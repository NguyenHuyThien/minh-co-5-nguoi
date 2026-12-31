import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dichoho/main_render_ui.dart';
import 'package:dichoho/screens/cart_page.dart';
import 'package:dichoho/screens/customer_order_detail_page.dart';
import 'package:dichoho/screens/customer_order_list_page.dart';
import 'package:dichoho/screens/render_order_confirm_page.dart';
import 'package:dichoho/services/render_ui_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_test_support.dart';
import 'catalog_test_support.dart';
import 'order_read_test_support.dart';
import 'session_catalog_test_support.dart';

const _createdOrderId = orderTwo;
const _existingOrderId = orderOne;

Map<String, dynamic> _createdOrderDetailJson({
  String id = _createdOrderId,
  String customerId = 'user-1',
  String marketId = marketOne,
  String deliveryAddress = '42 Lê Lợi, Quận 1',
  String? deliveryNote = 'Gọi trước khi giao',
  String subtotal = '44000.00',
  String deliveryFee = '0.00',
  String totalAmount = '44000.00',
  String unitPrice = '22000.00',
  int quantity = 2,
  String lineTotal = '44000.00',
}) => {
  'data': {
    ...orderSummaryJson(
      id: id,
      marketId: marketId,
      customerId: customerId,
      marketName: 'Chợ Bến Thành',
      deliveryAddress: deliveryAddress,
      deliveryNote: deliveryNote,
      subtotal: subtotal,
      deliveryFee: deliveryFee,
      totalAmount: totalAmount,
      status: 'pending',
      paymentStatus: 'pending',
      includeItemCount: false,
    ),
    'items': [
      {
        ...orderItemJson(
          orderId: id,
          marketId: marketId,
          productName: 'Cải ngọt hữu cơ',
          unitPrice: unitPrice,
          quantity: quantity,
          lineTotal: lineTotal,
          note: 'Chọn non',
        ),
        'stall_name': 'Sạp Rau A01',
      },
    ],
    'status_history': [
      orderHistoryJson(
        orderId: id,
        oldStatus: null,
        newStatus: 'pending',
        note: 'Đơn hàng được tạo',
      ),
    ],
  },
};

http.Response _baseCatalog(http.Request request) {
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
      {...stallJson(id: stallOne, marketId: marketOne), 'name': 'Sạp Rau A01'},
    ]);
  }
  if (path == '/api/products/$productOne') {
    return catalogResponse({
      ...productJson(
        id: productOne,
        marketId: marketOne,
        stallId: stallOne,
        name: 'Cải ngọt hữu cơ',
        price: '22000.00',
        stock: 15,
      ),
      'stall_name': 'Sạp Rau A01',
    });
  }
  if (path == '/api/products') {
    return productPageResponse([
      {
        ...productJson(
          id: productOne,
          marketId: marketOne,
          stallId: stallOne,
          name: 'Cải ngọt hữu cơ',
          price: '22000.00',
          stock: 15,
        ),
        'stall_name': 'Sạp Rau A01',
      },
    ]);
  }
  return jsonResponse({'error': 'Unexpected path $path'}, 404);
}

Future<void> _openConfirmScreen(
  WidgetTester tester,
  FutureOr<http.Response> Function(http.Request) handler, {
  bool allowOrderCreation = true,
  int quantity = 1,
  String note = '',
}) async {
  await tester.pumpWidget(
    buildRenderUi(
      allowOrderCreation: allowOrderCreation,
      now: () => DateTime.utc(2026, 12, 26, 0, 20),
      clientFactory: () => MockClient((r) async => handler(r)),
    ),
  );
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.byKey(const ValueKey('login_email')));
  await tester.enterText(
    find.byKey(const ValueKey('login_email')),
    userJson()['email'] as String,
  );
  await tester.ensureVisible(find.byKey(const ValueKey('login_password')));
  await tester.enterText(
    find.byKey(const ValueKey('login_password')),
    'test-only-value',
  );
  await tester.pumpAndSettle();
  await tapKey(tester, 'login_submit');

  await tapKey(tester, 'api_choose_market');
  final marketCard = find.byKey(const ValueKey('market_$marketOne'));
  if (marketCard.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      marketCard,
      200,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await tapKey(tester, 'market_$marketOne');
  await tapKey(tester, 'render_tab_categories');
  final areaCard = find.byKey(const ValueKey('area_$areaOne'));
  if (areaCard.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      areaCard,
      200,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await tapKey(tester, 'area_$areaOne');
  final stallCard = find.byKey(const ValueKey('stall_$stallOne'));
  if (stallCard.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      stallCard,
      200,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await tapKey(tester, 'stall_$stallOne');
  final prodList = find.byKey(const ValueKey('product_list'));
  await tester.scrollUntilVisible(
    find.byKey(const ValueKey('product_$productOne')),
    200,
    scrollable: find
        .descendant(of: prodList, matching: find.byType(Scrollable))
        .first,
  );
  await tapKey(tester, 'product_$productOne');

  for (var i = 1; i < quantity; i++) {
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('product_quantity_increase')),
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await tapKey(tester, 'product_quantity_increase');
  }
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
  await tapKey(tester, 'open_cart');
  expect(find.byType(CartPage), findsOneWidget);

  await tapKey(tester, 'open_api_order_confirm');
  expect(find.byType(RenderOrderConfirmPage), findsOneWidget);
}

Future<void> _fillAndSubmit(
  WidgetTester tester, {
  String address = '42 Lê Lợi, Quận 1',
  String note = '',
  bool settle = true,
}) async {
  final addrField = find.byKey(const ValueKey('order_delivery_address'));
  await tester.ensureVisible(addrField);
  await tester.pumpAndSettle();
  await tester.enterText(addrField, address);
  await tester.pumpAndSettle();
  if (note.isNotEmpty) {
    final noteField = find.byKey(const ValueKey('order_delivery_note'));
    await tester.ensureVisible(noteField);
    await tester.pumpAndSettle();
    await tester.enterText(noteField, note);
    await tester.pumpAndSettle();
  }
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
  final submitBtn = find.byKey(const ValueKey('submit_api_order'));
  await tester.ensureVisible(submitBtn);
  await tester.pumpAndSettle();
  await tester.tap(submitBtn);
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('Cờ build gửi đơn Render UI mặc định tắt', () {
    expect(renderUiOrderCreationBuildFlag, isFalse);
  });

  test(
    'RenderUiHttpClient chỉ mở POST /api/orders khi bật cờ, đòi Bearer và chặn gửi chồng',
    () async {
      final tokens = RenderRamTokenStore();
      await tokens.write(fixtureToken);
      final headers = {'Authorization': 'Bearer $fixtureToken'};

      final locked = RenderUiHttpClient(
        inner: MockClient((_) async => jsonResponse({}, 201)),
        tokens: tokens,
      );
      addTearDown(locked.close);
      await expectLater(
        locked.post(renderUiOrigin.resolve('/api/orders'), headers: headers),
        throwsStateError,
      );

      final pending = Completer<http.Response>();
      var postCount = 0;
      final open = RenderUiHttpClient(
        inner: MockClient((r) async {
          postCount++;
          expect(r.followRedirects, isFalse);
          return pending.future;
        }),
        tokens: tokens,
        allowOrderCreation: true,
      );
      addTearDown(open.close);

      await expectLater(
        open.post(renderUiOrigin.resolve('/api/orders')),
        throwsStateError,
      );
      await expectLater(
        open.post(
          renderUiOrigin.resolve('/api/orders?retry=1'),
          headers: headers,
        ),
        throwsStateError,
      );
      await expectLater(
        open.delete(renderUiOrigin.resolve('/api/orders'), headers: headers),
        throwsStateError,
      );

      final first = open.post(
        renderUiOrigin.resolve('/api/orders'),
        headers: headers,
      );
      await Future<void>.delayed(Duration.zero);
      await expectLater(
        open.post(renderUiOrigin.resolve('/api/orders'), headers: headers),
        throwsStateError,
      );
      pending.complete(jsonResponse({}, 201));
      await first;
      expect(postCount, 1);
    },
  );

  testWidgets(
    'Mặc định Render UI giữ khóa gửi đơn chờ chốt quy tắc phí, vẫn mở xem xác nhận',
    (tester) async {
      var orderPosts = 0;
      await _openConfirmScreen(tester, (r) {
        if (r.method == 'POST' && r.url.path == '/api/orders') orderPosts++;
        return _baseCatalog(r);
      }, allowOrderCreation: false);

      expect(
        find.byKey(const ValueKey('order_submit_pending_decision')),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('confirm_estimated_delivery_fee')),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      final submitBtn = find.byKey(const ValueKey('submit_api_order'));
      expect(find.text('Phí giao hàng dự kiến: 15.000 ₫'), findsOneWidget);
      expect(find.text('Tổng dự kiến: 37.000 ₫'), findsOneWidget);
      expect(tester.widget<FilledButton>(submitBtn).onPressed, isNull);
      expect(orderPosts, 0);
    },
  );

  testWidgets(
    'Đặt đơn 201 hợp lệ: đúng payload chuẩn backend, xóa giỏ, đối chiếu đúng ID trong Đơn hàng của tôi và mở chi tiết',
    (tester) async {
      Map<String, dynamic>? sentBody;
      var postCount = 0;
      final detailCalls = <String>[];

      await _openConfirmScreen(
        tester,
        (r) {
          if (r.method == 'POST' && r.url.path == '/api/orders') {
            postCount++;
            expect(r.headers['Authorization'], 'Bearer $fixtureToken');
            expect(r.followRedirects, isFalse);
            sentBody =
                jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
            return jsonResponse(_createdOrderDetailJson(), 201);
          }
          if (r.method == 'GET' && r.url.path == '/api/orders/mine') {
            return orderPageResponse([
              orderSummaryJson(
                id: _createdOrderId,
                marketId: marketOne,
                marketName: 'Chợ Bến Thành',
                deliveryAddress: '42 Lê Lợi, Quận 1',
                subtotal: '44000.00',
                deliveryFee: '0.00',
                totalAmount: '44000.00',
                status: 'pending',
                paymentStatus: 'pending',
                itemCount: 1,
              ),
              orderSummaryJson(
                id: _existingOrderId,
                marketId: marketOne,
                marketName: 'Chợ Bến Thành',
                deliveryAddress: '10 Nguyễn Huệ',
                subtotal: '18000.00',
                deliveryFee: '0.00',
                totalAmount: '18000.00',
                status: 'confirmed',
                paymentStatus: 'pending',
                itemCount: 1,
              ),
            ]);
          }
          if (r.method == 'GET' &&
              r.url.path == '/api/orders/mine/$_createdOrderId') {
            detailCalls.add(r.url.path);
            return jsonResponse(_createdOrderDetailJson());
          }
          return _baseCatalog(r);
        },
        quantity: 2,
        note: 'Chọn non',
      );

      // Bỏ trống địa chỉ bị chặn ngay ở form; kiểm tra phí giao hàng dự kiến 15.000 ₫ và tổng dự kiến 59.000 ₫.
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('confirm_estimated_delivery_fee')),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Phí giao hàng dự kiến: 15.000 ₫'), findsOneWidget);
      expect(find.text('Tổng dự kiến: 59.000 ₫'), findsOneWidget);
      await tapKey(tester, 'submit_api_order');
      expect(find.text('Vui lòng nhập địa chỉ giao hàng.'), findsOneWidget);
      expect(postCount, 0);

      await _fillAndSubmit(
        tester,
        address: '  42 Lê Lợi, Quận 1  ',
        note: '  Gọi trước khi giao  ',
      );

      expect(postCount, 1);
      expect(sentBody, isNotNull);
      expect(sentBody!.keys.toSet(), {
        'marketId',
        'deliveryAddress',
        'deliveryNote',
        'deliverySlot',
        'items',
      });
      expect(sentBody!['marketId'], marketOne);
      expect(sentBody!['deliveryAddress'], '42 Lê Lợi, Quận 1');
      expect(sentBody!['deliveryNote'], 'Gọi trước khi giao');
      expect(sentBody!['deliverySlot'], '2026-12-26T03:00:00.000Z');
      expect(sentBody!['items'], [
        {'productId': productOne, 'quantity': 2, 'note': 'Chọn non'},
      ]);

      // Đã chuyển sang Đơn hàng của tôi và đối chiếu đúng ID vừa tạo.
      expect(find.byType(CustomerOrderListPage), findsOneWidget);
      expect(
        find.byKey(const ValueKey('highlighted_order_found_banner')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('highlighted_order_badge_$_createdOrderId')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('highlighted_order_badge_$_existingOrderId')),
        findsNothing,
      );

      // Mở chi tiết đúng đơn vừa đặt theo ID trả về.
      await tapKey(tester, 'open_highlighted_order_detail');
      expect(find.byType(CustomerOrderDetailPage), findsOneWidget);
      expect(detailCalls, ['/api/orders/mine/$_createdOrderId']);
      expect(find.textContaining('42 Lê Lợi, Quận 1'), findsWidgets);

      // Back từ chi tiết -> danh sách -> Tài khoản khách hàng (không quay lại form đã gửi) và giỏ đã trống.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(CustomerOrderListPage), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('api_selected_market')), findsOneWidget);
      expect(find.byType(RenderOrderConfirmPage), findsNothing);
      await tapKey(tester, 'open_cart');
      expect(find.text('Giỏ hàng đang trống.'), findsOneWidget);
      expect(find.text('Tạm tính tiền hàng: 0 ₫'), findsOneWidget);
    },
  );

  testWidgets(
    'Sau tạo hiển thị đúng khoản tiền máy chủ trả về khác số dự kiến và mở đúng ID trong Đơn hàng của tôi',
    (tester) async {
      final detailCalls = <String>[];
      await _openConfirmScreen(
        tester,
        (r) {
          if (r.method == 'POST' && r.url.path == '/api/orders') {
            return jsonResponse(
              _createdOrderDetailJson(
                id: _createdOrderId,
                subtotal: '47000.00',
                deliveryFee: '15000.00',
                totalAmount: '62000.00',
                unitPrice: '23500.00',
                quantity: 2,
                lineTotal: '47000.00',
              ),
              201,
            );
          }
          if (r.method == 'GET' && r.url.path == '/api/orders/mine') {
            return orderPageResponse([
              orderSummaryJson(
                id: _createdOrderId,
                marketId: marketOne,
                marketName: 'Chợ Bến Thành',
                deliveryAddress: '42 Lê Lợi, Quận 1',
                subtotal: '47000.00',
                deliveryFee: '15000.00',
                totalAmount: '62000.00',
                status: 'pending',
                paymentStatus: 'pending',
                itemCount: 1,
              ),
              orderSummaryJson(
                id: _existingOrderId,
                marketId: marketOne,
                marketName: 'Chợ Bến Thành',
                subtotal: '18000.00',
                deliveryFee: '0.00',
                totalAmount: '18000.00',
                itemCount: 1,
              ),
            ]);
          }
          if (r.method == 'GET' &&
              r.url.path == '/api/orders/mine/$_createdOrderId') {
            detailCalls.add(r.url.path);
            return jsonResponse(
              _createdOrderDetailJson(
                id: _createdOrderId,
                subtotal: '47000.00',
                deliveryFee: '15000.00',
                totalAmount: '62000.00',
                unitPrice: '23500.00',
                quantity: 2,
                lineTotal: '47000.00',
              ),
            );
          }
          return _baseCatalog(r);
        },
        quantity: 2,
        note: 'Chọn non',
      );

      // Trước khi đặt: hiển thị dự kiến theo giỏ (44.000 ₫ + phí dự kiến 15.000 ₫ = 59.000 ₫).
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('confirm_estimated_delivery_fee')),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Phí giao hàng dự kiến: 15.000 ₫'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('confirm_estimated_total')),
        findsOneWidget,
      );
      expect(find.text('Tổng dự kiến: 59.000 ₫'), findsOneWidget);

      await _fillAndSubmit(tester);

      // Sau khi tạo: dùng đúng khoản tiền máy chủ trả (47.000 ₫ + 15.000 ₫ = 62.000 ₫), không dùng số dự kiến 59.000 ₫.
      expect(find.byType(CustomerOrderListPage), findsOneWidget);
      expect(
        find.byKey(const ValueKey('highlighted_order_found_banner')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('highlighted_order_server_amounts')),
        findsOneWidget,
      );
      expect(find.textContaining('47.000 ₫'), findsWidgets);
      expect(find.textContaining('15.000 ₫'), findsWidgets);
      expect(find.textContaining('62.000 ₫'), findsWidgets);
      expect(find.textContaining('59.000 ₫'), findsNothing);
      expect(find.textContaining('44.000 ₫'), findsNothing);

      // Mở đúng thẻ đơn theo ID trả về để kiểm tra chi tiết tiền server trả.
      await tapKey(tester, 'customer_order_$_createdOrderId');
      expect(find.byType(CustomerOrderDetailPage), findsOneWidget);
      expect(detailCalls, ['/api/orders/mine/$_createdOrderId']);
      final detailScroll = find
          .descendant(
            of: find.byKey(const ValueKey('customer_order_detail_list')),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.textContaining('62.000 ₫'),
        220,
        scrollable: detailScroll,
      );
      expect(find.textContaining('47.000 ₫'), findsWidgets);
      expect(find.textContaining('15.000 ₫'), findsWidgets);
      expect(find.textContaining('62.000 ₫'), findsWidgets);
      await tester.scrollUntilVisible(
        find.textContaining('23.500 ₫'),
        -220,
        scrollable: detailScroll,
      );
      expect(find.textContaining('23.500 ₫'), findsWidgets);
      expect(find.textContaining('44.000 ₫'), findsNothing);
    },
  );

  testWidgets(
    'Khi đơn mới chưa có ở trang đầu /mine: hiện cảnh báo đối chiếu và mở chi tiết trực tiếp theo ID',
    (tester) async {
      final detailCalls = <String>[];
      await _openConfirmScreen(tester, (r) {
        if (r.method == 'POST' && r.url.path == '/api/orders') {
          return jsonResponse(_createdOrderDetailJson(), 201);
        }
        if (r.method == 'GET' && r.url.path == '/api/orders/mine') {
          return orderPageResponse([]);
        }
        if (r.method == 'GET' &&
            r.url.path == '/api/orders/mine/$_createdOrderId') {
          detailCalls.add(r.url.path);
          return jsonResponse(_createdOrderDetailJson());
        }
        return _baseCatalog(r);
      });

      await _fillAndSubmit(tester);
      expect(find.byType(CustomerOrderListPage), findsOneWidget);
      expect(
        find.byKey(const ValueKey('highlighted_order_missing_banner')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('customer_order_$_createdOrderId')),
        findsNothing,
      );
      await tapKey(tester, 'open_highlighted_order_detail');
      expect(find.byType(CustomerOrderDetailPage), findsOneWidget);
      expect(detailCalls, ['/api/orders/mine/$_createdOrderId']);
    },
  );

  for (final status in [409, 400, 403, 404]) {
    testWidgets(
      'Lỗi $status giữ nguyên giỏ, không lộ lỗi thô, khóa gửi lặp và chỉ mở GET Đơn hàng của tôi cho đến khi sửa giỏ',
      (tester) async {
        var postCalls = 0;
        var mineCalls = 0;
        var shouldSucceed = false;

        await _openConfirmScreen(tester, (r) {
          if (r.method == 'POST' && r.url.path == '/api/orders') {
            postCalls++;
            if (shouldSucceed) {
              return jsonResponse(_createdOrderDetailJson(), 201);
            }
            return jsonResponse({'error': 'RAW_INTERNAL_$status'}, status);
          }
          if (r.method == 'GET' && r.url.path == '/api/orders/mine') {
            mineCalls++;
            return orderPageResponse(
              shouldSucceed
                  ? [orderSummaryJson(id: _createdOrderId, marketId: marketOne)]
                  : [],
            );
          }
          return _baseCatalog(r);
        });

        await _fillAndSubmit(tester);
        expect(postCalls, 1);
        expect(find.byType(RenderOrderConfirmPage), findsOneWidget);
        expect(
          find.byKey(const ValueKey('order_submit_error')),
          findsOneWidget,
        );
        expect(find.textContaining('RAW_INTERNAL_'), findsNothing);
        expect(find.text('Tạm tính tiền hàng: 22.000 ₫'), findsOneWidget);

        // Nút gửi bị khóa ngay sau lỗi (chặn gửi lặp ngay cả khi lỗi 4xx).
        final submitBtn = find.byKey(const ValueKey('submit_api_order'));
        await tester.ensureVisible(submitBtn);
        await tester.pumpAndSettle();
        expect(tester.widget<FilledButton>(submitBtn).onPressed, isNull);

        // Vẫn mở tra cứu GET Đơn hàng của tôi trực tiếp.
        final checkOrders = find.byKey(
          const ValueKey('check_orders_after_error'),
        );
        await tester.ensureVisible(checkOrders);
        await tester.pumpAndSettle();
        await tapKey(tester, 'check_orders_after_error');
        expect(find.byType(CustomerOrderListPage), findsOneWidget);
        expect(mineCalls, 1);

        // Back -> mở lại xác nhận khi chưa sửa giỏ vẫn khóa gửi lặp.
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(CartPage), findsOneWidget);
        expect(find.text('Tạm tính tiền hàng: 22.000 ₫'), findsOneWidget);

        await tapKey(tester, 'open_api_order_confirm');
        expect(
          find.byKey(const ValueKey('order_submit_error')),
          findsOneWidget,
        );
        expect(tester.widget<FilledButton>(submitBtn).onPressed, isNull);

        // Chỉ sau khi người dùng sửa giỏ (tăng số lượng) mới mở khóa cho ảnh chụp giỏ mới.
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('cart_increase_cart-1')),
          -220,
          scrollable: find.byType(Scrollable).first,
        );
        await tapKey(tester, 'cart_increase_cart-1');
        await tapKey(tester, 'open_api_order_confirm');
        expect(find.byKey(const ValueKey('order_submit_error')), findsNothing);

        shouldSucceed = true;
        await _fillAndSubmit(tester);
        expect(postCalls, 2);
        expect(find.byType(CustomerOrderListPage), findsOneWidget);
      },
    );
  }

  testWidgets('401 khi POST /api/orders đưa về đăng nhập và dọn phiên', (
    tester,
  ) async {
    await _openConfirmScreen(tester, (r) {
      if (r.method == 'POST' && r.url.path == '/api/orders') {
        return jsonResponse({'error': 'Unauthorized'}, 401);
      }
      return _baseCatalog(r);
    });

    await _fillAndSubmit(tester);
    expect(find.byKey(const ValueKey('login_submit')), findsOneWidget);
    expect(find.byType(RenderOrderConfirmPage), findsNothing);
  });

  testWidgets('Chống bấm gửi trùng và chặn Back trong lúc đang gửi đơn', (
    tester,
  ) async {
    final pending = Completer<http.Response>();
    var postCalls = 0;

    await _openConfirmScreen(tester, (r) {
      if (r.method == 'POST' && r.url.path == '/api/orders') {
        postCalls++;
        return pending.future;
      }
      if (r.method == 'GET' && r.url.path == '/api/orders/mine') {
        return orderPageResponse([
          orderSummaryJson(id: _createdOrderId, marketId: marketOne),
        ]);
      }
      return _baseCatalog(r);
    });

    await _fillAndSubmit(tester, settle: false);
    expect(postCalls, 1);
    expect(find.text('Đang gửi đơn hàng…'), findsOneWidget);
    final submitBtn = find.byKey(const ValueKey('submit_api_order'));
    expect(tester.widget<FilledButton>(submitBtn).onPressed, isNull);

    // Thử bấm Back khi đang gửi -> bị chặn.
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byType(RenderOrderConfirmPage), findsOneWidget);
    expect(postCalls, 1);

    pending.complete(jsonResponse(_createdOrderDetailJson(), 201));
    await tester.pumpAndSettle();
    expect(find.byType(CustomerOrderListPage), findsOneWidget);
    expect(postCalls, 1);
  });

  for (final scenario in <String, FutureOr<http.Response> Function()>{
    '500 sau commit': () => jsonResponse({'error': 'Internal'}, 500),
    'mất mạng SocketException': () => throw const SocketException('offline'),
    'quá thời gian TimeoutException': () =>
        throw TimeoutException('request timeout'),
    '201 sai chủ/schema': () =>
        jsonResponse(_createdOrderDetailJson(customerId: 'other-user'), 201),
  }.entries) {
    testWidgets(
      'Kết quả chưa rõ (${scenario.key}): giữ giỏ, khóa gửi lại kể cả sau Back/mở lại, mở khóa khi sửa giỏ',
      (tester) async {
        var postCalls = 0;
        var mineCalls = 0;
        var shouldSucceed = false;

        await _openConfirmScreen(tester, (r) {
          if (r.method == 'POST' && r.url.path == '/api/orders') {
            postCalls++;
            if (shouldSucceed) {
              return jsonResponse(_createdOrderDetailJson(), 201);
            }
            return scenario.value();
          }
          if (r.method == 'GET' && r.url.path == '/api/orders/mine') {
            mineCalls++;
            return orderPageResponse(
              shouldSucceed
                  ? [orderSummaryJson(id: _createdOrderId, marketId: marketOne)]
                  : [],
            );
          }
          return _baseCatalog(r);
        });

        await _fillAndSubmit(tester);
        expect(postCalls, 1);
        expect(
          find.byKey(const ValueKey('order_uncertain_banner')),
          findsOneWidget,
        );
        final submitBtn = find.byKey(const ValueKey('submit_api_order'));
        expect(tester.widget<FilledButton>(submitBtn).onPressed, isNull);

        // Có thể mở Đơn hàng của tôi từ cảnh báo kết quả chưa rõ.
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('check_orders_after_uncertain')),
          -220,
          scrollable: find.byType(Scrollable).first,
        );
        await tapKey(tester, 'check_orders_after_uncertain');
        expect(find.byType(CustomerOrderListPage), findsOneWidget);
        expect(mineCalls, 1);

        // Quay lại xác nhận -> quay lại giỏ -> giỏ vẫn nguyên 1 món!
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(CartPage), findsOneWidget);
        expect(find.text('Cải ngọt hữu cơ'), findsOneWidget);
        expect(find.text('Tạm tính tiền hàng: 22.000 ₫'), findsOneWidget);

        // Mở lại màn xác nhận mà CHƯA sửa giỏ -> nút gửi vẫn bị khóa chống gửi trùng!
        await tapKey(tester, 'open_api_order_confirm');
        expect(
          find.byKey(const ValueKey('order_uncertain_banner')),
          findsOneWidget,
        );
        expect(tester.widget<FilledButton>(submitBtn).onPressed, isNull);

        // Back ra giỏ, thay đổi số lượng (đổi cart.revision) -> mở lại xác nhận cho phép gửi mới.
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('cart_increase_cart-1')),
          -220,
          scrollable: find.byType(Scrollable).first,
        );
        await tapKey(tester, 'cart_increase_cart-1');
        await tapKey(tester, 'open_api_order_confirm');
        expect(
          find.byKey(const ValueKey('order_uncertain_banner')),
          findsNothing,
        );

        shouldSucceed = true;
        await _fillAndSubmit(tester);
        expect(postCalls, 2);
        expect(find.byType(CustomerOrderListPage), findsOneWidget);
      },
    );
  }

  testWidgets('Xác nhận đặt đơn ổn định trên màn hẹp 320x568 chữ 145%', (
    tester,
  ) async {
    setSmallScreen(tester);
    tester.platformDispatcher.textScaleFactorTestValue = 1.45;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await _openConfirmScreen(tester, (r) {
      if (r.method == 'POST' && r.url.path == '/api/orders') {
        return jsonResponse(_createdOrderDetailJson(), 201);
      }
      if (r.method == 'GET' && r.url.path == '/api/orders/mine') {
        return orderPageResponse([
          orderSummaryJson(id: _createdOrderId, marketId: marketOne),
        ]);
      }
      return _baseCatalog(r);
    });

    final addrField = find.byKey(const ValueKey('order_delivery_address'));
    await tester.scrollUntilVisible(
      addrField,
      180,
      scrollable: find.byType(Scrollable).first,
    );
    tester.view.viewInsets = const FakeViewPadding(bottom: 220);
    await tester.pumpAndSettle();
    await tester.enterText(addrField, '42 Lê Lợi');
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();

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

    await tapKey(tester, 'submit_api_order');
    expect(find.byType(CustomerOrderListPage), findsOneWidget);
    expect(
      find.byKey(const ValueKey('highlighted_order_found_banner')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Phí dự kiến 15.000 ₫ hiển thị cả khi mở bàn phím hẹp, và đơn đã tạo vẫn giữ nguyên phí 0 ₫ do server trả',
    (tester) async {
      setSmallScreen(tester);
      await _openConfirmScreen(tester, (r) {
        if (r.method == 'POST' && r.url.path == '/api/orders') {
          return jsonResponse(
            _createdOrderDetailJson(
              id: _createdOrderId,
              subtotal: '44000.00',
              deliveryFee: '0.00',
              totalAmount: '44000.00',
            ),
            201,
          );
        }
        if (r.method == 'GET' && r.url.path == '/api/orders/mine') {
          return orderPageResponse([
            orderSummaryJson(
              id: _createdOrderId,
              marketId: marketOne,
              marketName: 'Chợ Bến Thành',
              deliveryAddress: '42 Lê Lợi',
              subtotal: '44000.00',
              deliveryFee: '0.00',
              totalAmount: '44000.00',
              status: 'pending',
              paymentStatus: 'pending',
              itemCount: 1,
            ),
          ]);
        }
        if (r.method == 'GET' &&
            r.url.path == '/api/orders/mine/$_createdOrderId') {
          return jsonResponse(
            _createdOrderDetailJson(
              id: _createdOrderId,
              subtotal: '44000.00',
              deliveryFee: '0.00',
              totalAmount: '44000.00',
            ),
          );
        }
        return _baseCatalog(r);
      }, quantity: 2);

      // Mở bàn phím khiến tightKeyboard == true -> hiển thị khối Tổng dự kiến nội tuyến (44.000 + 15.000 = 59.000 ₫).
      tester.view.viewInsets = const FakeViewPadding(bottom: 390);
      await tester.pumpAndSettle();
      final scroll = find
          .descendant(
            of: find.byKey(const ValueKey('render_order_confirm_scroll')),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('confirm_estimated_total')),
        180,
        scrollable: scroll,
      );
      expect(find.text('Phí giao hàng dự kiến: 15.000 ₫'), findsOneWidget);
      expect(find.text('Tổng dự kiến: 59.000 ₫'), findsOneWidget);
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();

      await _fillAndSubmit(tester, address: '42 Lê Lợi');

      // Đơn đã tạo từ server trả phí 0 ₫ và tổng 44.000 ₫: hiển thị đúng theo server, tuyệt đối không ghi đè thành 15.000 ₫ / 59.000 ₫.
      expect(find.byType(CustomerOrderListPage), findsOneWidget);
      expect(find.textContaining('Phí giao: 0 ₫'), findsOneWidget);
      expect(find.textContaining('44.000 ₫'), findsWidgets);
      expect(find.textContaining('59.000 ₫'), findsNothing);
      expect(find.textContaining('15.000 ₫'), findsNothing);

      await tapKey(tester, 'open_highlighted_order_detail');
      expect(find.byType(CustomerOrderDetailPage), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('customer_order_money_card')),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('0 ₫'), findsOneWidget);
      expect(find.text('44.000 ₫'), findsWidgets);
      expect(find.text('59.000 ₫'), findsNothing);
      expect(find.text('15.000 ₫'), findsNothing);
    },
  );
}
