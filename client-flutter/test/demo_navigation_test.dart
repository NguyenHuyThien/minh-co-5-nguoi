import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dichoho/main.dart';
import 'package:dichoho/models/checkout.dart';
import 'package:dichoho/models/demo_order.dart';
import 'package:dichoho/models/demo_complaint.dart';
import 'package:dichoho/screens/demo_home_page.dart';
import 'package:dichoho/screens/login_page.dart';
import 'package:dichoho/services/mock_market_service.dart';
import 'package:dichoho/services/mock_product_service.dart';
import 'package:dichoho/services/mock_checkout_service.dart';
import 'package:dichoho/services/mock_order_service.dart';
import 'package:dichoho/services/mock_complaint_service.dart';
import 'package:dichoho/state/cart_controller.dart';
import 'package:dichoho/state/cart_scope.dart';
import 'package:dichoho/state/demo_checkout_controller.dart';
import 'package:dichoho/state/demo_checkout_scope.dart';
import 'package:dichoho/state/demo_order_controller.dart';
import 'package:dichoho/state/demo_order_scope.dart';
import 'package:dichoho/state/demo_complaint_controller.dart';
import 'package:dichoho/state/demo_complaint_scope.dart';
import 'package:dichoho/state/session_scope.dart';

typedef _DemoSession = ({
  CartController cart,
  DemoCheckoutController checkout,
  DemoOrderController orders,
  DemoComplaintController complaints,
});
final _market = MockMarketService.sampleMarkets.first;
final _otherMarket = MockMarketService.sampleMarkets[1];
final _product = MockProductService.sampleProducts.first;

Future<void> _tap(WidgetTester tester, String key) async {
  final finder = find.byKey(ValueKey(key));
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      finder,
      250,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 60,
    );
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<_DemoSession> _start(WidgetTester tester, {bool open = true}) async {
  await tester.pumpWidget(const MyApp());
  await tester.pumpAndSettle();
  final context = tester.element(find.byType(LoginPage));
  expect(SessionScope.maybeOf(context), isNull);
  final session = (
    cart: CartScope.maybeOf(context)!,
    checkout: DemoCheckoutScope.maybeOf(context)!,
    orders: DemoOrderScope.maybeOf(context)!,
    complaints: DemoComplaintScope.maybeOf(context)!,
  );
  if (open) await _tap(tester, 'open_full_demo');
  return session;
}

Future<void> _back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

Future<void> _choose(WidgetTester tester, String id) async {
  await _tap(tester, 'demo_choose_market');
  expect(find.byType(NavigationBar), findsNothing);
  await _tap(tester, 'market_$id');
}

Future<DemoOrder> _create(
  _DemoSession session, {
  String name = 'Khách mẫu',
}) async {
  session.cart.add(market: _market, product: _product);
  final clock = DateTime.utc(2026, 11, 22);
  final checkout = MockCheckoutService(now: () => clock, delay: Duration.zero);
  final quote = await checkout.quote(
    marketId: _market.id,
    items: session.cart.items,
    recipient: DeliveryRecipient(
      name: name,
      phone: '0901234567',
      address: 'Địa chỉ mẫu',
    ),
    slot: (await checkout.getSlots(_market.id)).first,
  );
  return session.orders.create(
    cart: session.cart,
    quote: quote,
    checkoutService: checkout,
    service: MockOrderService(now: () => clock, delay: Duration.zero),
  );
}

void main() {
  testWidgets('Lối demo mới và cũ cùng tồn tại, không tạo phiên đăng nhập', (
    tester,
  ) async {
    await _start(tester, open: false);
    expect(find.byKey(const ValueKey('open_full_demo')), findsOneWidget);
    expect(find.byKey(const ValueKey('open_market_demo')), findsOneWidget);
    expect(find.byKey(const ValueKey('open_orders_demo')), findsOneWidget);
    await _tap(tester, 'open_full_demo');
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(AppBar), findsOneWidget);
    expect(find.byType(Scaffold), findsOneWidget);
    expect(find.text('Demo · Dữ liệu mẫu'), findsOneWidget);
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      0,
    );
    expect(find.text('Chưa chọn chợ mẫu'), findsOneWidget);
    expect(
      tester
          .widget<OutlinedButton>(
            find.byKey(const ValueKey('demo_open_directory')),
          )
          .onPressed,
      isNull,
    );
  });

  testWidgets(
    'Chọn chợ trong khung mới đồng bộ lối cũ, thoát/mở lại vẫn giữ chợ',
    (tester) async {
      final session = await _start(tester);
      await _choose(tester, _market.id);
      expect(session.cart.market?.id, _market.id);
      expect(find.text(_market.name), findsOneWidget);
      await _tap(tester, 'exit_demo_home');
      expect(find.byType(LoginPage), findsOneWidget);
      expect(find.text('Chợ mẫu đã chọn: ${_market.name}'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('open_market_directory_demo')),
        findsOneWidget,
      );
      await _tap(tester, 'open_full_demo');
      expect(find.text(_market.name), findsOneWidget);
    },
  );

  testWidgets('Lối chọn chợ cũ vẫn hoạt động và khung mới đọc cùng nguồn chợ', (
    tester,
  ) async {
    final session = await _start(tester, open: false);
    await _tap(tester, 'open_market_demo');
    await _tap(tester, 'market_${_market.id}');
    await _tap(tester, 'open_full_demo');
    expect(find.text(_market.name), findsOneWidget);
    expect(session.cart.market?.id, _market.id);
  });

  testWidgets(
    'Back từ Giỏ/Đơn về Đi chợ; Back Đi chợ về login, không xóa giỏ',
    (tester) async {
      final session = await _start(tester);
      session.cart.add(market: _market, product: _product, note: 'Rau non');
      for (final key in ['demo_tab_cart', 'demo_tab_orders']) {
        await _tap(tester, key);
        await _back(tester);
        expect(find.byType(DemoHomePage), findsOneWidget);
        expect(
          tester
              .widget<NavigationBar>(find.byType(NavigationBar))
              .selectedIndex,
          0,
        );
      }
      await _back(tester);
      expect(find.byType(LoginPage), findsOneWidget);
      expect(session.cart.items.single.note, 'Rau non');
    },
  );

  testWidgets('Thoát demo từ Giỏ về login, giữ giỏ và form đăng nhập', (
    tester,
  ) async {
    final session = await _start(tester, open: false);
    await tester.enterText(
      find.byKey(const ValueKey('login_email')),
      'toan@example.invalid',
    );
    session.cart.add(market: _market, product: _product);
    await _tap(tester, 'open_full_demo');
    await _tap(tester, 'demo_tab_cart');
    await _tap(tester, 'exit_demo_home');
    expect(find.byType(LoginPage), findsOneWidget);
    expect(
      tester
          .widget<TextFormField>(find.byKey(const ValueKey('login_email')))
          .controller!
          .text,
      'toan@example.invalid',
    );
    expect(session.cart.items, hasLength(1));
  });

  testWidgets('Màn con che NavigationBar, Back trở về khung đã chọn chợ', (
    tester,
  ) async {
    final session = await _start(tester);
    session.cart.selectMarket(_market);
    await tester.pumpAndSettle();
    await _tap(tester, 'demo_open_directory');
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.byKey(const ValueKey('area_list')), findsOneWidget);
    await _back(tester);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text(_market.name), findsOneWidget);
  });

  testWidgets('Thêm hàng từ sản phẩm của khung mới rồi đổi tab thấy cùng giỏ', (
    tester,
  ) async {
    final session = await _start(tester);
    session.cart.selectMarket(_market);
    await tester.pumpAndSettle();
    await _tap(tester, 'demo_search_products');
    await _tap(tester, 'product_${_product.id}');
    await _tap(tester, 'add_to_cart');
    expect(session.cart.items, hasLength(1));
    await _back(tester);
    await _back(tester);
    await _tap(tester, 'demo_tab_cart');
    expect(find.text(_product.name), findsOneWidget);
    expect(find.byType(AppBar), findsOneWidget);
  });

  testWidgets('IndexedStack giữ vị trí cuộn giỏ khi đổi tab và bấm lại tab', (
    tester,
  ) async {
    final session = await _start(tester);
    for (var i = 0; i < 15; i++) {
      session.cart.add(market: _market, product: _product, note: 'Dòng $i');
    }
    await _tap(tester, 'demo_tab_cart');
    final list = find.byKey(const PageStorageKey('demo_cart_list'));
    await tester.drag(list, const Offset(0, -900));
    await tester.pumpAndSettle();
    final controller = tester.widget<ListView>(list).controller!;
    final offset = controller.offset;
    expect(offset, greaterThan(0));
    await _tap(tester, 'demo_tab_orders');
    await _tap(tester, 'demo_tab_cart');
    await _tap(tester, 'demo_tab_cart');
    expect(tester.widget<ListView>(list).controller, same(controller));
    expect(controller.offset, closeTo(offset, 0.1));
    expect(session.cart.items, hasLength(15));
  });

  testWidgets('Tab Đơn giữ vị trí cuộn và dữ liệu khi chuyển qua Đi chợ/Giỏ', (
    tester,
  ) async {
    final session = await _start(tester);
    await tester.runAsync(() async {
      for (var i = 0; i < 15; i++) {
        await _create(session, name: 'Khách mẫu $i');
      }
    });
    await tester.pumpAndSettle();
    await _tap(tester, 'demo_tab_orders');
    final list = find.byKey(const PageStorageKey('demo_order_list'));
    await tester.drag(list, const Offset(0, -900));
    await tester.pumpAndSettle();
    final controller = tester.widget<ListView>(list).controller!;
    final offset = controller.offset;
    expect(offset, greaterThan(0));
    await _tap(tester, 'demo_tab_shopping');
    await _tap(tester, 'demo_tab_cart');
    await _tap(tester, 'demo_tab_orders');
    expect(tester.widget<ListView>(list).controller, same(controller));
    expect(controller.offset, closeTo(offset, 0.1));
    expect(session.orders.orders, hasLength(15));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Xóa/Hoàn tác vẫn dùng được sau chuyển tab', (tester) async {
    final session = await _start(tester);
    session.cart.add(market: _market, product: _product);
    final id = session.cart.items.single.id;
    await _tap(tester, 'demo_tab_cart');
    await _tap(tester, 'cart_delete_$id');
    await _tap(tester, 'confirm_cart_delete');
    expect(session.cart.items, isEmpty);
    await _tap(tester, 'demo_tab_orders');
    await tester.tap(find.text('Hoàn tác'));
    await tester.pumpAndSettle();
    expect(session.cart.items.single.id, id);
    await _tap(tester, 'demo_tab_cart');
    expect(find.text(_product.name), findsOneWidget);
  });

  testWidgets(
    'Đổi chợ: Hủy giữ giỏ/nháp, xác nhận xóa giỏ/nháp theo quy tắc cũ',
    (tester) async {
      final session = await _start(tester);
      session.cart.add(market: _market, product: _product);
      session.checkout.save(
        const DemoCheckoutDraft(name: 'Đang nhập'),
        generation: session.cart.generation,
      );
      await _choose(tester, _otherMarket.id);
      await tester.tap(find.text('Hủy'));
      await tester.pumpAndSettle();
      expect(session.cart.market?.id, _market.id);
      expect(session.cart.items, hasLength(1));
      expect(session.checkout.value.name, 'Đang nhập');
      await _choose(tester, _otherMarket.id);
      await _tap(tester, 'confirm_market_change');
      expect(session.cart.market?.id, _otherMarket.id);
      expect(session.cart.items, isEmpty);
      expect(session.checkout.value.name, isEmpty);
    },
  );

  testWidgets(
    'Bản nháp checkout giữ qua Back, chuyển tab và thoát/mở lại demo',
    (tester) async {
      final session = await _start(tester);
      session.cart.add(market: _market, product: _product);
      await _tap(tester, 'demo_tab_cart');
      await _tap(tester, 'open_checkout');
      final field = find.byKey(const ValueKey('recipient_name'));
      await tester.ensureVisible(field);
      await tester.enterText(field, 'Toàn đang nhập');
      await _back(tester);
      await _tap(tester, 'demo_tab_orders');
      await _tap(tester, 'demo_tab_cart');
      await _tap(tester, 'exit_demo_home');
      await _tap(tester, 'open_full_demo');
      await _tap(tester, 'demo_tab_cart');
      await _tap(tester, 'open_checkout');
      expect(
        tester
            .widget<TextFormField>(find.byKey(const ValueKey('recipient_name')))
            .controller!
            .text,
        'Toàn đang nhập',
      );
      expect(session.cart.items, hasLength(1));
    },
  );

  testWidgets(
    'Đơn mới/ảnh khiếu nại vẫn dùng cùng root qua điều hướng và thoát demo',
    (tester) async {
      final session = await _start(tester);
      final order = (await tester.runAsync(() => _create(session)))!;
      expect(session.cart.items, isEmpty);
      expect(session.cart.market?.id, _market.id);
      for (var i = 0; i < 3; i++) {
        session.orders.simulateNext(
          order.id,
          order.createdAt.add(Duration(minutes: i + 1)),
        );
      }
      final complaint = (await tester.runAsync(() async {
        final photo = await ComplaintPhoto.fromBytes(
          'mau.png',
          await File('test/fixtures/complaint_sample.png').readAsBytes(),
        );
        return session.complaints.submit(
          requestToken: Object(),
          orderId: order.id,
          content: 'Hàng mẫu không đúng mô tả',
          photos: [photo],
          service: const MockComplaintService(delay: Duration.zero),
        );
      }))!;
      await tester.pumpAndSettle();
      await _tap(tester, 'demo_tab_orders');
      await _tap(tester, 'order_${order.id}');
      expect(find.byType(NavigationBar), findsNothing);
      await _tap(tester, 'view_order_complaint');
      expect(find.text(complaint.id), findsOneWidget);
      await _back(tester);
      await _back(tester);
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        2,
      );
      await _tap(tester, 'exit_demo_home');
      await _tap(tester, 'open_full_demo');
      await _tap(tester, 'demo_tab_orders');
      expect(find.byKey(ValueKey('order_${order.id}')), findsOneWidget);
      expect(
        session.complaints.forOrder(order.id)?.photos.single.bytes,
        complaint.photos.single.bytes,
      );
    },
  );

  testWidgets('NavigationBar và ba tab không tràn ở 320 × 568', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await _start(tester);
    for (final key in [
      'demo_tab_cart',
      'demo_tab_orders',
      'demo_tab_shopping',
    ]) {
      await _tap(tester, key);
      expect(find.byType(AppBar), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}
