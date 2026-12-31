import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dichoho/main_render_ui.dart';
import 'package:dichoho/models/market.dart';
import 'package:dichoho/models/product.dart';
import 'package:dichoho/screens/cart_page.dart';
import 'package:dichoho/screens/catalog_product_detail_page.dart';
import 'package:dichoho/screens/customer_order_list_page.dart';
import 'package:dichoho/screens/render_order_confirm_page.dart';
import 'package:dichoho/services/mock_market_service.dart';
import 'package:dichoho/services/mock_product_service.dart';
import 'package:dichoho/state/cart_controller.dart';
import 'package:dichoho/state/cart_scope.dart';
import 'package:dichoho/widgets/cart_quantity_dialog.dart';
import 'package:dichoho/widgets/render_ui_surfaces.dart';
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

const _apiMarket = Market(
  id: marketOne,
  name: 'Chợ Bến Thành',
  address: 'Lê Lợi, Q1',
  status: 'active',
);

const _otherApiMarket = Market(
  id: marketTwo,
  name: 'Chợ Tân Định',
  address: 'Hai Bà Trưng, Q1',
  status: 'active',
);

Product _stockedProduct({
  String id = productOne,
  String marketId = marketOne,
  String stallId = stallOne,
  String stallName = 'Sạp Rau A01',
  String name = 'Cải ngọt hữu cơ',
  int priceVnd = 20000,
  String unit = 'kg',
  int? stockQuantity = 5,
  bool inStock = true,
}) => Product(
  id: id,
  marketId: marketId,
  stallId: stallId,
  stallName: stallName,
  name: name,
  priceVnd: priceVnd,
  unit: unit,
  description: 'Mô tả kiểm thử',
  inStock: inStock,
  status: 'approved',
  stallStatus: 'approved',
  stockQuantity: stockQuantity,
);

Map<String, dynamic> _createdOrderJson({int quantity = 1}) {
  final total = '${quantity * 20000}.00';
  final grand = '${quantity * 20000 + 15000}.00';
  return {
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
        deliveryFee: '15000.00',
        totalAmount: grand,
        status: 'pending',
        paymentStatus: 'pending',
        includeItemCount: false,
      ),
      'items': [
        {
          ...orderItemJson(
            orderId: _createdOrderId,
            marketId: marketOne,
            productId: productOne,
            stallId: stallOne,
            productName: 'Cải ngọt hữu cơ',
            unitPrice: '20000.00',
            quantity: quantity,
            lineTotal: total,
            note: null,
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
}

class _StockFixture {
  String stallOneStatus = 'approved';
  String stallTwoStatus = 'approved';
  int productOneStock = 5;
  int productTwoStock = 4;
  bool productOneInStock = true;
  bool productOneHidden404 = false;
  bool failProductOneNetwork = false;
  Completer<http.Response>? productOneGate;

  int stallGetCalls = 0;
  int productOneGetCalls = 0;
  int productTwoGetCalls = 0;
  int postOrderCalls = 0;
  Map<String, dynamic>? lastOrderPayload;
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
      stallGetCalls++;
      final mId = request.url.queryParameters['marketId'] ?? marketOne;
      if (mId == marketTwo) {
        return catalogResponse([
          {...stallJson(id: stallOne, marketId: marketTwo), 'name': 'Sạp TD'},
        ]);
      }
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
      productOneGetCalls++;
      if (productOneGate != null) {
        final gate = productOneGate!;
        productOneGate = null;
        return gate.future;
      }
      if (failProductOneNetwork) {
        throw const SocketException('stock.fixture.invalid offline');
      }
      if (productOneHidden404) {
        return jsonResponse({'error': 'Product not found'}, 404);
      }
      return catalogResponse({
        ...productJson(
          id: productOne,
          marketId: marketOne,
          stallId: stallOne,
          name: 'Cải ngọt hữu cơ',
          price: '20000.00',
          stock: productOneStock,
        ),
        'is_in_stock': productOneInStock && productOneStock > 0,
        'stall_name': 'Sạp Rau A01',
      });
    }
    if (path == '/api/products/$_productTwo') {
      productTwoGetCalls++;
      return catalogResponse({
        ...productJson(
          id: _productTwo,
          marketId: marketOne,
          stallId: _stallTwo,
          name: 'Thịt ba rọi',
          price: '120000.00',
          stock: productTwoStock,
        ),
        'is_in_stock': productTwoStock > 0,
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
              price: '20000.00',
              stock: productOneStock,
            ),
            'is_in_stock': productOneInStock && productOneStock > 0,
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
              stock: productTwoStock,
            ),
            'is_in_stock': productTwoStock > 0,
            'stall_name': 'Sạp Thịt B01',
          },
      ]);
    }
    if (request.method == 'POST' && path == '/api/orders') {
      postOrderCalls++;
      lastOrderPayload = jsonDecode(request.body) as Map<String, dynamic>;
      if (onPostOrder != null) return onPostOrder!(request);
      final items = lastOrderPayload!['items'] as List<dynamic>;
      final totalQty = items.fold<int>(
        0,
        (sum, e) => sum + ((e as Map<String, dynamic>)['quantity'] as int),
      );
      return jsonResponse(_createdOrderJson(quantity: totalQty), 201);
    }
    if (path == '/api/orders/mine') {
      return orderPageResponse(
        postOrderCalls > 0
            ? [
                orderSummaryJson(
                  id: _createdOrderId,
                  marketId: marketOne,
                  customerId: 'user-1',
                  subtotal: '20000.00',
                  deliveryFee: '15000.00',
                  totalAmount: '35000.00',
                ),
              ]
            : const [],
      );
    }
    return defaultCatalog(request);
  }
}

Future<void> _signInAndSelectMarket(
  WidgetTester tester,
  _StockFixture fixture, {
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
  await tester.ensureVisible(find.byKey(const ValueKey('login_email')));
  await tester.enterText(
    find.byKey(const ValueKey('login_email')),
    userJson()['email'] as String,
  );
  await tester.ensureVisible(find.byKey(const ValueKey('login_password')));
  await tester.enterText(
    find.byKey(const ValueKey('login_password')),
    'fixture-password',
  );
  await tester.pumpAndSettle();
  await tapKey(tester, 'login_submit');

  await tapKey(tester, 'api_choose_market');
  await tester.scrollUntilVisible(
    find.byKey(const ValueKey('market_$marketOne')),
    180,
    scrollable: find.byType(Scrollable).first,
  );
  await tapKey(tester, 'market_$marketOne');
}

Future<void> _openProductFromHome(
  WidgetTester tester, {
  required String productId,
}) async {
  final homeScroll = find.byType(Scrollable).first;
  await tester.scrollUntilVisible(
    find.byKey(ValueKey('product_$productId')),
    200,
    scrollable: homeScroll,
  );
  await tapKey(tester, 'product_$productId');
  expect(find.byType(CatalogProductDetailPage), findsOneWidget);
}

Future<void> _addLineOnDetail(
  WidgetTester tester, {
  int quantity = 1,
  String note = '',
}) async {
  final scroll = find.byType(Scrollable).first;
  // Đưa bộ chọn về 1 trước khi tăng nếu cần.
  for (var i = 0; i < 10; i++) {
    final dec = find.byKey(const ValueKey('product_quantity_decrease'));
    if (dec.evaluate().isEmpty) break;
    await tester.scrollUntilVisible(dec, 180, scrollable: scroll);
    final btn = tester.widget<IconButton>(dec);
    if (btn.onPressed == null) break;
    await tapKey(tester, 'product_quantity_decrease');
  }
  for (var i = 1; i < quantity; i++) {
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('product_quantity_increase')),
      180,
      scrollable: scroll,
    );
    await tapKey(tester, 'product_quantity_increase');
  }
  final noteField = find.byKey(const ValueKey('product_cart_note'));
  await tester.scrollUntilVisible(noteField, 180, scrollable: scroll);
  await tester.enterText(noteField, note);
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(
    find.byKey(const ValueKey('add_to_cart')),
    180,
    scrollable: scroll,
  );
  await tapKey(tester, 'add_to_cart');
  await tester.pump(const Duration(seconds: 5));
  await tester.pumpAndSettle();
}

Future<void> _fillConfirmAndSubmit(WidgetTester tester) async {
  final scroll = find
      .descendant(
        of: find.byKey(const ValueKey('render_order_confirm_scroll')),
        matching: find.byType(Scrollable),
      )
      .first;
  final addr = find.byKey(const ValueKey('order_delivery_address'));
  await tester.scrollUntilVisible(addr, -220, scrollable: scroll);
  await tester.enterText(addr, '42 Lê Lợi, Quận 1');
  await tester.pumpAndSettle();
  if (find.text('Chưa chọn khung giờ giao (bắt buộc)').evaluate().isNotEmpty) {
    await tester.ensureVisible(
      find.byKey(const ValueKey('open_delivery_slot_picker')),
    );
    await tapKey(tester, 'open_delivery_slot_picker');
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('slot_option_2026-12-26T10:00+07:00')),
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await tapKey(tester, 'slot_option_2026-12-26T10:00+07:00');
  }
  await tapKey(tester, 'submit_api_order');
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('Unit: validateCartQuantityInput (input/paste/số lớn/tồn kho)', () {
    const unbounded = CartLineQuantityBounds(
      currentLineQuantity: 2,
      currentTotalQuantity: 2,
      otherLinesQuantity: 0,
      stockLimit: null,
      maxAllowedForLine: null,
      maxTechnicalQuantity: 500000,
    );

    test('Từ chối rỗng, 0, âm, lẻ, chuỗi dán rác và số vượt giới hạn', () {
      for (final empty in ['', '   ', '\n\t']) {
        final r = validateCartQuantityInput(
          rawInput: empty,
          unit: 'kg',
          bounds: unbounded,
        );
        expect(r.isValid, isFalse);
        expect(r.failure, CartQuantityValidationFailure.empty);
      }
      for (final zero in ['0', '000', ' 0 ']) {
        final r = validateCartQuantityInput(
          rawInput: zero,
          unit: 'kg',
          bounds: unbounded,
        );
        expect(r.isValid, isFalse);
        expect(r.failure, CartQuantityValidationFailure.zero);
        expect(r.errorMessage, contains('Xóa'));
      }
      for (final neg in ['-1', '-25', '-0', '-1.5', '-2,3']) {
        final r = validateCartQuantityInput(
          rawInput: neg,
          unit: 'kg',
          bounds: unbounded,
        );
        expect(r.isValid, isFalse);
        expect(r.failure, CartQuantityValidationFailure.negative);
      }
      for (final dec in ['1.5', '1,5', '2.0', '0.5', '.5', '3.']) {
        final r = validateCartQuantityInput(
          rawInput: dec,
          unit: 'kg',
          bounds: unbounded,
        );
        expect(r.isValid, isFalse);
        expect(r.failure, CartQuantityValidationFailure.decimal);
      }
      for (final pasted in ['abc', '12kg', '1 2', '+5', '1e3', '5-2']) {
        final r = validateCartQuantityInput(
          rawInput: pasted,
          unit: 'kg',
          bounds: unbounded,
        );
        expect(r.isValid, isFalse);
        expect(r.failure, CartQuantityValidationFailure.invalidFormat);
      }
      final huge = validateCartQuantityInput(
        rawInput: '9999999999999999999999999',
        unit: 'kg',
        bounds: unbounded,
      );
      expect(huge.isValid, isFalse);
      expect(huge.failure, CartQuantityValidationFailure.exceedsTechnicalLimit);

      final subtotalOverflow = validateCartQuantityInput(
        rawInput: '500001',
        unit: 'kg',
        bounds: unbounded,
      );
      expect(subtotalOverflow.isValid, isFalse);
      expect(
        subtotalOverflow.failure,
        CartQuantityValidationFailure.exceedsSubtotalLimit,
      );

      final ok = validateCartQuantityInput(
        rawInput: ' 150 ',
        unit: 'kg',
        bounds: unbounded,
      );
      expect(ok.isValid, isTrue);
      expect(ok.quantity, 150);
    });

    test(
      'Kiểm tổng theo productId: chặn vượt, gợi ý áp mức tối đa và cho giảm khi giỏ đã vượt',
      () {
        // Tổng hiện tại = 2 + 2 = 4, tồn kho = 5 -> tối đa dòng này là 3.
        const multiLineBounds = CartLineQuantityBounds(
          currentLineQuantity: 2,
          currentTotalQuantity: 4,
          otherLinesQuantity: 2,
          stockLimit: 5,
          maxAllowedForLine: 3,
          maxTechnicalQuantity: 500000,
        );
        expect(
          validateCartQuantityInput(
            rawInput: '3',
            unit: 'kg',
            bounds: multiLineBounds,
          ).isValid,
          isTrue,
        );
        final exceeded = validateCartQuantityInput(
          rawInput: '4',
          unit: 'kg',
          bounds: multiLineBounds,
        );
        expect(exceeded.isValid, isFalse);
        expect(exceeded.failure, CartQuantityValidationFailure.exceedsStock);
        expect(exceeded.canOfferApplyMax, isTrue);
        expect(exceeded.maxApplyQuantity, 3);

        // Giỏ đã vượt tồn (4 + 3 = 7 > 5): giảm 4 -> 3 vẫn cho phép, giữ 4 hoặc tăng 5 bị chặn và gợi ý áp 2.
        const overStockBounds = CartLineQuantityBounds(
          currentLineQuantity: 4,
          currentTotalQuantity: 7,
          otherLinesQuantity: 3,
          stockLimit: 5,
          maxAllowedForLine: 2,
          maxTechnicalQuantity: 500000,
        );
        expect(
          validateCartQuantityInput(
            rawInput: '3',
            unit: 'kg',
            bounds: overStockBounds,
          ).isValid,
          isTrue,
        );
        final stayOver = validateCartQuantityInput(
          rawInput: '4',
          unit: 'kg',
          bounds: overStockBounds,
        );
        expect(stayOver.isValid, isFalse);
        expect(stayOver.canOfferApplyMax, isTrue);
        expect(stayOver.maxApplyQuantity, 2);

        // Tồn = 0 hoặc dòng khác đã chiếm hết tồn -> không gợi ý áp mức tối đa <= 0.
        const zeroMaxBounds = CartLineQuantityBounds(
          currentLineQuantity: 2,
          currentTotalQuantity: 7,
          otherLinesQuantity: 5,
          stockLimit: 5,
          maxAllowedForLine: 0,
          maxTechnicalQuantity: 500000,
        );
        final blockedNoMax = validateCartQuantityInput(
          rawInput: '3',
          unit: 'kg',
          bounds: zeroMaxBounds,
        );
        expect(blockedNoMax.isValid, isFalse);
        expect(blockedNoMax.canOfferApplyMax, isFalse);
        expect(blockedNoMax.maxApplyQuantity, isNull);
      },
    );
  });

  group('Controller: CartController kiểm tồn chung qua add/setQuantity/restore', () {
    late CartController cart;
    setUp(() => cart = CartController());
    tearDown(() => cart.dispose());

    test(
      'Gom nhiều dòng ghi chú: chạm tồn đạt, vượt tồn chặn ở add/setQuantity/restore',
      () {
        final p = _stockedProduct(stockQuantity: 5);
        cart.add(market: _apiMarket, product: p, quantity: 2, note: 'Xanh');
        cart.add(market: _apiMarket, product: p, quantity: 3, note: 'Non');
        expect(cart.totalQuantityForProduct(p.id), 5);

        // add vượt tồn bị chặn.
        expect(
          () => cart.add(
            market: _apiMarket,
            product: p,
            quantity: 1,
            note: 'Mới',
          ),
          throwsA(isA<CartStockExceededException>()),
        );
        expect(cart.items, hasLength(2));

        // setQuantity vượt tồn bị chặn, giữ ghi chú và tổng tiền.
        final lineA = cart.items.first;
        final lineB = cart.items.last;
        expect(
          () => cart.setQuantity(lineA.id, 3),
          throwsA(isA<CartStockExceededException>()),
        );
        expect(cart.itemById(lineA.id)!.quantity, 2);
        expect(cart.itemById(lineA.id)!.note, 'Xanh');
        expect(cart.totalVnd, 100000);

        // Xóa dòng B (3), tăng dòng A lên 4 -> Hoàn tác dòng B (4 + 3 > 5) bị chặn và giữ nguyên phiếu hoàn tác.
        final removalB = cart.remove(lineB.id)!;
        cart.setQuantity(lineA.id, 4);
        expect(
          () => cart.restore(removalB),
          throwsA(isA<CartStockExceededException>()),
        );
        expect(cart.items, hasLength(1));

        // Giảm dòng A xuống 2 -> Hoàn tác dòng B (2 + 3 = 5) thành công!
        cart.setQuantity(lineA.id, 2);
        expect(cart.restore(removalB), isTrue);
        expect(cart.items, hasLength(2));
        expect(cart.totalQuantityForProduct(p.id), 5);
      },
    );

    test(
      'Cho giảm dòng đang vượt tồn sau khi tồn kho thực tế giảm; syncVerifiedStock không tăng revision',
      () {
        final p = _stockedProduct(stockQuantity: 10);
        cart.add(market: _apiMarket, product: p, quantity: 4, note: 'A');
        cart.add(market: _apiMarket, product: p, quantity: 3, note: 'B');
        final revBefore = cart.revision;

        // Đồng bộ tồn mới = 5 (giỏ đang có 7): không đổi revision!
        cart.syncVerifiedStock(
          {p.id: 5},
          expectedMarketId: _apiMarket.id,
          expectedGeneration: cart.generation,
          expectedRevision: revBefore,
        );
        expect(cart.revision, revBefore);
        expect(cart.effectiveStockLimit(p.id, product: p), 5);

        // Đồng bộ sai generation / revision phải bị bỏ qua.
        cart.syncVerifiedStock(
          {p.id: 1},
          expectedMarketId: _apiMarket.id,
          expectedGeneration: cart.generation + 1,
        );
        cart.syncVerifiedStock(
          {p.id: 1},
          expectedMarketId: _apiMarket.id,
          expectedGeneration: cart.generation,
          expectedRevision: revBefore - 1,
        );
        expect(cart.effectiveStockLimit(p.id, product: p), 5);

        final lineA = cart.items.first;
        // Giảm 4 -> 3 (tổng vẫn 6 > 5) được phép để xử lý giỏ đã vượt!
        cart.setQuantity(lineA.id, 3);
        expect(cart.itemById(lineA.id)!.quantity, 3);
        // Tăng ngược 3 -> 4 bị chặn!
        expect(
          () => cart.setQuantity(lineA.id, 4),
          throwsA(isA<CartStockExceededException>()),
        );
        // Đổi chợ xóa luôn cache tồn cũ.
        cart.selectMarket(_otherApiMarket, clearExisting: true);
        expect(cart.effectiveStockLimit(p.id), isNull);
      },
    );

    test(
      'Demo giữ null stock và các chặn số hiện tại không bị giới hạn tồn',
      () {
        final demoMarket = MockMarketService.sampleMarkets.first;
        final demoProduct = MockProductService.sampleProducts.first;
        expect(demoProduct.stockQuantity, isNull);
        cart.add(market: demoMarket, product: demoProduct, quantity: 10);
        final id = cart.items.single.id;
        cart.setQuantity(id, 250);
        expect(cart.items.single.quantity, 250);
        expect(
          cart.effectiveStockLimit(demoProduct.id, product: demoProduct),
          isNull,
        );
        expect(
          () => cart.setQuantity(id, CartController.maxExactInteger),
          throwsA(isA<CartException>()),
        );
      },
    );
  });

  group('Widget: Nhập trực tiếp Demo, màn hẹp bàn phím, hủy/xóa/undo/ghi chú', () {
    testWidgets(
      'Demo CartPage: lỗi inline (rỗng/0/âm/lẻ/paste/số lớn), Hủy giữ cũ, lưu giữ ghi chú & cập nhật tổng, Xóa tách riêng, không rò Render',
      (tester) async {
        final cart = CartController();
        addTearDown(cart.dispose);
        final demoMarket = MockMarketService.sampleMarkets.first;
        final demoProduct = MockProductService.sampleProducts.first;
        cart.add(
          market: demoMarket,
          product: demoProduct,
          quantity: 2,
          note: 'Chọn lá non',
        );
        final id = cart.items.single.id;

        await tester.pumpWidget(
          CartScope(
            controller: cart,
            child: const MaterialApp(home: CartPage()),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(RenderSurfaceCard), findsNothing);
        expect(find.byType(RenderStatusStateView), findsNothing);

        await tapKey(tester, 'cart_quantity_$id');
        expect(
          find.byKey(const ValueKey('edit_cart_quantity')),
          findsOneWidget,
        );

        // Kiểm tra các lỗi inline (gồm dán chuỗi sai và số cực lớn) — không đóng hộp thoại, không xóa dòng.
        for (final invalid in [
          '',
          '0',
          '-3',
          '1.5',
          '2,5',
          '12abc',
          '999999999999999999999',
        ]) {
          await tester.enterText(
            find.byKey(const ValueKey('edit_cart_quantity')),
            invalid,
          );
          await tester.pumpAndSettle();
          await tapKey(tester, 'save_cart_quantity');
          expect(
            find.byKey(const ValueKey('cart_quantity_inline_error')),
            findsOneWidget,
            reason: 'Expected inline error for "$invalid"',
          );
          expect(cart.items.single.quantity, 2);
        }

        // Hủy giữ nguyên số cũ và ghi chú.
        await tester.enterText(
          find.byKey(const ValueKey('edit_cart_quantity')),
          '9',
        );
        await tapKey(tester, 'cancel_cart_quantity');
        expect(cart.items.single.quantity, 2);
        expect(cart.items.single.note, 'Chọn lá non');

        // Nhập số hợp lệ lớn (> 99, chứng minh Demo không có trần giả) -> giữ ghi chú, cập nhật tổng.
        await tapKey(tester, 'cart_quantity_$id');
        await tester.enterText(
          find.byKey(const ValueKey('edit_cart_quantity')),
          '120',
        );
        await tapKey(tester, 'save_cart_quantity');
        expect(cart.items.single.quantity, 120);
        expect(cart.items.single.note, 'Chọn lá non');
        expect(cart.totalVnd, 120 * demoProduct.priceVnd);
        expect(find.text('Số lượng: 120 kg'), findsOneWidget);
        expect(find.text('Ghi chú: Chọn lá non'), findsOneWidget);

        // Xóa vẫn tách riêng với xác nhận và Hoàn tác.
        await tapKey(tester, 'cart_delete_$id');
        await tapKey(tester, 'confirm_cart_delete');
        expect(cart.items, isEmpty);
        await tester.tap(find.text('Hoàn tác'));
        await tester.pumpAndSettle();
        expect(cart.items.single.quantity, 120);
        expect(cart.items.single.note, 'Chọn lá non');
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Màn hẹp 320x568 chữ 145% mở bàn phím: hộp thoại nhập số giữ đủ vùng nhập >=48dp, nút Lưu trên bàn phím, không overflow',
      (tester) async {
        setSmallScreen(tester);
        tester.platformDispatcher.textScaleFactorTestValue = 1.45;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        final cart = CartController();
        addTearDown(cart.dispose);
        final demoMarket = MockMarketService.sampleMarkets.first;
        final demoProduct = MockProductService.sampleProducts.first;
        cart.add(market: demoMarket, product: demoProduct, quantity: 3);
        final id = cart.items.single.id;

        await tester.pumpWidget(
          CartScope(
            controller: cart,
            child: const MaterialApp(home: CartPage()),
          ),
        );
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.byKey(ValueKey('cart_quantity_$id')),
          180,
          scrollable: find.byType(Scrollable).first,
        );
        await tapKey(tester, 'cart_quantity_$id');

        tester.view.viewInsets = const FakeViewPadding(bottom: 280);
        await tester.pumpAndSettle();

        final field = find.byKey(const ValueKey('edit_cart_quantity'));
        await tester.ensureVisible(field);
        await tester.pumpAndSettle();
        final viewport = find
            .ancestor(of: field, matching: find.byType(Scrollable))
            .first;
        final visible = tester
            .getRect(field)
            .intersect(tester.getRect(viewport));
        expect(visible.height, greaterThanOrEqualTo(48));

        final save = find.byKey(const ValueKey('save_cart_quantity'));
        expect(tester.getRect(save).bottom, lessThanOrEqualTo(288));

        await tester.enterText(field, '7');
        await tester.tap(save);
        await tester.pumpAndSettle();

        tester.view.resetViewInsets();
        await tester.pumpAndSettle();
        expect(cart.items.single.quantity, 7);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group(
    'Mock API Render: tồn kho ngoài/trong giỏ, áp mức tối đa có xác nhận, GET tồn/404/mạng/409/race',
    () {
      testWidgets(
        'Chốt tồn chung ở Chi tiết sản phẩm, thẻ ngoài giỏ và nhiều dòng ghi chú trong giỏ (áp mức tối đa có xác nhận)',
        (tester) async {
          final fixture = _StockFixture()..productOneStock = 5;
          await _signInAndSelectMarket(tester, fixture);

          // 1. Vào Chi tiết sản phẩm: thêm 2 kg (ghi chú Xanh), sau đó thử bấm + quá mức còn lại (3 kg).
          await _openProductFromHome(tester, productId: productOne);
          await _addLineOnDetail(tester, quantity: 2, note: 'Xanh');

          // Tăng số lượng muốn thêm: 1 -> 2 -> 3 (tổng 2+3=5 ok), bấm lần nữa bị chặn!
          final scroll = find.byType(Scrollable).first;
          await tester.scrollUntilVisible(
            find.byKey(const ValueKey('product_quantity_decrease')),
            -180,
            scrollable: scroll,
          );
          // Bộ chọn đang ở 2, tăng lên 3.
          await tapKey(tester, 'product_quantity_increase');
          expect(find.text('3 kg'), findsOneWidget);
          // Thử tăng lên 4 -> bị chặn (tổng 2 + 4 > 5), giữ nguyên 3 kg.
          await tapKey(tester, 'product_quantity_increase');
          expect(find.text('3 kg'), findsOneWidget);
          expect(find.textContaining('tồn kho hiện có (5 kg)'), findsOneWidget);

          // Thêm 2 kg nữa (ghi chú Non) -> tổng 4 kg (2 dòng).
          await _addLineOnDetail(tester, quantity: 2, note: 'Non');
          // Thử bấm + trên dòng có sẵn trên màn Chi tiết: tăng lên 5 ok, bấm tiếp bị chặn!
          await tester.scrollUntilVisible(
            find.byKey(const ValueKey('detail_increase_cart-1')),
            200,
            scrollable: scroll,
          );
          await tapKey(tester, 'detail_increase_cart-1');
          expect(find.text('Số lượng: 3 kg'), findsOneWidget);
          await tapKey(tester, 'detail_increase_cart-1');
          expect(find.text('Số lượng: 3 kg'), findsOneWidget);
          expect(
            find.textContaining('đã đạt tồn kho hiện có (5 kg)'),
            findsOneWidget,
          );
          await tester.scrollUntilVisible(
            find.byKey(const ValueKey('detail_cart_total_qty')),
            -220,
            scrollable: scroll,
          );
          expect(find.text('Trong giỏ: 5 kg'), findsOneWidget);

          // Quay lại Trang chủ: bấm + trên RenderProductCard cũng bị chặn chung (tổng 5/5).
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          await tester.scrollUntilVisible(
            find.byKey(const ValueKey('quick_add_product_$productOne')),
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await tapKey(tester, 'quick_add_product_$productOne');
          expect(
            find.textContaining('đã đạt tồn kho hiện có (5 kg)'),
            findsOneWidget,
          );

          // 2. Mở Giỏ hàng: giảm dòng 1 xuống 2 (tổng 4), mở nhập trực tiếp và nhập 10 -> gợi ý Áp mức tối đa (3 kg) có xác nhận!
          await tapKey(tester, 'open_cart');
          expect(find.byType(CartPage), findsOneWidget);
          await tester.scrollUntilVisible(
            find.byKey(const ValueKey('cart_decrease_cart-1')),
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await tapKey(tester, 'cart_decrease_cart-1');
          expect(find.text('Số lượng: 2 kg'), findsWidgets);

          await tapKey(tester, 'cart_quantity_cart-1');
          await tester.enterText(
            find.byKey(const ValueKey('edit_cart_quantity')),
            '10',
          );
          await tapKey(tester, 'save_cart_quantity');
          expect(
            find.byKey(const ValueKey('cart_quantity_inline_error')),
            findsOneWidget,
          );
          expect(
            find.byKey(const ValueKey('apply_max_cart_quantity')),
            findsOneWidget,
          );

          // Bấm Áp mức tối đa -> Hủy ở hộp thoại xác nhận phải giữ số cũ (2 kg).
          await tapKey(tester, 'apply_max_cart_quantity');
          expect(find.text('Xác nhận áp mức tối đa?'), findsOneWidget);
          await tapKey(tester, 'cancel_apply_max_quantity');
          // Vẫn ở hộp thoại nhập số, giỏ chưa đổi.
          expect(
            find.byKey(const ValueKey('edit_cart_quantity')),
            findsOneWidget,
          );

          // Bấm Áp mức tối đa -> Xác nhận -> cập nhật đúng 3 kg, giữ ghi chú Xanh, tổng tiền = 5 * 20.000 = 100.000 ₫.
          await tapKey(tester, 'apply_max_cart_quantity');
          await tapKey(tester, 'confirm_apply_max_quantity');
          expect(find.text('Số lượng: 3 kg'), findsOneWidget);
          expect(find.text('Ghi chú: Xanh'), findsOneWidget);
          expect(find.text('Tạm tính tiền hàng: 100.000 ₫'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );

      testWidgets(
        'Mở giỏ Render chỉ GET duy nhất sản phẩm thuộc sạp approved (bỏ qua sạp khóa C03) và xử lý tồn giảm -> tự giảm để mở khóa',
        (tester) async {
          final fixture = _StockFixture()
            ..productOneStock = 6
            ..productTwoStock = 4;
          await _signInAndSelectMarket(tester, fixture);

          // Thêm 2 dòng ghi chú khác nhau của productOne (sạp A01) và 1 dòng của _productTwo (sạp B01).
          await _openProductFromHome(tester, productId: productOne);
          await _addLineOnDetail(tester, quantity: 3, note: 'Xanh');
          await _addLineOnDetail(tester, quantity: 2, note: 'Non');
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();

          await tester.scrollUntilVisible(
            find.byKey(const ValueKey('quick_add_product_$_productTwo')),
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await tapKey(tester, 'quick_add_product_$_productTwo');

          // Trước khi mở giỏ: khóa Sạp B01 và hạ tồn productOne từ 6 xuống 4 (giỏ đang có 3 + 2 = 5).
          fixture
            ..stallTwoStatus = 'locked'
            ..productOneStock = 4
            ..productOneGetCalls = 0
            ..productTwoGetCalls = 0;

          await tapKey(tester, 'open_cart');
          expect(find.byType(CartPage), findsOneWidget);

          // Chỉ GET productOne đúng 1 lần (gom 2 dòng) và 0 lần cho _productTwo (sạp bị khóa theo C03)!
          expect(fixture.productOneGetCalls, 1);
          expect(fixture.productTwoGetCalls, 0);

          // Hiện cả banner sạp khóa lẫn banner tồn kho giảm, giữ nguyên giỏ và khóa nút tiếp tục.
          expect(
            find.byKey(const ValueKey('cart_locked_stalls_banner')),
            findsOneWidget,
          );
          await tester.scrollUntilVisible(
            find.byKey(const ValueKey('cart_stock_issues_banner')),
            180,
            scrollable: find.byType(Scrollable).first,
          );
          expect(
            find.byKey(const ValueKey('cart_stock_issues_banner')),
            findsOneWidget,
          );
          expect(
            tester
                .widget<FilledButton>(
                  find.byKey(const ValueKey('open_api_order_confirm')),
                )
                .onPressed,
            isNull,
          );

          // Bỏ món sạp khóa + giảm dòng 1 từ 3 xuống 2 (tổng 2+2=4 <= 4) -> hết cảnh báo và mở khóa!
          await tester.scrollUntilVisible(
            find.byKey(const ValueKey('cart_delete_cart-3')),
            220,
            scrollable: find.byType(Scrollable).first,
          );
          await tapKey(tester, 'cart_delete_cart-3');
          await tapKey(tester, 'confirm_cart_delete');

          await tester.scrollUntilVisible(
            find.byKey(const ValueKey('cart_decrease_cart-1')),
            -220,
            scrollable: find.byType(Scrollable).first,
          );
          await tapKey(tester, 'cart_decrease_cart-1');

          expect(
            find.byKey(const ValueKey('cart_locked_stalls_banner')),
            findsNothing,
          );
          expect(
            find.byKey(const ValueKey('cart_stock_issues_banner')),
            findsNothing,
          );
          expect(
            tester
                .widget<FilledButton>(
                  find.byKey(const ValueKey('open_api_order_confirm')),
                )
                .onPressed,
            isNotNull,
          );
        },
      );

      testWidgets(
        'Tồn về 0, món ẩn 404 và lỗi mạng khi kiểm tồn: giữ giỏ, khóa gửi (0 POST), không lộ hostname và cho thử lại',
        (tester) async {
          final fixture = _StockFixture()..productOneStock = 5;
          await _signInAndSelectMarket(tester, fixture);
          await tester.scrollUntilVisible(
            find.byKey(const ValueKey('quick_add_product_$productOne')),
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await tapKey(tester, 'quick_add_product_$productOne');

          // 1. Tồn kho giảm về 0 khi mở giỏ.
          fixture.productOneStock = 0;
          await tapKey(tester, 'open_cart');
          expect(
            find.byKey(const ValueKey('cart_stock_issues_banner')),
            findsOneWidget,
          );
          expect(find.textContaining('hết hàng'), findsWidgets);
          expect(
            tester
                .widget<FilledButton>(
                  find.byKey(const ValueKey('open_api_order_confirm')),
                )
                .onPressed,
            isNull,
          );

          // 2. Món bị ẩn (404) khi bấm kiểm tra lại.
          fixture
            ..productOneStock = 5
            ..productOneHidden404 = true;
          await tapKey(tester, 'cart_retry_stock_check');
          expect(
            find.byKey(const ValueKey('cart_stock_issues_banner')),
            findsOneWidget,
          );
          expect(
            find.textContaining('tạm ẩn hoặc không còn bán'),
            findsWidgets,
          );
          expect(
            find.byKey(const ValueKey('cart_locked_stalls_banner')),
            findsNothing,
          );
          expect(
            tester
                .widget<FilledButton>(
                  find.byKey(const ValueKey('open_api_order_confirm')),
                )
                .onPressed,
            isNull,
          );

          // 3. Lỗi mạng SocketException khi kiểm tồn: giữ giỏ, không lộ hostname, khóa gửi, thử lại hồi phục.
          fixture
            ..productOneHidden404 = false
            ..failProductOneNetwork = true;
          await tapKey(tester, 'cart_retry_stock_check');
          expect(
            find.byKey(const ValueKey('cart_stock_check_error')),
            findsOneWidget,
          );
          expect(find.textContaining('stock.fixture.invalid'), findsNothing);
          expect(
            find.byKey(const ValueKey('cart_locked_stalls_banner')),
            findsNothing,
          );
          expect(
            tester
                .widget<FilledButton>(
                  find.byKey(const ValueKey('open_api_order_confirm')),
                )
                .onPressed,
            isNull,
          );

          // Hồi phục mạng và tồn kho -> mở khóa đi tới xác nhận đặt đơn.
          fixture.failProductOneNetwork = false;
          await tapKey(tester, 'cart_retry_check_error');
          expect(
            find.byKey(const ValueKey('cart_stock_check_error')),
            findsNothing,
          );
          expect(
            tester
                .widget<FilledButton>(
                  find.byKey(const ValueKey('open_api_order_confirm')),
                )
                .onPressed,
            isNotNull,
          );
          expect(fixture.postOrderCalls, 0);
        },
      );

      testWidgets(
        'Kiểm tồn tươi trước khi POST chặn 0 POST khi tồn giảm đột ngột; chỉnh số lượng ngay trên xác nhận rồi đặt thành công',
        (tester) async {
          final fixture = _StockFixture()..productOneStock = 5;
          await _signInAndSelectMarket(tester, fixture);
          await _openProductFromHome(tester, productId: productOne);
          await _addLineOnDetail(tester, quantity: 3);
          await tapKey(tester, 'open_cart');
          await tapKey(tester, 'open_api_order_confirm');
          expect(find.byType(RenderOrderConfirmPage), findsOneWidget);

          // Tồn giảm xuống 2 ngay trước khi bấm Xác nhận đặt đơn -> chặn trước POST (0 POST)!
          fixture.productOneStock = 2;
          await _fillConfirmAndSubmit(tester);
          expect(fixture.postOrderCalls, 0);
          expect(find.byType(RenderOrderConfirmPage), findsOneWidget);
          expect(
            find.byKey(const ValueKey('checkout_stock_issues_banner')),
            findsOneWidget,
          );
          expect(
            find.byKey(const ValueKey('order_submit_error')),
            findsNothing,
          );

          // Chỉnh số lượng trực tiếp từ 3 xuống 2 ngay trên màn xác nhận -> mở khóa đặt đơn!
          final scroll = find
              .descendant(
                of: find.byKey(const ValueKey('render_order_confirm_scroll')),
                matching: find.byType(Scrollable),
              )
              .first;
          await tester.scrollUntilVisible(
            find.byKey(const ValueKey('edit_stock_item_cart-1')),
            220,
            scrollable: scroll,
          );
          await tapKey(tester, 'edit_stock_item_cart-1');
          await tapKey(tester, 'apply_max_cart_quantity');
          await tapKey(tester, 'confirm_apply_max_quantity');

          expect(
            find.byKey(const ValueKey('checkout_stock_issues_banner')),
            findsNothing,
          );
          await tapKey(tester, 'submit_api_order');
          expect(fixture.postOrderCalls, 1);
          expect(fixture.lastOrderPayload!['items'], [
            {'productId': productOne, 'quantity': 2},
          ]);
          expect(find.byType(CustomerOrderListPage), findsOneWidget);
        },
      );

      testWidgets(
        'POST 409 race: giữ giỏ, làm mới tồn và sạp qua GET, không đoán từ chuỗi lỗi 409 và không tự gửi lại',
        (tester) async {
          final fixture = _StockFixture()..productOneStock = 5;
          fixture.onPostOrder = (_) {
            // Trong cửa sổ race, tồn giảm còn 1 (sạp vẫn approved), nhưng chuỗi 409 cố tình gây nhiễu.
            fixture.productOneStock = 1;
            return jsonResponse({'error': 'Stall locked by race text'}, 409);
          };

          await _signInAndSelectMarket(tester, fixture);
          await _openProductFromHome(tester, productId: productOne);
          await _addLineOnDetail(tester, quantity: 3);
          await tapKey(tester, 'open_cart');
          await tapKey(tester, 'open_api_order_confirm');

          final stallsBefore = fixture.stallGetCalls;
          final productBefore = fixture.productOneGetCalls;
          await _fillConfirmAndSubmit(tester);

          // Không tự gửi lại (đúng 1 POST), giữ giỏ, làm mới cả sạp lẫn tồn qua GET.
          expect(fixture.postOrderCalls, 1);
          expect(fixture.stallGetCalls, greaterThan(stallsBefore));
          expect(fixture.productOneGetCalls, greaterThan(productBefore));
          expect(
            find.byKey(const ValueKey('order_submit_error')),
            findsOneWidget,
          );
          // Không đoán nhầm là sạp bị khóa từ chuỗi lỗi 409!
          expect(
            find.byKey(const ValueKey('checkout_locked_stalls_banner')),
            findsNothing,
          );
          // Hiển thị đúng tồn kho mới xác minh (còn 1 kg).
          expect(
            find.byKey(const ValueKey('checkout_stock_issues_banner')),
            findsOneWidget,
          );
          expect(find.textContaining('còn 1 kg'), findsOneWidget);
          expect(
            tester
                .widget<FilledButton>(
                  find.byKey(const ValueKey('submit_api_order')),
                )
                .onPressed,
            isNull,
          );
        },
      );

      testWidgets(
        'Phản hồi GET tồn kho muộn sau khi người dùng đã sửa giỏ bị bỏ qua, không áp lên giỏ mới',
        (tester) async {
          final fixture = _StockFixture()..productOneStock = 5;
          await _signInAndSelectMarket(tester, fixture);
          await _openProductFromHome(tester, productId: productOne);
          await _addLineOnDetail(tester, quantity: 2);

          // Giữ chậm GET tồn kho khi mở Giỏ hàng.
          final staleGate = Completer<http.Response>();
          fixture.productOneGate = staleGate;

          await tester.tap(find.byKey(const ValueKey('open_cart')));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 350));
          expect(
            find.byKey(const ValueKey('cart_verification_loading')),
            findsOneWidget,
          );

          // Trong lúc request cũ đang bay, người dùng tăng số lượng 2 -> 3 (đổi cart.revision).
          await tester.scrollUntilVisible(
            find.byKey(const ValueKey('cart_increase_cart-1')),
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await tapKey(tester, 'cart_increase_cart-1');
          expect(find.text('Số lượng: 3 kg'), findsOneWidget);

          // Phản hồi muộn từ revision cũ báo tồn = 1 phải bị bỏ qua hoàn toàn!
          expect(staleGate.isCompleted, isFalse);
          staleGate.complete(
            catalogResponse({
              ...productJson(
                id: productOne,
                marketId: marketOne,
                stallId: stallOne,
                name: 'Cải ngọt hữu cơ',
                price: '20000.00',
                stock: 1,
              ),
              'stall_name': 'Sạp Rau A01',
            }),
          );
          await tester.pumpAndSettle();
          expect(
            find.byKey(const ValueKey('cart_stock_issues_banner')),
            findsNothing,
          );
          expect(find.text('Số lượng: 3 kg'), findsOneWidget);
        },
      );

      testWidgets(
        'Render màn hẹp 320x568 chữ 145% mở bàn phím: nhập trực tiếp vượt tồn + xác nhận áp mức tối đa + Hoàn tác bị chặn khi vượt tồn',
        (tester) async {
          setSmallScreen(tester);
          tester.platformDispatcher.textScaleFactorTestValue = 1.45;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

          final fixture = _StockFixture()..productOneStock = 5;
          await _signInAndSelectMarket(tester, fixture);
          await _openProductFromHome(tester, productId: productOne);
          await _addLineOnDetail(tester, quantity: 2, note: 'Xanh');
          await _addLineOnDetail(tester, quantity: 2, note: 'Non');
          await tapKey(tester, 'open_cart');

          final cartScroll = find.byType(Scrollable).first;
          await tester.scrollUntilVisible(
            find.byKey(const ValueKey('cart_quantity_cart-1')),
            200,
            scrollable: cartScroll,
          );
          await tapKey(tester, 'cart_quantity_cart-1');

          // Mở bàn phím 280dp trên màn 320x568 145%: nhập 8 (vượt tồn 5) -> lỗi inline + Áp mức tối đa (3 kg) có xác nhận.
          tester.view.viewInsets = const FakeViewPadding(bottom: 280);
          await tester.pumpAndSettle();
          final field = find.byKey(const ValueKey('edit_cart_quantity'));
          await tester.ensureVisible(field);
          await tester.pumpAndSettle();
          final viewport = find
              .ancestor(of: field, matching: find.byType(Scrollable))
              .first;
          final visible = tester
              .getRect(field)
              .intersect(tester.getRect(viewport));
          expect(visible.height, greaterThanOrEqualTo(48));

          await tester.enterText(field, '8');
          await tester.pumpAndSettle();
          await tapKey(tester, 'save_cart_quantity');
          expect(
            find.byKey(const ValueKey('cart_quantity_inline_error')),
            findsOneWidget,
          );
          await tester.ensureVisible(
            find.byKey(const ValueKey('apply_max_cart_quantity')),
          );
          await tapKey(tester, 'apply_max_cart_quantity');
          tester.view.resetViewInsets();
          await tester.pumpAndSettle();
          await tapKey(tester, 'confirm_apply_max_quantity');

          // Tổng hiện tại 3 (Xanh) + 2 (Non) = 5. Xóa dòng Non (2), tăng dòng Xanh lên 4, rồi bấm Hoàn tác -> bị chặn vượt tồn!
          await tester.scrollUntilVisible(
            find.byKey(const ValueKey('cart_delete_cart-2')),
            200,
            scrollable: cartScroll,
          );
          await tapKey(tester, 'cart_delete_cart-2');
          await tapKey(tester, 'confirm_cart_delete');

          await tester.scrollUntilVisible(
            find.byKey(const ValueKey('cart_increase_cart-1')),
            -200,
            scrollable: cartScroll,
          );
          await tapKey(tester, 'cart_increase_cart-1');
          expect(find.text('Số lượng: 4 kg'), findsOneWidget);

          await tester.tap(find.text('Hoàn tác'));
          await tester.pumpAndSettle();
          expect(find.byKey(const ValueKey('cart_item_cart-2')), findsNothing);
          expect(find.textContaining('tồn kho hiện có (5 kg)'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );

      testWidgets(
        'Kiểm tồn tươi trước POST chặn 0 POST khi sản phẩm bất ngờ hết hàng (0), bị ẩn (404) hoặc lỗi mạng',
        (tester) async {
          final fixture = _StockFixture()..productOneStock = 5;
          await _signInAndSelectMarket(tester, fixture);
          await _openProductFromHome(tester, productId: productOne);
          await _addLineOnDetail(tester, quantity: 2);
          await tapKey(tester, 'open_cart');
          await tapKey(tester, 'open_api_order_confirm');

          // 1. Tồn kho đột ngột về 0 ngay trước khi bấm gửi -> 0 POST.
          fixture.productOneStock = 0;
          await _fillConfirmAndSubmit(tester);
          expect(fixture.postOrderCalls, 0);
          expect(
            find.byKey(const ValueKey('checkout_stock_issues_banner')),
            findsOneWidget,
          );
          expect(find.textContaining('hết hàng'), findsWidgets);

          // 2. Món đột ngột bị ẩn 404 -> 0 POST khi kiểm tra lại.
          fixture
            ..productOneStock = 5
            ..productOneHidden404 = true;
          await tapKey(tester, 'retry_stock_check');
          expect(fixture.postOrderCalls, 0);
          expect(
            find.byKey(const ValueKey('checkout_stock_issues_banner')),
            findsOneWidget,
          );
          expect(
            find.textContaining('tạm ẩn hoặc không còn bán'),
            findsWidgets,
          );

          // 3. Lỗi mạng khi kiểm tồn -> 0 POST, giữ giỏ, không lộ hostname, thử lại hồi phục.
          fixture
            ..productOneHidden404 = false
            ..failProductOneNetwork = true;
          await tapKey(tester, 'retry_stock_check');
          expect(fixture.postOrderCalls, 0);
          expect(
            find.byKey(const ValueKey('checkout_stock_check_error')),
            findsOneWidget,
          );
          expect(find.textContaining('stock.fixture.invalid'), findsNothing);
          expect(
            tester
                .widget<FilledButton>(
                  find.byKey(const ValueKey('submit_api_order')),
                )
                .onPressed,
            isNull,
          );

          fixture.failProductOneNetwork = false;
          await tapKey(tester, 'retry_stock_check_error');
          expect(
            find.byKey(const ValueKey('checkout_stock_check_error')),
            findsNothing,
          );
          expect(
            tester
                .widget<FilledButton>(
                  find.byKey(const ValueKey('submit_api_order')),
                )
                .onPressed,
            isNotNull,
          );
        },
      );
    },
  );
}
