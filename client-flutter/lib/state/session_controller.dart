import 'package:flutter/foundation.dart';
import '../models/auth_failure.dart';
import '../models/auth_user.dart';
import '../services/auth_service.dart';
import '../services/token_store.dart';

enum SessionStatus { checking, signedOut, signedIn, checkFailed }

class SessionController extends ChangeNotifier {
  SessionController({
    required this.auth,
    required this.tokens,
    this.onClearApiState,
    this.allowedRoles = const {'customer'},
  });
  final AuthService auth;
  final TokenStore tokens;
  // Dành cho dữ liệu API theo người dùng ở giai đoạn sau. Không xóa state demo.
  final VoidCallback? onClearApiState;
  final Set<String> allowedRoles;
  SessionStatus _status = SessionStatus.checking;
  AuthUser? _user;
  String? _token;
  AuthFailure? _failure;
  bool _busy = false;
  bool _logoutPending = false;
  bool _disposed = false;
  int _epoch = 0;
  Future<void> _storageQueue = Future.value();

  SessionStatus get status => _status;
  int get sessionRevision => _epoch;
  AuthUser? get user => _user;
  AuthFailure? get failure => _failure;
  bool get busy => _busy;
  bool get logoutPending => _logoutPending;
  String? get accessToken =>
      !_disposed &&
          _status == SessionStatus.signedIn &&
          !_busy &&
          !_logoutPending
      ? _token
      : null;
  bool _current(int epoch) => !_disposed && _epoch == epoch;
  void _emit() {
    if (!_disposed) notifyListeners();
  }

  /// Xóa thông báo lỗi cũ khi chuyển qua lại giữa màn đăng nhập và đăng ký.
  void clearFailure() {
    if (_disposed ||
        _busy ||
        _status != SessionStatus.signedOut ||
        _failure == null) {
      return;
    }
    _failure = null;
    _emit();
  }

  void _dropIdentity() {
    _user = null;
    _token = null;
    onClearApiState?.call();
  }

  Future<T> _storage<T>(Future<T> Function() operation) {
    final next = _storageQueue.then((_) => operation());
    _storageQueue = next.then<void>(
      (_) {},
      onError: (Object error, StackTrace stack) {},
    );
    return next;
  }

  AuthFailure _asFailure(Object error) => error is AuthFailure
      ? error
      : const AuthFailure(
          AuthFailureKind.unknown,
          'Chưa xử lý được phiên đăng nhập. Vui lòng thử lại.',
        );
  void _checkUser(AuthUser user, {bool forRegistration = false}) {
    final roles = forRegistration ? const {'customer'} : allowedRoles;
    if (!roles.contains(user.role)) {
      throw AuthFailure(
        AuthFailureKind.forbidden,
        roles.length == 1 && roles.contains('customer')
            ? 'Tài khoản này không dành cho ứng dụng khách hàng.'
            : 'Tài khoản quản trị hoặc vai trò này không hỗ trợ trên ứng dụng Đi Chợ Hộ.',
      );
    }
    if (user.status != null && user.status != 'active') {
      throw const AuthFailure(
        AuthFailureKind.forbidden,
        'Tài khoản chưa hoạt động hoặc đang bị khóa.',
      );
    }
  }

  Future<void> restoreSession() async {
    if (_disposed || _busy || _logoutPending) return;
    final epoch = ++_epoch;
    _busy = true;
    _status = SessionStatus.checking;
    _failure = null;
    _dropIdentity();
    _emit();
    try {
      String? token;
      try {
        token = await _storage(tokens.read);
      } catch (_) {
        throw AuthFailure.storage;
      }
      if (!_current(epoch)) return;
      if (token == null || token.trim().isEmpty) {
        _status = SessionStatus.signedOut;
        return;
      }
      final user = await auth.getCurrentUser(token);
      if (!_current(epoch)) return;
      try {
        _checkUser(user);
      } on AuthFailure catch (error) {
        await _invalidate(epoch, error);
        return;
      }
      _user = user;
      _token = token;
      _status = SessionStatus.signedIn;
    } catch (error) {
      if (!_current(epoch)) return;
      final failure = _asFailure(error);
      if (failure.kind == AuthFailureKind.unauthorized) {
        await _invalidate(epoch, failure);
      } else {
        // Mạng/500/403 không đồng nghĩa token hết hạn. Giữ token trên thiết bị.
        _failure = failure;
        _status = SessionStatus.checkFailed;
      }
    } finally {
      if (_current(epoch)) {
        _busy = false;
        _emit();
      }
    }
  }

  Future<void> _invalidate(int epoch, AuthFailure reason) async {
    _dropIdentity();
    try {
      await _storage(() async {
        if (_current(epoch)) await tokens.clear();
      });
      if (!_current(epoch)) return;
      _logoutPending = false;
      _status = SessionStatus.signedOut;
      _failure = reason;
    } catch (_) {
      if (!_current(epoch)) return;
      _logoutPending = true;
      _status = SessionStatus.checkFailed;
      _failure = AuthFailure.storage;
    }
  }

  Future<bool> login({required String email, required String password}) async {
    if (_disposed ||
        _busy ||
        _logoutPending ||
        _status != SessionStatus.signedOut) {
      return false;
    }
    final epoch = ++_epoch;
    _busy = true;
    _failure = null;
    _emit();
    try {
      final result = await auth.login(email: email, password: password);
      if (!_current(epoch)) return false;
      _checkUser(result.user);
      try {
        await _storage(() async {
          if (_current(epoch)) await tokens.write(result.token);
        });
      } catch (_) {
        if (_current(epoch)) await _invalidate(epoch, AuthFailure.storage);
        return false;
      }
      if (!_current(epoch)) return false;
      _user = result.user;
      _token = result.token;
      _status = SessionStatus.signedIn;
      return true;
    } catch (error) {
      if (_current(epoch)) {
        _failure = _asFailure(error);
        _user = null;
        _token = null;
        _status = SessionStatus.signedOut;
      }
      return false;
    } finally {
      if (_current(epoch)) {
        _busy = false;
        _emit();
      }
    }
  }

  Future<AuthUser?> register({
    required String fullName,
    required String email,
    required String phone,
    required String password,
  }) async {
    if (_disposed ||
        _busy ||
        _logoutPending ||
        _status != SessionStatus.signedOut) {
      return null;
    }
    final epoch = ++_epoch;
    _busy = true;
    _failure = null;
    _emit();
    try {
      final user = await auth.register(
        fullName: fullName,
        email: email,
        phone: phone,
        password: password,
      );
      if (!_current(epoch)) return null;
      _checkUser(user, forRegistration: true);
      return user; // Không tạo phiên và không lưu token.
    } catch (error) {
      if (_current(epoch)) _failure = _asFailure(error);
      return null;
    } finally {
      if (_current(epoch)) {
        _busy = false;
        _emit();
      }
    }
  }

  // 401 từ API khác chỉ kết thúc đúng phiên đã gửi request.
  Future<void> expireSession({required int expectedRevision}) async {
    if (!_current(expectedRevision) || _status != SessionStatus.signedIn) {
      return;
    }
    final epoch = ++_epoch;
    _busy = true;
    _status = SessionStatus.checking;
    final clearing = _invalidate(
      epoch,
      const AuthFailure(
        AuthFailureKind.unauthorized,
        'Phiên đăng nhập không còn hợp lệ. Vui lòng đăng nhập lại.',
        statusCode: 401,
      ),
    );
    _emit();
    try {
      await clearing;
    } finally {
      if (_current(epoch)) {
        _busy = false;
        _emit();
      }
    }
  }

  Future<void> logout() async {
    if (_disposed || (_logoutPending && _busy)) return;
    // Vô hiệu cả response cũ, kể cả login hoặc /me đang chờ.
    final epoch = ++_epoch;
    _logoutPending = true;
    _busy = true;
    _status = SessionStatus.checking;
    _failure = null;
    _dropIdentity();
    _emit();
    try {
      // Xếp sau write đang chạy để token cũ không xuất hiện lại sau đăng xuất.
      await _storage(() async {
        if (_current(epoch)) await tokens.clear();
      });
      if (!_current(epoch)) return;
      _logoutPending = false;
      _status = SessionStatus.signedOut;
    } catch (_) {
      if (_current(epoch)) {
        _status = SessionStatus.checkFailed;
        _failure = AuthFailure.storage;
      }
    } finally {
      if (_current(epoch)) {
        _busy = false;
        _emit();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _epoch++;
    auth.close();
    super.dispose();
  }
}
