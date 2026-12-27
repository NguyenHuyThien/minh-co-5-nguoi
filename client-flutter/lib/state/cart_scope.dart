import 'package:flutter/widgets.dart';

import '../services/catalog_http_client.dart';
import 'cart_controller.dart';

// Flutter SDK thuần; controller do root (demo) hoặc ApiSessionPage (Render UI) sở hữu và dispose.
class CartScope extends InheritedNotifier<CartController> {
  const CartScope({
    super.key,
    required CartController controller,
    this.transport,
    required super.child,
  }) : super(notifier: controller);

  /// Null với giỏ demo; gắn đúng transport của phiên API khi chạy Render UI.
  final CatalogHttpClient? transport;

  static CartScope? _scopeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<CartScope>();
  }

  /// Chỉ trả về giỏ demo (không gắn transport API) để tránh lẫn giữa demo và phiên API.
  static CartController? maybeOf(BuildContext context) {
    final scope = _scopeOf(context);
    if (scope == null || scope.transport != null) return null;
    return scope.notifier;
  }

  /// Trả về đúng giỏ theo nguồn dữ liệu: demo (`null`) hoặc đúng phiên API còn hiệu lực.
  static CartController? maybeOfTransport(
    BuildContext context,
    CatalogHttpClient? transport,
  ) {
    final scope = _scopeOf(context);
    if (scope == null) return null;
    if (transport == null) {
      return scope.transport == null ? scope.notifier : null;
    }
    if (!identical(scope.transport, transport) || !transport.hasAccess) {
      return null;
    }
    return scope.notifier;
  }

  @override
  bool updateShouldNotify(CartScope oldWidget) =>
      super.updateShouldNotify(oldWidget) ||
      !identical(oldWidget.transport, transport);
}
