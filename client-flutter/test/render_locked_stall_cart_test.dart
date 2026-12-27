import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dichoho/main_render_ui.dart';
import 'package:dichoho/screens/api_session_page.dart';
import 'package:dichoho/screens/cart_page.dart';
import 'package:dichoho/screens/customer_order_list_page.dart';
import 'package:dichoho/screens/login_page.dart';
import 'package:dichoho/screens/render_order_confirm_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_test_support.dart';
import 'catalog_test_support.dart';
import 'order_read_test_support.dart';
import 'session_catalog_test_support.dart';

const _stallTwo = '30000000-0000-4000-8000-000000000002';
const _productTwo = '40000000-0000-4000-8000-000000000002';
const _createdOrderId = orderTwo;
final _fixedNow = DateTime.utc(2026, 12, 26, 0, 0);

Map<String, dynamic> _createdOrderDetailJson({
  required String productId,
  required String productName,
  required String stallName,
  required String total,
}) => {
  'data': {
    ...orderSummaryJson(
      id: _createdOrderId,
      marketId: marketOne,
      customerId: 'user-1',
      marketName: 'Chợ Bến Thành',
      deliveryAddress: '42 Lê Lợi, Quận 1',
      deliveryNote: null,
      deliverySlot: '2026-12-26T03:00:00.000Z',
      subtotal: total,
      deliveryFee: '0.00',
      totalAmount: total,
      status: 'pending',
      paymentStatus: 'pending',
      includeItemCount: false,
    ),
    'items': [
      {
        ...orderItemJson(
          orderId: _createdOrderId,
          marketId: marketOne,
          productId: productId,
          stallId: _stallTwo,
          productName: productName,
          unitPrice: total,
          quantity: 1,
          lineTotal: total,
          note: null,
        ),
        'stall_name': stallName,
      },
    ],
    'status_history': [
      orderHistoryJson(
        orderId: _createdOrderId,
        oldStatus: null,
        newStatus: 'pending',
        note: 'Đơn hàng được tạo',
      ),
    ],
  },
};

class _MultiStallFixture {
  String stallOneStatus = 'approved';
  String stallTwoStatus = 'approved';
  bool omitStallOne = false;
  bool failStallsNetwork = false;
  bool failStalls401 = false;
  Completer<http.Response>? stallsGate;

  int stallChecks = 0;
  int postOrderCalls = 0;
  Map<String, dynamic>? lastOrderPayload;
  FutureOr<http.Response> Function(http.Request request)? onPostOrder;

  List<Map<String, dynamic>> currentStalls({String? areaId}) => [
    if (!omitStallOne)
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
  ];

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
      stallChecks++;
      if (stallsGate != null) {
        final gate = stallsGate!;
        stallsGate = null;
        return gate.future;
      }
      if (failStalls401) {
        return jsonResponse({'error': 'Invalid token'}, 401);
      }
      if (failStallsNetwork) {
        throw const SocketException('stalls.fixture.invalid offline');
      }
      return catalogResponse(
        currentStalls(areaId: request.url.queryParameters['areaId']),
      );
    }
    if (path == '/api/products') {
      final stallId = request.url.queryParameters['stallId'];
      if (stallId == _stallTwo) {
        return productPageResponse([
          productJson(
            id: _productTwo,
            marketId: marketOne,
            stallId: _stallTwo,
            name: 'Thịt ba rọi',
            price: '120000.00',
          ),
        ]);
      }
      return productPageResponse([
        productJson(
          id: productOne,
          marketId: marketOne,
          stallId: stallOne,
          name: 'Cà rốt Đà Lạt',
          price: '28000.00',
        ),
      ]);
    }
    if (path == '/api/products/$productOne') {
      return catalogResponse(
        productJson(
          id: productOne,
          marketId: marketOne,
          stallId: stallOne,
          name: 'Cà rốt Đà Lạt',
          price: '28000.00',
        ),
      );
    }
    if (path == '/api/products/$_productTwo') {
      return catalogResponse(
        productJson(
          id: _productTwo,
          marketId: marketOne,
          stallId: _stallTwo,
          name: 'Thịt ba rọi',
          price: '120000.00',
        ),
      );
    }
    if (request.method == 'POST' && path == '/api/orders') {
      postOrderCalls++;
      lastOrderPayload = jsonDecode(request.body) as Map<String, dynamic>;
      if (onPostOrder != null) return onPostOrder!(request);
      return jsonResponse(
        _createdOrderDetailJson(
          productId: _productTwo,
          productName: 'Thịt ba rọi',
          stallName: 'Sạp Thịt B01',
          total: '120000.00',
        ),
        201,
      );
    }
    if (path == '/api/orders/mine') {
      return orderPageResponse(
        postOrderCalls > 0
            ? [
                orderSummaryJson(
                  id: _createdOrderId,
                  marketId: marketOne,
                  customerId: 'user-1',
                  subtotal: '120000.00',
                  totalAmount: '120000.00',
                ),
              ]
            : [],
      );
    }
    return defaultCatalog(request);
  }
}

Future<void> _scrollAndTapKey(
  WidgetTester tester,
  String key, {
  double delta = 180,
}) async {
  final finder = find.byKey(ValueKey(key));
  await tester.scrollUntilVisible(
    finder,
    delta,
    scrollable: find.byType(Scrollable).first,
  );
  await tapKey(tester, key);
}

Future<void> _addProductFromStall(
  WidgetTester tester, {
  required String stallId,
  required String productId,
  List<String> notes = const [''],
}) async {
  await _scrollAndTapKey(tester, 'stall_$stallId');
  await _scrollAndTapKey(tester, 'product_$productId');
  for (final note in notes) {
    final noteField = find.byKey(const ValueKey('product_cart_note'));
    await tester.scrollUntilVisible(
      noteField,
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(noteField);
    await tester.pumpAndSettle();
    await tester.enterText(noteField, note);
    await tester.pumpAndSettle();
    await _scrollAndTapKey(tester, 'add_to_cart');
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  }
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

Finder _confirmScrollable() => find
    .descendant(
      of: find.byKey(const ValueKey('render_order_confirm_scroll')),
      matching: find.byType(Scrollable),
    )
    .first;

Future<void> _signInAndBuildTwoStallCart(
  WidgetTester tester,
  _MultiStallFixture fixture, {
  List<String> stallOneNotes = const ['Chọn củ nhỏ'],
  bool openCartAfter = true,
  bool allowOrderCreation = true,
}) async {
  await tester.pumpWidget(
    buildRenderUi(
      clientFactory: () => MockClient((r) async => fixture.handle(r)),
      allowOrderCreation: allowOrderCreation,
      now: () => _fixedNow,
    ),
  );
  await tester.pumpAndSettle();
  final emailField = find.byKey(const ValueKey('login_email'));
  await tester.ensureVisible(emailField);
  await tester.pumpAndSettle();
  await tester.enterText(emailField, userJson()['email'] as String);
  final passwordField = find.byKey(const ValueKey('login_password'));
  await tester.ensureVisible(passwordField);
  await tester.pumpAndSettle();
  await tester.enterText(passwordField, 'test-only-value');
  await tester.pumpAndSettle();
  await tapKey(tester, 'login_submit');
  expect(find.byType(ApiSessionPage), findsOneWidget);

  await _scrollAndTapKey(tester, 'api_choose_market');
  await _scrollAndTapKey(tester, 'market_$marketOne');
  await tapKey(tester, 'render_tab_categories');
  await _scrollAndTapKey(tester, 'area_$areaOne');

  await _addProductFromStall(
    tester,
    stallId: stallOne,
    productId: productOne,
    notes: stallOneNotes,
  );
  await _addProductFromStall(
    tester,
    stallId: _stallTwo,
    productId: _productTwo,
    notes: const [''],
  );

  if (openCartAfter) {
    await tapKey(tester, 'open_cart');
    expect(find.byType(CartPage), findsOneWidget);
  }
}

Future<void> _openConfirmFromCart(WidgetTester tester) async {
  await tapKey(tester, 'open_api_order_confirm');
  expect(find.byType(RenderOrderConfirmPage), findsOneWidget);
}

Future<void> _fillAddressAndSlot(WidgetTester tester) async {
  final scroll = _confirmScrollable();
  final addrField = find.byKey(const ValueKey('order_delivery_address'));
  await tester.scrollUntilVisible(addrField, -220, scrollable: scroll);
  await tester.enterText(addrField, '42 Lê Lợi, Quận 1');
  await tester.pumpAndSettle();

  if (find.text('Chưa chọn khung giờ giao (bắt buộc)').evaluate().isNotEmpty) {
    final pickSlot = find.byKey(const ValueKey('open_delivery_slot_picker'));
    await tester.ensureVisible(pickSlot);
    await tester.pumpAndSettle();
    await tapKey(tester, 'open_delivery_slot_picker');
    final slotOption = find.byKey(
      const ValueKey('slot_option_2026-12-26T10:00+07:00'),
    );
    await tester.scrollUntilVisible(
      slotOption,
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await tapKey(tester, 'slot_option_2026-12-26T10:00+07:00');
  }
}

Future<void> _tapSubmitOrder(WidgetTester tester) async {
  await tapKey(tester, 'submit_api_order');
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'Giỏ nhiều sạp nhiều dòng: sạp bị khóa khi vào checkout cảnh báo rõ sạp/món, không tự xóa, chặn đặt cho tới khi tự bỏ hết món sạp khóa (kể cả Hoàn tác)',
    (tester) async {
      final fixture = _MultiStallFixture();
      await _signInAndBuildTwoStallCart(
        tester,
        fixture,
        stallOneNotes: const ['Chọn củ nhỏ', 'Không dập'],
      );

      // Admin khóa Sạp Rau A01 sau khi khách đã thêm 2 dòng của sạp đó + 1 dòng Sạp Thịt B01.
      fixture.stallOneStatus = 'locked';
      await _openConfirmFromCart(tester);

      // Cảnh báo nêu rõ sạp bị khóa và cả 2 dòng món, không tự xóa bất kỳ món nào, khóa nút đặt đơn.
      expect(
        find.byKey(const ValueKey('checkout_locked_stalls_banner')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('stall_status_badge_$stallOne')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('stall_status_badge_$_stallTwo')),
        findsNothing,
      );
      expect(find.textContaining('Sạp Rau A01'), findsWidgets);
      expect(find.textContaining('Chọn củ nhỏ'), findsWidgets);
      expect(find.textContaining('Không dập'), findsWidgets);
      expect(find.byKey(const ValueKey('confirm_item_cart-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('confirm_item_cart-2')), findsOneWidget);
      expect(find.byKey(const ValueKey('confirm_item_cart-3')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('remove_blocked_item_cart-1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('remove_blocked_item_cart-2')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('remove_blocked_item_cart-3')),
        findsNothing,
      );

      final submitBtn = find.byKey(const ValueKey('submit_api_order'));
      expect(tester.widget<FilledButton>(submitBtn).onPressed, isNull);
      expect(fixture.postOrderCalls, 0);

      // Quay lại CartPage: đồng bộ cảnh báo và chặn mở checkout cho tới khi tự bỏ hết món sạp khóa.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(CartPage), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('cart_locked_stalls_banner')),
        -240,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.byKey(const ValueKey('cart_locked_stalls_banner')),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('cart_stall_status_badge_$stallOne')),
        240,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.byKey(const ValueKey('cart_stall_status_badge_$stallOne')),
        findsOneWidget,
      );
      final openConfirm = find.byKey(const ValueKey('open_api_order_confirm'));
      expect(tester.widget<FilledButton>(openConfirm).onPressed, isNull);

      // Tự xóa dòng 1 của sạp bị khóa -> vẫn còn dòng 2 nên vẫn khóa.
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('cart_delete_cart-1')),
        -240,
        scrollable: find.byType(Scrollable).first,
      );
      await tapKey(tester, 'cart_delete_cart-1');
      await tapKey(tester, 'confirm_cart_delete');
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('cart_locked_stalls_banner')),
        -240,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.byKey(const ValueKey('cart_locked_stalls_banner')),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('cart_delete_cart-2')),
        240,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byKey(const ValueKey('cart_item_cart-2')), findsOneWidget);
      expect(find.byKey(const ValueKey('cart_item_cart-3')), findsOneWidget);

      // Tự xóa dòng 2 -> cảnh báo hết, Sạp Thịt B01 giữ nguyên; bấm Hoàn tác phải khóa lại ngay!
      await tapKey(tester, 'cart_delete_cart-2');
      await tapKey(tester, 'confirm_cart_delete');
      expect(
        find.byKey(const ValueKey('cart_locked_stalls_banner')),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('cart_item_cart-3')), findsOneWidget);

      await tester.tap(find.text('Hoàn tác'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('cart_locked_stalls_banner')),
        -240,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.byKey(const ValueKey('cart_locked_stalls_banner')),
        findsOneWidget,
      );

      // Tự xóa lại dòng 2 lần cuối -> mở checkout và đặt đơn thành công với đúng món Sạp Thịt B01.
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('cart_delete_cart-2')),
        240,
        scrollable: find.byType(Scrollable).first,
      );
      await tapKey(tester, 'cart_delete_cart-2');
      await tapKey(tester, 'confirm_cart_delete');
      expect(
        find.byKey(const ValueKey('cart_locked_stalls_banner')),
        findsNothing,
      );

      await _openConfirmFromCart(tester);
      expect(
        find.byKey(const ValueKey('checkout_locked_stalls_banner')),
        findsNothing,
      );
      await _fillAddressAndSlot(tester);
      await _tapSubmitOrder(tester);

      expect(fixture.postOrderCalls, 1);
      expect(fixture.lastOrderPayload!['items'], [
        {'productId': _productTwo, 'quantity': 1},
      ]);
      expect(find.byType(CustomerOrderListPage), findsOneWidget);
    },
  );

  testWidgets(
    'Sạp bị khóa giữa lúc đang nhập checkout: kiểm tra tươi trước khi gửi chặn 0 POST, cho bỏ trực tiếp món bị khóa rồi đặt phần hợp lệ',
    (tester) async {
      final fixture = _MultiStallFixture();
      await _signInAndBuildTwoStallCart(tester, fixture);
      await _openConfirmFromCart(tester);

      // Lúc vào checkout cả 2 sạp đều approved.
      expect(
        find.byKey(const ValueKey('checkout_locked_stalls_banner')),
        findsNothing,
      );
      await _fillAddressAndSlot(tester);

      // Admin khóa Sạp Rau A01 ngay trước khi khách bấm Xác nhận đặt đơn.
      fixture.stallOneStatus = 'locked';
      await _tapSubmitOrder(tester);

      // Chặn trước khi phát POST /api/orders -> 0 POST, không tạo khóa gửi lặp giả, giữ nguyên giỏ.
      expect(fixture.postOrderCalls, 0);
      expect(find.byType(RenderOrderConfirmPage), findsOneWidget);
      expect(
        find.byKey(const ValueKey('checkout_locked_stalls_banner')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('order_submit_error')), findsNothing);
      expect(find.byKey(const ValueKey('confirm_item_cart-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('confirm_item_cart-2')), findsOneWidget);

      // Tự bỏ món thuộc sạp bị khóa ngay trên màn xác nhận -> mở khóa đặt món Sạp Thịt B01.
      final scroll = _confirmScrollable();
      final removeBtn = find.byKey(
        const ValueKey('remove_blocked_item_cart-1'),
      );
      await tester.scrollUntilVisible(removeBtn, 220, scrollable: scroll);
      await tapKey(tester, 'remove_blocked_item_cart-1');
      await tapKey(tester, 'confirm_cart_delete');

      expect(
        find.byKey(const ValueKey('checkout_locked_stalls_banner')),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('confirm_item_cart-2')), findsOneWidget);

      await _tapSubmitOrder(tester);
      expect(fixture.postOrderCalls, 1);
      expect(fixture.lastOrderPayload!['items'], [
        {'productId': _productTwo, 'quantity': 1},
      ]);
      expect(find.byType(CustomerOrderListPage), findsOneWidget);
    },
  );

  testWidgets(
    '409 trong cửa sổ race: đối chiếu lại xác nhận sạp khóa thì cảnh báo sạp/món nhưng vẫn giữ khóa chống gửi trùng; 409 khi sạp vẫn approved không đoán nhầm là khóa',
    (tester) async {
      // Kịch bản A: 409 do sạp vừa khóa đúng lúc POST /api/orders.
      final fixtureA = _MultiStallFixture();
      var lockedOnFirstPost = false;
      fixtureA.onPostOrder = (request) {
        if (!lockedOnFirstPost) {
          lockedOnFirstPost = true;
          fixtureA.stallOneStatus = 'locked';
          return jsonResponse({'error': 'Conflict'}, 409);
        }
        return jsonResponse(
          _createdOrderDetailJson(
            productId: _productTwo,
            productName: 'Thịt ba rọi',
            stallName: 'Sạp Thịt B01',
            total: '120000.00',
          ),
          201,
        );
      };

      await _signInAndBuildTwoStallCart(tester, fixtureA);
      await _openConfirmFromCart(tester);
      await _fillAddressAndSlot(tester);
      await _tapSubmitOrder(tester);

      expect(fixtureA.postOrderCalls, 1);
      // Vẫn bảo toàn khóa chống gửi trùng + nút kiểm tra Đơn hàng của tôi,
      // đồng thời đối chiếu GET /api/stalls xác nhận rõ Sạp Rau A01 bị khóa.
      expect(find.byKey(const ValueKey('order_submit_error')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('check_orders_after_error')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('checkout_locked_stalls_banner')),
        findsOneWidget,
      );
      expect(find.textContaining('Sạp Rau A01'), findsWidgets);

      // Bỏ món thuộc sạp khóa -> sửa giỏ mở khóa cả 2 lớp và gửi lại phần hợp lệ thành công.
      final scrollA = _confirmScrollable();
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('remove_blocked_item_cart-1')),
        220,
        scrollable: scrollA,
      );
      await tapKey(tester, 'remove_blocked_item_cart-1');
      await tapKey(tester, 'confirm_cart_delete');
      expect(find.byKey(const ValueKey('order_submit_error')), findsNothing);
      expect(
        find.byKey(const ValueKey('checkout_locked_stalls_banner')),
        findsNothing,
      );
      await _tapSubmitOrder(tester);
      expect(fixtureA.postOrderCalls, 2);
      expect(find.byType(CustomerOrderListPage), findsOneWidget);

      // Kịch bản B: 409 khi mọi sạp vẫn approved (ví dụ hết tồn kho) -> tuyệt đối không gán nhãn sạp bị khóa.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      SharedPreferences.setMockInitialValues({});
      final fixtureB = _MultiStallFixture()
        ..onPostOrder = (_) =>
            jsonResponse({'error': 'Insufficient stock'}, 409);

      await _signInAndBuildTwoStallCart(tester, fixtureB);
      await _openConfirmFromCart(tester);
      await _fillAddressAndSlot(tester);
      await _tapSubmitOrder(tester);

      expect(fixtureB.postOrderCalls, 1);
      expect(find.byKey(const ValueKey('order_submit_error')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('checkout_locked_stalls_banner')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('checkout_missing_stalls_banner')),
        findsNothing,
      );
    },
  );

  testWidgets(
    'Phân biệt rạch ròi vắng dữ liệu sạp, sạp chưa duyệt (pending), lỗi mạng và lỗi kết quả không chắc 500 — không đánh đồng là bị khóa',
    (tester) async {
      // 1. Vắng dữ liệu sạp (stallId không có trong GET /api/stalls): không kết luận bị khóa.
      final fixtureMissing = _MultiStallFixture();
      await _signInAndBuildTwoStallCart(tester, fixtureMissing);
      fixtureMissing.omitStallOne = true;
      await _openConfirmFromCart(tester);

      expect(
        find.byKey(const ValueKey('checkout_missing_stalls_banner')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('checkout_locked_stalls_banner')),
        findsNothing,
      );
      expect(
        find.textContaining('Chưa đủ căn cứ kết luận gian hàng bị khóa'),
        findsOneWidget,
      );
      final scroll = _confirmScrollable();
      final submitBtn = find.byKey(const ValueKey('submit_api_order'));
      expect(tester.widget<FilledButton>(submitBtn).onPressed, isNull);

      // 2. Sạp trạng thái pending: cảnh báo chưa duyệt, không gọi là bị khóa.
      fixtureMissing.omitStallOne = false;
      fixtureMissing.stallOneStatus = 'pending';
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('retry_stall_status_check')),
        -260,
        scrollable: scroll,
      );
      await tapKey(tester, 'retry_stall_status_check');
      expect(
        find.byKey(const ValueKey('checkout_non_approved_stalls_banner')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('checkout_locked_stalls_banner')),
        findsNothing,
      );

      // 3. Lỗi mạng SocketException khi kiểm tra sạp: hiển thị lỗi mạng, không lộ hostname, không báo bị khóa; retry phục hồi mở khóa nút đặt.
      fixtureMissing.failStallsNetwork = true;
      await tapKey(tester, 'retry_stall_status_check');
      expect(
        find.byKey(const ValueKey('checkout_stall_check_error')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('checkout_locked_stalls_banner')),
        findsNothing,
      );
      expect(find.textContaining('stalls.fixture.invalid'), findsNothing);

      fixtureMissing.failStallsNetwork = false;
      fixtureMissing.stallOneStatus = 'approved';
      await tapKey(tester, 'retry_stall_status_check');
      expect(
        find.byKey(const ValueKey('checkout_stall_check_error')),
        findsNothing,
      );

      // 4. POST /api/orders trả 500 (kết quả không chắc): bảo toàn order_uncertain_banner, không báo bị khóa.
      fixtureMissing.onPostOrder = (_) =>
          jsonResponse({'error': 'Internal Server Error'}, 500);
      await _fillAddressAndSlot(tester);
      await _tapSubmitOrder(tester);
      expect(
        find.byKey(const ValueKey('order_uncertain_banner')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('check_orders_after_uncertain')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('checkout_locked_stalls_banner')),
        findsNothing,
      );
    },
  );

  testWidgets(
    'Phản hồi GET /api/stalls muộn sau khi sửa giỏ bị bỏ qua và 401 khi kiểm tra sạp xóa phiên về đăng nhập',
    (tester) async {
      final fixture = _MultiStallFixture();
      await _signInAndBuildTwoStallCart(tester, fixture);

      // Giữ chậm lượt kiểm tra sạp khi mở checkout cho giỏ rev cũ.
      final staleGate = Completer<http.Response>();
      fixture.stallsGate = staleGate;

      final openConfirm = find.byKey(const ValueKey('open_api_order_confirm'));
      await tester.tap(openConfirm);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(
        find.byKey(const ValueKey('checkout_stall_check_loading')),
        findsOneWidget,
      );

      // Quay về giỏ và xóa món của Sạp Rau A01 trước khi phản hồi cũ trở về.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(CartPage), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('cart_delete_cart-1')),
        -220,
        scrollable: find.byType(Scrollable).first,
      );
      await tapKey(tester, 'cart_delete_cart-1');
      await tapKey(tester, 'confirm_cart_delete');

      // Phản hồi muộn từ rev cũ báo Sạp Rau A01 bị khóa phải bị bỏ qua hoàn toàn.
      staleGate.complete(
        catalogResponse([
          {
            ...stallJson(
              id: stallOne,
              marketId: marketOne,
              areaId: areaOne,
              status: 'locked',
            ),
            'name': 'Sạp Rau A01',
          },
          {
            ...stallJson(
              id: _stallTwo,
              marketId: marketOne,
              areaId: areaOne,
              status: 'approved',
            ),
            'name': 'Sạp Thịt B01',
          },
        ]),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('cart_locked_stalls_banner')),
        findsNothing,
      );

      // 401 khi kiểm tra trạng thái sạp lúc vào checkout -> kết thúc phiên sạch về LoginPage và xóa token.
      fixture.failStalls401 = true;
      await tapKey(tester, 'open_api_order_confirm');
      expect(find.byType(LoginPage), findsOneWidget);
      expect(find.byType(RenderOrderConfirmPage), findsNothing);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('dichoho.auth.token'), isNull);
    },
  );

  testWidgets(
    'Cảnh báo sạp bị khóa trên màn xác nhận và giỏ hàng ổn định ở 320x568 chữ 145%',
    (tester) async {
      setSmallScreen(tester);
      tester.platformDispatcher.textScaleFactorTestValue = 1.45;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      final fixture = _MultiStallFixture();
      await _signInAndBuildTwoStallCart(tester, fixture);
      fixture.stallOneStatus = 'locked';
      await _openConfirmFromCart(tester);

      expect(
        find.byKey(const ValueKey('checkout_locked_stalls_banner')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('cart_locked_stalls_banner')),
        -240,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.byKey(const ValueKey('cart_locked_stalls_banner')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
