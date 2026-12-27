import 'package:dichoho/main_render_ui.dart';
import 'package:dichoho/screens/api_session_page.dart';
import 'package:dichoho/screens/cart_page.dart';
import 'package:dichoho/screens/catalog_product_detail_page.dart';
import 'package:dichoho/services/api_config.dart';
import 'package:dichoho/services/catalog_http_client.dart';
import 'package:dichoho/services/mock_market_service.dart';
import 'package:dichoho/services/mock_product_service.dart';
import 'package:dichoho/state/cart_controller.dart';
import 'package:dichoho/state/cart_scope.dart';
import 'package:dichoho/widgets/cart_button.dart';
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
const _productOut = '40000000-0000-4000-8000-000000000003';
const _productNotSelling = '40000000-0000-4000-8000-000000000004';

http.Response _cartCatalog(http.Request request) {
  final rawPath = request.url.path;
  final path = rawPath.startsWith('/root')
      ? rawPath.substring('/root'.length)
      : rawPath;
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
        name: 'Cải ngọt hữu cơ',
        price: '22000.00',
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
        price: '145000.00',
        stock: 8,
      ),
      'stall_name': 'Sạp Thịt B01',
    });
  }
  if (path == '/api/products/$_productOut') {
    return catalogResponse({
      ...productJson(
        id: _productOut,
        marketId: marketOne,
        stallId: stallOne,
        name: 'Rau hết tồn',
        price: '18000.00',
        stock: 0,
      ),
      'stall_name': 'Sạp Rau A01',
    });
  }
  if (path == '/api/products/$_productNotSelling') {
    return catalogResponse({
      ...productJson(
        id: _productNotSelling,
        marketId: marketOne,
        stallId: stallOne,
        name: 'Rau ngưng bán',
        price: '19000.00',
        stock: 10,
      ),
      'stall_name': 'Sạp Rau A01',
      'is_in_stock': false,
    });
  }
  if (path == '/api/products') {
    final stallId = request.url.queryParameters['stallId'];
    final items = <Map<String, dynamic>>[
      if (stallId == null || stallId == stallOne) ...[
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
        {
          ...productJson(
            id: _productOut,
            marketId: marketOne,
            stallId: stallOne,
            name: 'Rau hết tồn',
            price: '18000.00',
            stock: 0,
          ),
          'stall_name': 'Sạp Rau A01',
        },
        {
          ...productJson(
            id: _productNotSelling,
            marketId: marketOne,
            stallId: stallOne,
            name: 'Rau ngưng bán',
            price: '19000.00',
            stock: 10,
          ),
          'stall_name': 'Sạp Rau A01',
          'is_in_stock': false,
        },
      ],
      if (stallId == null || stallId == _stallTwo)
        {
          ...productJson(
            id: _productTwo,
            marketId: marketOne,
            stallId: _stallTwo,
            name: 'Thịt ba rọi',
            price: '145000.00',
            stock: 8,
          ),
          'stall_name': 'Sạp Thịt B01',
        },
    ];
    return productPageResponse(items);
  }
  return jsonResponse({'error': 'Unexpected path $path'}, 404);
}

Future<void> _signInRenderUi(
  WidgetTester tester,
  http.Response Function(http.Request) respond,
) async {
  await tester.pumpWidget(
    buildRenderUi(clientFactory: () => MockClient((r) async => respond(r))),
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
}

Future<void> _chooseMarketAndOpenProduct(
  WidgetTester tester, {
  String productId = productOne,
}) async {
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
  final list = find.byKey(const ValueKey('product_list'));
  await tester.scrollUntilVisible(
    find.byKey(ValueKey('product_$productId')),
    200,
    scrollable: find
        .descendant(of: list, matching: find.byType(Scrollable))
        .first,
  );
  await tapKey(tester, 'product_$productId');
}

Future<void> _scrollCartTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    220,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'Render UI: thêm món còn bán, mở giỏ đúng tên giá, tăng giảm, tạm tính, xóa, hoàn tác và Back',
    (tester) async {
      final writePaths = <String>[];
      await _signInRenderUi(tester, (r) {
        if (r.method != 'GET' && r.url.path != '/api/auth/login') {
          writePaths.add('${r.method} ${r.url.path}');
        }
        return _cartCatalog(r);
      });
      await _chooseMarketAndOpenProduct(tester);
      expect(find.byType(CatalogProductDetailPage), findsOneWidget);
      expect(find.byType(CartButton), findsOneWidget);

      await tapKey(tester, 'product_quantity_increase');
      expect(find.text('2 kg'), findsOneWidget);
      await tester.ensureVisible(
        find.byKey(const ValueKey('product_cart_note')),
      );
      await tester.enterText(
        find.byKey(const ValueKey('product_cart_note')),
        '  Chọn non  ',
      );
      await tapKey(tester, 'add_to_cart');
      expect(find.text('Đã thêm Cải ngọt hữu cơ vào giỏ.'), findsOneWidget);

      await tapKey(tester, 'open_cart');
      expect(find.byType(CartPage), findsOneWidget);
      expect(find.text('Giỏ hàng'), findsOneWidget);
      expect(find.text('Giỏ hàng · Demo'), findsNothing);
      expect(find.text('Chợ Bến Thành'), findsOneWidget);
      expect(find.text('Gian hàng: Sạp Rau A01'), findsOneWidget);
      expect(find.text('Cải ngọt hữu cơ'), findsOneWidget);
      expect(find.text('Giá: 22.000 ₫ / kg'), findsOneWidget);
      expect(find.textContaining('Giá mẫu'), findsNothing);
      expect(find.text('Số lượng: 2 kg'), findsOneWidget);
      expect(find.text('Ghi chú: Chọn non'), findsOneWidget);
      expect(find.text('Thành tiền: 44.000 ₫'), findsOneWidget);
      expect(find.byKey(const ValueKey('cart_total')), findsOneWidget);
      expect(find.text('Tạm tính tiền hàng: 44.000 ₫'), findsOneWidget);
      expect(find.byKey(const ValueKey('open_checkout')), findsNothing);
      await _scrollCartTo(
        tester,
        find.byKey(const ValueKey('api_cart_checkout_disabled_note')),
      );
      expect(
        find.byKey(const ValueKey('api_cart_checkout_disabled_note')),
        findsOneWidget,
      );

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('cart_increase_cart-1')),
        -220,
        scrollable: find.byType(Scrollable).first,
      );
      await tapKey(tester, 'cart_increase_cart-1');
      expect(find.text('Số lượng: 3 kg'), findsOneWidget);
      expect(find.text('Thành tiền: 66.000 ₫'), findsOneWidget);
      expect(find.text('Tạm tính tiền hàng: 66.000 ₫'), findsOneWidget);

      await tapKey(tester, 'cart_decrease_cart-1');
      expect(find.text('Số lượng: 2 kg'), findsOneWidget);
      await tapKey(tester, 'cart_note_cart-1');
      await tester.enterText(
        find.byKey(const ValueKey('edit_cart_note')),
        'Ít dập',
      );
      await tapKey(tester, 'save_cart_note');
      expect(find.text('Ghi chú: Ít dập'), findsOneWidget);

      // Xóa rồi hủy giữ nguyên dòng; xác nhận xóa và Hoàn tác ngay trong giỏ.
      await tapKey(tester, 'cart_delete_cart-1');
      expect(find.text('Xóa dòng hàng?'), findsOneWidget);
      expect(find.text('Xóa "Cải ngọt hữu cơ" khỏi giỏ hàng?'), findsOneWidget);
      await tester.tap(find.text('Hủy'));
      await tester.pumpAndSettle();
      expect(find.text('Cải ngọt hữu cơ'), findsOneWidget);

      await tapKey(tester, 'cart_delete_cart-1');
      await tapKey(tester, 'confirm_cart_delete');
      expect(find.text('Giỏ hàng đang trống.'), findsOneWidget);
      expect(find.text('Tạm tính tiền hàng: 0 ₫'), findsOneWidget);
      await tester.tap(find.text('Hoàn tác'));
      await tester.pumpAndSettle();
      expect(find.text('Cải ngọt hữu cơ'), findsOneWidget);
      expect(find.text('Số lượng: 2 kg'), findsOneWidget);
      expect(find.text('Ghi chú: Ít dập'), findsOneWidget);
      expect(find.text('Thành tiền: 44.000 ₫'), findsOneWidget);

      // Giảm về 1 rồi giảm tiếp: Back hộp thoại giữ hàng; xác nhận xóa rồi Back sang chi tiết vẫn Hoàn tác được.
      await tapKey(tester, 'cart_decrease_cart-1');
      expect(find.text('Số lượng: 1 kg'), findsOneWidget);
      await tapKey(tester, 'cart_decrease_cart-1');
      expect(find.text('Xóa dòng hàng?'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Số lượng: 1 kg'), findsOneWidget);

      await tapKey(tester, 'cart_decrease_cart-1');
      await tapKey(tester, 'confirm_cart_delete');
      expect(find.text('Giỏ hàng đang trống.'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(CatalogProductDetailPage), findsOneWidget);
      await tester.tap(find.text('Hoàn tác'));
      await tester.pumpAndSettle();

      // Back về tài khoản vẫn giữ đúng giỏ của phiên.
      for (final key in [
        'product_$productOne',
        'stall_$stallOne',
        'area_$areaOne',
        'api_selected_market',
      ]) {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byKey(ValueKey(key)), findsOneWidget);
      }
      await tapKey(tester, 'open_cart');
      expect(find.text('Cải ngọt hữu cơ'), findsOneWidget);
      expect(find.text('Số lượng: 1 kg'), findsOneWidget);
      expect(find.text('Tạm tính tiền hàng: 22.000 ₫'), findsOneWidget);
      expect(writePaths, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Render UI: món hết tồn hoặc ngừng bán bị khóa thêm vào giỏ', (
    tester,
  ) async {
    await _signInRenderUi(tester, _cartCatalog);
    await _chooseMarketAndOpenProduct(tester, productId: _productOut);
    final addOut = find.byKey(const ValueKey('add_to_cart'));
    await tester.scrollUntilVisible(
      addOut,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(addOut).onPressed, isNull);
    final unavailableText = find.textContaining(
      'không còn bán hoặc đã hết hàng',
    );
    await tester.scrollUntilVisible(
      unavailableText,
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(unavailableText, findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tapKey(tester, 'product_$_productNotSelling');
    final addStopped = find.byKey(const ValueKey('add_to_cart'));
    await tester.ensureVisible(addStopped);
    expect(tester.widget<FilledButton>(addStopped).onPressed, isNull);

    await tapKey(tester, 'open_cart');
    expect(find.text('Giỏ hàng đang trống.'), findsOneWidget);
    expect(find.text('Tạm tính tiền hàng: 0 ₫'), findsOneWidget);
  });

  testWidgets('Render UI: nhiều gian hàng cùng chợ và gộp dòng cùng ghi chú', (
    tester,
  ) async {
    await _signInRenderUi(tester, _cartCatalog);
    await _chooseMarketAndOpenProduct(tester, productId: productOne);
    await tester.ensureVisible(find.byKey(const ValueKey('product_cart_note')));
    await tester.enterText(
      find.byKey(const ValueKey('product_cart_note')),
      'Xanh',
    );
    await tapKey(tester, 'add_to_cart');
    await tester.enterText(
      find.byKey(const ValueKey('product_cart_note')),
      '  Xanh ',
    );
    await tapKey(tester, 'add_to_cart');
    await tester.enterText(
      find.byKey(const ValueKey('product_cart_note')),
      'Non',
    );
    await tapKey(tester, 'add_to_cart');

    // Sang gian hàng thứ hai cùng chợ.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tapKey(tester, 'stall_$_stallTwo');
    await tapKey(tester, 'product_$_productTwo');
    await tapKey(tester, 'add_to_cart');

    await tapKey(tester, 'open_cart');
    expect(find.text('Gian hàng: Sạp Rau A01'), findsOneWidget);
    expect(find.text('Số lượng: 2 kg'), findsOneWidget);
    await _scrollCartTo(tester, find.text('Gian hàng: Sạp Thịt B01'));
    expect(find.text('Gian hàng: Sạp Thịt B01'), findsOneWidget);
    expect(find.text('Thịt ba rọi'), findsOneWidget);
    expect(find.byKey(const ValueKey('cart_total')), findsOneWidget);
    expect(find.text('Tạm tính tiền hàng: 211.000 ₫'), findsOneWidget);

    // Sửa ghi chú dòng thứ 2 trùng "Xanh" sẽ gộp thành 3 kg.
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('cart_note_cart-2')),
      -220,
      scrollable: find.byType(Scrollable).first,
    );
    await tapKey(tester, 'cart_note_cart-2');
    await tester.enterText(
      find.byKey(const ValueKey('edit_cart_note')),
      'Xanh',
    );
    await tapKey(tester, 'save_cart_note');
    expect(find.text('Số lượng: 3 kg'), findsOneWidget);
    expect(find.text('Tạm tính tiền hàng: 211.000 ₫'), findsOneWidget);
  });

  testWidgets(
    'Render UI: đổi chợ xác nhận xóa giỏ, hủy/Back giữ giỏ và vô hiệu hoàn tác cũ',
    (tester) async {
      await _signInRenderUi(tester, _cartCatalog);
      await _chooseMarketAndOpenProduct(tester);
      await tapKey(tester, 'add_to_cart');
      for (var i = 0; i < 4; i++) {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }

      // Chọn lại cùng chợ không hỏi.
      await tapKey(tester, 'api_choose_market');
      await tapKey(tester, 'market_$marketOne');
      expect(find.text('Đổi chợ đang mua?'), findsNothing);
      expect(find.text('Chợ Bến Thành'), findsOneWidget);

      // Chọn chợ khác rồi Hủy giữ nguyên chợ và giỏ.
      await tapKey(tester, 'api_choose_market');
      await tapKey(tester, 'market_$marketTwo');
      expect(find.text('Đổi chợ đang mua?'), findsOneWidget);
      await tester.tap(find.text('Hủy'));
      await tester.pumpAndSettle();
      expect(find.text('Chợ Bến Thành'), findsOneWidget);

      // Chọn chợ khác rồi Back hộp thoại giữ nguyên chợ và giỏ.
      await tapKey(tester, 'api_choose_market');
      await tapKey(tester, 'market_$marketTwo');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Chợ Bến Thành'), findsOneWidget);

      // Xác nhận đổi chợ sẽ xóa giỏ và cập nhật tên chợ.
      await tapKey(tester, 'api_choose_market');
      await tapKey(tester, 'market_$marketTwo');
      await tapKey(tester, 'confirm_market_change');
      expect(find.text('Chợ Tân Định'), findsOneWidget);
      await tapKey(tester, 'open_cart');
      expect(find.text('Chợ Tân Định'), findsOneWidget);
      expect(find.text('Giỏ hàng đang trống.'), findsOneWidget);
      expect(find.text('Tạm tính tiền hàng: 0 ₫'), findsOneWidget);

      // Giỏ rỗng đổi lại chợ cũ không hiện hộp thoại xác nhận.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tapKey(tester, 'api_choose_market');
      await tapKey(tester, 'market_$marketOne');
      expect(find.text('Đổi chợ đang mua?'), findsNothing);
      expect(find.text('Chợ Bến Thành'), findsOneWidget);

      // Xóa món cuối rồi đổi chợ ngay -> ẩn SnackBar Hoàn tác và không phục hồi giỏ chợ cũ.
      await tapKey(tester, 'render_tab_categories');
      await tapKey(tester, 'area_$areaOne');
      await tapKey(tester, 'stall_$stallOne');
      await tapKey(tester, 'product_$productOne');
      await tapKey(tester, 'add_to_cart');
      await tapKey(tester, 'open_cart');
      await tapKey(tester, 'cart_delete_cart-2');
      await tapKey(tester, 'confirm_cart_delete');
      expect(find.text('Hoàn tác'), findsOneWidget);
      for (var i = 0; i < 5; i++) {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }
      await tapKey(tester, 'api_choose_market');
      await tapKey(tester, 'market_$marketTwo');
      expect(find.text('Hoàn tác'), findsNothing);
      await tapKey(tester, 'open_cart');
      expect(find.text('Chợ Tân Định'), findsOneWidget);
      expect(find.text('Giỏ hàng đang trống.'), findsOneWidget);
    },
  );

  testWidgets(
    'Render UI: kiểm tra lại phiên tạo giỏ mới, đăng xuất và 401 xóa giỏ cũ',
    (tester) async {
      var failWith401 = false;
      await _signInRenderUi(tester, (r) {
        if (failWith401 && r.url.path == '/api/markets') {
          return jsonResponse({}, 401);
        }
        return _cartCatalog(r);
      });
      await _chooseMarketAndOpenProduct(tester);
      await tapKey(tester, 'add_to_cart');
      for (var i = 0; i < 4; i++) {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }

      // Kiểm tra lại phiên (ở tab Cá nhân) tăng revision -> khởi tạo giỏ mới trống.
      await tapKey(tester, 'render_tab_profile');
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('session_recheck')),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      await tapKey(tester, 'session_recheck');
      await tapKey(tester, 'open_cart');
      expect(find.text('Giỏ hàng đang trống.'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tapKey(tester, 'render_tab_shopping');

      // Thêm lại hàng rồi đăng xuất (có hộp thoại xác nhận) và đăng nhập lại -> giỏ trống.
      await _chooseMarketAndOpenProduct(tester);
      await tapKey(tester, 'add_to_cart');
      for (var i = 0; i < 4; i++) {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await tapKey(tester, 'render_tab_profile');
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('session_logout')),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      await tapKey(tester, 'session_logout');
      await tapKey(tester, 'confirm_session_logout');
      expect(find.byKey(const ValueKey('login_submit')), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('login_email')),
        userJson()['email'] as String,
      );
      await tester.enterText(
        find.byKey(const ValueKey('login_password')),
        'test-only-value',
      );
      await tester.pumpAndSettle();
      await tapKey(tester, 'login_submit');
      await tapKey(tester, 'open_cart');
      expect(find.text('Giỏ hàng đang trống.'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // Thêm hàng rồi gặp 401 -> về đăng nhập và xóa giỏ phiên.
      await _chooseMarketAndOpenProduct(tester);
      await tapKey(tester, 'add_to_cart');
      for (var i = 0; i < 4; i++) {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }
      failWith401 = true;
      await tapKey(tester, 'api_choose_market');
      expect(find.byKey(const ValueKey('login_submit')), findsOneWidget);

      failWith401 = false;
      await tester.enterText(
        find.byKey(const ValueKey('login_email')),
        userJson()['email'] as String,
      );
      await tester.enterText(
        find.byKey(const ValueKey('login_password')),
        'test-only-value',
      );
      await tester.pumpAndSettle();
      await tapKey(tester, 'login_submit');
      await tapKey(tester, 'open_cart');
      expect(find.text('Giỏ hàng đang trống.'), findsOneWidget);
      expect(find.text('Tạm tính tiền hàng: 0 ₫'), findsOneWidget);
    },
  );

  testWidgets(
    'Giỏ phiên API tách biệt hoàn toàn với giỏ demo bên ngoài và transport khác',
    (tester) async {
      final demoCart = CartController();
      addTearDown(demoCart.dispose);
      final demoMarket = MockMarketService.sampleMarkets.first;
      demoCart.selectMarket(demoMarket);
      demoCart.add(
        market: demoMarket,
        product: MockProductService.sampleProducts.first,
        quantity: 2,
        note: 'Giỏ demo độc lập',
      );
      final demoRevisionBefore = demoCart.revision;

      final harness = SessionCatalogHarness(
        authHandler: (_) => jsonResponse({'user': userJson()}),
        catalogHandler: _cartCatalog,
      )..tokens.token = fixtureToken;
      final session = harness.createSession();
      addTearDown(session.dispose);
      await session.restoreSession();

      final otherTransport = CatalogHttpClient(
        client: MockClient((r) async => _cartCatalog(r)),
        config: ApiConfig(
          baseUri: Uri.parse('https://catalog.fixture.invalid/root/'),
        ),
        session: session,
      );
      addTearDown(otherTransport.close);

      await tester.pumpWidget(
        CartScope(
          controller: demoCart,
          child: MaterialApp(
            home: ApiSessionPage(
              session: session,
              catalogClientFactory: harness.createCatalog,
              enableCart: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Bên trong ApiSessionPage, CartScope.maybeOf trả null (không chạm giỏ demo hoặc giỏ API).
      final accountElement = tester.element(
        find.byKey(const ValueKey('api_selected_market')),
      );
      expect(CartScope.maybeOf(accountElement), isNull);
      expect(
        CartScope.maybeOfTransport(accountElement, otherTransport),
        isNull,
      );

      await _chooseMarketAndOpenProduct(tester);
      await tapKey(tester, 'add_to_cart');
      await tapKey(tester, 'open_cart');
      expect(find.text('Cải ngọt hữu cơ'), findsOneWidget);
      expect(find.text('Tạm tính tiền hàng: 22.000 ₫'), findsOneWidget);

      // Giỏ demo bên ngoài giữ nguyên 100%.
      expect(demoCart.revision, demoRevisionBefore);
      expect(demoCart.items.single.note, 'Giỏ demo độc lập');
      expect(demoCart.items.single.quantity, 2);
      expect(demoCart.market!.id, demoMarket.id);

      await tester.pumpWidget(const SizedBox());
      expect(harness.catalogTransports.single.closeCalls, 1);
    },
  );

  testWidgets('Render UI giỏ hàng ổn định trên màn hẹp 320x568 chữ 145%', (
    tester,
  ) async {
    setSmallScreen(tester);
    tester.platformDispatcher.textScaleFactorTestValue = 1.45;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      buildRenderUi(
        clientFactory: () => MockClient((r) async => _cartCatalog(r)),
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
    await _chooseMarketAndOpenProduct(tester);
    final noteField = find.byKey(const ValueKey('product_cart_note'));
    await tester.scrollUntilVisible(
      noteField,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: 220);
    await tester.pumpAndSettle();
    await tester.enterText(noteField, 'Ghi chú ngắn');
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    final addButton = find.byKey(const ValueKey('add_to_cart'));
    await tester.scrollUntilVisible(
      addButton,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tapKey(tester, 'add_to_cart');
    await tapKey(tester, 'open_cart');
    await _scrollCartTo(tester, find.byKey(const ValueKey('cart_note_cart-1')));
    await tapKey(tester, 'cart_note_cart-1');
    tester.view.viewInsets = const FakeViewPadding(bottom: 220);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('edit_cart_note')),
      'Chọn bó tươi',
    );
    await tapKey(tester, 'save_cart_note');
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(find.text('Ghi chú: Chọn bó tươi'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('CartPage phiên API bị chặn khi transport hết quyền truy cập', (
    tester,
  ) async {
    final harness = SessionCatalogHarness(
      authHandler: (_) => jsonResponse({'user': userJson()}),
      catalogHandler: _cartCatalog,
    )..tokens.token = fixtureToken;
    final session = harness.createSession();
    addTearDown(session.dispose);
    await session.restoreSession();
    final transport = harness.createCatalog(session);
    addTearDown(transport.close);
    final apiCart = CartController();
    addTearDown(apiCart.dispose);

    await tester.pumpWidget(
      CartScope(
        controller: apiCart,
        transport: transport,
        child: MaterialApp(home: CartPage(transport: transport)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Giỏ hàng'), findsOneWidget);

    await session.logout();
    await tester.pumpAndSettle();
    expect(find.textContaining('Phiên danh mục đã thay đổi'), findsOneWidget);
    expect(find.text('Tạm tính tiền hàng: 0 ₫'), findsNothing);
  });
}
