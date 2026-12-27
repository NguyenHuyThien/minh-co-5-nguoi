import 'dart:async';

import 'package:dichoho/main_render_ui.dart';
import 'package:dichoho/screens/api_session_page.dart';
import 'package:dichoho/screens/cart_page.dart';
import 'package:dichoho/screens/customer_order_detail_page.dart';
import 'package:dichoho/screens/customer_order_list_page.dart';
import 'package:dichoho/screens/market_selection_page.dart';
import 'package:dichoho/screens/render_order_confirm_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
const _existingOrderId = orderOne;
const _slotMorningIso = '2026-12-26T01:00:00.000Z';

Map<String, dynamic> _createdDetailJson() => {
  'data': {
    ...orderSummaryJson(
      id: _createdOrderId,
      marketId: marketOne,
      customerId: 'user-1',
      marketName: 'Chợ Bến Thành',
      deliveryAddress: '42 Lê Lợi, Quận 1',
      deliveryNote: 'Giao cổng Bắc',
      deliverySlot: _slotMorningIso,
      subtotal: '28000.00',
      deliveryFee: '0.00',
      totalAmount: '28000.00',
      status: 'pending',
      paymentStatus: 'pending',
      includeItemCount: false,
    ),
    'items': [
      {
        ...orderItemJson(
          orderId: _createdOrderId,
          marketId: marketOne,
          productName: 'Cà rốt Đà Lạt',
          unitPrice: '28000.00',
          quantity: 1,
          lineTotal: '28000.00',
          note: 'Chọn củ tươi',
        ),
        'stall_name': 'Sạp Rau A01',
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

http.Response _catalogResponse(http.Request request) {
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
      {...marketJson(id: marketTwo), 'name': 'Chợ Tân Định'},
    ]);
  }
  if (path == '/api/markets/$marketOne/areas') {
    return catalogResponse([areaJson(id: areaOne, marketId: marketOne)]);
  }
  if (path == '/api/markets/$marketTwo/areas') {
    return catalogResponse([areaJson(id: areaOne, marketId: marketTwo)]);
  }
  if (path == '/api/stalls') {
    final marketId = request.url.queryParameters['marketId'] ?? marketOne;
    if (marketId == marketOne) {
      return catalogResponse([
        {
          ...stallJson(id: stallOne, marketId: marketOne),
          'name': 'Sạp Rau A01',
        },
        {
          ...stallJson(id: _stallTwo, marketId: marketOne),
          'name': 'Sạp Thịt B01',
        },
      ]);
    }
    return catalogResponse([
      {...stallJson(id: stallOne, marketId: marketTwo), 'name': 'Sạp Tân Định'},
    ]);
  }
  if (path == '/api/products/$productOne') {
    return catalogResponse({
      ...productJson(
        id: productOne,
        marketId: marketOne,
        stallId: stallOne,
        name: 'Cà rốt Đà Lạt',
        price: '28000.00',
        stock: 15,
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
        name: 'Thịt ba rọi',
        price: '120000.00',
        stock: 10,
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
            name: 'Cà rốt Đà Lạt',
            price: '28000.00',
            stock: 15,
          ),
          'stall_name': 'Sạp Rau A01',
        },
      if (stallId == null || stallId == _stallTwo)
        {
          ...productJson(
            id: _productTwo,
            marketId: marketOne,
            stallId: _stallTwo,
            name: 'Thịt ba rọi',
            price: '120000.00',
            stock: 10,
          ),
          'stall_name': 'Sạp Thịt B01',
        },
    ]);
  }
  return jsonResponse({'error': 'Unexpected path $path'}, 404);
}

Future<void> _signInRenderUi(
  WidgetTester tester,
  FutureOr<http.Response> Function(http.Request) respond, {
  bool allowOrderCreation = false,
  DateTime Function()? now,
}) async {
  await tester.pumpWidget(
    buildRenderUi(
      allowOrderCreation: allowOrderCreation,
      now: now ?? () => DateTime.utc(2026, 12, 26, 0, 20),
      clientFactory: () => MockClient((r) async => respond(r)),
    ),
  );
  await tester.pumpAndSettle();
  await _loginForm(tester);
}

Future<void> _loginForm(WidgetTester tester) async {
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
}

Future<void> _chooseMarketAndAddFirstProduct(
  WidgetTester tester, {
  bool addSecondStall = false,
}) async {
  await tapKey(tester, 'api_choose_market');
  expect(find.byType(MarketSelectionPage), findsOneWidget);
  expect(find.byType(NavigationBar), findsNothing);
  await tapKey(tester, 'market_$marketOne');
  expect(find.byType(NavigationBar), findsOneWidget);

  await tapKey(tester, 'render_tab_categories');
  expect(find.byType(NavigationBar), findsOneWidget);
  await tapKey(tester, 'area_$areaOne');
  expect(find.byType(NavigationBar), findsNothing);
  await tapKey(tester, 'stall_$stallOne');
  await tapKey(tester, 'product_$productOne');
  final addBtn = find.byKey(const ValueKey('add_to_cart'));
  await tester.scrollUntilVisible(
    addBtn,
    180,
    scrollable: find.byType(Scrollable).first,
  );
  await tapKey(tester, 'add_to_cart');

  if (addSecondStall) {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tapKey(tester, 'stall_$_stallTwo');
    await tapKey(tester, 'product_$_productTwo');
    final addBtn2 = find.byKey(const ValueKey('add_to_cart'));
    await tester.scrollUntilVisible(
      addBtn2,
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await tapKey(tester, 'add_to_cart');
  }

  for (var i = 0; i < 4; i++) {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }
  expect(find.byKey(const ValueKey('api_selected_market')), findsOneWidget);
  expect(find.byType(NavigationBar), findsOneWidget);
}

int _selectedTab(WidgetTester tester) =>
    tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'NavigationBar Render UI: 4 tab Trang chủ/Danh mục/Đơn hàng/Cá nhân, giỏ qua AppBar, tải đơn lười, giữ trạng thái khi chuyển tab, màn con che thanh dưới và Back về Trang chủ',
    (tester) async {
      var orderListCalls = 0;
      var detailCalls = 0;

      await _signInRenderUi(tester, (r) {
        if (r.url.path == '/api/orders/mine') {
          orderListCalls++;
          return orderPageResponse([
            orderSummaryJson(
              id: _existingOrderId,
              marketName: 'Chợ Bến Thành',
              deliverySlot: _slotMorningIso,
            ),
          ]);
        }
        if (r.url.path == '/api/orders/mine/$_existingOrderId') {
          detailCalls++;
          return jsonResponse({
            'data': {
              ...orderSummaryJson(
                id: _existingOrderId,
                marketName: 'Chợ Bến Thành',
                deliverySlot: _slotMorningIso,
                includeItemCount: false,
              ),
              'items': [orderItemJson(orderId: _existingOrderId)],
              'status_history': [orderHistoryJson(orderId: _existingOrderId)],
            },
          });
        }
        return _catalogResponse(r);
      });

      // Vào Render UI ở tab 0 Trang chủ; chưa gọi GET /api/orders/mine.
      expect(find.byKey(const ValueKey('render_navigation')), findsOneWidget);
      expect(_selectedTab(tester), 0);
      expect(find.text('Trang chủ'), findsOneWidget);
      expect(find.text('Danh mục'), findsOneWidget);
      expect(find.text('Đơn hàng'), findsOneWidget);
      expect(find.text('Cá nhân'), findsOneWidget);
      expect(orderListCalls, 0);

      // Chuyển sang tab Danh mục -> bấm lại không lỗi -> Back quay về Trang chủ.
      await tapKey(tester, 'render_tab_categories');
      expect(_selectedTab(tester), 1);
      await tapKey(tester, 'render_tab_categories');
      expect(_selectedTab(tester), 1);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(_selectedTab(tester), 0);
      expect(find.byKey(const ValueKey('api_selected_market')), findsOneWidget);
      expect(orderListCalls, 0);

      // Mở Giỏ hàng qua nút giỏ trên AppBar -> che NavigationBar -> Back quay đúng Trang chủ.
      await tapKey(tester, 'open_cart');
      expect(find.byType(CartPage), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      expect(find.text('Giỏ hàng đang trống.'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(_selectedTab(tester), 0);
      expect(orderListCalls, 0);

      // Chuyển sang tab Cá nhân -> Back quay về Trang chủ.
      await tapKey(tester, 'render_tab_profile');
      expect(_selectedTab(tester), 3);
      expect(find.byKey(const ValueKey('session_logout')), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(_selectedTab(tester), 0);

      // Chuyển sang tab Đơn hàng lần đầu -> gọi đúng 1 lần GET /api/orders/mine.
      await tapKey(tester, 'render_tab_orders');
      expect(_selectedTab(tester), 2);
      expect(find.byType(CustomerOrderListPage), findsOneWidget);
      expect(orderListCalls, 1);
      expect(find.textContaining('Chợ Bến Thành'), findsWidgets);

      // Bấm lại tab Đơn hàng hiện tại không reset hay gọi lại API.
      await tapKey(tester, 'render_tab_orders');
      expect(_selectedTab(tester), 2);
      expect(orderListCalls, 1);

      // Mở Chi tiết đơn hàng che NavigationBar; Back lần 1 về tab Đơn hàng, Back lần 2 về Trang chủ.
      await tapKey(tester, 'customer_order_$_existingOrderId');
      expect(find.byType(CustomerOrderDetailPage), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      expect(detailCalls, 1);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(_selectedTab(tester), 2);
      expect(find.byType(CustomerOrderListPage), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(_selectedTab(tester), 0);
      expect(find.byKey(const ValueKey('api_selected_market')), findsOneWidget);

      // Quay lại tab Đơn hàng giữ nguyên danh sách đã tải mà không gọi thừa API.
      await tapKey(tester, 'render_tab_orders');
      expect(_selectedTab(tester), 2);
      expect(orderListCalls, 1);
      expect(find.textContaining('Chợ Bến Thành'), findsWidgets);
    },
  );

  testWidgets(
    'Giỏ hàng mở từ AppBar dùng chung giỏ phiên: đồng bộ badge, xóa + Hoàn tác, và đổi chợ ở Trang chủ xóa giỏ ngay',
    (tester) async {
      await _signInRenderUi(tester, _catalogResponse);
      await _chooseMarketAndAddFirstProduct(tester, addSecondStall: true);

      // Badge nút giỏ trên AppBar phản ánh 2 dòng hàng từ 2 sạp cùng chợ.
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('open_cart')),
          matching: find.text('2'),
        ),
        findsOneWidget,
      );

      await tapKey(tester, 'open_cart');
      expect(find.byType(CartPage), findsOneWidget);
      expect(find.text('Chợ Bến Thành'), findsOneWidget);
      expect(find.text('Cà rốt Đà Lạt'), findsOneWidget);
      expect(find.byKey(const ValueKey('cart_total')), findsOneWidget);
      expect(find.text('Tạm tính tiền hàng: 148.000 ₫'), findsOneWidget);

      // Xóa 1 dòng trong Giỏ hàng và Hoàn tác ngay trên cùng giỏ phiên.
      final delFirst = find.byKey(const ValueKey('cart_delete_cart-1'));
      await tester.scrollUntilVisible(
        delFirst,
        -220,
        scrollable: find.byType(Scrollable).first,
      );
      await tapKey(tester, 'cart_delete_cart-1');
      await tapKey(tester, 'confirm_cart_delete');
      expect(find.text('Cà rốt Đà Lạt'), findsNothing);
      await tester.tap(find.text('Hoàn tác'));
      await tester.pumpAndSettle();
      expect(find.text('Cà rốt Đà Lạt'), findsOneWidget);

      // Quay về Trang chủ đổi sang Chợ Tân Định -> Hủy giữ giỏ, Xác nhận xóa giỏ và cập nhật badge.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(_selectedTab(tester), 0);
      await tapKey(tester, 'api_choose_market');
      await tapKey(tester, 'market_$marketTwo');
      expect(find.text('Đổi chợ đang mua?'), findsOneWidget);
      await tester.tap(find.text('Hủy'));
      await tester.pumpAndSettle();
      expect(find.text('Chợ Bến Thành'), findsOneWidget);

      await tapKey(tester, 'api_choose_market');
      await tapKey(tester, 'market_$marketTwo');
      await tapKey(tester, 'confirm_market_change');
      expect(find.text('Chợ Tân Định'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('open_cart')),
          matching: find.text('2'),
        ),
        findsNothing,
      );

      await tapKey(tester, 'open_cart');
      expect(find.text('Chợ Tân Định'), findsOneWidget);
      expect(find.text('Giỏ hàng đang trống.'), findsOneWidget);
      expect(find.text('Tạm tính tiền hàng: 0 ₫'), findsOneWidget);
    },
  );

  testWidgets(
    'Checkout từ Giỏ hàng -> đặt 201 xóa giỏ, chuyển về tab Đơn hàng nạp mới kèm banner khung giờ và Back về Trang chủ',
    (tester) async {
      var postCount = 0;
      var orderListCalls = 0;
      var created = false;

      await _signInRenderUi(
        tester,
        (r) {
          if (r.method == 'POST' && r.url.path == '/api/orders') {
            postCount++;
            created = true;
            return jsonResponse(_createdDetailJson(), 201);
          }
          if (r.method == 'GET' && r.url.path == '/api/orders/mine') {
            orderListCalls++;
            return orderPageResponse([
              if (created)
                orderSummaryJson(
                  id: _createdOrderId,
                  marketId: marketOne,
                  marketName: 'Chợ Bến Thành',
                  deliveryAddress: '42 Lê Lợi, Quận 1',
                  deliverySlot: _slotMorningIso,
                  subtotal: '28000.00',
                  deliveryFee: '0.00',
                  totalAmount: '28000.00',
                  status: 'pending',
                  paymentStatus: 'pending',
                  itemCount: 1,
                ),
              orderSummaryJson(
                id: _existingOrderId,
                marketId: marketOne,
                marketName: 'Chợ Bến Thành',
                deliverySlot: '2026-12-26T03:00:00.000Z',
              ),
            ]);
          }
          if (r.method == 'GET' &&
              r.url.path == '/api/orders/mine/$_createdOrderId') {
            return jsonResponse(_createdDetailJson());
          }
          return _catalogResponse(r);
        },
        allowOrderCreation: true,
        now: () => DateTime.utc(2026, 12, 26, 0, 20),
      );

      // Mở tab Đơn hàng trước khi đặt để kiểm chứng sau khi đặt 201 vẫn reload lấy đơn mới.
      await tapKey(tester, 'render_tab_orders');
      expect(orderListCalls, 1);
      expect(
        find.byKey(const ValueKey('highlighted_order_found_banner')),
        findsNothing,
      );

      // Về tab Trang chủ chọn chợ và thêm món, rồi mở xác nhận đặt đơn từ Giỏ hàng.
      await tapKey(tester, 'render_tab_shopping');
      await _chooseMarketAndAddFirstProduct(tester);
      await tapKey(tester, 'open_cart');
      expect(find.byType(CartPage), findsOneWidget);

      await tapKey(tester, 'open_api_order_confirm');
      expect(find.byType(RenderOrderConfirmPage), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);

      // Back từ màn xác nhận quay đúng về Giỏ hàng, giữ nguyên giỏ.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(CartPage), findsOneWidget);
      expect(find.text('Cà rốt Đà Lạt'), findsOneWidget);

      // Mở lại màn xác nhận, chọn khung 08:00–10:00 và đặt đơn 201.
      await tapKey(tester, 'open_api_order_confirm');
      final addrField = find.byKey(const ValueKey('order_delivery_address'));
      await tester.ensureVisible(addrField);
      await tester.enterText(addrField, '42 Lê Lợi, Quận 1');
      await tester.pumpAndSettle();
      await tapKey(tester, 'open_delivery_slot_picker');
      await tapKey(tester, 'slot_option_2026-12-26T08:00+07:00');
      await tapKey(tester, 'submit_api_order');

      expect(postCount, 1);
      expect(orderListCalls, 2);
      expect(find.byType(RenderOrderConfirmPage), findsNothing);
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(_selectedTab(tester), 2);
      expect(
        find.byKey(const ValueKey('highlighted_order_found_banner')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<Text>(
              find.byKey(const ValueKey('highlighted_order_delivery_slot')),
            )
            .data,
        contains('26/12/2026 · 08:00–10:00 (giờ Việt Nam)'),
      );

      // Mở Chi tiết đơn từ banner, rồi Back -> tab Đơn hàng (còn banner) -> Back -> tab Trang chủ.
      await tapKey(tester, 'open_highlighted_order_detail');
      expect(find.byType(CustomerOrderDetailPage), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(_selectedTab(tester), 2);
      expect(
        find.byKey(const ValueKey('highlighted_order_found_banner')),
        findsOneWidget,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(_selectedTab(tester), 0);
      expect(find.byKey(const ValueKey('api_selected_market')), findsOneWidget);

      // Giỏ hàng đã trống và badge đã tắt.
      await tapKey(tester, 'open_cart');
      expect(find.text('Giỏ hàng đang trống.'), findsOneWidget);
    },
  );

  testWidgets(
    'Lỗi không rõ 500 khi checkout từ Giỏ hàng vẫn giữ form khóa gửi và mở tra cứu Đơn hàng của tôi đúng ngăn xếp',
    (tester) async {
      await _signInRenderUi(
        tester,
        (r) {
          if (r.method == 'POST' && r.url.path == '/api/orders') {
            return jsonResponse({'error': 'Internal Server Error'}, 500);
          }
          if (r.method == 'GET' && r.url.path == '/api/orders/mine') {
            return orderPageResponse([orderSummaryJson(id: _existingOrderId)]);
          }
          return _catalogResponse(r);
        },
        allowOrderCreation: true,
        now: () => DateTime.utc(2026, 12, 26, 0, 20),
      );

      await _chooseMarketAndAddFirstProduct(tester);
      await tapKey(tester, 'open_cart');
      await tapKey(tester, 'open_api_order_confirm');

      final addrField = find.byKey(const ValueKey('order_delivery_address'));
      await tester.ensureVisible(addrField);
      await tester.enterText(addrField, '42 Lê Lợi, Quận 1');
      await tester.pumpAndSettle();
      await tapKey(tester, 'open_delivery_slot_picker');
      await tapKey(tester, 'slot_option_2026-12-26T08:00+07:00');
      await tapKey(tester, 'submit_api_order');

      final banner = find.byKey(const ValueKey('order_uncertain_banner'));
      await tester.scrollUntilVisible(
        banner,
        -220,
        scrollable: find.byType(Scrollable).first,
      );
      expect(banner, findsOneWidget);
      await tapKey(tester, 'check_orders_after_uncertain');
      expect(find.byType(CustomerOrderListPage), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);

      // Back từ màn tra cứu đơn quay đúng lại màn xác nhận vẫn bị khóa gửi lặp.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(RenderOrderConfirmPage), findsOneWidget);
      expect(banner, findsOneWidget);
    },
  );

  testWidgets(
    'Hết phiên 401 ở tab Đơn hàng và đăng xuất ở tab Cá nhân xóa sạch trạng thái tab, giỏ, banner; đăng nhập lại về Trang chủ',
    (tester) async {
      var failOrders401 = false;
      var orderListCalls = 0;

      await _signInRenderUi(tester, (r) {
        if (r.url.path == '/api/orders/mine') {
          orderListCalls++;
          if (failOrders401) return jsonResponse({}, 401);
          return orderPageResponse([orderSummaryJson(id: _existingOrderId)]);
        }
        return _catalogResponse(r);
      });

      await _chooseMarketAndAddFirstProduct(tester);
      await tapKey(tester, 'render_tab_orders');
      expect(_selectedTab(tester), 2);
      expect(orderListCalls, 1);

      // Làm mới tab Đơn hàng gặp 401 -> về Đăng nhập, ẩn NavigationBar và xóa dữ liệu phiên cũ.
      failOrders401 = true;
      await tester
          .widget<RefreshIndicator>(find.byType(RefreshIndicator))
          .onRefresh();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('login_submit')), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);

      // Đăng nhập lại -> bắt đầu sạch ở tab 0 Trang chủ, giỏ trống, chưa gọi lại /api/orders/mine.
      failOrders401 = false;
      orderListCalls = 0;
      await _loginForm(tester);
      expect(_selectedTab(tester), 0);
      expect(orderListCalls, 0);
      await tapKey(tester, 'open_cart');
      expect(find.text('Giỏ hàng đang trống.'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // Đăng xuất từ tab Cá nhân (có hộp thoại xác nhận) -> đăng nhập lại vẫn về tab 0 sạch.
      await tapKey(tester, 'render_tab_profile');
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('session_logout')),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      await tapKey(tester, 'session_logout');
      await tapKey(tester, 'confirm_session_logout');
      expect(find.byKey(const ValueKey('login_submit')), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      await _loginForm(tester);
      expect(_selectedTab(tester), 0);
      expect(orderListCalls, 0);
    },
  );

  testWidgets(
    'NavigationBar Render UI ổn định trên màn hẹp 320x568 chữ 145% và nhánh 15.2 chỉ đọc không bật NavigationBar',
    (tester) async {
      setSmallScreen(tester);
      tester.platformDispatcher.textScaleFactorTestValue = 1.45;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await _signInRenderUi(tester, (r) {
        if (r.url.path == '/api/orders/mine') {
          return orderPageResponse([
            orderSummaryJson(
              id: _existingOrderId,
              marketName: 'Chợ Bến Thành',
              deliverySlot: _slotMorningIso,
            ),
          ]);
        }
        return _catalogResponse(r);
      });

      for (final tab in [
        'render_tab_shopping',
        'render_tab_categories',
        'render_tab_orders',
        'render_tab_profile',
        'render_tab_shopping',
      ]) {
        await tapKey(tester, tab);
        expect(tester.takeException(), isNull);
      }
      await tapKey(tester, 'open_cart');
      expect(tester.takeException(), isNull);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // Nhánh 15.2 chỉ đọc (enableCart: false) không bật NavigationBar.
      final harness = SessionCatalogHarness(
        authHandler: (_) => jsonResponse({'user': userJson()}),
        catalogHandler: _catalogResponse,
      )..tokens.token = fixtureToken;
      final session = harness.createSession();
      addTearDown(session.dispose);
      await session.restoreSession();

      await tester.pumpWidget(
        MaterialApp(
          home: ApiSessionPage(
            session: session,
            catalogClientFactory: harness.createCatalog,
            enableCart: false,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(NavigationBar), findsNothing);
      expect(find.byKey(const ValueKey('api_selected_market')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Android 14–17 predictive back: pop Chi tiết đơn hoặc checkout 201 về tab Đơn hàng vẫn giữ setFrameworkHandlesBack(true) cho Back thứ hai về Đi chợ',
    (tester) async {
      final handlesBack = <bool>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'SystemNavigator.setFrameworkHandlesBack') {
          handlesBack.add(call.arguments as bool);
        }
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(SystemChannels.platform, null);
      });

      var created = false;
      await _signInRenderUi(
        tester,
        (r) {
          if (r.method == 'POST' && r.url.path == '/api/orders') {
            created = true;
            return jsonResponse(_createdDetailJson(), 201);
          }
          if (r.url.path == '/api/orders/mine') {
            return orderPageResponse([
              if (created)
                orderSummaryJson(
                  id: _createdOrderId,
                  marketId: marketOne,
                  marketName: 'Chợ Bến Thành',
                  deliveryAddress: '42 Lê Lợi, Quận 1',
                  deliverySlot: _slotMorningIso,
                  subtotal: '28000.00',
                  deliveryFee: '0.00',
                  totalAmount: '28000.00',
                ),
              orderSummaryJson(
                id: _existingOrderId,
                marketId: marketOne,
                marketName: 'Chợ Bến Thành',
                deliverySlot: _slotMorningIso,
              ),
            ]);
          }
          if (r.url.path == '/api/orders/mine/$_existingOrderId') {
            return jsonResponse({
              'data': {
                ...orderSummaryJson(
                  id: _existingOrderId,
                  marketId: marketOne,
                  marketName: 'Chợ Bến Thành',
                  deliverySlot: _slotMorningIso,
                  includeItemCount: false,
                ),
                'items': [orderItemJson(orderId: _existingOrderId)],
                'status_history': [orderHistoryJson(orderId: _existingOrderId)],
              },
            });
          }
          return _catalogResponse(r);
        },
        allowOrderCreation: true,
        now: () => DateTime.utc(2026, 12, 26, 0, 20),
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      // 1) Tab Đơn hàng -> Chi tiết đơn -> Back #1 về Đơn hàng: KHÔNG được gửi setFrameworkHandlesBack(false).
      await tapKey(tester, 'render_tab_orders');
      expect(_selectedTab(tester), 2);
      expect(handlesBack.isNotEmpty && handlesBack.last, isTrue);

      await tapKey(tester, 'customer_order_$_existingOrderId');
      expect(find.byType(CustomerOrderDetailPage), findsOneWidget);
      expect(handlesBack.last, isTrue);

      handlesBack.clear();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(CustomerOrderDetailPage), findsNothing);
      expect(_selectedTab(tester), 2);
      // Nested Navigator không được ghi đè handlesBack thành false khi vẫn ở tab Đơn hàng.
      expect(handlesBack.contains(false), isFalse);

      // Back #2 đi vào Flutter chuyển từ Đơn hàng về Đi chợ, sau đó mới nhả handlesBack=false.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(_selectedTab(tester), 0);
      expect(find.byKey(const ValueKey('api_selected_market')), findsOneWidget);
      expect(handlesBack.isNotEmpty && handlesBack.last == false, isTrue);

      // 2) Đặt đơn 201 từ Giỏ hàng (popUntil về tab Đơn hàng) cũng giữ handlesBack=true cho Back về Trang chủ.
      await _chooseMarketAndAddFirstProduct(tester);
      await tapKey(tester, 'open_cart');
      expect(handlesBack.last, isTrue);
      await tapKey(tester, 'open_api_order_confirm');
      final addrField = find.byKey(const ValueKey('order_delivery_address'));
      await tester.ensureVisible(addrField);
      await tester.enterText(addrField, '42 Lê Lợi, Quận 1');
      await tester.pumpAndSettle();
      await tapKey(tester, 'open_delivery_slot_picker');
      await tapKey(tester, 'slot_option_2026-12-26T08:00+07:00');
      handlesBack.clear();
      await tapKey(tester, 'submit_api_order');
      expect(_selectedTab(tester), 2);
      expect(
        find.byKey(const ValueKey('highlighted_order_found_banner')),
        findsOneWidget,
      );
      expect(handlesBack.contains(false), isFalse);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(_selectedTab(tester), 0);
      expect(find.byKey(const ValueKey('api_selected_market')), findsOneWidget);
      expect(handlesBack.isNotEmpty && handlesBack.last == false, isTrue);
    },
  );
}
