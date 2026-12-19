import 'auth_failure.dart';

class AuthUser {
  const AuthUser({
    required this.id,
    required this.email,
    required this.fullName,
    required this.role,
    this.phone,
    this.status,
  });
  final String id;
  final String email;
  final String fullName;
  final String role;
  final String? phone;
  // Có trong user Backend hiện tại; không coi HTTP 200 với tài khoản khóa là phiên hợp lệ.
  final String? status;

  factory AuthUser.fromJson(Map<String, dynamic> json) {
    String requiredString(String key) {
      final value = json[key];
      if (value is! String || value.trim().isEmpty) {
        throw AuthFailure.invalidResponse;
      }
      return value.trim();
    }

    final email = requiredString('email');
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
      throw AuthFailure.invalidResponse;
    }
    final phone = json['phone'];
    final status = json['status'];
    if ((phone != null && phone is! String) ||
        (status != null && status is! String)) {
      throw AuthFailure.invalidResponse;
    }
    return AuthUser(
      id: requiredString('id'),
      email: email,
      fullName: requiredString('full_name'),
      role: requiredString('role'),
      phone: phone as String?,
      status: status as String?,
    );
  }
}

class LoginResult {
  const LoginResult({required this.token, required this.user});
  final String token;
  final AuthUser user;
  factory LoginResult.fromJson(Map<String, dynamic> json) {
    final token = json['token'];
    final user = json['user'];
    if (token is! String ||
        token.isEmpty ||
        RegExp(r'\s').hasMatch(token) ||
        user is! Map<String, dynamic>) {
      throw AuthFailure.invalidResponse;
    }
    return LoginResult(token: token, user: AuthUser.fromJson(user));
  }
}
