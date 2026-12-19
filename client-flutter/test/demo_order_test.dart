import 'package:dichoho/models/checkout.dart';
import 'package:dichoho/models/demo_order.dart';
import 'package:dichoho/screens/checkout_page.dart';
import 'package:dichoho/screens/demo_order_detail_page.dart';
import 'package:dichoho/screens/demo_order_list_page.dart';
import 'package:dichoho/services/mock_checkout_service.dart';
import 'package:dichoho/services/mock_market_service.dart';
import 'package:dichoho/services/mock_order_service.dart';
import 'package:dichoho/services/mock_product_service.dart';
import 'package:dichoho/state/cart_controller.dart';
import 'package:dichoho/state/cart_scope.dart';
import 'package:dichoho/state/demo_order_controller.dart';
import 'package:dichoho/state/demo_order_scope.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'checkout_test.dart' as checkout;

class RetryOrderService extends MockOrderService {
  RetryOrderService() : super(delay: Duration.zero);
  int calls = 0;
  @override
  Future<List<DemoOrder>> loadOrders(List<DemoOrder> orders) async {
    if (++calls == 1) throw const DemoOrderException('Lỗi mẫu');
    return super.loadOrders(orders);
  }
}

void main() {
  final market = MockMarketService.sampleMarkets.first;
  final product = MockProductService.sampleProducts.first;
  late DateTime clock;
  late CartController cart;
  late DemoOrderController orders;
  late MockCheckoutService checkoutService;
  late MockOrderService orderService;

  setUp(() {
    clock = DateTime.utc(2026, 11, 22);
    checkout.clock = clock;
    cart = CartController()
      ..add(market: market, product: product, quantity: 2, note: 'Rau non');
    orders = DemoOrderController();
    checkoutService = MockCheckoutService(
      now: () => clock,
      delay: Duration.zero,
    );
    orderService = MockOrderService(now: () => clock, delay: Duration.zero);
  });
  tearDown(() {
    orders.dispose();
    cart.dispose();
  });

  Future<CheckoutQuote> quote() async => checkoutService.quote(
    marketId: market.id,
    items: cart.items,
    recipient: checkout.recipient,
    slot: (await checkoutService.getSlots(market.id)).first,
  );
  Future<DemoOrder> create(
    CheckoutQuote q, {
    MockOrderService? service,
    MockCheckoutService? recheck,
  }) => orders.create(
    cart: cart,
    quote: q,
    checkoutService: recheck ?? checkoutService,
    service: service ?? orderService,
  );
  Widget app(Widget page) => CartScope(
    controller: cart,
    child: DemoOrderScope(
      controller: orders,
      child: MaterialApp(home: page),
    ),
  );
  Future<void> ready(WidgetTester tester, {MockOrderService? service}) async {
    await tester.pumpWidget(
      app(
        CheckoutPage(
          service: checkoutService,
          orderService: service ?? orderService,
        ),
      ),
    );
    await checkout.fill(tester);
    await checkout.selectSlot(tester);
    await checkout.load(tester);
  }

  Future<void> confirm(WidgetTester tester) async {
    await checkout.tapVisible(
      tester,
      find.byKey(const ValueKey('checkout_demo')),
    );
    await tester.tap(find.byKey(const ValueKey('confirm_checkout_demo')));
    await tester.pumpAndSettle();
  }

  test('Tạo snapshot đủ dữ liệu, xóa giỏ và giữ chợ', () async {
    final q = await quote();
    final order = await create(q);
    expect(order.id, 'DEMO-0001');
    expect(order.marketId, market.id);
    expect(order.marketName, market.name);
    expect(order.lines.single.name, product.name);
    expect(order.lines.single.stallId, product.stallId);
    expect(order.lines.single.quantity, 2);
    expect(order.lines.single.note, 'Rau non');
    expect(order.lines.single.priceVnd, product.priceVnd);
    expect(order.lines.single.unit, product.unit);
    expect(order.recipient.address, checkout.recipient.address);
    expect(order.slot.start, q.slot.start);
    expect(order.totalVnd, product.priceVnd * 2 + 15000);
    expect(order.status, DemoOrderStatus.waiting);
    expect(order.history.single.at, clock);
    expect(cart.items, isEmpty);
    expect(cart.market, same(market));
  });
  test('Gọi đồng thời hoặc gọi lại cùng báo phí chỉ tạo một đơn', () async {
    final q = await quote();
    final first = create(q);
    final second = create(q);
    final result = await Future.wait([first, second]);
    expect(result.first.id, result.last.id);
    cart.add(market: market, product: product, note: 'Giỏ mới');
    final again = await create(q);
    expect(again.id, result.first.id);
    expect(orders.orders.length, 1);
    expect(cart.items.single.note, 'Giỏ mới');
  });
  test(
    'Lỗi tạo giữ giỏ, cùng báo phí thử lại được và không mất mã đơn',
    () async {
      final q = await quote();
      await expectLater(
        create(
          q,
          service: MockOrderService(delay: Duration.zero, failCreate: true),
        ),
        throwsA(isA<DemoOrderException>()),
      );
      expect(orders.orders, isEmpty);
      expect(cart.items.single.quantity, 2);
      expect((await create(q)).id, 'DEMO-0001');
    },
  );
  test('Báo phí cũ bị từ chối nhưng không khóa lượt thử lại', () async {
    final q = await quote();
    cart.setQuantity(cart.items.single.id, 3);
    await expectLater(create(q), throwsA(isA<DemoOrderException>()));
    expect(orders.orders, isEmpty);
    expect((await create(await quote())).lines.single.quantity, 3);
  });
  test('Giỏ đổi giữa lúc tạo: không lưu đơn và không xóa hàng mới', () async {
    final q = await quote();
    final request = create(
      q,
      service: MockOrderService(delay: const Duration(milliseconds: 20)),
    );
    cart.updateNote(cart.items.single.id, 'Giỏ đã sửa');
    await expectLater(request, throwsA(isA<DemoOrderException>()));
    expect(orders.orders, isEmpty);
    expect(cart.items.single.note, 'Giỏ đã sửa');
  });
  test('Khung giờ hết hạn trong lúc tạo: giữ giỏ', () async {
    final q = await quote();
    final request = create(
      q,
      service: MockOrderService(delay: const Duration(milliseconds: 20)),
    );
    clock = DateTime.utc(2026, 11, 22, 0, 31);
    await expectLater(
      request,
      throwsA(anyOf(isA<CheckoutException>(), isA<DemoOrderException>())),
    );
    expect(orders.orders, isEmpty);
    expect(cart.items, isNotEmpty);
  });
  test('Kiểm tra lại khóa gian hàng và giá trước lưu đơn', () async {
    final q = await quote();
    for (final scenario in [
      MockCheckoutScenario.lockedStall,
      MockCheckoutScenario.outOfStock,
      MockCheckoutScenario.priceChanged,
    ]) {
      await expectLater(
        create(
          q,
          recheck: MockCheckoutService(
            now: () => clock,
            delay: Duration.zero,
            scenario: scenario,
          ),
        ),
        throwsA(isA<CheckoutException>()),
      );
      expect(orders.orders, isEmpty);
      expect(cart.items.single.note, 'Rau non');
    }
  });
  test('Tạo thành công vô hiệu phiếu hoàn tác cũ', () async {
    final second = MockProductService.sampleProducts[1];
    cart.add(market: market, product: second);
    final undo = cart.remove(cart.items.last.id)!;
    await create(await quote());
    expect(cart.restore(undo), isFalse);
    expect(cart.items, isEmpty);
  });
  test('Snapshot và danh sách bất biến, đổi chợ không sửa đơn cũ', () async {
    final order = await create(await quote());
    cart.selectMarket(MockMarketService.sampleMarkets[1]);
    expect(order.marketName, market.name);
    expect(order.lines.single.quantity, 2);
    expect(() => order.lines.clear(), throwsUnsupportedError);
    expect(() => order.history.clear(), throwsUnsupportedError);
    expect(() => orders.orders.clear(), throwsUnsupportedError);
    expect(orders.orders.single.id, order.id);
  });
  test('Nhiều gian hàng và ghi chú khác nhau giữ đủ dòng', () async {
    final another = MockProductService.sampleProducts.firstWhere(
      (p) =>
          p.marketId == market.id && p.stallId != product.stallId && p.inStock,
    );
    cart.add(market: market, product: product, note: 'Ghi chú khác');
    cart.add(market: market, product: another);
    final order = await create(await quote());
    expect(order.lines.length, 3);
    expect(order.lines.where((line) => line.productId == product.id).length, 2);
    expect(order.lines.map((line) => line.stallId).toSet().length, 2);
  });
  test('Trạng thái chỉ đi tuần tự, giữ lịch sử cũ và dừng ở đã giao', () async {
    final initial = await create(await quote());
    for (final status in [
      DemoOrderStatus.shopping,
      DemoOrderStatus.delivering,
      DemoOrderStatus.delivered,
    ]) {
      clock = clock.add(const Duration(minutes: 1));
      orders.simulateNext(initial.id, clock);
      expect(orders.byId(initial.id)!.status, status);
    }
    final finished = orders.byId(initial.id)!;
    expect(finished.history.length, 4);
    orders.simulateNext(initial.id, clock);
    orders.simulateNext('khong-ton-tai', clock);
    expect(orders.byId(initial.id), same(finished));
    expect(initial.history.length, 1);
    expect(initial.status, DemoOrderStatus.waiting);
    expect(DemoOrderStatus.cancelled.next, isNull);
  });
  test(
    'Lịch sử không đi lùi khi đồng hồ bị chỉnh, giờ hiển thị UTC+7',
    () async {
      final order = await create(await quote());
      orders.simulateNext(order.id, clock.subtract(const Duration(hours: 1)));
      expect(orders.byId(order.id)!.history.last.at, order.createdAt);
      expect(formatDemoTime(clock), '22/11/2026 07:00:00 (UTC+7)');
    },
  );
  test('Controller mới không có lịch sử phiên trước', () async {
    await create(await quote());
    final nextSession = DemoOrderController();
    expect(nextSession.orders, isEmpty);
    nextSession.dispose();
  });
  // Chuẩn bị đơn ngoài đồng hồ giả; các thao tác UI vẫn chạy bằng pump.
  Future<DemoOrder> seed(WidgetTester tester) async =>
      (await tester.runAsync(() async => create(await quote())))!;
  testWidgets(
    'Tạo thành công mở chi tiết, không còn checkout, giỏ trống giữ chợ',
    (tester) async {
      await ready(tester);
      await confirm(tester);
      expect(find.text('Chi tiết đơn · Demo'), findsOneWidget);
      expect(find.byType(CheckoutPage), findsNothing);
      expect(find.text('DEMO-0001'), findsOneWidget);
      expect(cart.items, isEmpty);
      expect(cart.market!.id, market.id);
      expect(orders.orders.length, 1);
    },
  );
  testWidgets('Hủy hoặc Back hộp thoại không tạo đơn và giữ giỏ', (
    tester,
  ) async {
    await ready(tester);
    await checkout.tapVisible(
      tester,
      find.byKey(const ValueKey('checkout_demo')),
    );
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();
    await checkout.tapVisible(
      tester,
      find.byKey(const ValueKey('checkout_demo')),
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(orders.orders, isEmpty);
    expect(cart.items.single.quantity, 2);
  });
  testWidgets('Đang tạo khóa nút và Back; bấm lặp chỉ có một đơn', (
    tester,
  ) async {
    await ready(
      tester,
      service: MockOrderService(
        delay: const Duration(seconds: 2),
        now: () => clock,
      ),
    );
    await checkout.tapVisible(
      tester,
      find.byKey(const ValueKey('checkout_demo')),
    );
    await tester.tap(find.byKey(const ValueKey('confirm_checkout_demo')));
    await tester.pump();
    expect(
      tester
          .widget<PopScope>(
            find.byWidgetPredicate((widget) => widget is PopScope).first,
          )
          .canPop,
      isFalse,
    );
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('checkout_demo')))
          .onPressed,
      isNull,
    );
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byType(CheckoutPage), findsOneWidget);
    expect(orders.orders, isEmpty);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(orders.orders.length, 1);
    expect(find.text('Chi tiết đơn · Demo'), findsOneWidget);
  });
  testWidgets('Lỗi tạo giữ form và giỏ, cho phép thử lại', (tester) async {
    await ready(
      tester,
      service: MockOrderService(delay: Duration.zero, failCreate: true),
    );
    await confirm(tester);
    expect(
      find.textContaining('Kịch bản mẫu: tạo đơn thất bại.'),
      findsOneWidget,
    );
    expect(cart.items.single.quantity, 2);
    expect(orders.orders, isEmpty);
    expect(
      tester
          .widget<TextFormField>(find.byKey(const ValueKey('recipient_name')))
          .controller!
          .text,
      checkout.recipient.name,
    );
    await confirm(tester);
    expect(orders.orders, isEmpty);
  });
  testWidgets('Danh sách loading rồi rỗng', (tester) async {
    await tester.pumpWidget(app(DemoOrderListPage(service: orderService)));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('Chưa có đơn mẫu trong phiên này.'), findsOneWidget);
  });
  testWidgets('Lỗi tải, thử lại, mở đúng đơn và cập nhật trạng thái', (
    tester,
  ) async {
    final order = await seed(tester);
    await tester.pumpWidget(
      app(DemoOrderListPage(service: RetryOrderService())),
    );
    await tester.pumpAndSettle();
    expect(find.text('Không tải được danh sách đơn mẫu.'), findsOneWidget);
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('order_${order.id}')));
    await tester.pumpAndSettle();
    expect(find.text('Trạng thái mẫu: Chờ người đi chợ'), findsOneWidget);
    for (final label in ['Đang đi chợ', 'Đang giao', 'Đã giao']) {
      await checkout.tapVisible(
        tester,
        find.byKey(const ValueKey('simulate_order_next')),
      );
      await tester.drag(find.byType(ListView), const Offset(0, 1200));
      await tester.pumpAndSettle();
      expect(find.text('Trạng thái mẫu: $label'), findsOneWidget);
      expect(find.text('Thanh toán: Chưa thanh toán — demo'), findsOneWidget);
    }
    await checkout.tapVisible(
      tester,
      find.byKey(const ValueKey('simulate_order_next')),
    );
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const ValueKey('simulate_order_next')),
          )
          .onPressed,
      isNull,
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.textContaining('Đã giao'), findsOneWidget);
  });
  testWidgets('Không tìm thấy ID không được hiển thị đơn khác', (tester) async {
    await seed(tester);
    await tester.pumpWidget(app(const DemoOrderDetailPage(orderId: 'khac')));
    expect(
      find.text('Không tìm thấy đơn trong phiên demo hiện tại.'),
      findsOneWidget,
    );
    expect(find.text('DEMO-0001'), findsNothing);
  });
  testWidgets('Danh sách chứa đúng đơn của hai chợ, đơn cũ không đổi', (
    tester,
  ) async {
    final first = await seed(tester);
    final other = MockMarketService.sampleMarkets[1];
    cart.selectMarket(other);
    cart.add(
      market: other,
      product: MockProductService.sampleProducts.firstWhere(
        (p) => p.marketId == other.id && p.inStock,
      ),
    );
    final second = (await tester.runAsync(() async {
      final q = await checkoutService.quote(
        marketId: other.id,
        items: cart.items,
        recipient: checkout.recipient,
        slot: (await checkoutService.getSlots(other.id)).first,
      );
      return create(q);
    }))!;
    await tester.pumpWidget(app(DemoOrderListPage(service: orderService)));
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('order_${first.id}')), findsOneWidget);
    expect(find.byKey(ValueKey('order_${second.id}')), findsOneWidget);
    await tester.tap(find.byKey(ValueKey('order_${first.id}')));
    await tester.pumpAndSettle();
    expect(find.text('Chợ: ${market.name}'), findsOneWidget);
  });
  testWidgets('Chi tiết màn hình nhỏ cuộn được, không tràn', (tester) async {
    final order = await seed(tester);
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(app(DemoOrderDetailPage(orderId: order.id)));
    await checkout.tapVisible(
      tester,
      find.byKey(const ValueKey('simulate_order_next')),
    );
    expect(tester.takeException(), isNull);
  });
}
