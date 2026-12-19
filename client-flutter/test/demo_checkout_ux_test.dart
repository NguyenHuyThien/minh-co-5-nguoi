import 'package:dichoho/models/cart_item.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dichoho/models/checkout.dart';
import 'package:dichoho/screens/cart_page.dart';
import 'package:dichoho/screens/checkout_page.dart';
import 'package:dichoho/screens/delivery_slot_page.dart';
import 'package:dichoho/services/mock_checkout_service.dart';
import 'package:dichoho/services/mock_order_service.dart';
import 'package:dichoho/services/mock_market_service.dart';
import 'package:dichoho/services/mock_product_service.dart';
import 'package:dichoho/state/cart_controller.dart';
import 'package:dichoho/state/cart_scope.dart';
import 'package:dichoho/state/demo_checkout_controller.dart';
import 'package:dichoho/state/demo_checkout_scope.dart';
import 'package:dichoho/state/demo_order_controller.dart';
import 'package:dichoho/state/demo_order_scope.dart';
import 'package:dichoho/widgets/cart_note_dialog.dart';

final market = MockMarketService.sampleMarkets.first;
final otherMarket = MockMarketService.sampleMarkets[1];
final product = MockProductService.sampleProducts.first;

class CountingCheckout extends MockCheckoutService {
  CountingCheckout(DateTime Function() clock)
    : super(now: clock, delay: Duration.zero);
  int quotes = 0;
  @override
  Future<CheckoutQuote> quote({
    required String marketId,
    required List<CartItem> items,
    required DeliveryRecipient recipient,
    required DeliverySlot slot,
  }) {
    quotes++;
    return super.quote(
      marketId: marketId,
      items: items,
      recipient: recipient,
      slot: slot,
    );
  }
}

Future<void> tapVisible(WidgetTester tester, Finder target) async {
  if (target.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      target,
      200,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 40,
    );
  }
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> fill(WidgetTester tester) async {
  for (final entry in {
    'recipient_name': 'Toàn Demo',
    'recipient_phone': '0901234567',
    'recipient_address': '12 Đường thử',
  }.entries) {
    final field = find.byKey(ValueKey(entry.key));
    await tester.ensureVisible(field);
    await tester.enterText(field, entry.value);
  }
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
}

Future<void> quote(WidgetTester tester) async {
  await fill(tester);
  await tapVisible(tester, find.byKey(const ValueKey('choose_delivery_slot')));
  await tester.tap(find.textContaining('08:00–10:00').first);
  await tester.pumpAndSettle();
  await tapVisible(tester, find.byKey(const ValueKey('load_checkout_quote')));
}

String textValue(WidgetTester tester, String key) =>
    tester.widget<TextFormField>(find.byKey(ValueKey(key))).controller!.text;

void main() {
  late CartController cart;
  late DemoCheckoutController draft;
  late DemoOrderController orders;
  late CountingCheckout service;
  late DateTime now;
  setUp(() {
    now = DateTime.utc(2026, 11, 22);
    cart = CartController()..add(market: market, product: product, quantity: 2);
    draft = DemoCheckoutController(cart: cart);
    orders = DemoOrderController();
    service = CountingCheckout(() => now);
  });
  tearDown(() {
    draft.dispose();
    orders.dispose();
    cart.dispose();
  });
  Future<void> cache() async {
    final slot = (await service.getSlots(market.id)).first;
    final q = await service.quote(
      marketId: market.id,
      items: cart.items,
      recipient: const DeliveryRecipient(
        name: 'Toàn Demo',
        phone: '0901234567',
        address: '12 Đường thử',
      ),
      slot: slot,
    );
    draft.save(
      DemoCheckoutDraft(
        name: 'Toàn Demo',
        phone: '0901234567',
        address: '12 Đường thử',
        slot: slot,
        quote: q,
        service: service,
      ),
      generation: cart.generation,
    );
  }

  Widget app() => CartScope(
    controller: cart,
    child: DemoCheckoutScope(
      controller: draft,
      child: DemoOrderScope(
        controller: orders,
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Column(
                children: [
                  TextButton(
                    onPressed: () => Navigator.push<void>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => CheckoutPage(
                          service: service,
                          orderService: MockOrderService(
                            delay: Duration.zero,
                            now: () => now,
                          ),
                        ),
                      ),
                    ),
                    child: const Text('Mở checkout'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.push<void>(
                      context,
                      MaterialPageRoute(builder: (_) => const CartPage()),
                    ),
                    child: const Text('Mở giỏ'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
  Future<void> open(WidgetTester tester) async {
    await tester.tap(find.text('Mở checkout'));
    await tester.pumpAndSettle();
  }

  test(
    'Giỏ cùng chợ thay đổi chỉ bỏ báo phí; xóa/hoàn tác không phục hồi báo phí cũ',
    () async {
      await cache();
      cart.setQuantity(cart.items.first.id, 3);
      expect(draft.value.name, 'Toàn Demo');
      expect(draft.value.slot, isNotNull);
      expect(draft.value.quote, isNull);
      final removal = cart.remove(cart.items.first.id)!;
      expect(draft.value.address, '12 Đường thử');
      cart.restore(removal);
      expect(draft.value.quote, isNull);
    },
  );
  test(
    'Đổi chợ xóa bản nháp; save trễ của phiên cũ không khôi phục dữ liệu',
    () async {
      await cache();
      final oldGeneration = cart.generation;
      final old = draft.value;
      cart.selectMarket(otherMarket, clearExisting: true);
      draft.save(old, generation: oldGeneration);
      expect(draft.value.name, isEmpty);
      expect(draft.value.slot, isNull);
      expect(draft.value.quote, isNull);
      cart.selectMarket(market);
      expect(draft.value.phone, isEmpty);
    },
  );
  test('Tạo đơn xong bắt đầu phiên giỏ mới, xóa nháp và giữ chợ', () async {
    await cache();
    cart.clearAfterCheckout(expectedRevision: cart.revision);
    expect(cart.market?.id, market.id);
    expect(draft.value.name, isEmpty);
    expect(draft.value.service, isNull);
    expect(draft.value.quote, isNull);
  });
  test('Controller mới không đọc bản nháp từ file hoặc phiên cũ', () async {
    await cache();
    final fresh = DemoCheckoutController(cart: cart);
    expect(fresh.value.name, isEmpty);
    expect(fresh.value.quote, isNull);
    fresh.dispose();
  });

  testWidgets('Địa chỉ còn thấy con trỏ khi bàn phím chiếm màn ngang nhỏ', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpWidget(app());
    await open(tester);
    await fill(tester);
    final field = find.byKey(const ValueKey('recipient_address'));
    await tester.ensureVisible(field);
    await tester.enterText(field, '12 Đường thử');
    tester.view.physicalSize = const Size(568, 320);
    tester.view.viewInsets = const FakeViewPadding(bottom: 214);
    await tester.pumpAndSettle();
    await tester.ensureVisible(field);
    await tester.pumpAndSettle();
    expect(find.byType(AppBar), findsNothing);
    final state = tester.state<EditableTextState>(
      find.descendant(of: field, matching: find.byType(EditableText)),
    );
    final caret = state.renderEditable.getLocalRectForCaret(
      state.textEditingValue.selection.extent,
    );
    final bottom = state.renderEditable.localToGlobal(caret.bottomRight).dy;
    expect(bottom, inInclusiveRange(0, 106));
    expect(textValue(tester, 'recipient_address'), '12 Đường thử');
    expect(cart.items.single.quantity, 2);
    expect(tester.takeException(), isNull);
    tester.view.resetViewInsets();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    expect(find.byType(AppBar), findsOneWidget);
  });

  testWidgets('Xoay checkout giữ người nhận, giờ, báo phí và giỏ', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 640);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpWidget(app());
    await open(tester);
    await quote(tester);
    final oldQuote = draft.value.quote;
    final oldSlot = draft.value.slot;
    expect(oldQuote, isNotNull);
    expect(oldSlot, isNotNull);
    for (final size in [const Size(640, 360), const Size(360, 640)]) {
      tester.view.physicalSize = size;
      tester.view.viewInsets = const FakeViewPadding(bottom: 120);
      await tester.pumpAndSettle();
      for (final entry in {
        'recipient_name': 'Toàn Demo',
        'recipient_phone': '0901234567',
        'recipient_address': '12 Đường thử',
      }.entries) {
        final field = find.byKey(ValueKey(entry.key));
        if (field.evaluate().isEmpty) {
          await tester.scrollUntilVisible(
            field,
            entry.key == 'recipient_name' ? -150 : 150,
            scrollable: find.byType(Scrollable).first,
            maxScrolls: 40,
          );
        }
        await tester.ensureVisible(field);
        await tester.pumpAndSettle();
        expect(textValue(tester, entry.key), entry.value);
      }
      expect(draft.value.quote, same(oldQuote));
      expect(draft.value.slot, same(oldSlot));
      expect(service.quotes, 1);
      expect(cart.items.single.quantity, 2);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Back rồi mở lại giữ cả nội dung nhập dở chưa hợp lệ', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await open(tester);
    await tester.enterText(find.byKey(const ValueKey('recipient_name')), 'A');
    await tester.enterText(find.byKey(const ValueKey('recipient_phone')), '09');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await open(tester);
    expect(textValue(tester, 'recipient_name'), 'A');
    expect(textValue(tester, 'recipient_phone'), '09');
    expect(textValue(tester, 'recipient_address'), isEmpty);
  });
  testWidgets(
    'Back qua giỏ rồi mở lại giữ người nhận, giờ và báo phí, không gọi báo phí lại',
    (tester) async {
      await tester.pumpWidget(app());
      await open(tester);
      await quote(tester);
      expect(service.quotes, 1);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mở giỏ'));
      await tester.pumpAndSettle();
      expect(cart.items.single.quantity, 2);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await open(tester);
      expect(textValue(tester, 'recipient_name'), 'Toàn Demo');
      expect(textValue(tester, 'recipient_address'), '12 Đường thử');
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('checkout_total')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Tổng mẫu: 51.000 ₫'), findsOneWidget);
      expect(service.quotes, 1);
    },
  );
  testWidgets('Sửa giỏ sau Back giữ người nhận/giờ nhưng phải báo phí lại', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await open(tester);
    await quote(tester);
    await tester.pageBack();
    await tester.pumpAndSettle();
    cart.setQuantity(cart.items.single.id, 3);
    await open(tester);
    expect(textValue(tester, 'recipient_name'), 'Toàn Demo');
    expect(draft.value.slot, isNotNull);
    expect(draft.value.quote, isNull);
    expect(find.byKey(const ValueKey('checkout_demo')), findsNothing);
    await tapVisible(tester, find.byKey(const ValueKey('load_checkout_quote')));
    expect(draft.value.quote?.totalVnd, 69000);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('checkout_total')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Tổng mẫu: 69.000 ₫'), findsOneWidget);
    expect(service.quotes, 2);
  });
  testWidgets(
    'Giờ hết hạn khi quay lại: giữ người nhận, bỏ giờ/báo phí và báo chọn lại',
    (tester) async {
      await tester.pumpWidget(app());
      await open(tester);
      await quote(tester);
      await tester.pageBack();
      await tester.pumpAndSettle();
      now = now.add(const Duration(minutes: 31));
      await open(tester);
      expect(textValue(tester, 'recipient_phone'), '0901234567');
      expect(draft.value.slot, isNull);
      expect(draft.value.quote, isNull);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('checkout_error')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.textContaining('Khung giờ đã hết hiệu lực'), findsOneWidget);
      expect(find.byKey(const ValueKey('checkout_demo')), findsNothing);
    },
  );
  testWidgets(
    'Tạo đơn local thành công không phục hồi nháp cũ khi thêm hàng rồi checkout lại',
    (tester) async {
      await tester.pumpWidget(app());
      await open(tester);
      await quote(tester);
      await tapVisible(tester, find.byKey(const ValueKey('checkout_demo')));
      await tester.tap(find.byKey(const ValueKey('confirm_checkout_demo')));
      await tester.pumpAndSettle();
      expect(orders.orders, hasLength(1));
      expect(cart.items, isEmpty);
      expect(draft.value.name, isEmpty);
      cart.add(market: market, product: product);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await open(tester);
      expect(textValue(tester, 'recipient_name'), isEmpty);
      expect(draft.value.quote, isNull);
    },
  );
  testWidgets(
    'Mở khung giờ bỏ focus địa chỉ, Back không tự mở bàn phím và vẫn giữ nội dung',
    (tester) async {
      await tester.pumpWidget(app());
      await open(tester);
      await fill(tester);
      final address = find.byKey(const ValueKey('recipient_address'));
      await tester.showKeyboard(address);
      expect(tester.testTextInput.isVisible, isTrue);
      await tapVisible(
        tester,
        find.byKey(const ValueKey('choose_delivery_slot')),
      );
      expect(find.byType(DeliverySlotPage), findsOneWidget);
      expect(
        tester.testTextInput.isVisible,
        isFalse,
        reason:
            FocusManager.instance.primaryFocus.toString() +
            tester.testTextInput.log.map((e) => e.method).toList().toString(),
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(textValue(tester, 'recipient_address'), '12 Đường thử');
      expect(
        tester.testTextInput.isVisible,
        isFalse,
        reason:
            FocusManager.instance.primaryFocus.toString() +
            tester.testTextInput.log.map((e) => e.method).toList().toString(),
      );
    },
  );
  testWidgets(
    'Dialog ghi chú 320x568 với bàn phím: ô nhập còn đủ cao và Lưu/Hủy dùng được',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetViewInsets);
      String? saved;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  saved = await showDialog<String>(
                    context: context,
                    builder: (_) =>
                        const CartNoteDialog(initialNote: 'Ban đầu'),
                  );
                },
                child: const Text('Sửa'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Sửa'));
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      await tester.pumpAndSettle();
      final field = find.byKey(const ValueKey('edit_cart_note'));
      await tester.enterText(field, 'Dòng 1\nDòng 2\nDòng 3');
      await tester.ensureVisible(field);
      await tester.pumpAndSettle();
      final viewport = find
          .ancestor(of: field, matching: find.byType(Scrollable))
          .first;
      final visible = tester.getRect(field).intersect(tester.getRect(viewport));
      expect(visible.height, greaterThanOrEqualTo(48));
      final save = find.byKey(const ValueKey('save_cart_note'));
      expect(tester.getRect(save).bottom, lessThanOrEqualTo(288));
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(saved, 'Dòng 1\nDòng 2\nDòng 3');
      tester.view.viewInsets = const FakeViewPadding();
      await tester.tap(find.text('Sửa'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hủy'));
      await tester.pumpAndSettle();
      expect(saved, isNull);
      expect(tester.takeException(), isNull);
    },
  );
}
