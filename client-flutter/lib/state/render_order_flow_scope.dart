import 'package:flutter/widgets.dart';

import '../models/api_order.dart';
import '../services/cart_stall_check_service.dart';
import '../services/catalog_http_client.dart';
import '../services/order_create_service.dart';
import '../services/order_read_service.dart';
import '../state/order_submit_guard.dart';

/// Phạm vi luồng xác nhận đặt đơn cho đúng một phiên Render UI (gắn theo transport).
class RenderOrderFlowScope extends InheritedWidget {
  const RenderOrderFlowScope({
    super.key,
    required this.transport,
    required this.createService,
    required this.readService,
    required this.submitGuard,
    required this.stallCheck,
    required this.allowOrderCreation,
    required this.now,
    this.openOrdersTab,
    required super.child,
  });

  final CatalogHttpClient transport;
  final OrderCreateService createService;
  final OrderReadService readService;
  final OrderSubmitGuard submitGuard;
  final CartStallCheckController stallCheck;
  final bool allowOrderCreation;
  final DateTime Function() now;
  final void Function({String? highlightedOrderId, ApiOrder? createdOrder})?
  openOrdersTab;

  static RenderOrderFlowScope? maybeOf(
    BuildContext context,
    CatalogHttpClient? transport,
  ) {
    if (transport == null || !transport.hasAccess) return null;
    final scope = context
        .dependOnInheritedWidgetOfExactType<RenderOrderFlowScope>();
    if (scope == null || !identical(scope.transport, transport)) return null;
    return scope;
  }

  @override
  bool updateShouldNotify(RenderOrderFlowScope oldWidget) =>
      !identical(oldWidget.transport, transport) ||
      !identical(oldWidget.createService, createService) ||
      !identical(oldWidget.readService, readService) ||
      !identical(oldWidget.submitGuard, submitGuard) ||
      !identical(oldWidget.stallCheck, stallCheck) ||
      oldWidget.allowOrderCreation != allowOrderCreation ||
      !identical(oldWidget.now, now) ||
      oldWidget.openOrdersTab != openOrdersTab;
}
