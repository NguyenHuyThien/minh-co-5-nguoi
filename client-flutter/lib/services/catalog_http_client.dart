import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import '../models/catalog_failure.dart';
import '../state/session_controller.dart';
import 'api_config.dart';
import '../utils/catalog_json.dart';

// Hợp đồng backend@1871c14; dữ liệu main@bc77f0c có fixture riêng.
// Chỉ inject HTTP giả trong test, chưa xác nhận phiên bản được deploy.
class CatalogApiPaths {
  const CatalogApiPaths({
    this.markets = 'api/markets',
    this.stalls = 'api/stalls',
    this.products = 'api/products',
    this.orders = 'api/orders',
    this.stallApplications = 'api/stall-applications',
  });
  final String markets;
  final String stalls;
  final String products;
  final String orders;
  final String stallApplications;
}

class CatalogPostResponse {
  const CatalogPostResponse({
    required this.statusCode,
    required this.bodyBytes,
  });

  final int statusCode;
  final List<int> bodyBytes;
}

class CatalogHttpClient {
  CatalogHttpClient({
    required http.Client client,
    required this.config,
    required this.session,
    this.paths = const CatalogApiPaths(),
    this.allowedRoles = const {'customer'},
  }) : _client = client,
       _ownerRevision = session.sessionRevision;
  final http.Client _client;
  final ApiConfig config;
  final SessionController session;
  final CatalogApiPaths paths;
  final Set<String> allowedRoles;
  final int _ownerRevision;
  bool _closed = false;
  bool get hasAccess =>
      !_closed &&
      session.sessionRevision == _ownerRevision &&
      session.accessToken != null &&
      allowedRoles.contains(session.user?.role);
  void ensureAccess() => _checkSession();
  void _checkSession() {
    if (!hasAccess) throw CatalogFailure.stale;
  }

  Future<Object?> get(
    String path, {
    Map<String, String> query = const {},
  }) async {
    _checkSession();
    final token = session.accessToken!;
    try {
      final uri = config.resolvePath(path, query: query);
      final response = await _client
          .get(
            uri,
            headers: {
              'Accept': 'application/json',
              'Authorization': 'Bearer $token',
            },
          )
          .timeout(config.timeout);
      _checkSession();
      if (response.statusCode == 401) {
        await session.expireSession(expectedRevision: _ownerRevision);
        throw const CatalogFailure(
          CatalogFailureKind.unauthorized,
          'Phiên đăng nhập không còn hợp lệ. Vui lòng đăng nhập lại.',
          statusCode: 401,
        );
      }
      if (response.statusCode != 200) {
        final kind = switch (response.statusCode) {
          403 => CatalogFailureKind.forbidden,
          404 => CatalogFailureKind.notFound,
          >= 500 => CatalogFailureKind.server,
          _ => CatalogFailureKind.invalidResponse,
        };
        final message = switch (kind) {
          CatalogFailureKind.forbidden =>
            'Bạn không có quyền xem danh mục này.',
          CatalogFailureKind.notFound => 'Không tìm thấy dữ liệu danh mục.',
          CatalogFailureKind.server =>
            'Hệ thống danh mục đang gặp lỗi. Vui lòng thử lại.',
          _ => 'Chưa nhận được dữ liệu danh mục hợp lệ.',
        };
        throw CatalogFailure(kind, message, statusCode: response.statusCode);
      }
      return jsonDecode(utf8.decode(response.bodyBytes));
    } on CatalogFailure {
      rethrow;
    } on TimeoutException {
      _checkSession();
      throw const CatalogFailure(
        CatalogFailureKind.timeout,
        'Tải danh mục quá thời gian chờ. Vui lòng thử lại.',
      );
    } on SocketException {
      _checkSession();
      throw const CatalogFailure(
        CatalogFailureKind.network,
        'Không kết nối được danh mục. Vui lòng kiểm tra mạng.',
      );
    } on http.ClientException {
      _checkSession();
      throw const CatalogFailure(
        CatalogFailureKind.network,
        'Không kết nối được danh mục. Vui lòng kiểm tra mạng.',
      );
    } on FormatException {
      _checkSession();
      throw CatalogFailure.invalid;
    } catch (_) {
      _checkSession();
      throw const CatalogFailure(
        CatalogFailureKind.configuration,
        'Chưa xử lý được yêu cầu danh mục hoặc cấu hình đường dẫn chưa hợp lệ.',
      );
    }
  }

  Future<Map<String, dynamic>> envelope(
    String path, {
    Map<String, String> query = const {},
  }) async {
    final json = await get(path, query: query);
    _checkSession();
    if (json is! Map<String, dynamic>) throw CatalogFailure.invalid;
    return json;
  }

  List<Map<String, dynamic>> rows(Object? json) {
    if (json is! List) throw CatalogFailure.invalid;
    final result = <Map<String, dynamic>>[];
    final ids = <String>{};
    for (final row in json) {
      if (row is! Map<String, dynamic> ||
          !ids.add(CatalogJson.text(row, 'id'))) {
        throw CatalogFailure.invalid;
      }
      result.add(row);
    }
    return result;
  }

  Future<List<Map<String, dynamic>>> list(
    String path, {
    Map<String, String> query = const {},
  }) async => rows((await envelope(path, query: query))['data']);
  Future<Map<String, dynamic>> object(String path) async {
    final json = (await envelope(path))['data'];
    if (json is! Map<String, dynamic>) throw CatalogFailure.invalid;
    return json;
  }

  /// Gửi POST JSON có Bearer của đúng phiên hiện hành.
  /// Không nuốt TimeoutException/SocketException/ClientException để tầng gọi phân biệt kết quả chưa rõ.
  Future<CatalogPostResponse> postJsonRaw(
    String path, {
    required Map<String, Object?> body,
  }) async {
    _checkSession();
    final token = session.accessToken!;
    final uri = config.resolvePath(path);
    final encoded = utf8.encode(jsonEncode(body));
    final response = await _client
        .post(
          uri,
          headers: {
            'Accept': 'application/json',
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
          body: encoded,
        )
        .timeout(config.timeout);
    _checkSession();
    if (response.statusCode == 401) {
      await session.expireSession(expectedRevision: _ownerRevision);
      throw const CatalogFailure(
        CatalogFailureKind.unauthorized,
        'Phiên đăng nhập không còn hợp lệ. Vui lòng đăng nhập lại.',
        statusCode: 401,
      );
    }
    return CatalogPostResponse(
      statusCode: response.statusCode,
      bodyBytes: response.bodyBytes,
    );
  }

  /// Gửi PATCH JSON có Bearer của đúng phiên hiện hành.
  /// Không nuốt TimeoutException/SocketException/ClientException để tầng gọi tự xử lý lỗi.
  Future<CatalogPostResponse> patchJsonRaw(
    String path, {
    required Map<String, Object?> body,
  }) async {
    _checkSession();
    final token = session.accessToken!;
    final uri = config.resolvePath(path);
    final encoded = utf8.encode(jsonEncode(body));
    final response = await _client
        .patch(
          uri,
          headers: {
            'Accept': 'application/json',
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
          body: encoded,
        )
        .timeout(config.timeout);
    _checkSession();
    if (response.statusCode == 401) {
      await session.expireSession(expectedRevision: _ownerRevision);
      throw const CatalogFailure(
        CatalogFailureKind.unauthorized,
        'Phiên đăng nhập không còn hợp lệ. Vui lòng đăng nhập lại.',
        statusCode: 401,
      );
    }
    return CatalogPostResponse(
      statusCode: response.statusCode,
      bodyBytes: response.bodyBytes,
    );
  }

  void close() {
    _closed = true;
    _client.close();
  }
}
