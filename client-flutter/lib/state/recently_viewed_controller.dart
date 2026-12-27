import 'package:flutter/widgets.dart';

import '../models/market.dart';
import '../models/product.dart';
import '../services/catalog_http_client.dart';

/// Mục sản phẩm đã mở chi tiết gần đây trong phiên hiện tại (chỉ lưu trong bộ nhớ).
class RecentlyViewedEntry {
  const RecentlyViewedEntry({
    required this.market,
    required this.product,
    this.stallId,
  });

  final Market market;
  final Product product;
  final String? stallId;
}

/// Quản lý danh sách sản phẩm đã xem gần đây theo đúng phiên khách hàng.
/// Mới nhất đứng đầu, tách riêng theo từng chợ và tự dọn khi kết thúc phiên.
class RecentlyViewedController extends ChangeNotifier {
  static const int maxItemsPerMarket = 12;

  final List<RecentlyViewedEntry> _entries = <RecentlyViewedEntry>[];
  bool _disposed = false;

  int get totalCount => _entries.length;

  /// Danh sách đã xem gần đây khớp đúng [marketId], mới nhất trước.
  List<RecentlyViewedEntry> itemsForMarket(String marketId) =>
      List<RecentlyViewedEntry>.unmodifiable(
        _entries.where(
          (entry) =>
              entry.market.id == marketId && entry.product.marketId == marketId,
        ),
      );

  void record({
    required Market market,
    required Product product,
    String? stallId,
  }) {
    if (_disposed || product.marketId != market.id) return;
    _entries.removeWhere(
      (entry) => entry.market.id == market.id && entry.product.id == product.id,
    );
    _entries.insert(
      0,
      RecentlyViewedEntry(
        market: market,
        product: product,
        stallId: stallId ?? product.stallId,
      ),
    );
    var countForMarket = 0;
    _entries.removeWhere((entry) {
      if (entry.market.id != market.id) return false;
      countForMarket++;
      return countForMarket > maxItemsPerMarket;
    });
    notifyListeners();
  }

  void clearForMarket(String marketId) {
    if (_disposed) return;
    final before = _entries.length;
    _entries.removeWhere((entry) => entry.market.id == marketId);
    if (_entries.length != before) {
      notifyListeners();
    }
  }

  void clear() {
    if (_disposed || _entries.isEmpty) return;
    _entries.clear();
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _entries.clear();
    super.dispose();
  }
}

/// Phạm vi danh sách sản phẩm đã xem gần đây gắn với đúng transport của phiên API.
class RecentlyViewedScope extends InheritedNotifier<RecentlyViewedController> {
  const RecentlyViewedScope({
    super.key,
    required RecentlyViewedController controller,
    required this.transport,
    required super.child,
  }) : super(notifier: controller);

  final CatalogHttpClient transport;

  /// Đăng ký lắng nghe thay đổi cho widget hiển thị danh sách đã xem.
  static RecentlyViewedController? maybeOfTransport(
    BuildContext context,
    CatalogHttpClient? transport,
  ) {
    if (transport == null || !transport.hasAccess) return null;
    final scope = context
        .dependOnInheritedWidgetOfExactType<RecentlyViewedScope>();
    if (scope == null || !identical(scope.transport, transport)) return null;
    return scope.notifier;
  }

  /// Đọc controller mà không đăng ký rebuild (an toàn khi ghi nhận sau khi tải chi tiết).
  static RecentlyViewedController? readOfTransport(
    BuildContext context,
    CatalogHttpClient? transport,
  ) {
    if (transport == null || !transport.hasAccess) return null;
    final scope = context.getInheritedWidgetOfExactType<RecentlyViewedScope>();
    if (scope == null || !identical(scope.transport, transport)) return null;
    return scope.notifier;
  }

  @override
  bool updateShouldNotify(RecentlyViewedScope oldWidget) =>
      super.updateShouldNotify(oldWidget) ||
      !identical(oldWidget.transport, transport);
}
