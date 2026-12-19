import '../models/auth_failure.dart';

// Chưa có cấu hình mặc định hoặc đọc URL từ môi trường để tự bật API.
class ApiConfig {
  ApiConfig({
    required this.baseUri,
    this.authPath = 'api/auth',
    this.timeout = const Duration(seconds: 15),
  }) {
    if (!['https', 'http'].contains(baseUri.scheme) ||
        !baseUri.hasAuthority ||
        baseUri.host.isEmpty ||
        baseUri.userInfo.isNotEmpty ||
        baseUri.hasQuery ||
        baseUri.hasFragment ||
        timeout <= Duration.zero ||
        authPath.isEmpty ||
        !RegExp(r'^[A-Za-z0-9_/-]+$').hasMatch(authPath) ||
        authPath.startsWith('/') ||
        authPath.contains('..') ||
        authPath.contains('?') ||
        authPath.contains('#')) {
      throw const AuthFailure(
        AuthFailureKind.configuration,
        'Cấu hình kết nối xác thực chưa hợp lệ.',
      );
    }
  }
  final Uri baseUri;
  final String authPath;
  final Duration timeout;
  Uri resolvePath(String path, {Map<String, String> query = const {}}) {
    final relative = Uri.tryParse(path);
    if (relative == null ||
        relative.hasScheme ||
        relative.hasAuthority ||
        path.startsWith('/') ||
        relative.hasQuery ||
        relative.hasFragment ||
        relative.pathSegments.any((part) => part == '..') ||
        path.isEmpty ||
        path.contains(r'\')) {
      throw const AuthFailure(
        AuthFailureKind.configuration,
        'Đường dẫn API chưa hợp lệ.',
      );
    }
    final base = baseUri.toString().endsWith('/')
        ? baseUri
        : Uri.parse('$baseUri/');
    return base
        .resolve(path)
        .replace(queryParameters: query.isEmpty ? null : query);
  }

  Uri endpoint(String action) =>
      resolvePath('${authPath.replaceFirst(RegExp(r"/+$"), "")}/$action');
}
