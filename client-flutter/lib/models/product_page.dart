import 'product.dart';
import 'catalog_failure.dart';

class ProductPagination {
  const ProductPagination({
    required this.page,
    required this.limit,
    required this.total,
    required this.totalPages,
  });
  final int page, limit, total, totalPages;
  bool get hasNext => page < totalPages;
  factory ProductPagination.fromJson(
    Object? value, {
    required int page,
    required int limit,
    required int rows,
  }) {
    if (value is! Map<String, dynamic>) throw CatalogFailure.invalid;
    for (final k in ['page', 'limit', 'total', 'totalPages']) {
      if (value[k] is! int || value[k] < 0 || value[k] > 9007199254740991) {
        throw CatalogFailure.invalid;
      }
    }
    final p = value['page'] as int,
        l = value['limit'] as int,
        t = value['total'] as int,
        pages = value['totalPages'] as int;
    if (l < 1 || l > 100) throw CatalogFailure.invalid;
    final expected = t == 0 ? 0 : (t - 1) ~/ l + 1;
    if (p != page ||
        l != limit ||
        l < 1 ||
        l > 100 ||
        pages != expected ||
        (t == 0
            ? (p != 1 || rows != 0)
            : (p > pages || rows != (p < pages ? l : t - (p - 1) * l)))) {
      throw CatalogFailure.invalid;
    }
    return ProductPagination(page: p, limit: l, total: t, totalPages: pages);
  }
}

class ProductPage {
  ProductPage({required List<Product> items, required this.pagination})
    : items = List.unmodifiable(items);
  final List<Product> items;
  final ProductPagination pagination;
}
