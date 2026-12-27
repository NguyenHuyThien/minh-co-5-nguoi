import 'state/demo_checkout_controller.dart';
import 'state/demo_checkout_scope.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'services/catalog_http_client.dart';
import 'services/complaint_image_service.dart';
import 'services/market_location_service.dart';
import 'state/demo_complaint_controller.dart';
import 'state/demo_complaint_scope.dart';
import 'state/cart_controller.dart';
import 'state/cart_scope.dart';
import 'state/demo_order_controller.dart';
import 'state/demo_order_scope.dart';
import 'state/session_controller.dart';
import 'state/session_scope.dart';
import 'screens/login_page.dart';
import 'screens/session_gate.dart';
import 'theme/app_theme.dart';

void main() => runApp(const MyApp());

class MyApp extends StatefulWidget {
  const MyApp({
    super.key,
    this.sessionFactory,
    this.catalogClientFactory,
    this.marketLocationService,
    this.loginOptions,
    this.allowOrderCreation = false,
    this.now,
  });
  // Demo mặc định không có factory. Render UI và test truyền riêng khi khởi tạo.
  final SessionController Function()? sessionFactory;
  final CatalogHttpClient Function(SessionController session)?
  catalogClientFactory;
  final MarketLocationService? marketLocationService;
  final LoginViewOptions? loginOptions;
  final bool allowOrderCreation;
  final DateTime Function()? now;
  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final _cart = CartController();
  late final _checkout = DemoCheckoutController(cart: _cart);
  final _orders = DemoOrderController();
  late final _complaints = DemoComplaintController(orders: _orders);
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  SessionController? _session;
  @override
  void initState() {
    super.initState();
    _session = widget.sessionFactory?.call();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _session != null) unawaited(_session!.restoreSession());
    });
    if (widget.loginOptions == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final lost = await ComplaintImageService().discardLostData();
        if (!mounted || !lost) return;
        _messenger.currentState?.showSnackBar(
          const SnackBar(
            content: Text(
              'Phiên demo chọn ảnh đã kết thúc. Không thể khôi phục đơn và bản nháp; vui lòng tạo lại. Ảnh không được gắn tự động vào đơn khác.',
            ),
          ),
        );
      });
    }
  }

  @override
  void dispose() {
    _session?.dispose();
    _complaints.dispose();
    _orders.dispose();
    _checkout.dispose();
    _cart.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final renderMode = widget.loginOptions != null;
    Widget app = MaterialApp(
      scaffoldMessengerKey: _messenger,
      title: 'Đi Chợ Hộ',
      debugShowCheckedModeBanner: false,
      theme: renderMode ? AppTheme.render() : AppTheme.demo(),
      home: SessionGate(
        catalogClientFactory: widget.catalogClientFactory,
        marketLocationService: widget.marketLocationService,
        loginOptions: widget.loginOptions,
        allowOrderCreation: widget.allowOrderCreation,
        now: widget.now,
      ),
    );
    if (renderMode) {
      return _session != null
          ? SessionScope(controller: _session!, child: app)
          : app;
    }
    app = DemoCheckoutScope(controller: _checkout, child: app);
    if (_session != null) app = SessionScope(controller: _session!, child: app);
    return CartScope(
      controller: _cart,
      child: DemoOrderScope(
        controller: _orders,
        child: DemoComplaintScope(controller: _complaints, child: app),
      ),
    );
  }
}
