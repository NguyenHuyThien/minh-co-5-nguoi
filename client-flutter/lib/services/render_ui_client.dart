import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

import '../models/auth_failure.dart';
import '../models/auth_user.dart';
import 'api_config.dart';
import 'auth_service.dart';
import 'token_store.dart';

final Uri renderUiOrigin = Uri.parse('https://minh-co-5-nguoi.onrender.com');

/// Các vai trò được phép sử dụng ứng dụng Flutter Render UI (chặn admin).
const Set<String> renderUiAllowedRoles = {'customer', 'merchant', 'shopper'};

final ApiConfig renderUiApiConfig = ApiConfig(
  baseUri: renderUiOrigin,
  timeout: const Duration(seconds: 60),
);

http.Client createRenderDirectClient() =>
    IOClient(HttpClient()..findProxy = (_) => 'DIRECT');

class RenderRamTokenStore implements TokenStore {
  String? _value;
  String? _verifiedId;
  String? _verifiedEmail;
  String? _pendingToken;
  String? _pendingId;
  String? _pendingEmail;

  String? get verifiedId => _verifiedId;
  String? get verifiedEmail => _verifiedEmail;

  void stageVerifiedUser({
    required String token,
    required String id,
    required String email,
  }) {
    _pendingToken = token;
    _pendingId = id;
    _pendingEmail = email;
  }

  @override
  Future<String?> read() async => _value;

  @override
  Future<void> write(String token) async {
    if (token.isEmpty) throw AuthFailure.storage;
    _value = token;
    if (_pendingToken == token) {
      _verifiedId = _pendingId;
      _verifiedEmail = _pendingEmail;
    }
    _pendingToken = null;
    _pendingId = null;
    _pendingEmail = null;
  }

  void clearSync() {
    _value = null;
    _verifiedId = null;
    _verifiedEmail = null;
    _pendingToken = null;
    _pendingId = null;
    _pendingEmail = null;
  }

  @override
  Future<void> clear() async => clearSync();
}

/// Bộ lưu phiên cho luồng Render UI: chỉ lưu chuỗi token truy cập vào
/// [SharedPreferencesTokenStore] (không lưu mật khẩu hay dữ liệu cá nhân),
/// đồng thời xếp hàng tuần tự mọi thao tác đọc/ghi/xóa và giữ ràng buộc danh
/// tính xác minh trong RAM để chống sống lại phiên từ phản hồi muộn.
class RenderSessionTokenStore implements TokenStore {
  RenderSessionTokenStore({TokenStore? inner})
    : _inner = inner ?? SharedPreferencesTokenStore();

  final TokenStore _inner;
  Future<void> _queue = Future<void>.value();
  int _clearGeneration = 0;

  String? _boundToken;
  String? _boundId;
  String? _boundEmail;
  String? _boundRole;
  String? _pendingToken;
  String? _pendingId;
  String? _pendingEmail;
  String? _pendingRole;

  int get clearGeneration => _clearGeneration;

  bool hasBoundIdentityFor(String token) =>
      _boundToken == token && _boundId != null && _boundEmail != null;

  bool matchesBoundIdentity({
    required String token,
    required String id,
    required String email,
    String? role,
  }) =>
      _boundToken == token &&
      _boundId == id &&
      _boundEmail == email &&
      (_boundRole == null || role == null || _boundRole == role);

  void stageVerifiedUser({
    required String token,
    required String id,
    required String email,
    String? role,
    required int expectedGeneration,
  }) {
    if (_clearGeneration != expectedGeneration) return;
    _pendingToken = token;
    _pendingId = id;
    _pendingEmail = email;
    _pendingRole = role;
  }

  void bindVerifiedUser({
    required String token,
    required String id,
    required String email,
    String? role,
    required int expectedGeneration,
  }) {
    if (_clearGeneration != expectedGeneration) return;
    _boundToken = token;
    _boundId = id;
    _boundEmail = email;
    _boundRole = role;
  }

  /// Chỉ dọn trạng thái danh tính tạm trong RAM khi hủy widget/đóng client;
  /// tuyệt đối không xóa token đã lưu trong SharedPreferences.
  void resetMemory() {
    _clearGeneration++;
    _boundToken = null;
    _boundId = null;
    _boundEmail = null;
    _boundRole = null;
    _pendingToken = null;
    _pendingId = null;
    _pendingEmail = null;
    _pendingRole = null;
  }

  Future<T> _serialize<T>(Future<T> Function() operation) {
    final next = _queue.then((_) => operation());
    _queue = next.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return next;
  }

  @override
  Future<String?> read() => _serialize(_inner.read);

  @override
  Future<void> write(String token) {
    final gen = _clearGeneration;
    return _serialize(() async {
      if (token.isEmpty) throw AuthFailure.storage;
      if (_clearGeneration != gen) {
        _pendingToken = null;
        _pendingId = null;
        _pendingEmail = null;
        _pendingRole = null;
        return;
      }
      try {
        await _inner.write(token);
      } catch (_) {
        _pendingToken = null;
        _pendingId = null;
        _pendingEmail = null;
        _pendingRole = null;
        rethrow;
      }
      if (_clearGeneration != gen) {
        _pendingToken = null;
        _pendingId = null;
        _pendingEmail = null;
        _pendingRole = null;
        return;
      }
      if (_pendingToken == token) {
        _boundToken = token;
        _boundId = _pendingId;
        _boundEmail = _pendingEmail;
        _boundRole = _pendingRole;
      } else {
        _boundToken = null;
        _boundId = null;
        _boundEmail = null;
        _boundRole = null;
      }
      _pendingToken = null;
      _pendingId = null;
      _pendingEmail = null;
      _pendingRole = null;
    });
  }

  @override
  Future<void> clear() {
    resetMemory();
    return _serialize(_inner.clear);
  }
}

class RenderUiHttpClient extends http.BaseClient {
  RenderUiHttpClient({
    required http.Client inner,
    required this.tokens,
    this.allowOrderCreation = false,
  }) : _inner = inner;

  final http.Client _inner;
  final TokenStore tokens;
  final bool allowOrderCreation;
  bool _closed = false;
  bool _loginInFlight = false;
  bool _registerInFlight = false;
  bool _orderCreateInFlight = false;
  bool _orderStatusUpdateInFlight = false;
  bool _stallApplicationCreateInFlight = false;
  String? _pendingBearer;

  static final RegExp _uuid = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );
  static final RegExp _areasPath = RegExp(
    r'^/api/markets/[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}/areas$',
  );
  static final RegExp _productDetailPath = RegExp(
    r'^/api/products/[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );
  static final RegExp _orderDetailPath = RegExp(
    r'^/api/orders/[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );
  static final RegExp _orderStatusPath = RegExp(
    r'^/api/orders/[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}/status$',
  );
  static final RegExp _myStallApplicationDetailPath = RegExp(
    r'^/api/stall-applications/mine/[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );
  static final RegExp _dateOnly = RegExp(r'^[1-9]\d{3}-\d{2}-\d{2}$');
  static const Set<String> _orderStatuses = {
    'all',
    'pending',
    'confirmed',
    'preparing',
    'ready',
    'shopping',
    'delivering',
    'delivered',
    'completed',
    'cancelled',
  };
  static const Set<String> _applicationStatuses = {
    'pending',
    'approved',
    'rejected',
  };

  Future<T> withPendingMeBearer<T>(
    String token,
    Future<T> Function() action,
  ) async {
    _pendingBearer = token;
    try {
      return await action();
    } finally {
      _pendingBearer = null;
    }
  }

  static bool _isValidPositivePageLimit(Map<String, String> params) {
    final page = int.tryParse(params['page'] ?? '');
    final limit = int.tryParse(params['limit'] ?? '');
    return page != null &&
        page > 0 &&
        params['page'] == page.toString() &&
        limit != null &&
        limit > 0 &&
        limit <= 100 &&
        params['limit'] == limit.toString();
  }

  static bool _isAllowedAuthenticatedGet(Uri uri) {
    final allParams = uri.queryParametersAll;
    for (final values in allParams.values) {
      if (values.length != 1) return false;
    }
    final params = uri.queryParameters;
    final path = uri.path;
    const orders = '/api/orders/mine';
    if (path == orders) {
      return params.length == 2 && _isValidPositivePageLimit(params);
    }
    if (path.startsWith('$orders/')) {
      return !uri.hasQuery && _uuid.hasMatch(path.substring(orders.length + 1));
    }
    if (path == '/api/orders/assigned') {
      if (!_isValidPositivePageLimit(params)) return false;
      for (final key in params.keys) {
        if (key != 'page' &&
            key != 'limit' &&
            key != 'status' &&
            key != 'marketId' &&
            key != 'date' &&
            key != 'keyword') {
          return false;
        }
      }
      final status = params['status'];
      if (status != null && !_orderStatuses.contains(status)) return false;
      final marketId = params['marketId'];
      if (marketId != null && !_uuid.hasMatch(marketId)) return false;
      final date = params['date'];
      if (date != null && !_dateOnly.hasMatch(date)) return false;
      final keyword = params['keyword'];
      if (keyword != null &&
          (keyword.trim().isEmpty || keyword.trim().length > 200)) {
        return false;
      }
      return true;
    }
    if (_orderDetailPath.hasMatch(path)) {
      return !uri.hasQuery;
    }
    if (path == '/api/stall-applications/mine') {
      if (!_isValidPositivePageLimit(params)) return false;
      for (final key in params.keys) {
        if (key != 'page' &&
            key != 'limit' &&
            key != 'status' &&
            key != 'marketId' &&
            key != 'areaId') {
          return false;
        }
      }
      final status = params['status'];
      if (status != null && !_applicationStatuses.contains(status)) {
        return false;
      }
      final marketId = params['marketId'];
      if (marketId != null && !_uuid.hasMatch(marketId)) return false;
      final areaId = params['areaId'];
      if (areaId != null && !_uuid.hasMatch(areaId)) return false;
      return true;
    }
    if (_myStallApplicationDetailPath.hasMatch(path)) {
      return !uri.hasQuery;
    }
    if (path == '/api/markets') {
      return params.length == 1 && params['status'] == 'active';
    }
    if (_areasPath.hasMatch(path) || _productDetailPath.hasMatch(path)) {
      return !uri.hasQuery;
    }
    if (path == '/api/stalls') {
      final marketId = params['marketId'];
      if (marketId == null || !_uuid.hasMatch(marketId)) return false;
      for (final key in params.keys) {
        if (key != 'marketId' && key != 'areaId') return false;
      }
      final areaId = params['areaId'];
      if (areaId != null && !_uuid.hasMatch(areaId)) return false;
      return true;
    }
    if (path == '/api/products') {
      final marketId = params['marketId'];
      final page = int.tryParse(params['page'] ?? '');
      final limit = int.tryParse(params['limit'] ?? '');
      if (marketId == null ||
          !_uuid.hasMatch(marketId) ||
          page == null ||
          page < 1 ||
          limit == null ||
          limit < 1 ||
          limit > 100) {
        return false;
      }
      for (final key in params.keys) {
        if (key != 'marketId' &&
            key != 'page' &&
            key != 'limit' &&
            key != 'stallId' &&
            key != 'search') {
          return false;
        }
      }
      final stallId = params['stallId'];
      if (stallId != null && !_uuid.hasMatch(stallId)) return false;
      final search = params['search'];
      if (search != null && search.trim().isEmpty) return false;
      return true;
    }
    return false;
  }

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (_closed) throw StateError('RenderUiHttpClient closed');
    final uri = request.url;
    if (uri.scheme != 'https' ||
        uri.origin != renderUiOrigin.origin ||
        uri.userInfo.isNotEmpty ||
        uri.hasFragment) {
      throw StateError('Blocked origin');
    }

    final path = uri.path;
    final isHealth =
        request.method == 'GET' && path == '/health' && !uri.hasQuery;
    final isLogin =
        request.method == 'POST' && path == '/api/auth/login' && !uri.hasQuery;
    final isRegister =
        request.method == 'POST' &&
        path == '/api/auth/register' &&
        !uri.hasQuery;
    final isCreateOrder =
        allowOrderCreation &&
        request.method == 'POST' &&
        path == '/api/orders' &&
        !uri.hasQuery;
    final isCreateStallApplication =
        request.method == 'POST' &&
        path == '/api/stall-applications' &&
        !uri.hasQuery;
    final isUpdateOrderStatus =
        request.method == 'PATCH' &&
        _orderStatusPath.hasMatch(path) &&
        !uri.hasQuery;
    final isMe =
        request.method == 'GET' && path == '/api/auth/me' && !uri.hasQuery;
    final isAuthenticatedGet =
        request.method == 'GET' && _isAllowedAuthenticatedGet(uri);

    if (!(isHealth ||
        isLogin ||
        isRegister ||
        isCreateOrder ||
        isCreateStallApplication ||
        isUpdateOrderStatus ||
        isMe ||
        isAuthenticatedGet)) {
      throw StateError('Blocked route');
    }

    final authValues = request.headers.entries
        .where((entry) => entry.key.toLowerCase() == 'authorization')
        .map((entry) => entry.value)
        .toList();

    if (isHealth || isLogin || isRegister) {
      if (authValues.isNotEmpty) {
        throw StateError('Unexpected Authorization header');
      }
    } else {
      final expectedToken = isMe
          ? (_pendingBearer ?? await tokens.read())
          : await tokens.read();
      if (expectedToken == null ||
          expectedToken.isEmpty ||
          authValues.length != 1 ||
          authValues.single != 'Bearer $expectedToken') {
        throw StateError('Blocked bearer header');
      }
    }

    request.followRedirects = false;
    request.maxRedirects = 0;

    if (isLogin) {
      if (_loginInFlight) throw StateError('Concurrent login blocked');
      _loginInFlight = true;
      try {
        return await _inner.send(request);
      } finally {
        _loginInFlight = false;
      }
    }
    if (isRegister) {
      if (_registerInFlight) throw StateError('Concurrent register blocked');
      _registerInFlight = true;
      try {
        return await _inner.send(request);
      } finally {
        _registerInFlight = false;
      }
    }
    if (isCreateOrder) {
      if (_orderCreateInFlight) {
        throw StateError('Concurrent order create blocked');
      }
      _orderCreateInFlight = true;
      try {
        return await _inner.send(request);
      } finally {
        _orderCreateInFlight = false;
      }
    }
    if (isCreateStallApplication) {
      if (_stallApplicationCreateInFlight) {
        throw StateError('Concurrent stall application create blocked');
      }
      _stallApplicationCreateInFlight = true;
      try {
        return await _inner.send(request);
      } finally {
        _stallApplicationCreateInFlight = false;
      }
    }
    if (isUpdateOrderStatus) {
      if (_orderStatusUpdateInFlight) {
        throw StateError('Concurrent order status update blocked');
      }
      _orderStatusUpdateInFlight = true;
      try {
        return await _inner.send(request);
      } finally {
        _orderStatusUpdateInFlight = false;
      }
    }
    return _inner.send(request);
  }

  @override
  void close() {
    _closed = true;
    _pendingBearer = null;
    _inner.close();
  }
}

class RenderUiAuthService extends AuthService {
  RenderUiAuthService({
    required RenderUiHttpClient client,
    required this.tokens,
    ApiConfig? config,
  }) : _lockedClient = client,
       super(client: client, config: config ?? renderUiApiConfig);

  final RenderUiHttpClient _lockedClient;
  final RenderSessionTokenStore tokens;
  bool _closed = false;

  void _requireActiveRole(AuthUser user, {required Set<String> roles}) {
    if (!roles.contains(user.role)) {
      throw AuthFailure(
        AuthFailureKind.forbidden,
        roles.length == 1 && roles.contains('customer')
            ? 'Tài khoản này không dành cho ứng dụng khách hàng.'
            : 'Tài khoản quản trị hoặc vai trò này không hỗ trợ trên ứng dụng Đi Chợ Hộ.',
      );
    }
    if (user.status != 'active') {
      throw const AuthFailure(
        AuthFailureKind.forbidden,
        'Tài khoản chưa hoạt động hoặc đang bị khóa.',
      );
    }
  }

  @override
  Future<AuthUser> register({
    required String fullName,
    required String email,
    required String phone,
    required String password,
  }) async {
    final user = await super.register(
      fullName: fullName,
      email: email,
      phone: phone,
      password: password,
    );
    _requireActiveRole(user, roles: const {'customer'});
    if (_closed) throw AuthFailure.invalidResponse;
    return user;
  }

  @override
  Future<LoginResult> login({
    required String email,
    required String password,
  }) async {
    final gen = tokens.clearGeneration;
    final result = await super.login(email: email, password: password);
    _requireActiveRole(result.user, roles: renderUiAllowedRoles);
    final me = await _lockedClient.withPendingMeBearer(
      result.token,
      () => super.getCurrentUser(result.token),
    );
    _requireActiveRole(me, roles: renderUiAllowedRoles);
    if (me.id != result.user.id ||
        me.email != result.user.email ||
        me.role != result.user.role) {
      throw const AuthFailure(
        AuthFailureKind.invalidResponse,
        'Thông tin xác minh /me không khớp tài khoản đăng nhập.',
      );
    }
    if (_closed || tokens.clearGeneration != gen) {
      throw AuthFailure.invalidResponse;
    }
    tokens.stageVerifiedUser(
      token: result.token,
      id: me.id,
      email: me.email,
      role: me.role,
      expectedGeneration: gen,
    );
    return LoginResult(token: result.token, user: me);
  }

  @override
  Future<AuthUser> getCurrentUser(String token) async {
    final gen = tokens.clearGeneration;
    final me = await super.getCurrentUser(token);
    if (!renderUiAllowedRoles.contains(me.role) ||
        (me.status != null && me.status != 'active')) {
      return me;
    }
    if (me.status != 'active') {
      throw const AuthFailure(
        AuthFailureKind.unauthorized,
        'Tài khoản chưa hoạt động hoặc không xác định được trạng thái.',
      );
    }
    if (tokens.hasBoundIdentityFor(token)) {
      if (!tokens.matchesBoundIdentity(
        token: token,
        id: me.id,
        email: me.email,
        role: me.role,
      )) {
        throw const AuthFailure(
          AuthFailureKind.unauthorized,
          'Thông tin tài khoản xác minh không khớp phiên hiện tại. Vui lòng đăng nhập lại.',
        );
      }
    } else if (!_closed && tokens.clearGeneration == gen) {
      tokens.bindVerifiedUser(
        token: token,
        id: me.id,
        email: me.email,
        role: me.role,
        expectedGeneration: gen,
      );
    }
    return me;
  }

  @override
  void close() {
    _closed = true;
    tokens.resetMemory();
    super.close();
  }
}

Future<bool> checkRenderHealth(http.Client client) async {
  try {
    final response = await client
        .get(
          renderUiOrigin.resolve('/health'),
          headers: const {'Accept': 'application/json'},
        )
        .timeout(renderUiApiConfig.timeout);
    if (response.statusCode != 200) return false;
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    return decoded is Map &&
        decoded['duLieu'] is Map &&
        decoded['duLieu']['trangThai'] == 'OK';
  } catch (_) {
    return false;
  }
}
