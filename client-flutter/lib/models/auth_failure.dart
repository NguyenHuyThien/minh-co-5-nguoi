enum AuthFailureKind {
  configuration,
  validation,
  invalidCredentials,
  unauthorized,
  forbidden,
  conflict,
  rateLimited,
  network,
  timeout,
  server,
  invalidResponse,
  storage,
  unknown,
}

class AuthFailure implements Exception {
  const AuthFailure(
    this.kind,
    this.message, {
    this.statusCode,
    this.backendCode,
  });
  final AuthFailureKind kind;
  final String message;
  final int? statusCode;
  final String? backendCode;
  static const invalidResponse = AuthFailure(
    AuthFailureKind.invalidResponse,
    'Dữ liệu xác thực chưa đúng định dạng. Vui lòng thử lại sau.',
  );
  static const storage = AuthFailure(
    AuthFailureKind.storage,
    'Không đọc hoặc lưu được phiên trên thiết bị. Vui lòng thử lại.',
  );
}
