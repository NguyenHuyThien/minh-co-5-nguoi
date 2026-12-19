import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import '../models/auth_failure.dart';
import '../models/auth_user.dart';
import 'api_config.dart';

class AuthService {
  // Bắt buộc inject client. Ứng dụng mặc định không tạo HTTP client hoặc gọi API.
  AuthService({required http.Client client, required this.config})
    : _client = client;
  final http.Client _client;
  final ApiConfig config;

  Future<AuthUser> register({
    required String fullName,
    required String email,
    required String phone,
    required String password,
  }) async {
    final json = await _send(
      'POST',
      'register',
      expected: 201,
      body: {
        'full_name': fullName.trim(),
        'email': email.trim(),
        'phone': phone.trim(),
        'password': password,
        'role': 'customer',
      },
    );
    final user = json['user'];
    if (user is! Map<String, dynamic>) throw AuthFailure.invalidResponse;
    return AuthUser.fromJson(user);
  }

  Future<LoginResult> login({
    required String email,
    required String password,
  }) async => LoginResult.fromJson(
    await _send(
      'POST',
      'login',
      expected: 200,
      body: {'email': email.trim(), 'password': password},
    ),
  );

  Future<AuthUser> getCurrentUser(String token) async {
    if (token.isEmpty || RegExp(r'\s').hasMatch(token)) {
      throw AuthFailure.invalidResponse;
    }
    final json = await _send('GET', 'me', expected: 200, token: token);
    final user = json['user'];
    if (user is! Map<String, dynamic>) throw AuthFailure.invalidResponse;
    return AuthUser.fromJson(user);
  }

  Future<Map<String, dynamic>> _send(
    String method,
    String action, {
    required int expected,
    Map<String, dynamic>? body,
    String? token,
  }) async {
    try {
      final headers = <String, String>{
        'Accept': 'application/json',
        if (body != null) 'Content-Type': 'application/json; charset=utf-8',
        if (token != null) 'Authorization': 'Bearer $token',
      };
      final uri = config.endpoint(action);
      final response =
          await (method == 'GET'
                  ? _client.get(uri, headers: headers)
                  : _client.post(uri, headers: headers, body: jsonEncode(body)))
              .timeout(config.timeout);
      if (response.statusCode != expected) {
        String? code;
        try {
          final error = jsonDecode(utf8.decode(response.bodyBytes));
          if (error is Map<String, dynamic> && error['code'] is String) {
            code = error['code'] as String;
          }
        } catch (_) {
          /* Lỗi HTML/JSON không làm lộ nội dung kỹ thuật ra UI. */
        }
        final status = response.statusCode;
        final kind = switch (status) {
          400 || 422 => AuthFailureKind.validation,
          401 =>
            action == 'login'
                ? AuthFailureKind.invalidCredentials
                : AuthFailureKind.unauthorized,
          403 => AuthFailureKind.forbidden,
          409 => AuthFailureKind.conflict,
          429 => AuthFailureKind.rateLimited,
          >= 500 => AuthFailureKind.server,
          >= 200 && < 300 => AuthFailureKind.invalidResponse,
          _ => AuthFailureKind.unknown,
        };
        final message = switch (kind) {
          AuthFailureKind.validation =>
            'Thông tin chưa hợp lệ. Vui lòng kiểm tra và thử lại.',
          AuthFailureKind.invalidCredentials =>
            'Email hoặc mật khẩu không đúng.',
          AuthFailureKind.unauthorized =>
            'Phiên đăng nhập không còn hợp lệ. Vui lòng đăng nhập lại.',
          AuthFailureKind.forbidden =>
            'Tài khoản không có quyền truy cập hoặc đang bị khóa.',
          AuthFailureKind.conflict =>
            'Email hoặc số điện thoại đã được sử dụng. Vui lòng kiểm tra lại.',
          AuthFailureKind.rateLimited =>
            'Bạn đã thử đăng nhập quá nhiều lần. Vui lòng chờ rồi thử lại.',
          AuthFailureKind.server =>
            'Hệ thống xác thực đang gặp lỗi. Vui lòng thử lại sau.',
          _ => 'Chưa nhận được kết quả xác thực hợp lệ. Vui lòng thử lại sau.',
        };
        throw AuthFailure(kind, message, statusCode: status, backendCode: code);
      }
      final json = jsonDecode(utf8.decode(response.bodyBytes));
      if (json is! Map<String, dynamic>) throw AuthFailure.invalidResponse;
      return json;
    } on AuthFailure {
      rethrow;
    } on TimeoutException {
      throw const AuthFailure(
        AuthFailureKind.timeout,
        'Kết nối xác thực quá thời gian chờ. Vui lòng thử lại.',
      );
    } on SocketException {
      throw const AuthFailure(
        AuthFailureKind.network,
        'Không kết nối được hệ thống xác thực. Vui lòng kiểm tra mạng.',
      );
    } on http.ClientException {
      throw const AuthFailure(
        AuthFailureKind.network,
        'Không kết nối được hệ thống xác thực. Vui lòng kiểm tra mạng.',
      );
    } on FormatException {
      throw AuthFailure.invalidResponse;
    } catch (_) {
      throw const AuthFailure(
        AuthFailureKind.unknown,
        'Chưa xử lý được yêu cầu xác thực. Vui lòng thử lại.',
      );
    }
  }

  // Service sở hữu client được truyền vào; không dùng chung client với vòng đời khác.
  void close() => _client.close();
}
