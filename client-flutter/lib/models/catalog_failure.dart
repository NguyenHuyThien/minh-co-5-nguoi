enum CatalogFailureKind {
  configuration,
  unauthorized,
  forbidden,
  notFound,
  server,
  network,
  timeout,
  invalidResponse,
  scopeMismatch,
  unavailable,
  staleSession,
}

class CatalogFailure implements Exception {
  const CatalogFailure(this.kind, this.message, {this.statusCode});
  final CatalogFailureKind kind;
  final String message;
  final int? statusCode;
  static const invalid = CatalogFailure(
    CatalogFailureKind.invalidResponse,
    'Dữ liệu danh mục chưa hợp lệ. Vui lòng thử lại sau.',
  );
  static const scope = CatalogFailure(
    CatalogFailureKind.scopeMismatch,
    'Dữ liệu không thuộc chợ, khu vực hoặc gian hàng đang xem.',
  );
  static const stale = CatalogFailure(
    CatalogFailureKind.staleSession,
    'Phiên danh mục đã thay đổi. Vui lòng mở lại từ phiên hiện tại.',
  );
}
