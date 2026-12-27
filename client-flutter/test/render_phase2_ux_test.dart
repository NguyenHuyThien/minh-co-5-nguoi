import 'dart:async';

import 'package:dichoho/main_render_ui.dart';
import 'package:dichoho/models/api_order.dart';
import 'package:dichoho/models/market.dart';
import 'package:dichoho/models/product.dart';
import 'package:dichoho/screens/cart_page.dart';
import 'package:dichoho/screens/catalog_product_detail_page.dart';
import 'package:dichoho/screens/customer_order_detail_page.dart';
import 'package:dichoho/screens/customer_order_list_page.dart';
import 'package:dichoho/screens/render_order_confirm_page.dart';
import 'package:dichoho/state/cart_controller.dart';
import 'package:dichoho/state/recently_viewed_controller.dart';
import 'package:dichoho/theme/app_theme.dart';
import 'package:dichoho/widgets/customer_order_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_test_support.dart';
import 'catalog_test_support.dart';
import 'order_read_test_support.dart';
import 'session_catalog_test_support.dart';

const _areaTwo = '20000000-0000-4000-8000-000000000002';
const _stallTwo = '30000000-0000-4000-8000-000000000002';
const _productThree = '40000000-0000-4000-8000-000000000003';
const _productOut = '40000000-0000-4000-8000-000000000004';
const _orderThree = '60000000-0000-4000-8000-000000000003';
const _orderFour = '60000000-0000-4000-8000-000000000004';

class _Phase2Fixture {
  bool failAreasOnce = false;
  bool omitUserPhone = false;
  bool paginateHome = false;
  Completer<http.Response>? productsGate;
  Completer<http.Response>? areasGate;
  Completer<http.Response>? ordersGate;
  Completer<http.Response>? orderDetailGate;
  Completer<http.Response>? searchFirstGate;
  int searchCalls = 0;
  int meCalls = 0;

  List<Map<String, dynamic>> orders = [
    orderSummaryJson(
      id: orderOne,
      marketId: marketOne,
      marketName: 'Chợ Bến Thành',
      status: 'pending',
      paymentStatus: 'pending',
      deliverySlot: '2026-12-26T01:00:00.000Z',
    ),
    orderSummaryJson(
      id: orderTwo,
      marketId: marketOne,
      marketName: 'Chợ Bến Thành',
      status: 'completed',
      paymentStatus: 'paid',
      deliverySlot: '2026-12-25T03:00:00.000Z',
    ),
    orderSummaryJson(
      id: _orderThree,
      marketId: marketOne,
      marketName: 'Chợ Bến Thành',
      status: 'cancelled',
      paymentStatus: 'failed',
      deliverySlot: null,
    ),
    orderSummaryJson(
      id: _orderFour,
      marketId: marketOne,
      marketName: 'Chợ Bến Thành',
      status: 'custom_hold',
      paymentStatus: 'pending',
      deliverySlot: null,
    ),
  ];

  Map<String, dynamic> _userPayload() => {
    ...userJson(),
    'full_name': 'Nguyễn Minh Toàn',
    'email': 'toan@dichoho.vn',
    'phone': omitUserPhone ? null : '0909123456',
    'status': 'active',
  };

  List<Map<String, dynamic>> _marketOneProducts() => [
    {
      ...productJson(
        id: productOne,
        marketId: marketOne,
        stallId: stallOne,
        name: 'Cải ngọt hữu cơ',
        price: '24000.00',
        stock: 3,
      ),
      'stall_name': 'Sạp Rau A01',
    },
    {
      ...productJson(
        id: productTwo,
        marketId: marketOne,
        stallId: _stallTwo,
        name: 'Thịt ba rọi tươi',
        price: '125000.00',
        stock: 5,
      ),
      'area_id': _areaTwo,
      'stall_name': 'Sạp Thịt B01',
    },
    {
      ...productJson(
        id: _productThree,
        marketId: marketOne,
        stallId: stallOne,
        name: 'Cà chua Đà Lạt',
        price: '32000.00',
        stock: 6,
      ),
      'stall_name': 'Sạp Rau A01',
    },
    {
      ...productJson(
        id: _productOut,
        marketId: marketOne,
        stallId: stallOne,
        name: 'Mồng tơi hết hàng',
        price: '15000.00',
        stock: 0,
      ),
      'stall_name': 'Sạp Rau A01',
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
      return jsonResponse({'token': fixtureToken, 'user': _userPayload()});
    }
    if (path == '/api/auth/me') {
      meCalls++;
      return jsonResponse({'user': _userPayload()});
    }
    if (path == '/api/markets') {
      return catalogResponse([
        {
          ...marketJson(id: marketOne),
          'name': 'Chợ Bến Thành',
          'address': 'Lê Lợi, Quận 1, TP.HCM',
        },
        {
          ...marketJson(id: marketTwo),
          'name': 'Chợ Tân Định',
          'address': 'Hai Bà Trưng, Quận 1, TP.HCM',
        },
      ]);
    }
    if (path == '/api/markets/$marketOne/areas') {
      if (areasGate != null) {
        final gate = areasGate!;
        areasGate = null;
        return gate.future;
      }
      if (failAreasOnce) {
        failAreasOnce = false;
        return jsonResponse({'error': 'Areas temporarily unavailable'}, 500);
      }
      return catalogResponse([
        {
          ...areaJson(id: areaOne, marketId: marketOne),
          'name': 'Khu Rau Củ',
          'description': 'Rau xanh Đà Lạt mỗi sáng',
        },
        {
          ...areaJson(id: _areaTwo, marketId: marketOne),
          'name': 'Khu Thịt Cá',
          'description': 'Thịt tươi và thủy sản',
        },
      ]);
    }
    if (path == '/api/markets/$marketTwo/areas') {
      return catalogResponse([
        {
          ...areaJson(id: areaOne, marketId: marketTwo),
          'name': 'Khu Thực Phẩm Tân Định',
        },
      ]);
    }
    if (path == '/api/stalls') {
      final marketId = request.url.queryParameters['marketId'] ?? marketOne;
      if (marketId == marketTwo) {
        return catalogResponse([
          {
            ...stallJson(id: stallOne, marketId: marketTwo),
            'name': 'Sạp Tân Định 01',
          },
        ]);
      }
      return catalogResponse([
        {
          ...stallJson(id: stallOne, marketId: marketOne, areaId: areaOne),
          'name': 'Sạp Rau A01',
          'stall_code': 'A01',
        },
        {
          ...stallJson(id: _stallTwo, marketId: marketOne, areaId: _areaTwo),
          'name': 'Sạp Thịt B01',
          'stall_code': 'B01',
        },
      ]);
    }
    if (path == '/api/products') {
      if (productsGate != null) {
        final gate = productsGate!;
        productsGate = null;
        return gate.future;
      }
      final marketId = request.url.queryParameters['marketId'] ?? marketOne;
      if (marketId == marketTwo) {
        return productPageResponse([
          {
            ...productJson(
              id: _productThree,
              marketId: marketTwo,
              stallId: stallOne,
              name: 'Bưởi da xanh Tân Định',
              price: '65000.00',
              stock: 5,
            ),
            'stall_name': 'Sạp Tân Định 01',
          },
        ]);
      }
      final query = (request.url.queryParameters['search'] ?? '')
          .trim()
          .toLowerCase();
      final page = int.tryParse(request.url.queryParameters['page'] ?? '') ?? 1;
      final stallId = request.url.queryParameters['stallId'];
      if (query.isNotEmpty) {
        searchCalls++;
        if (searchCalls == 1 && searchFirstGate != null) {
          final gate = searchFirstGate!;
          searchFirstGate = null;
          return gate.future;
        }
      }
      final all = _marketOneProducts().where((row) {
        if (stallId != null && row['stall_id'] != stallId) return false;
        if (query.isEmpty) return true;
        return (row['name'] as String).toLowerCase().contains(query);
      }).toList();
      if (query.isEmpty && stallId == null && paginateHome) {
        final extra = [
          for (var i = 1; i <= 18; i++)
            {
              ...productJson(
                id: '40000000-0000-4000-8000-0000000001${i.toString().padLeft(2, '0')}',
                marketId: marketOne,
                stallId: stallOne,
                name: 'Rau củ thêm $i',
                price: '19000.00',
                stock: 5,
              ),
              'stall_name': 'Sạp Rau A01',
            },
        ];
        final pageOneItems = [all[0], all[1], ...extra];
        final pageTwoItems = [all[2], all[3]];
        final total = pageOneItems.length + pageTwoItems.length;
        if (page == 1) {
          return productPageResponse(
            pageOneItems,
            page: 1,
            limit: 20,
            total: total,
          );
        }
        return productPageResponse(
          pageTwoItems,
          page: 2,
          limit: 20,
          total: total,
        );
      }
      return productPageResponse(all, page: 1, limit: 20, total: all.length);
    }
    for (final row in _marketOneProducts()) {
      if (path == '/api/products/${row['id']}') {
        return catalogResponse(row);
      }
    }
    if (path == '/api/orders/mine') {
      if (ordersGate != null) {
        final gate = ordersGate!;
        ordersGate = null;
        return gate.future;
      }
      return orderPageResponse(orders);
    }
    if (path.startsWith('/api/orders/mine/')) {
      if (orderDetailGate != null) {
        final gate = orderDetailGate!;
        orderDetailGate = null;
        return gate.future;
      }
      final id = path.split('/').last;
      final summary = orders.firstWhere(
        (o) => o['id'] == id,
        orElse: () => orders.first,
      );
      return jsonResponse({
        'data': {
          ...summary,
          'customer_name': 'Nguyễn Minh Toàn',
          'customer_phone': '0909123456',
          'items': [
            {
              ...orderItemJson(
                orderId: id,
                marketId: marketOne,
                productName: 'Cải ngọt hữu cơ',
                unitPrice: '24000.00',
                quantity: 1,
                lineTotal: '24000.00',
              ),
              'stall_name': 'Sạp Rau A01',
            },
          ],
          'status_history': [
            orderHistoryJson(
              orderId: id,
              oldStatus: null,
              newStatus: summary['status'] as String,
              note: 'Cập nhật trạng thái đơn',
            ),
          ],
        },
      });
    }
    return jsonResponse({'error': 'Unexpected path $path'}, 404);
  }
}

Future<void> _signIn(
  WidgetTester tester,
  _Phase2Fixture fixture, {
  bool allowOrderCreation = false,
}) async {
  await tester.pumpWidget(
    buildRenderUi(
      allowOrderCreation: allowOrderCreation,
      now: () => DateTime.utc(2026, 12, 26, 0, 20),
      clientFactory: () => MockClient((r) async => fixture.handle(r)),
    ),
  );
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.byKey(const ValueKey('login_email')));
  await tester.enterText(
    find.byKey(const ValueKey('login_email')),
    'toan@dichoho.vn',
  );
  await tester.ensureVisible(find.byKey(const ValueKey('login_password')));
  await tester.enterText(
    find.byKey(const ValueKey('login_password')),
    'fixture-password',
  );
  await tester.pumpAndSettle();
  await tapKey(tester, 'login_submit');
}

Future<void> _selectMarket(
  WidgetTester tester, {
  String marketId = marketOne,
}) async {
  final chooseBtn = find.byKey(const ValueKey('api_choose_market'));
  await tester.scrollUntilVisible(
    chooseBtn,
    -240,
    scrollable: find.byType(Scrollable).first,
  );
  await tapKey(tester, 'api_choose_market');
  final marketCard = find.byKey(ValueKey('market_$marketId'));
  await tester.scrollUntilVisible(
    marketCard,
    180,
    scrollable: find.byType(Scrollable).first,
  );
  await tapKey(tester, 'market_$marketId');
}

ApiOrder _makeOrder(String status) => ApiOrder.fromJson(
  orderSummaryJson(id: orderOne, marketId: marketOne, status: status),
);

Market _sampleMarket(String id, String name) =>
    Market(id: id, name: name, address: 'Quận 1');

Product _sampleProduct(String id, String marketId, String name) => Product(
  id: id,
  marketId: marketId,
  stallId: stallOne,
  stallName: 'Sạp Rau A01',
  name: name,
  priceVnd: 24000,
  unit: 'kg',
  description: 'Rau tươi trong ngày',
  inStock: true,
  stockQuantity: 10,
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group(
    'Phase 2 logic thuần (CustomerOrderTab, CartController, RecentlyViewed)',
    () {
      test(
        'Phân loại 4 tab đơn hàng giữ trạng thái chưa ánh xạ ở tab Tất cả',
        () {
          for (final status in [
            'pending',
            'confirmed',
            'shopping',
            'delivering',
          ]) {
            final order = _makeOrder(status);
            expect(classifyOrderStatusTab(status), CustomerOrderTab.inProgress);
            expect(orderMatchesTab(order, CustomerOrderTab.all), isTrue);
            expect(orderMatchesTab(order, CustomerOrderTab.inProgress), isTrue);
            expect(orderMatchesTab(order, CustomerOrderTab.completed), isFalse);
            expect(orderMatchesTab(order, CustomerOrderTab.cancelled), isFalse);
          }
          final completed = _makeOrder('completed');
          expect(
            classifyOrderStatusTab('completed'),
            CustomerOrderTab.completed,
          );
          expect(
            orderMatchesTab(completed, CustomerOrderTab.completed),
            isTrue,
          );
          expect(orderMatchesTab(completed, CustomerOrderTab.all), isTrue);

          final cancelled = _makeOrder('cancelled');
          expect(
            classifyOrderStatusTab('cancelled'),
            CustomerOrderTab.cancelled,
          );
          expect(
            orderMatchesTab(cancelled, CustomerOrderTab.cancelled),
            isTrue,
          );
          expect(orderMatchesTab(cancelled, CustomerOrderTab.all), isTrue);

          expect(classifyOrderStatusTab(''), isNull);
          for (final unmapped in ['custom_hold', 'unknown_status']) {
            final order = _makeOrder(unmapped);
            expect(classifyOrderStatusTab(unmapped), isNull);
            expect(orderMatchesTab(order, CustomerOrderTab.all), isTrue);
            expect(
              orderMatchesTab(order, CustomerOrderTab.inProgress),
              isFalse,
            );
            expect(orderMatchesTab(order, CustomerOrderTab.completed), isFalse);
            expect(orderMatchesTab(order, CustomerOrderTab.cancelled), isFalse);
          }
        },
      );

      test(
        'CartController: tùy chọn không hỏi lại trong phiên, tra dòng không ghi chú và removeAll',
        () {
          final cart = CartController();
          addTearDown(cart.dispose);
          final m1 = _sampleMarket(marketOne, 'Chợ Bến Thành');
          final p1 = _sampleProduct(productOne, marketOne, 'Cải ngọt');
          final p2 = _sampleProduct(productTwo, marketOne, 'Thịt ba rọi');

          expect(cart.skipSingleDeleteConfirm, isFalse);
          cart.rememberSkipSingleDeleteConfirm();
          expect(cart.skipSingleDeleteConfirm, isTrue);
          cart.setSkipSingleDeleteConfirm(false);
          expect(cart.skipSingleDeleteConfirm, isFalse);

          cart.add(market: m1, product: p1, quantity: 2);
          cart.add(market: m1, product: p1, quantity: 1, note: 'Chọn bó non');
          cart.add(market: m1, product: p2, quantity: 1);

          expect(cart.noNoteItemForProduct(productOne)?.quantity, 2);
          expect(cart.totalQuantityForProduct(productOne), 3);
          expect(cart.notedLineCountForProduct(productOne), 1);

          final revBefore = cart.revision;
          final removed = cart.removeAll({cart.items[0].id, cart.items[2].id});
          expect(removed, 2);
          expect(cart.revision, revBefore + 1);
          expect(cart.items, hasLength(1));
          expect(cart.items.single.note, 'Chọn bó non');
        },
      );

      test(
        'RecentlyViewedController: mới nhất lên trước, tách theo chợ và giới hạn 12 món/chợ',
        () {
          final rv = RecentlyViewedController();
          addTearDown(rv.dispose);
          final m1 = _sampleMarket(marketOne, 'Chợ Bến Thành');
          final m2 = _sampleMarket(marketTwo, 'Chợ Tân Định');
          expect(rv.totalCount, 0);
          expect(rv.itemsForMarket(marketOne), isEmpty);

          for (var i = 1; i <= 14; i++) {
            rv.record(
              market: m1,
              product: _sampleProduct('p-$i', marketOne, 'Sản phẩm $i'),
              stallId: stallOne,
            );
          }
          final m1Items = rv.itemsForMarket(marketOne);
          expect(
            m1Items,
            hasLength(RecentlyViewedController.maxItemsPerMarket),
          );
          expect(m1Items.first.product.id, 'p-14');
          expect(m1Items.last.product.id, 'p-3');

          // Mở lại p-5 đẩy lên đầu và giữ nguyên số lượng 12.
          rv.record(
            market: m1,
            product: _sampleProduct('p-5', marketOne, 'Sản phẩm 5'),
            stallId: _stallTwo,
          );
          expect(rv.itemsForMarket(marketOne).first.product.id, 'p-5');
          expect(rv.itemsForMarket(marketOne).first.stallId, _stallTwo);
          expect(rv.itemsForMarket(marketOne), hasLength(12));

          // Chợ khác độc lập hoàn toàn.
          rv.record(
            market: m2,
            product: _sampleProduct('p-m2', marketTwo, 'Món chợ 2'),
          );
          expect(rv.itemsForMarket(marketTwo), hasLength(1));
          expect(rv.itemsForMarket(marketOne), hasLength(12));

          rv.clearForMarket(marketOne);
          expect(rv.itemsForMarket(marketOne), isEmpty);
          expect(rv.itemsForMarket(marketTwo), hasLength(1));
          rv.clear();
          expect(rv.totalCount, 0);
        },
      );
    },
  );

  testWidgets(
    '7.1 Trang chủ, Danh mục, tìm kiếm phân trang, bỏ phản hồi cũ, nút + tôn trọng tồn kho/ghi chú và nhãn sạch',
    (tester) async {
      final fixture = _Phase2Fixture()
        ..failAreasOnce = true
        ..paginateHome = true;
      await _signIn(tester, fixture);

      // Trước khi chọn chợ: có lời nhắc nhập địa chỉ, AppBar sáng nền kem, không lộ thuật ngữ kỹ thuật.
      expect(
        find.byKey(const ValueKey('home_address_reminder')),
        findsOneWidget,
      );
      expect(find.text('Nhập địa chỉ khi xác nhận đơn'), findsOneWidget);
      expect(find.byKey(const ValueKey('home_product_search')), findsNothing);
      final appBar = tester.widget<AppBar>(find.byType(AppBar).first);
      expect(appBar.backgroundColor, RenderDesignTokens.creamBackground);
      for (final forbidden in [
        'Render',
        'HTTP 200',
        'Backend',
        'SharedPreferences',
        'POST /api/orders',
        'UTC+7',
        'đăng xuất local',
      ]) {
        expect(find.textContaining(forbidden), findsNothing);
      }

      // Chọn chợ -> tải ngay trang 1 (2/4 món) và cho Tải thêm đủ 4 món.
      await _selectMarket(tester, marketId: marketOne);
      final homeScroll = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('product_$productOne')),
        180,
        scrollable: homeScroll,
      );
      expect(find.byKey(const ValueKey('product_$productOne')), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('product_$productTwo')),
        180,
        scrollable: homeScroll,
      );
      expect(find.byKey(const ValueKey('product_$productTwo')), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('home_load_more_products')),
        600,
        maxScrolls: 30,
        scrollable: homeScroll,
      );
      await tapKey(tester, 'home_load_more_products');
      await tester.scrollUntilVisible(
        find.text('Đã hiển thị 22 sản phẩm'),
        200,
        scrollable: homeScroll,
      );
      expect(
        find.byKey(const ValueKey('product_$_productThree')),
        findsOneWidget,
      );
      expect(find.text('Đã hiển thị 22 sản phẩm'), findsOneWidget);

      // Nút + của món hết hàng bị khóa; món còn hàng thêm vào giỏ và chặn vượt tồn kho (stock = 3).
      final outBtn = tester.widget<IconButton>(
        find.byKey(const ValueKey('quick_add_product_$_productOut')),
      );
      expect(outBtn.onPressed, isNull);

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('product_$productOne')),
        -600,
        maxScrolls: 30,
        scrollable: homeScroll,
      );
      // Thêm 1 dòng có ghi chú trong Chi tiết, rồi quay lại dùng nút + để kiểm tra giữ nguyên dòng có ghi chú.
      await tapKey(tester, 'product_$productOne');
      final noteField = find.byKey(const ValueKey('product_cart_note'));
      await tester.scrollUntilVisible(
        noteField,
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.enterText(noteField, 'Bó non');
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('add_to_cart')),
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await tapKey(tester, 'add_to_cart');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('quick_add_product_$productOne')),
        200,
        scrollable: homeScroll,
      );
      await tapKey(tester, 'quick_add_product_$productOne');
      expect(find.text('Trong giỏ: 2 (1 dòng có ghi chú)'), findsOneWidget);
      // Tồn kho = 3 -> thêm lần nữa lên 3, lần tiếp theo bị chặn với thông báo tồn kho.
      await tapKey(tester, 'quick_add_product_$productOne');
      expect(find.text('Trong giỏ: 3 (1 dòng có ghi chú)'), findsOneWidget);
      await tapKey(tester, 'quick_add_product_$productOne');
      expect(
        find.textContaining('đã đạt tồn kho hiện có (3 kg)'),
        findsOneWidget,
      );

      // Tìm kiếm theo tên: gửi truy vấn 1 bị treo, gửi truy vấn 2 về trước -> phản hồi cũ bị bỏ qua.
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('home_product_search')),
        -600,
        maxScrolls: 30,
        scrollable: homeScroll,
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('home_submit_product_search')),
      );
      await tester.pumpAndSettle();
      final staleSearch = Completer<http.Response>();
      fixture.searchFirstGate = staleSearch;
      await tester.enterText(
        find.byKey(const ValueKey('home_product_search')),
        'Cải',
      );
      await tester.tap(
        find.byKey(const ValueKey('home_submit_product_search')),
      );
      await tester.pump();

      await tester.enterText(
        find.byKey(const ValueKey('home_product_search')),
        'Thịt',
      );
      await tapKey(tester, 'home_submit_product_search');
      expect(find.byKey(const ValueKey('product_$productTwo')), findsOneWidget);
      expect(find.byKey(const ValueKey('product_$productOne')), findsNothing);

      staleSearch.complete(
        productPageResponse([
          {
            ...productJson(id: productOne, name: 'Cải ngọt hữu cơ'),
            'stall_name': 'Sạp Rau A01',
          },
        ]),
      );
      await tester.pumpAndSettle();
      // Kết quả vẫn giữ 'Thịt', phản hồi cũ của 'Cải' không ghi đè.
      expect(find.byKey(const ValueKey('product_$productTwo')), findsOneWidget);
      expect(find.byKey(const ValueKey('product_$productOne')), findsNothing);

      // Tìm rỗng + Xóa tìm kiếm khôi phục danh sách.
      await tester.enterText(
        find.byKey(const ValueKey('home_product_search')),
        'không-tồn-tại',
      );
      await tapKey(tester, 'home_submit_product_search');
      expect(
        find.byKey(const ValueKey('home_search_empty_state')),
        findsOneWidget,
      );
      await tapKey(tester, 'home_clear_product_search');
      expect(find.byKey(const ValueKey('product_$productOne')), findsOneWidget);

      // Tab Danh mục: lỗi -> thử lại -> lưới khu vực thực + badge đồng bộ giỏ.
      await tapKey(tester, 'render_tab_categories');
      expect(
        find.byKey(const ValueKey('category_areas_retry')),
        findsOneWidget,
      );
      await tapKey(tester, 'category_areas_retry');
      expect(find.byKey(const ValueKey('category_area_grid')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('category_cart_sync_badge')),
        findsOneWidget,
      );
      expect(find.text('Giỏ hiện có 3 sản phẩm (2 dòng)'), findsOneWidget);
      expect(find.byKey(const ValueKey('area_$areaOne')), findsOneWidget);
      expect(find.byKey(const ValueKey('area_$_areaTwo')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    '7.2 Đồng bộ −/+/số lượng, xóa 1 món (Không hỏi lại / Hủy / Back / Hoàn tác / reset phiên) và xóa nhiều dòng luôn hỏi xác nhận',
    (tester) async {
      final fixture = _Phase2Fixture();
      await _signIn(tester, fixture);
      await _selectMarket(tester, marketId: marketOne);

      final homeScroll = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('quick_add_product_$productOne')),
        200,
        scrollable: homeScroll,
      );
      // Bấm + -> chuyển sang bộ điều khiển − / 1 / + đồng bộ ngay với nút giỏ AppBar.
      await tapKey(tester, 'quick_add_product_$productOne');
      expect(
        find.byKey(const ValueKey('quick_stepper_product_$productOne')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<Text>(
              find.byKey(const ValueKey('quick_qty_product_$productOne')),
            )
            .data,
        '1',
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('open_cart')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );

      // Giảm 1 -> 0: tích "Không hỏi lại" nhưng bấm Hủy -> giữ nguyên số lượng 1 và KHÔNG ghi nhớ.
      await tapKey(tester, 'quick_decrease_product_$productOne');
      expect(find.text('Xóa dòng hàng?'), findsOneWidget);
      await tapKey(tester, 'cart_delete_dont_ask_again');
      await tapKey(tester, 'cancel_cart_delete');
      expect(
        tester
            .widget<Text>(
              find.byKey(const ValueKey('quick_qty_product_$productOne')),
            )
            .data,
        '1',
      );

      // Giảm 1 -> 0 lần nữa: vẫn hỏi; tích "Không hỏi lại" rồi bấm Back -> giữ 1 và KHÔNG ghi nhớ.
      await tapKey(tester, 'quick_decrease_product_$productOne');
      expect(find.text('Xóa dòng hàng?'), findsOneWidget);
      await tapKey(tester, 'cart_delete_dont_ask_again');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Text>(
              find.byKey(const ValueKey('quick_qty_product_$productOne')),
            )
            .data,
        '1',
      );

      // Giảm 1 -> 0: tích "Không hỏi lại" + bấm Xóa -> xóa dòng, trở về nút +, Hoàn tác khôi phục lại 1.
      await tapKey(tester, 'quick_decrease_product_$productOne');
      await tapKey(tester, 'cart_delete_dont_ask_again');
      await tapKey(tester, 'confirm_cart_delete');
      expect(
        find.byKey(const ValueKey('quick_stepper_product_$productOne')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('quick_add_product_$productOne')),
        findsOneWidget,
      );
      await tester.tap(find.text('Hoàn tác'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Text>(
              find.byKey(const ValueKey('quick_qty_product_$productOne')),
            )
            .data,
        '1',
      );

      // Sau khi đã ghi nhớ: giảm 1 -> 0 xóa TRỰC TIẾP không hiện hộp thoại, vẫn có Hoàn tác!
      await tapKey(tester, 'quick_decrease_product_$productOne');
      expect(find.text('Xóa dòng hàng?'), findsNothing);
      expect(
        find.byKey(const ValueKey('quick_stepper_product_$productOne')),
        findsNothing,
      );
      await tester.tap(find.text('Hoàn tác'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('quick_stepper_product_$productOne')),
        findsOneWidget,
      );

      // Mở Chi tiết sản phẩm: thấy pill Trong giỏ + sửa trực tiếp từng dòng.
      await tapKey(tester, 'product_$productOne');
      expect(find.byType(CatalogProductDetailPage), findsOneWidget);
      expect(
        find.byKey(const ValueKey('detail_cart_total_qty')),
        findsOneWidget,
      );
      expect(find.text('Trong giỏ: 1 kg'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('detail_increase_cart-1')),
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await tapKey(tester, 'detail_increase_cart-1');
      expect(find.text('Trong giỏ: 2 kg'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // Thêm sản phẩm 2 -> mở Giỏ hàng: kiểm tra chọn tất cả & Xóa nhiều dòng LUÔN hỏi xác nhận dù đã bật "Không hỏi lại".
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('quick_add_product_$productTwo')),
        200,
        scrollable: homeScroll,
      );
      await tapKey(tester, 'quick_add_product_$productTwo');
      await tapKey(tester, 'open_cart');
      expect(find.byType(CartPage), findsOneWidget);
      expect(
        find.byKey(const ValueKey('cart_pinned_bottom_bar')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('cart_bulk_bar')), findsOneWidget);
      // Không có ghi chú -> không hiện dòng "Ghi chú:" thừa.
      expect(find.textContaining('Ghi chú:'), findsNothing);

      await tapKey(tester, 'cart_select_all');
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('cart_selected_count')))
            .data,
        'Đã chọn 2/2 dòng',
      );
      await tapKey(tester, 'cart_bulk_delete');
      expect(find.text('Xóa 2 dòng đã chọn?'), findsOneWidget);
      await tester.tap(find.text('Hủy'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('cart_item_cart-1')), findsOneWidget);

      await tapKey(tester, 'cart_bulk_delete');
      await tapKey(tester, 'confirm_cart_bulk_delete');
      expect(find.byKey(const ValueKey('cart_empty_state')), findsOneWidget);

      // Đăng xuất qua tab Cá nhân -> tùy chọn "Không hỏi lại" tự đặt lại khi đăng nhập lại (0 lưu đĩa).
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tapKey(tester, 'render_tab_profile');
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('session_logout')),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      await tapKey(tester, 'session_logout');
      await tapKey(tester, 'confirm_session_logout');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys(), isEmpty);

      await tester.enterText(
        find.byKey(const ValueKey('login_email')),
        'toan@dichoho.vn',
      );
      await tester.enterText(
        find.byKey(const ValueKey('login_password')),
        'fixture-password',
      );
      await tapKey(tester, 'login_submit');
      await _selectMarket(tester, marketId: marketOne);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('quick_add_product_$productOne')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tapKey(tester, 'quick_add_product_$productOne');
      await tapKey(tester, 'quick_decrease_product_$productOne');
      expect(find.text('Xóa dòng hàng?'), findsOneWidget);
      await tapKey(tester, 'cancel_cart_delete');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    '7.2 Skeleton tải dữ liệu, 4 tab Đơn hàng (giữ đơn ngoài nhóm ở Tất cả), Người nhận và thanh cố định dưới bàn phím hẹp',
    (tester) async {
      final fixture = _Phase2Fixture();
      await _signIn(tester, fixture, allowOrderCreation: false);

      // 1. Skeleton sản phẩm Trang chủ khi /api/products đang tải.
      final prodGate = Completer<http.Response>();
      fixture.productsGate = prodGate;
      await tapKey(tester, 'api_choose_market');
      await tester.tap(find.byKey(const ValueKey('market_$marketOne')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      expect(find.byKey(const ValueKey('products_skeleton')), findsOneWidget);
      prodGate.complete(
        productPageResponse([
          {
            ...productJson(
              id: productOne,
              marketId: marketOne,
              stallId: stallOne,
              name: 'Cải ngọt hữu cơ',
              price: '24000.00',
              stock: 5,
            ),
            'stall_name': 'Sạp Rau A01',
          },
        ]),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('products_skeleton')), findsNothing);

      // 2. Skeleton lưới khu vực Danh mục.
      final areasGate = Completer<http.Response>();
      fixture.areasGate = areasGate;
      await tester.tap(find.byKey(const ValueKey('render_tab_categories')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      expect(
        find.byKey(const ValueKey('category_areas_skeleton')),
        findsOneWidget,
      );
      areasGate.complete(
        catalogResponse([areaJson(id: areaOne, marketId: marketOne)]),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('category_areas_skeleton')),
        findsNothing,
      );

      // 3. Skeleton danh sách Đơn hàng -> 4 tab Tất cả / Chờ giao / Thành công / Đã hủy.
      final ordersGate = Completer<http.Response>();
      fixture.ordersGate = ordersGate;
      await tester.tap(find.byKey(const ValueKey('render_tab_orders')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      expect(find.byKey(const ValueKey('orders_skeleton')), findsOneWidget);
      ordersGate.complete(orderPageResponse(fixture.orders));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('orders_skeleton')), findsNothing);

      expect(find.byKey(const ValueKey('customer_order_tabs')), findsOneWidget);
      expect(find.text('Tất cả (4)'), findsOneWidget);
      expect(find.text('Chờ giao (1)'), findsOneWidget);
      expect(find.text('Thành công (1)'), findsOneWidget);
      expect(find.text('Đã hủy (1)'), findsOneWidget);
      // Trạng thái unmapped (custom_hold) vẫn hiển thị ở tab Tất cả!
      final orderListScroll = find
          .descendant(
            of: find.byKey(const ValueKey('customer_order_list')),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('customer_order_$_orderFour')),
        220,
        scrollable: orderListScroll,
      );
      expect(
        find.byKey(const ValueKey('customer_order_$_orderFour')),
        findsOneWidget,
      );

      // Tab Chờ giao tách biệt rõ Chờ xác nhận và Chờ thanh toán.
      await tapKey(tester, 'order_tab_inProgress');
      expect(
        find.byKey(const ValueKey('customer_order_$orderOne')),
        findsOneWidget,
      );
      expect(find.text('Chờ xác nhận'), findsOneWidget);
      expect(find.text('Chờ thanh toán'), findsOneWidget);

      await tapKey(tester, 'order_tab_completed');
      expect(
        find.byKey(const ValueKey('customer_order_$orderTwo')),
        findsOneWidget,
      );
      await tapKey(tester, 'order_tab_cancelled');
      expect(
        find.byKey(const ValueKey('customer_order_$_orderThree')),
        findsOneWidget,
      );

      // 4. Skeleton Chi tiết đơn + dòng Người nhận.
      final detailGate = Completer<http.Response>();
      fixture.orderDetailGate = detailGate;
      await tapKey(tester, 'order_tab_inProgress');
      await tester.tap(find.byKey(const ValueKey('customer_order_$orderOne')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(
        find.byKey(const ValueKey('order_detail_skeleton')),
        findsOneWidget,
      );
      detailGate.complete(
        jsonResponse({
          'data': {
            ...fixture.orders.first,
            'customer_name': 'Nguyễn Minh Toàn',
            'customer_phone': '0909123456',
            'items': [orderItemJson(orderId: orderOne)],
            'status_history': [orderHistoryJson(orderId: orderOne)],
          },
        }),
      );
      await tester.pumpAndSettle();
      expect(find.byType(CustomerOrderDetailPage), findsOneWidget);
      expect(find.text('Người nhận'), findsOneWidget);
      expect(find.textContaining('Nguyễn Minh Toàn'), findsWidgets);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // 5. Thanh cố định dưới đáy trên Xác nhận đơn + cảnh báo thiếu địa chỉ + co gọn khi bàn phím hẹp mở.
      setSmallScreen(tester);
      tester.platformDispatcher.textScaleFactorTestValue = 1.45;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      expect(
        tester.takeException(),
        isNull,
        reason: 'after setSmallScreen on orders',
      );

      await tapKey(tester, 'render_tab_shopping');
      expect(
        tester.takeException(),
        isNull,
        reason: 'after render_tab_shopping',
      );
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('quick_add_product_$productOne')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tapKey(tester, 'quick_add_product_$productOne');
      expect(tester.takeException(), isNull, reason: 'after quick_add_product');
      await tapKey(tester, 'open_cart');
      expect(tester.takeException(), isNull, reason: 'after open_cart');
      await tapKey(tester, 'open_api_order_confirm');
      expect(
        tester.takeException(),
        isNull,
        reason: 'after open_api_order_confirm',
      );
      expect(find.byType(RenderOrderConfirmPage), findsOneWidget);
      expect(
        find.byKey(const ValueKey('confirm_pinned_bottom_bar')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('confirm_missing_address_notice')),
        findsOneWidget,
      );

      // Khi mở bàn phím lớn làm chiều cao còn lại < 180dp, thanh cố định tự thả vào luồng cuộn không tràn.
      tester.view.viewInsets = const FakeViewPadding(bottom: 420);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('confirm_pinned_bottom_bar')),
        findsNothing,
      );
      expect(
        tester.takeException(),
        isNull,
        reason: 'after tight keyboard open',
      );
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('confirm_pinned_bottom_bar')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull, reason: 'after keyboard closed');
    },
  );

  testWidgets(
    '7.3 Đã xem gần đây (tách theo chợ, mới nhất lên trước, xóa) + Tab Cá nhân (hồ sơ thực, đồng bộ tùy chọn, kiểm tra phiên, xác nhận đăng xuất) ở 320x568 chữ 145%',
    (tester) async {
      setSmallScreen(tester);
      tester.platformDispatcher.textScaleFactorTestValue = 1.45;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      final fixture = _Phase2Fixture();
      await _signIn(tester, fixture);
      await _selectMarket(tester, marketId: marketOne);

      // Chưa xem món nào -> ẩn mục Đã xem gần đây.
      expect(
        find.byKey(const ValueKey('recently_viewed_section')),
        findsNothing,
      );

      // Mở sản phẩm 1 rồi quay lại -> xuất hiện ở Đã xem gần đây.
      final homeScroll = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('product_$productOne')),
        200,
        scrollable: homeScroll,
      );
      await tapKey(tester, 'product_$productOne');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // Mở sản phẩm 2 rồi quay lại -> thứ tự mới nhất lên trước: productTwo trước productOne.
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('product_$productTwo')),
        200,
        scrollable: homeScroll,
      );
      await tapKey(tester, 'product_$productTwo');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('recently_viewed_section')),
        -240,
        scrollable: homeScroll,
      );
      expect(
        find.byKey(const ValueKey('recently_viewed_section')),
        findsOneWidget,
      );
      final dxTwo = tester
          .getTopLeft(find.byKey(const ValueKey('recently_viewed_$productTwo')))
          .dx;
      final dxOne = tester
          .getTopLeft(find.byKey(const ValueKey('recently_viewed_$productOne')))
          .dx;
      expect(dxTwo, lessThan(dxOne));

      // Đổi sang Chợ Tân Định -> ẩn mục Đã xem gần đây của chợ 1; quay lại chợ 1 vẫn còn.
      await _selectMarket(tester, marketId: marketTwo);
      expect(
        find.byKey(const ValueKey('recently_viewed_section')),
        findsNothing,
      );
      await _selectMarket(tester, marketId: marketOne);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('recently_viewed_section')),
        180,
        scrollable: homeScroll,
      );
      expect(
        find.byKey(const ValueKey('recently_viewed_section')),
        findsOneWidget,
      );

      // Chuyển sang tab Cá nhân: kiểm tra hồ sơ thực, nút mở Đơn hàng, nút xóa lịch sử đã xem,
      // công tắc đồng bộ "Hỏi xác nhận khi giảm món về 0", kiểm tra lại phiên và xác nhận đăng xuất.
      await tapKey(tester, 'render_tab_profile');
      expect(find.text('Nguyễn Minh Toàn'), findsOneWidget);
      expect(find.text('toan@dichoho.vn'), findsOneWidget);
      expect(find.text('0909123456'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('profile_local_preferences_card')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('profile_help_card')), findsOneWidget);

      final profileScroll = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('profile_confirm_delete_toggle')),
        180,
        scrollable: profileScroll,
      );
      expect(
        tester
            .widget<SwitchListTile>(
              find.byKey(const ValueKey('profile_confirm_delete_toggle')),
            )
            .value,
        isTrue,
      );
      // Tắt công tắc hỏi xác nhận từ tab Cá nhân -> quay về Trang chủ giảm 1 -> 0 xóa trực tiếp!
      await tapKey(tester, 'profile_confirm_delete_toggle');
      expect(
        tester
            .widget<SwitchListTile>(
              find.byKey(const ValueKey('profile_confirm_delete_toggle')),
            )
            .value,
        isFalse,
      );

      // Xóa lịch sử đã xem từ tab Cá nhân.
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('profile_clear_recently_viewed')),
        180,
        scrollable: profileScroll,
      );
      await tapKey(tester, 'profile_clear_recently_viewed');
      expect(
        find.byKey(const ValueKey('profile_clear_recently_viewed')),
        findsNothing,
      );

      // Nút Mở Đơn hàng của tôi chuyển sang tab Đơn hàng.
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('profile_open_orders')),
        180,
        scrollable: profileScroll,
      );
      await tapKey(tester, 'profile_open_orders');
      expect(find.byType(CustomerOrderListPage), findsOneWidget);

      // Kiểm chứng đồng bộ công tắc đã tắt từ Cá nhân: thêm rồi giảm 1 -> 0 ở Trang chủ không hiện hộp thoại.
      await tapKey(tester, 'render_tab_shopping');
      expect(
        find.byKey(const ValueKey('recently_viewed_section')),
        findsNothing,
      );
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('quick_add_product_$productOne')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tapKey(tester, 'quick_add_product_$productOne');
      await tapKey(tester, 'quick_decrease_product_$productOne');
      expect(find.text('Xóa dòng hàng?'), findsNothing);

      // Ẩn SnackBar Hoàn tác trước khi bấm Kiểm tra lại phiên trên màn hẹp 320x568.
      ScaffoldMessenger.of(
        tester.element(find.byKey(const ValueKey('render_navigation'))),
      ).hideCurrentSnackBar();
      await tester.pumpAndSettle();

      // Về tab Cá nhân: kiểm tra lại phiên + Hủy đăng xuất giữ phiên + Xác nhận đăng xuất thoát sạch.
      await tapKey(tester, 'render_tab_profile');
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('session_recheck')),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      final meCallsBefore = fixture.meCalls;
      await tapKey(tester, 'session_recheck');
      expect(fixture.meCalls, meCallsBefore + 1);
      // Kiểm tra lại phiên xác minh /api/auth/me và khởi tạo phiên sạch tại tab 0.
      expect(find.text('Chưa chọn chợ'), findsOneWidget);

      await tapKey(tester, 'render_tab_profile');
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('profile_confirm_delete_toggle')),
        180,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        tester
            .widget<SwitchListTile>(
              find.byKey(const ValueKey('profile_confirm_delete_toggle')),
            )
            .value,
        isTrue,
      );
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('session_logout')),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      await tapKey(tester, 'session_logout');
      expect(find.text('Đăng xuất tài khoản?'), findsOneWidget);
      await tester.tap(find.text('Hủy'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('session_logout')), findsOneWidget);

      await tapKey(tester, 'session_logout');
      await tapKey(tester, 'confirm_session_logout');
      expect(find.byKey(const ValueKey('login_submit')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('7.3 Tab Cá nhân hiện "Chưa cập nhật" khi phone null', (
    tester,
  ) async {
    final fixture = _Phase2Fixture()..omitUserPhone = true;
    await _signIn(tester, fixture);
    await tapKey(tester, 'render_tab_profile');
    expect(find.text('Chưa cập nhật'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Hồi quy thanh lọc Đơn hàng căn đầu 16dp và cuộn tới hết tab cuối ở mặc định, hẹp 320x568 145% và màn rộng',
    (tester) async {
      // 1. Khổ chuẩn điện thoại tương đương Medium_Phone (411.43x914.29 dp, 100%).
      tester.view.devicePixelRatio = 2.625;
      tester.view.physicalSize = const Size(1080, 2400);
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final fixture = _Phase2Fixture();
      final ordersGate = Completer<http.Response>();
      fixture.ordersGate = ordersGate;
      await _signIn(tester, fixture);
      await tester.tap(find.byKey(const ValueKey('render_tab_orders')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));

      // Ngay cả lúc chưa có số đếm (nội dung hẹp hơn viewport), tab Tất cả vẫn căn đầu đúng lề 16dp.
      expect(
        tester.getTopLeft(find.byKey(const ValueKey('order_tab_all'))).dx,
        closeTo(16.0, 0.5),
      );

      ordersGate.complete(orderPageResponse(fixture.orders));
      await tester.pumpAndSettle();

      // Sau khi có số đếm, tab Tất cả ở vị trí đầu vẫn đúng lề trái 16dp.
      final tabScrollFinder = find
          .descendant(
            of: find.byKey(const ValueKey('customer_order_tabs')),
            matching: find.byType(Scrollable),
          )
          .first;
      final defaultTabState = tester.state<ScrollableState>(tabScrollFinder);
      expect(defaultTabState.position.pixels, closeTo(0.0, 0.01));
      expect(
        tester.getTopLeft(find.byKey(const ValueKey('order_tab_all'))).dx,
        closeTo(16.0, 0.5),
      );

      // Cuộn tới hết tab cuối (Đã hủy): hiển thị trọn vẹn và giữ lề phải 16dp, bấm lọc đúng.
      final defaultMax = defaultTabState.position.maxScrollExtent;
      if (defaultMax > 0) {
        await tester.drag(
          find.byKey(const ValueKey('customer_order_tabs')),
          Offset(-(defaultMax + 120), 0),
        );
        await tester.pumpAndSettle();
        final cancelledRect = tester.getRect(
          find.byKey(const ValueKey('order_tab_cancelled')),
        );
        expect(cancelledRect.right, closeTo(1080 / 2.625 - 16.0, 0.5));
      }
      await tester.tap(find.byKey(const ValueKey('order_tab_cancelled')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('customer_order_$_orderThree')),
        findsOneWidget,
      );
      if (defaultMax > 0) {
        await tester.drag(
          find.byKey(const ValueKey('customer_order_tabs')),
          Offset(defaultMax + 120, 0),
        );
        await tester.pumpAndSettle();
      }
      await tester.tap(find.byKey(const ValueKey('order_tab_all')));
      await tester.pumpAndSettle();
      expect(defaultTabState.position.pixels, closeTo(0.0, 0.01));
      expect(
        tester.getTopLeft(find.byKey(const ValueKey('order_tab_all'))).dx,
        closeTo(16.0, 0.5),
      );

      // 2. Màn hẹp 320x568 dp chữ 145%: lề trái Tất cả đúng 16dp và cuộn ngang tới hết Đã hủy.
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(320, 568);
      tester.platformDispatcher.textScaleFactorTestValue = 1.45;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();

      final narrowTabState = tester.state<ScrollableState>(tabScrollFinder);
      narrowTabState.position.jumpTo(0);
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.byKey(const ValueKey('order_tab_all'))).dx,
        closeTo(16.0, 0.5),
      );
      expect(narrowTabState.position.maxScrollExtent, greaterThan(0));

      await tester.drag(
        find.byKey(const ValueKey('customer_order_tabs')),
        Offset(-(narrowTabState.position.maxScrollExtent + 160), 0),
      );
      await tester.pumpAndSettle();
      final narrowCancelledRect = tester.getRect(
        find.byKey(const ValueKey('order_tab_cancelled')),
      );
      expect(narrowCancelledRect.left, greaterThanOrEqualTo(0.0));
      expect(narrowCancelledRect.right, closeTo(320.0 - 16.0, 0.5));
      await tester.tap(find.byKey(const ValueKey('order_tab_cancelled')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('customer_order_$_orderThree')),
        findsOneWidget,
      );

      // 3. Màn rộng 800x600 dp (vượt maxWidth 760): căn đầu theo mép vùng 760dp + lề 16dp = 36dp.
      tester.platformDispatcher.clearTextScaleFactorTestValue();
      tester.view.physicalSize = const Size(800, 600);
      await tester.pumpAndSettle();
      narrowTabState.position.jumpTo(0);
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.byKey(const ValueKey('order_tab_all'))).dx,
        closeTo(36.0, 0.5),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Hồi quy NavigationBar Render căn đều 4 icon, đủ 4 nhãn và giữ cỡ chữ trợ năng ở mặc định và 320x568 145%',
    (tester) async {
      const iconKeys = [
        ValueKey('render_tab_icon_shopping'),
        ValueKey('render_tab_icon_categories'),
        ValueKey('render_tab_icon_orders'),
        ValueKey('render_tab_icon_profile'),
      ];
      const tabKeys = [
        ValueKey('render_tab_shopping'),
        ValueKey('render_tab_categories'),
        ValueKey('render_tab_orders'),
        ValueKey('render_tab_profile'),
      ];
      const labels = ['Trang chủ', 'Danh mục', 'Đơn hàng', 'Cá nhân'];

      void expectNavGeometry({required double expectedScale}) {
        final barFinder = find.byKey(const ValueKey('render_navigation'));
        expect(barFinder, findsOneWidget);
        final barRect = tester.getRect(barFinder);

        final iconRects = [
          for (final key in iconKeys) tester.getRect(find.byKey(key)),
        ];
        for (var i = 0; i < iconRects.length; i++) {
          expect(
            iconRects[i].top,
            closeTo(iconRects[0].top, 0.01),
            reason: 'Icon $i phải cùng tọa độ top với icon 0',
          );
          expect(
            iconRects[i].center.dy,
            closeTo(iconRects[0].center.dy, 0.01),
            reason: 'Icon $i phải cùng trục dọc centerY với icon 0',
          );
          expect(
            iconRects[i].top,
            greaterThanOrEqualTo(barRect.top + 8.0),
            reason: 'Icon $i không dính sát mép trên NavigationBar',
          );
        }

        final labelRects = <Rect>[];
        for (var i = 0; i < labels.length; i++) {
          final slotRect = tester.getRect(find.byKey(tabKeys[i]));
          final labelFinder = find.descendant(
            of: find.byKey(tabKeys[i]),
            matching: find.text(labels[i]),
          );
          expect(labelFinder, findsOneWidget);
          final textWidget = tester.widget<Text>(labelFinder);
          expect(textWidget.overflow, isNull);
          expect(textWidget.maxLines, isNull);
          expect(textWidget.softWrap, isNot(isFalse));

          final labelContext = tester.element(labelFinder);
          expect(
            MediaQuery.textScalerOf(labelContext).scale(12.0),
            closeTo(12.0 * expectedScale, 0.01),
            reason: 'Giữ nguyên cỡ chữ trợ năng ở tab $i',
          );

          final rect = tester.getRect(labelFinder);
          labelRects.add(rect);
          expect(rect.left, greaterThanOrEqualTo(slotRect.left));
          expect(rect.right, lessThanOrEqualTo(slotRect.right));
          expect(rect.top, greaterThanOrEqualTo(iconRects[i].bottom));
          expect(rect.bottom, lessThanOrEqualTo(barRect.bottom));
        }

        for (var i = 1; i < labelRects.length; i++) {
          expect(
            labelRects[i].top,
            closeTo(labelRects[0].top, 0.01),
            reason: 'Mép trên nhãn tab $i phải thẳng hàng với tab 0',
          );
        }
      }

      // 1. Mặc định 411.43x914.29 dp (Medium_Phone), font 100%.
      tester.view.devicePixelRatio = 2.625;
      tester.view.physicalSize = const Size(1080, 2400);
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final fixture = _Phase2Fixture();
      await _signIn(tester, fixture);
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        0,
      );
      expectNavGeometry(expectedScale: 1.0);

      // 2. Màn hẹp 320x568 dp, font 145%.
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(320, 568);
      tester.platformDispatcher.textScaleFactorTestValue = 1.45;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();

      expectNavGeometry(expectedScale: 1.45);

      // Chuyển đủ 4 tab và bấm Back về Trang chủ ở 320x568 chữ 145%, icon luôn căn đều.
      await tapKey(tester, 'render_tab_categories');
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        1,
      );
      expectNavGeometry(expectedScale: 1.45);

      await tapKey(tester, 'render_tab_orders');
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        2,
      );
      expectNavGeometry(expectedScale: 1.45);

      await tapKey(tester, 'render_tab_profile');
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        3,
      );
      expectNavGeometry(expectedScale: 1.45);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        0,
      );
      expectNavGeometry(expectedScale: 1.45);
      expect(tester.takeException(), isNull);
    },
  );
}
