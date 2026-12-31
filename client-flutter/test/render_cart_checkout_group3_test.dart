import 'dart:async';

import 'package:dichoho/main_render_ui.dart';
import 'package:dichoho/screens/cart_page.dart';
import 'package:dichoho/screens/render_delivery_slot_page.dart';
import 'package:dichoho/screens/render_order_confirm_page.dart';
import 'package:dichoho/services/mock_market_service.dart';
import 'package:dichoho/services/mock_product_service.dart';
import 'package:dichoho/state/cart_controller.dart';
import 'package:dichoho/state/cart_scope.dart';
import 'package:dichoho/widgets/render_ui_surfaces.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_test_support.dart';
import 'catalog_test_support.dart';
import 'session_catalog_test_support.dart';

const _stallTwo = '30000000-0000-4000-8000-000000000002';
const _productTwo = '40000000-0000-4000-8000-000000000002';

class _Group3Fixture {
  String stallOneStatus = 'approved';
  String stallTwoStatus = 'approved';
  int postOrderCalls = 0;
  FutureOr<http.Response> Function(http.Request request)? onPostOrder;

  FutureOr<http.Response> handle(http.Request request) {
    final path = request.url.path;
    if (path == '/health') {
      return jsonResponse({
        'thanhCong': true,
        'duLieu': {'trangThai': 'OK'},
      });
    }
    if (path == '/api/auth/login') {
      return jsonResponse({'token': fixtureToken, 'user': userJson()});
    }
    if (path == '/api/auth/me') {
      return jsonResponse({'user': userJson()});
    }
    if (path == '/api/markets') {
      return catalogResponse([
        {...marketJson(id: marketOne), 'name': 'Chợ Bến Thành'},
      ]);
    }
    if (path == '/api/markets/$marketOne/areas') {
      return catalogResponse([areaJson(id: areaOne, marketId: marketOne)]);
    }
    if (path == '/api/stalls') {
      return catalogResponse([
        {
          ...stallJson(
            id: stallOne,
            marketId: marketOne,
            areaId: areaOne,
            status: stallOneStatus,
          ),
          'name': 'Sạp Rau A01',
          'stall_code': 'A01',
        },
        {
          ...stallJson(
            id: _stallTwo,
            marketId: marketOne,
            areaId: areaOne,
            status: stallTwoStatus,
          ),
          'name': 'Sạp Thịt B01',
          'stall_code': 'B01',
        },
      ]);
    }
    if (path == '/api/products/$productOne') {
      return catalogResponse({
        ...productJson(
          id: productOne,
          marketId: marketOne,
          stallId: stallOne,
          name: 'Cải ngọt hữu cơ',
          price: '24000.00',
        ),
        'stall_name': 'Sạp Rau A01',
      });
    }
    if (path == '/api/products/$_productTwo') {
      return catalogResponse({
        ...productJson(
          id: _productTwo,
          marketId: marketOne,
          stallId: _stallTwo,
          name: 'Thịt ba rọi tươi',
          price: '130000.00',
        ),
        'stall_name': 'Sạp Thịt B01',
      });
    }
    if (path == '/api/products') {
      final stallId = request.url.queryParameters['stallId'];
      return productPageResponse([
        if (stallId == null || stallId == stallOne)
          {
            ...productJson(
              id: productOne,
              marketId: marketOne,
              stallId: stallOne,
              name: 'Cải ngọt hữu cơ',
              price: '24000.00',
            ),
            'stall_name': 'Sạp Rau A01',
          },
        if (stallId == null || stallId == _stallTwo)
          {
            ...productJson(
              id: _productTwo,
              marketId: marketOne,
              stallId: _stallTwo,
              name: 'Thịt ba rọi tươi',
              price: '130000.00',
            ),
            'stall_name': 'Sạp Thịt B01',
          },
      ]);
    }
    if (request.method == 'POST' && path == '/api/orders') {
      postOrderCalls++;
      if (onPostOrder != null) return onPostOrder!(request);
      return jsonResponse({'error': 'Unexpected POST'}, 500);
    }
    return defaultCatalog(request);
  }
}

Future<void> _signInAndChooseMarket(
  WidgetTester tester,
  _Group3Fixture fixture, {
  bool allowOrderCreation = false,
  DateTime Function()? now,
}) async {
  await tester.pumpWidget(
    buildRenderUi(
      clientFactory: () => MockClient((r) async => fixture.handle(r)),
      allowOrderCreation: allowOrderCreation,
      now: now ?? () => DateTime.utc(2026, 12, 26, 0, 20), // 07:20 UTC+7
    ),
  );
  await tester.pumpAndSettle();
  final emailField = find.byKey(const ValueKey('login_email'));
  await tester.ensureVisible(emailField);
  await tester.enterText(emailField, userJson()['email'] as String);
  final passwordField = find.byKey(const ValueKey('login_password'));
  await tester.ensureVisible(passwordField);
  await tester.enterText(passwordField, 'fixture-password');
  await tester.pumpAndSettle();
  await tapKey(tester, 'login_submit');

  await tapKey(tester, 'api_choose_market');
  final marketCard = find.byKey(const ValueKey('market_$marketOne'));
  await tester.scrollUntilVisible(
    marketCard,
    180,
    scrollable: find.byType(Scrollable).first,
  );
  await tapKey(tester, 'market_$marketOne');
}

Future<void> _addItemFromStall(
  WidgetTester tester, {
  required String stallId,
  required String productId,
  String note = '',
}) async {
  final stallCard = find.byKey(ValueKey('stall_$stallId'));
  await tester.scrollUntilVisible(
    stallCard,
    180,
    scrollable: find.byType(Scrollable).first,
  );
  await tapKey(tester, 'stall_$stallId');
  final prodCard = find.byKey(ValueKey('product_$productId'));
  await tester.scrollUntilVisible(
    prodCard,
    180,
    scrollable: find.byType(Scrollable).first,
  );
  await tapKey(tester, 'product_$productId');
  if (note.isNotEmpty) {
    final noteField = find.byKey(const ValueKey('product_cart_note'));
    await tester.scrollUntilVisible(
      noteField,
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(noteField, note);
    await tester.pumpAndSettle();
  }
  final addBtn = find.byKey(const ValueKey('add_to_cart'));
  await tester.scrollUntilVisible(
    addBtn,
    180,
    scrollable: find.byType(Scrollable).first,
  );
  await tapKey(tester, 'add_to_cart');
  await tester.pump(const Duration(seconds: 5));
  await tester.pumpAndSettle();
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'Nhóm 3 Render UI 320x568 chữ 145%: giỏ trống -> 2 sạp (nút ±/xóa ≥48dp, Hoàn tác) -> Xác nhận đơn (15.000đ dự kiến, cờ tắt mặc định) -> Khung giờ Hôm nay/Ngày mai UTC+7 + dấu chọn',
    (tester) async {
      setSmallScreen(tester);
      tester.platformDispatcher.textScaleFactorTestValue = 1.45;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      final fixture = _Group3Fixture();
      await _signInAndChooseMarket(tester, fixture, allowOrderCreation: false);

      // 1. Giỏ trống Render mở qua nút giỏ trên AppBar, dùng RenderStatusStateView & thanh tạm tính cố định 0 ₫.
      await tapKey(tester, 'open_cart');
      expect(find.byType(CartPage), findsOneWidget);
      expect(find.byType(RenderStatusStateView), findsOneWidget);
      expect(find.text('Giỏ hàng đang trống.'), findsOneWidget);
      expect(find.byKey(const ValueKey('cart_total')), findsOneWidget);
      expect(find.text('Tạm tính tiền hàng: 0 ₫'), findsOneWidget);
      final cartScroll = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('api_cart_checkout_disabled_note')),
        180,
        scrollable: cartScroll,
      );
      expect(
        find.byKey(const ValueKey('api_cart_checkout_disabled_note')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      // 2. Quay lại trang chính, sang tab Danh mục và thêm 2 món ở 2 gian hàng khác nhau.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tapKey(tester, 'render_tab_categories');
      final areaCard = find.byKey(const ValueKey('area_$areaOne'));
      await tester.scrollUntilVisible(
        areaCard,
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await tapKey(tester, 'area_$areaOne');
      await _addItemFromStall(
        tester,
        stallId: stallOne,
        productId: productOne,
        note: 'Chọn lá xanh',
      );
      await _addItemFromStall(
        tester,
        stallId: _stallTwo,
        productId: _productTwo,
      );

      // Mở giỏ từ AppBar CartButton -> xác minh nhóm 2 sạp, vùng chạm 48dp, xóa & Hoàn tác.
      await tapKey(tester, 'open_cart');
      expect(find.byType(CartPage), findsOneWidget);
      expect(find.byType(RenderSurfaceCard), findsWidgets);

      final listScroll = find.byType(Scrollable).first;
      final decKey = find.byKey(const ValueKey('cart_decrease_cart-1'));
      final incKey = find.byKey(const ValueKey('cart_increase_cart-1'));
      final delKey = find.byKey(const ValueKey('cart_delete_cart-1'));
      await tester.scrollUntilVisible(incKey, 180, scrollable: listScroll);
      await tester.pumpAndSettle();

      for (final btnFinder in [decKey, incKey, delKey]) {
        final size = tester.getSize(btnFinder);
        expect(size.width, greaterThanOrEqualTo(48));
        expect(size.height, greaterThanOrEqualTo(48));
      }

      // Xóa dòng 1 rồi bấm Hoàn tác phục hồi đúng món và ghi chú.
      await tapKey(tester, 'cart_delete_cart-1');
      await tapKey(tester, 'confirm_cart_delete');
      expect(find.byKey(const ValueKey('cart_item_cart-1')), findsNothing);
      await tester.tap(find.text('Hoàn tác'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('cart_item_cart-1')),
        -200,
        scrollable: listScroll,
      );
      expect(find.text('Ghi chú: Chọn lá xanh'), findsOneWidget);

      // 3. Mở RenderOrderConfirmPage từ thanh cố định dưới đáy: cờ tắt gửi mặc định, phí dự kiến 15.000 ₫, 2 nhóm sạp.
      await tapKey(tester, 'open_api_order_confirm');
      expect(find.byType(RenderOrderConfirmPage), findsOneWidget);
      expect(
        find.byKey(const ValueKey('order_submit_pending_decision')),
        findsOneWidget,
      );
      expect(find.byType(RenderSurfaceCard), findsWidgets);
      expect(find.byType(RenderSectionHeader), findsWidgets);

      final confirmScroll = find
          .descendant(
            of: find.byKey(const ValueKey('render_order_confirm_scroll')),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('confirm_estimated_delivery_fee')),
        220,
        scrollable: confirmScroll,
      );
      expect(find.text('Phí giao hàng dự kiến: 15.000 ₫'), findsOneWidget);
      expect(find.text('Tổng dự kiến: 169.000 ₫'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const ValueKey('submit_api_order')),
            )
            .onPressed,
        isNull,
      );
      expect(tester.takeException(), isNull);

      // 4. Mở RenderDeliverySlotPage: nhóm Hôm nay / Ngày mai, đủ 08–10, 10–12, 14–16 và dấu chọn.
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('open_delivery_slot_picker')),
        -220,
        scrollable: confirmScroll,
      );
      await tapKey(tester, 'open_delivery_slot_picker');
      expect(find.byType(RenderDeliverySlotPage), findsOneWidget);
      expect(find.byType(RenderInfoBanner), findsOneWidget);
      final slotScroll = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
        find.text('Hôm nay · 26/12/2026'),
        180,
        scrollable: slotScroll,
      );
      expect(find.text('Hôm nay · 26/12/2026'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('08:00–10:00'),
        180,
        scrollable: slotScroll,
      );
      expect(find.text('08:00–10:00'), findsWidgets);
      await tester.scrollUntilVisible(
        find.text('10:00–12:00'),
        180,
        scrollable: slotScroll,
      );
      expect(find.text('10:00–12:00'), findsWidgets);
      await tester.scrollUntilVisible(
        find.text('14:00–16:00'),
        180,
        scrollable: slotScroll,
      );
      expect(find.text('14:00–16:00'), findsWidgets);
      await tester.scrollUntilVisible(
        find.text('Ngày mai · 27/12/2026'),
        200,
        scrollable: slotScroll,
      );
      expect(find.text('Ngày mai · 27/12/2026'), findsOneWidget);

      // Chọn 10:00–12:00 hôm nay rồi mở lại để xác nhận dấu chọn Icons.check_circle_rounded.
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('slot_option_2026-12-26T10:00+07:00')),
        -200,
        scrollable: slotScroll,
      );
      await tapKey(tester, 'slot_option_2026-12-26T10:00+07:00');
      expect(
        find.text('Hôm nay (26/12/2026) · 10:00–12:00 (giờ Việt Nam)'),
        findsOneWidget,
      );

      await tapKey(tester, 'open_delivery_slot_picker');
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('slot_option_2026-12-26T10:00+07:00')),
        180,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('slot_option_2026-12-26T10:00+07:00')),
          matching: find.byIcon(Icons.check_circle_rounded),
        ),
        findsOneWidget,
      );
      expect(fixture.postOrderCalls, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Nhóm 3 Render UI: kiểm tra trước gửi sạp khóa (0 POST) + 409 đối chiếu GET khóa vs approved giữ chống gửi trùng',
    (tester) async {
      final fixture = _Group3Fixture();
      await _signInAndChooseMarket(tester, fixture, allowOrderCreation: true);

      await tapKey(tester, 'render_tab_categories');
      await tapKey(tester, 'area_$areaOne');
      await _addItemFromStall(tester, stallId: stallOne, productId: productOne);
      await _addItemFromStall(
        tester,
        stallId: _stallTwo,
        productId: _productTwo,
      );

      await tapKey(tester, 'open_cart');
      await tapKey(tester, 'open_api_order_confirm');

      final confirmScroll = find
          .descendant(
            of: find.byKey(const ValueKey('render_order_confirm_scroll')),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('order_delivery_address')),
        180,
        scrollable: confirmScroll,
      );
      await tester.enterText(
        find.byKey(const ValueKey('order_delivery_address')),
        '42 Lê Lợi, Quận 1',
      );
      await tapKey(tester, 'open_delivery_slot_picker');
      await tapKey(tester, 'slot_option_2026-12-26T10:00+07:00');

      // 1. Khóa sạp trước khi bấm gửi -> chặn 0 POST, hiện RenderStatusPill & nút Bỏ món khỏi giỏ.
      fixture.stallOneStatus = 'locked';
      await tapKey(tester, 'submit_api_order');
      expect(fixture.postOrderCalls, 0);
      expect(
        find.byKey(const ValueKey('checkout_locked_stalls_banner')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('stall_status_badge_$stallOne')),
        findsOneWidget,
      );

      // Bỏ món sạp khóa, bấm Hoàn tác -> chặn lại; bỏ lại lần nữa -> chỉ còn món Sạp Thịt B01.
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('remove_blocked_item_cart-1')),
        180,
        scrollable: confirmScroll,
      );
      await tapKey(tester, 'remove_blocked_item_cart-1');
      await tapKey(tester, 'confirm_cart_delete');
      expect(
        find.byKey(const ValueKey('checkout_locked_stalls_banner')),
        findsNothing,
      );
      await tester.tap(find.text('Hoàn tác'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('checkout_locked_stalls_banner')),
        findsOneWidget,
      );

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('remove_blocked_item_cart-1')),
        180,
        scrollable: confirmScroll,
      );
      await tapKey(tester, 'remove_blocked_item_cart-1');
      await tapKey(tester, 'confirm_cart_delete');
      expect(find.byKey(const ValueKey('confirm_item_cart-2')), findsOneWidget);

      // 2. 409 khi tất cả sạp vẫn approved -> báo lỗi chung, không gắn nhãn sạp khóa, giữ khóa chống gửi trùng.
      fixture.onPostOrder = (_) => jsonResponse({'error': 'Out of stock'}, 409);
      await tapKey(tester, 'submit_api_order');
      expect(fixture.postOrderCalls, 1);
      expect(find.byKey(const ValueKey('order_submit_error')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('checkout_locked_stalls_banner')),
        findsNothing,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const ValueKey('submit_api_order')),
            )
            .onPressed,
        isNull,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Nhóm 3 cách ly Demo: CartPage Demo không rò rỉ RenderSurfaceCard hay nhãn Render',
    (tester) async {
      final demoCart = CartController();
      addTearDown(demoCart.dispose);
      demoCart.add(
        market: MockMarketService.sampleMarkets.first,
        product: MockProductService.sampleProducts.first,
      );
      await tester.pumpWidget(
        CartScope(
          controller: demoCart,
          child: const MaterialApp(home: CartPage()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Giỏ hàng · Demo'), findsOneWidget);
      expect(find.textContaining('Giá mẫu'), findsOneWidget);
      expect(find.byKey(const ValueKey('open_checkout')), findsOneWidget);
      expect(find.byType(RenderSurfaceCard), findsNothing);
      expect(find.byType(RenderStatusStateView), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
