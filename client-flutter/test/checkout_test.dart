import 'package:dichoho/state/demo_order_controller.dart';
import 'package:dichoho/state/demo_order_scope.dart';
import 'package:dichoho/models/checkout.dart';
import 'package:dichoho/models/cart_item.dart';
import 'package:dichoho/models/product.dart';
import 'package:dichoho/screens/cart_page.dart';
import 'package:dichoho/screens/checkout_page.dart';
import 'package:dichoho/screens/delivery_slot_page.dart';
import 'package:dichoho/services/mock_checkout_service.dart';
import 'package:dichoho/services/mock_market_service.dart';
import 'package:dichoho/services/mock_product_service.dart';
import 'package:dichoho/state/cart_controller.dart';
import 'package:dichoho/state/cart_scope.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final market = MockMarketService.sampleMarkets.first;
final product = MockProductService.sampleProducts.first;
const recipient = DeliveryRecipient(
  name: 'Nguyễn Văn A',
  phone: '0901234567',
  address: '12 Đường A',
);
DateTime clock = DateTime.utc(2026, 11, 22, 0);
MockCheckoutService service([
  MockCheckoutScenario scenario = MockCheckoutScenario.data,
]) => MockCheckoutService(
  now: () => clock,
  delay: Duration.zero,
  scenario: scenario,
);

class RetryService extends MockCheckoutService {
  RetryService() : super(now: () => clock, delay: Duration.zero);
  int slotCalls = 0;
  int quoteCalls = 0;
  @override
  Future<List<DeliverySlot>> getSlots(String marketId) async {
    if (++slotCalls == 1) throw const CheckoutException('Lỗi mẫu');
    return super.getSlots(marketId);
  }

  @override
  Future<CheckoutQuote> quote({
    required String marketId,
    required List<CartItem> items,
    required DeliveryRecipient recipient,
    required DeliverySlot slot,
  }) async {
    if (++quoteCalls == 1) throw const CheckoutException('Lỗi báo phí mẫu');
    return super.quote(
      marketId: marketId,
      items: items,
      recipient: recipient,
      slot: slot,
    );
  }
}

late DemoOrderController orders;
Widget app(CartController cart, Widget page) => CartScope(
  controller: cart,
  child: DemoOrderScope(
    controller: orders,
    child: MaterialApp(home: page),
  ),
);
Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      finder,
      250,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> fill(WidgetTester tester) async {
  for (final entry in {
    'recipient_name': 'Nguyễn Văn A',
    'recipient_phone': '0901234567',
    'recipient_address': '12 Đường A',
  }.entries) {
    final field = find.byKey(ValueKey(entry.key));
    await tester.ensureVisible(field);
    await tester.enterText(field, entry.value);
  }
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
}

Future<void> selectSlot(WidgetTester tester) async {
  await tapVisible(tester, find.byKey(const ValueKey('choose_delivery_slot')));
  await tester.pumpAndSettle();
  await tester.tap(find.textContaining('08:00–10:00').first);
  await tester.pumpAndSettle();
}

Future<void> load(WidgetTester tester) async {
  await tapVisible(tester, find.byKey(const ValueKey('load_checkout_quote')));
}

void main() {
  late CartController cart;
  setUp(() {
    clock = DateTime.utc(2026, 11, 22, 0);
    orders = DemoOrderController();
    cart = CartController()
      ..add(market: market, product: product, quantity: 2, note: 'Rau non');
  });
  tearDown(() {
    orders.dispose();
    cart.dispose();
  });

  test('Khung giờ đúng chợ, hôm nay/ngày mai và UTC+7', () async {
    final slots = await service().getSlots(market.id);
    expect(slots.length, 6);
    expect(slots.every((slot) => slot.marketId == market.id), isTrue);
    expect(slots.first.start, DateTime.utc(2026, 11, 22, 1));
    expect(slots.first.label, '22/11/2026 · 08:00–10:00');
    expect(slots.last.label, '23/11/2026 · 14:00–16:00');
  });
  test('Mốc 30 phút gồm đúng biên, loại giờ đã qua', () async {
    clock = DateTime.utc(2026, 11, 22, 0, 30);
    expect((await service().getSlots(market.id)).length, 6);
    clock = clock.add(const Duration(microseconds: 1));
    expect((await service().getSlots(market.id)).length, 5);
  });
  test('Ngày chuyển năm vẫn sinh đúng giờ Việt Nam', () async {
    clock = DateTime.utc(2026, 12, 31, 16);
    final slots = await service().getSlots(market.id);
    expect(slots.length, 3);
    expect(slots.first.label, '01/01/2027 · 08:00–10:00');
  });
  test('Báo phí 15.000, giữ snapshot số lượng và ghi chú', () async {
    final s = service();
    final quote = await s.quote(
      marketId: market.id,
      items: cart.items,
      recipient: recipient,
      slot: (await s.getSlots(market.id)).first,
    );
    expect(quote.feeVnd, 15000);
    expect(quote.totalVnd, product.priceVnd * 2 + 15000);
    expect(quote.items.single.note, 'Rau non');
    expect(quote.matches(cart), isTrue);
    cart.setQuantity(cart.items.single.id, 3);
    expect(quote.items.single.quantity, 2);
    expect(quote.matches(cart), isFalse);
  });
  test('Từ chối giỏ rỗng, sai chợ và khung giờ sai chợ', () async {
    final s = service();
    final slot = (await s.getSlots(market.id)).first;
    await expectLater(
      s.quote(marketId: market.id, items: [], recipient: recipient, slot: slot),
      throwsA(isA<CheckoutException>()),
    );
    await expectLater(
      s.quote(
        marketId: 'khac',
        items: cart.items,
        recipient: recipient,
        slot: slot,
      ),
      throwsA(isA<CheckoutException>()),
    );
    final otherSlot = (await s.getSlots('khac')).first;
    await expectLater(
      s.quote(
        marketId: market.id,
        items: cart.items,
        recipient: recipient,
        slot: otherSlot,
      ),
      throwsA(isA<CheckoutException>()),
    );
  });
  test('Khung giờ hết hạn khi báo phí bị từ chối', () async {
    final s = service();
    final slot = (await s.getSlots(market.id)).first;
    clock = DateTime.utc(2026, 11, 22, 0, 31);
    await expectLater(
      s.quote(
        marketId: market.id,
        items: cart.items,
        recipient: recipient,
        slot: slot,
      ),
      throwsA(isA<CheckoutException>()),
    );
  });
  test(
    'Kịch bản lỗi, hết hàng, khóa gian hàng, đổi giá không sửa giỏ',
    () async {
      final slot = (await service().getSlots(market.id)).first;
      for (final scenario in [
        MockCheckoutScenario.error,
        MockCheckoutScenario.outOfStock,
        MockCheckoutScenario.lockedStall,
        MockCheckoutScenario.priceChanged,
      ]) {
        await expectLater(
          service(scenario).quote(
            marketId: market.id,
            items: cart.items,
            recipient: recipient,
            slot: slot,
          ),
          throwsA(isA<CheckoutException>()),
        );
        expect(cart.items.single.quantity, 2);
      }
    },
  );
  test('Cộng phí vượt giới hạn số nguyên phải báo lỗi', () async {
    final expensive = Product(
      id: 'max',
      marketId: market.id,
      stallId: 'stall',
      stallName: 'Mẫu',
      name: 'Mẫu',
      priceVnd: CartController.maxExactInteger,
      unit: 'kg',
      description: '',
      inStock: true,
    );
    final s = service();
    await expectLater(
      s.quote(
        marketId: market.id,
        items: [CartItem(id: 'line', product: expensive, quantity: 1)],
        recipient: recipient,
        slot: (await s.getSlots(market.id)).first,
      ),
      throwsA(isA<CheckoutException>()),
    );
  });
  testWidgets('Giỏ rỗng không cho mở checkout', (tester) async {
    cart.remove(cart.items.single.id);
    await tester.pumpWidget(app(cart, const CartPage()));
    await tester.ensureVisible(find.byKey(const ValueKey('open_checkout')));
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('open_checkout')))
          .onPressed,
      isNull,
    );
  });
  testWidgets('Từ giỏ mở checkout và Back giữ nguyên giỏ', (tester) async {
    await tester.pumpWidget(app(cart, const CartPage()));
    await tapVisible(tester, find.byKey(const ValueKey('open_checkout')));
    expect(find.text('Checkout · Demo'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(cart.items.single.quantity, 2);
    expect(cart.items.single.note, 'Rau non');
  });
  testWidgets('Form bắt buộc và số điện thoại sai', (tester) async {
    await tester.pumpWidget(app(cart, CheckoutPage(service: service())));
    await load(tester);
    expect(find.text('Vui lòng nhập địa chỉ nhận hàng'), findsOneWidget);
    await fill(tester);
    await tester.ensureVisible(find.byKey(const ValueKey('recipient_phone')));
    await tester.enterText(
      find.byKey(const ValueKey('recipient_phone')),
      '123',
    );
    await load(tester);
    expect(
      find.text('Nhập 10 chữ số bắt đầu bằng 0 hoặc dạng +84'),
      findsOneWidget,
    );
  });
  testWidgets('Thiếu khung giờ, chọn trả kết quả và Back giữ form', (
    tester,
  ) async {
    await tester.pumpWidget(app(cart, CheckoutPage(service: service())));
    await fill(tester);
    await load(tester);
    expect(find.text('Vui lòng chọn khung giờ nhận hàng.'), findsOneWidget);
    await selectSlot(tester);
    expect(
      tester
          .widget<TextFormField>(find.byKey(const ValueKey('recipient_name')))
          .controller!
          .text,
      'Nguyễn Văn A',
    );
    await tapVisible(
      tester,
      find.byKey(const ValueKey('choose_delivery_slot')),
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.textContaining('08:00–10:00'), findsOneWidget);
  });
  testWidgets('Hủy giữ giỏ; tạo local thành công lưu ghi chú và xóa giỏ', (
    tester,
  ) async {
    await tester.pumpWidget(app(cart, CheckoutPage(service: service())));
    await fill(tester);
    await selectSlot(tester);
    await load(tester);
    await tapVisible(tester, find.byKey(const ValueKey('checkout_demo')));
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();
    expect(cart.items.single.quantity, 2);
    await tapVisible(tester, find.byKey(const ValueKey('checkout_demo')));
    await tester.tap(find.byKey(const ValueKey('confirm_checkout_demo')));
    await tester.pumpAndSettle();
    expect(find.text('Chi tiết đơn · Demo'), findsOneWidget);
    expect(orders.orders.single.lines.single.note, 'Rau non');
    expect(orders.orders.single.lines.single.quantity, 2);
    expect(cart.items, isEmpty);
  });
  testWidgets('Giỏ thay đổi sau báo phí phải xem lại, không xác nhận tổng cũ', (
    tester,
  ) async {
    await tester.pumpWidget(app(cart, CheckoutPage(service: service())));
    await fill(tester);
    await selectSlot(tester);
    await load(tester);
    cart.setQuantity(cart.items.single.id, 3);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('checkout_demo')), findsNothing);
    await load(tester);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('checkout_demo')),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(const ValueKey('checkout_demo')), findsOneWidget);
  });
  testWidgets('Giờ hết hạn trong hộp xác nhận không được xác nhận', (
    tester,
  ) async {
    await tester.pumpWidget(app(cart, CheckoutPage(service: service())));
    await fill(tester);
    await selectSlot(tester);
    await load(tester);
    await tapVisible(tester, find.byKey(const ValueKey('checkout_demo')));
    clock = DateTime.utc(2026, 11, 22, 0, 31);
    await tester.tap(find.byKey(const ValueKey('confirm_checkout_demo')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Đã xác nhận demo.'), findsNothing);
    expect(cart.items.single.quantity, 2);
  });
  testWidgets('Khung giờ loading, lỗi, thử lại có dữ liệu', (tester) async {
    final s = RetryService();
    await tester.pumpWidget(
      app(cart, DeliverySlotPage(marketId: market.id, service: s)),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('Không tải được khung giờ mẫu.'), findsOneWidget);
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.textContaining('08:00–10:00'), findsWidgets);
  });
  testWidgets('Khung giờ rỗng hiển thị thông báo', (tester) async {
    await tester.pumpWidget(
      app(
        cart,
        DeliverySlotPage(
          marketId: market.id,
          service: service(MockCheckoutScenario.empty),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Chưa có khung giờ mẫu có thể chọn.'), findsOneWidget);
  });
  testWidgets('Báo phí lỗi rồi thử lại không mất form hay giỏ', (tester) async {
    final s = RetryService()..slotCalls = 1;
    await tester.pumpWidget(app(cart, CheckoutPage(service: s)));
    await fill(tester);
    await selectSlot(tester);
    await load(tester);
    expect(find.text('Lỗi báo phí mẫu'), findsOneWidget);
    await load(tester);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('checkout_total')),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(const ValueKey('checkout_total')), findsOneWidget);
    expect(cart.items.single.quantity, 2);
  });
  testWidgets('Màn hình nhỏ và bàn phím không tràn', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(app(cart, CheckoutPage(service: service())));
    await fill(tester);
    tester.view.viewInsets = const FakeViewPadding(bottom: 250);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    await selectSlot(tester);
    await load(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Đang tải khóa nút và giỏ đổi trong lúc tải không dùng báo phí cũ',
    (tester) async {
      final slow = MockCheckoutService(
        now: () => clock,
        delay: const Duration(seconds: 1),
      );
      await tester.pumpWidget(app(cart, CheckoutPage(service: slow)));
      await fill(tester);
      await selectSlot(tester);
      final button = find.byKey(const ValueKey('load_checkout_quote'));
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pump();
      expect(tester.widget<FilledButton>(button).onPressed, isNull);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      cart.updateNote(cart.items.single.id, 'Ghi chú mới');
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(
        find.text('Giỏ đã thay đổi. Vui lòng xem lại báo phí mẫu.'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('checkout_demo')), findsNothing);
      expect(cart.items.single.note, 'Ghi chú mới');
    },
  );
  testWidgets('Sửa người nhận phải xem lại báo phí', (tester) async {
    await tester.pumpWidget(app(cart, CheckoutPage(service: service())));
    await fill(tester);
    await selectSlot(tester);
    await load(tester);
    await tester.ensureVisible(find.byKey(const ValueKey('recipient_name')));
    await tester.enterText(
      find.byKey(const ValueKey('recipient_name')),
      'Người nhận mới',
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('checkout_demo')), findsNothing);
    await load(tester);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('checkout_demo')),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(const ValueKey('checkout_demo')), findsOneWidget);
  });
  testWidgets('Giỏ đổi trong hộp xác nhận bị chặn và giữ dữ liệu mới', (
    tester,
  ) async {
    await tester.pumpWidget(app(cart, CheckoutPage(service: service())));
    await fill(tester);
    await selectSlot(tester);
    await load(tester);
    await tapVisible(tester, find.byKey(const ValueKey('checkout_demo')));
    cart.setQuantity(cart.items.single.id, 4);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('confirm_checkout_demo')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Đã xác nhận demo.'), findsNothing);
    expect(cart.items.single.quantity, 4);
  });
}
