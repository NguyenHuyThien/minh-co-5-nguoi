import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:dichoho/models/market.dart';
import 'package:dichoho/screens/market_selection_page.dart';
import 'package:dichoho/screens/market_area_page.dart';
import 'package:dichoho/screens/stall_list_page.dart';
import 'package:dichoho/screens/product_list_page.dart';
import 'package:dichoho/screens/catalog_product_detail_page.dart';
import 'package:dichoho/state/cart_controller.dart';
import 'package:dichoho/state/cart_scope.dart';
import 'package:dichoho/services/mock_market_service.dart';
import 'package:dichoho/services/mock_product_service.dart';
import 'package:dichoho/widgets/cart_button.dart';
import 'package:dichoho/widgets/catalog_product_image.dart';

import 'catalog_test_support.dart';

Future<CatalogFixture> ready(
  WidgetTester tester,
  FutureOr<http.Response> Function(http.Request) handler,
) async {
  final fixture = CatalogFixture();
  addTearDown(fixture.dispose);
  final initialized = fixture.initialize((r) {
    if (r.url.path.endsWith('/stalls') &&
        !r.url.queryParameters.containsKey('areaId')) {
      return catalogResponse([
        stallJson(marketId: r.url.queryParameters['marketId'] ?? marketOne),
      ]);
    }
    return handler(r);
  });
  await tester.pump();
  await initialized;
  return fixture;
}

Widget products(CatalogFixture f, {Market? market, bool whole = false}) =>
    MaterialApp(
      home: ProductListPage(
        market: market ?? f.market,
        stall: whole ? null : f.stall,
        catalog: f.services,
      ),
    );

// Bỏ các request xác minh gian hàng khỏi assertion luồng cũ; fixture vẫn ghi đủ.
List<http.Request> visibleRequests(CatalogFixture f) => f.requests
    .where(
      (r) =>
          !(r.url.path.endsWith('/stalls') &&
              !r.url.queryParameters.containsKey('areaId')),
    )
    .toList();
Future<void> submit(WidgetTester tester, String text) async {
  final field = find.byKey(const ValueKey('product_search'));
  await tester.ensureVisible(field);
  await tester.enterText(field, text);
  await tester.testTextInput.receiveAction(TextInputAction.search);
  await tester.pump();
}

void main() {
  testWidgets(
    'Chọn chợ HTTP: loading và Navigator trả Market, không đổi giỏ demo',
    (tester) async {
      final pending = Completer<http.Response>();
      final f = await ready(tester, (_) => pending.future);
      Market? selected;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  selected = await Navigator.push<Market>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => MarketSelectionPage(catalog: f.services),
                    ),
                  );
                },
                child: const Text('Mở danh mục'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Mở danh mục'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      pending.complete(catalogResponse([marketJson()]));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('market_scenario')), findsNothing);
      await tester.tap(
        find.byKey(
          const ValueKey('market_10000000-0000-4000-8000-000000000001'),
        ),
      );
      await tester.pumpAndSettle();
      expect(selected?.id, '10000000-0000-4000-8000-000000000001');
      expect(
        selected?.address,
        'Địa chỉ thử nghiệm 10000000-0000-4000-8000-000000000001',
      );
    },
  );

  testWidgets('Chợ HTTP rỗng, lỗi và thử lại không chuyển sang dữ liệu mock', (
    tester,
  ) async {
    var calls = 0;
    final f = await ready(tester, (_) {
      calls++;
      return calls == 1
          ? catalogResponse({'error': 'PRIVATE'}, 500)
          : catalogResponse([]);
    });
    await tester.pumpWidget(
      MaterialApp(home: MarketSelectionPage(catalog: f.services)),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('PRIVATE'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('market_retry')));
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(
      find.byKey(const ValueKey('market_10000000-0000-4000-8000-000000000001')),
      findsNothing,
    );
    expect(find.textContaining('Chưa có chợ'), findsOneWidget);
  });

  testWidgets(
    'Luồng khu vực → gian hàng → sản phẩm → chi tiết giữ HTTP và giỏ riêng',
    (tester) async {
      final f = await ready(tester, (r) {
        if (r.url.path.endsWith('/areas')) return catalogResponse([areaJson()]);
        if (r.url.path.endsWith('/stalls')) {
          return catalogResponse([
            stallJson(marketId: r.url.queryParameters['marketId'] ?? marketOne),
          ]);
        }
        if (r.url.path.endsWith(
          '/products/40000000-0000-4000-8000-000000000001',
        )) {
          return catalogResponse(
            productJson(name: 'Cải chi tiết', price: 21000, stock: 0),
          );
        }
        return productPageResponse([productJson()]);
      });
      final cart = CartController();
      addTearDown(cart.dispose);
      final demoMarket = MockMarketService.sampleMarkets.first;
      cart.selectMarket(demoMarket);
      cart.add(
        market: demoMarket,
        product: MockProductService.sampleProducts.first,
        note: 'Giữ nguyên',
      );
      final revision = cart.revision;
      await tester.pumpWidget(
        CartScope(
          controller: cart,
          child: MaterialApp(
            home: MarketAreaPage(market: f.market, catalog: f.services),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(CartButton), findsNothing);
      await tester.tap(
        find.byKey(const ValueKey('area_20000000-0000-4000-8000-000000000001')),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('R01'), findsOneWidget);
      await tester.tap(
        find.byKey(
          const ValueKey('stall_30000000-0000-4000-8000-000000000001'),
        ),
      );
      await tester.pumpAndSettle();
      final item = find.byKey(
        const ValueKey('product_40000000-0000-4000-8000-000000000001'),
      );
      await tester.ensureVisible(item);
      await tester.tap(item);
      await tester.pumpAndSettle();
      expect(find.byType(CatalogProductDetailPage), findsOneWidget);
      expect(find.text('Cải chi tiết'), findsOneWidget);
      expect(find.text('Giá: 21.000 ₫ / kg'), findsOneWidget);
      expect(find.text('Hết hàng'), findsOneWidget);
      expect(find.text('Chưa có ảnh sản phẩm'), findsOneWidget);
      expect(find.byType(CartButton), findsNothing);
      expect(find.textContaining('Thêm vào giỏ'), findsNothing);
      expect(cart.revision, revision);
      expect(cart.items.single.note, 'Giữ nguyên');
      expect(visibleRequests(f).map((r) => r.url.path).toList(), [
        '/root/api/markets/10000000-0000-4000-8000-000000000001/areas',
        '/root/api/stalls',
        '/root/api/products',
        '/root/api/products/40000000-0000-4000-8000-000000000001',
      ]);
      expect(visibleRequests(f)[1].url.queryParameters, {
        'marketId': '10000000-0000-4000-8000-000000000001',
        'areaId': '20000000-0000-4000-8000-000000000001',
      });
      expect(visibleRequests(f)[2].url.queryParameters, {
        'marketId': '10000000-0000-4000-8000-000000000001',
        'stallId': '30000000-0000-4000-8000-000000000001',
        'page': '1',
        'limit': '20',
      });
    },
  );

  testWidgets(
    'Tìm HTTP chỉ gửi khi Search, xóa q và tìm toàn chợ vẫn đúng chợ',
    (tester) async {
      final f = await ready(
        tester,
        (_) => productPageResponse([productJson()]),
      );
      await tester.pumpWidget(products(f));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('product_search')),
        '  cải & rau  ',
      );
      await tester.pumpAndSettle();
      expect(visibleRequests(f), hasLength(1));
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(visibleRequests(f).last.url.queryParameters, {
        'marketId': '10000000-0000-4000-8000-000000000001',
        'stallId': '30000000-0000-4000-8000-000000000001',
        'page': '1',
        'limit': '20',
        'search': 'cải & rau',
      });
      await tester.tap(find.byTooltip('Xóa tìm kiếm'));
      await tester.pumpAndSettle();
      expect(
        visibleRequests(f).last.url.queryParameters.containsKey('search'),
        isFalse,
      );
      final whole = find.byKey(const ValueKey('search_whole_market'));
      await tester.ensureVisible(whole);
      await tester.tap(whole);
      await tester.pumpAndSettle();
      expect(visibleRequests(f).last.url.queryParameters, {
        'marketId': '10000000-0000-4000-8000-000000000001',
        'page': '1',
        'limit': '20',
      });
      expect(find.byType(CartButton), findsNothing);
    },
  );

  testWidgets(
    'Nút Tìm kiếm, rỗng, lỗi, thử lại dùng từ đã gửi không dùng bản nháp',
    (tester) async {
      var fail = false;
      final f = await ready(
        tester,
        (_) => fail ? catalogResponse({}, 500) : productPageResponse([]),
      );
      await tester.pumpWidget(products(f, whole: true));
      await tester.pumpAndSettle();
      expect(
        find.text('Chưa có sản phẩm trong phạm vi đã chọn.'),
        findsOneWidget,
      );
      await tester.enterText(
        find.byKey(const ValueKey('product_search')),
        'rau',
      );
      fail = true;
      await tester.tap(find.byKey(const ValueKey('submit_product_search')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('product_search')),
        'bản nháp',
      );
      fail = false;
      final retry = find.text('Thử lại');
      await tester.ensureVisible(retry);
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(visibleRequests(f).last.url.queryParameters['search'], 'rau');
      expect(find.text('Không tìm thấy sản phẩm phù hợp.'), findsOneWidget);
    },
  );

  testWidgets('Response tìm kiếm cũ không ghi đè kết quả mới', (tester) async {
    final first = Completer<http.Response>();
    final second = Completer<http.Response>();
    final f = await ready(
      tester,
      (r) => switch (r.url.queryParameters['search']) {
        'A' => first.future,
        'B' => second.future,
        _ => productPageResponse([]),
      },
    );
    await tester.pumpWidget(products(f, whole: true));
    await tester.pumpAndSettle();
    await submit(tester, 'A');
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await submit(tester, 'B');
    second.complete(productPageResponse([productJson(name: 'Kết quả B')]));
    await tester.pumpAndSettle();
    first.complete(productPageResponse([productJson(name: 'Kết quả A')]));
    await tester.pumpAndSettle();
    expect(find.text('Kết quả B'), findsOneWidget);
    expect(find.text('Kết quả A'), findsNothing);
  });

  testWidgets('Đổi chợ trên cùng State xóa query, không hiện response chợ cũ', (
    tester,
  ) async {
    final pending = Completer<http.Response>();
    final f = await ready(
      tester,
      (r) =>
          r.url.queryParameters['marketId'] ==
              '10000000-0000-4000-8000-000000000001'
          ? pending.future
          : productPageResponse([
              productJson(
                marketId: '10000000-0000-4000-8000-000000000002',
                name: 'Hàng chợ 10000000-0000-4000-8000-000000000002',
              ),
            ]),
    );
    await tester.pumpWidget(products(f, whole: true));
    await tester.pump();
    await tester.enterText(
      find.byKey(const ValueKey('product_search')),
      'nháp',
    );
    await tester.pumpWidget(
      products(
        f,
        market: Market.fromJson(
          marketJson(id: '10000000-0000-4000-8000-000000000002'),
        ),
        whole: true,
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );
    pending.complete(
      productPageResponse([
        productJson(name: 'Hàng chợ 10000000-0000-4000-8000-000000000001'),
      ]),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Hàng chợ 10000000-0000-4000-8000-000000000002'),
      findsOneWidget,
    );
    expect(
      find.text('Hàng chợ 10000000-0000-4000-8000-000000000001'),
      findsNothing,
    );
    expect(visibleRequests(f).last.url.queryParameters, {
      'marketId': '10000000-0000-4000-8000-000000000002',
      'page': '1',
      'limit': '20',
    });
  });

  testWidgets(
    'Dữ liệu sai phạm vi báo lỗi cả lượt, không hiện một phần hoặc mock',
    (tester) async {
      final f = await ready(
        tester,
        (_) => productPageResponse([
          productJson(),
          productJson(
            id: '40000000-0000-4000-8000-000000000002',
            marketId: 'other',
            name: 'Không được lộ',
          ),
        ]),
      );
      await tester.pumpWidget(products(f));
      await tester.pumpAndSettle();
      expect(find.textContaining('Dữ liệu không thuộc'), findsOneWidget);
      expect(find.text('Không được lộ'), findsNothing);
      expect(
        find.byKey(
          const ValueKey('product_40000000-0000-4000-8000-000000000001'),
        ),
        findsNothing,
      );
      expect(find.text('Thử lại'), findsOneWidget);
    },
  );

  testWidgets('Khu vực HTTP loading, lỗi/thử lại và rỗng', (tester) async {
    final pending = Completer<http.Response>();
    var calls = 0;
    final f = await ready(
      tester,
      (_) => ++calls == 1 ? pending.future : catalogResponse([]),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: MarketAreaPage(market: f.market, catalog: f.services),
      ),
    );
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    pending.complete(catalogResponse({}, 500));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.text('Chưa có khu vực trong chợ này.'), findsOneWidget);
    expect(visibleRequests(f), hasLength(2));
  });

  testWidgets(
    'Gian hàng HTTP lỗi/thử lại, rỗng và chặn area sai chợ không gửi HTTP',
    (tester) async {
      var calls = 0;
      final f = await ready(
        tester,
        (_) => ++calls == 1 ? catalogResponse({}, 403) : catalogResponse([]),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: StallListPage(
            market: f.market,
            area: f.area,
            catalog: f.services,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Thử lại'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Chưa có gian hàng'), findsOneWidget);
      await tester.pumpWidget(
        MaterialApp(
          home: StallListPage(
            market: Market.fromJson(
              marketJson(id: '10000000-0000-4000-8000-000000000002'),
            ),
            area: f.area,
            catalog: f.services,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(visibleRequests(f), hasLength(2));
      expect(find.textContaining('Khu vực không thuộc'), findsOneWidget);
    },
  );

  testWidgets(
    'Chi tiết HTTP loading, 404/thử lại rồi đọc dữ liệu mới từ service',
    (tester) async {
      final pending = Completer<http.Response>();
      var calls = 0;
      final f = await ready(
        tester,
        (_) => ++calls == 1
            ? pending.future
            : catalogResponse(productJson(price: '19000.00')),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: CatalogProductDetailPage(
            market: f.market,
            productId: '40000000-0000-4000-8000-000000000001',
            service: f.services.products,
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      pending.complete(catalogResponse({}, 404));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Thử lại'));
      await tester.pumpAndSettle();
      expect(find.text('Giá: 19.000 ₫ / kg'), findsOneWidget);
      expect(calls, 2);
    },
  );

  testWidgets(
    'Logout che ngay dữ liệu đã tải, phiên mới không dùng lại client cũ',
    (tester) async {
      final f = await ready(
        tester,
        (_) => productPageResponse([productJson()]),
      );
      await tester.pumpWidget(products(f));
      await tester.pumpAndSettle();
      expect(
        find.byKey(
          const ValueKey('product_40000000-0000-4000-8000-000000000001'),
        ),
        findsOneWidget,
      );
      final logout = f.session.logout();
      await tester.pump();
      await logout;
      await tester.pumpAndSettle();
      expect(
        find.byKey(
          const ValueKey('product_40000000-0000-4000-8000-000000000001'),
        ),
        findsNothing,
      );
      expect(find.byType(TextField), findsNothing);
      final login = f.session.login(
        email: 'next@example.invalid',
        password: 'fixture-only-password',
      );
      await tester.pump();
      await login;
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      expect(visibleRequests(f), hasLength(1));
    },
  );

  testWidgets('Dispose trước response không cập nhật widget đã đóng', (
    tester,
  ) async {
    final pending = Completer<http.Response>();
    final f = await ready(tester, (_) => pending.future);
    await tester.pumpWidget(products(f));
    await tester.pump();
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    pending.complete(productPageResponse([productJson()]));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('Màn hình nhỏ có bàn phím vẫn cuộn và gửi tìm kiếm được', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 600);
    tester.view.devicePixelRatio = 1;
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    final f = await ready(tester, (_) => productPageResponse([]));
    await tester.pumpWidget(products(f));
    await tester.pumpAndSettle();
    await submit(tester, 'rau');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(visibleRequests(f).last.url.queryParameters['search'], 'rau');
  });

  testWidgets(
    'Ảnh thiếu/sai URL dùng placeholder, ảnh bộ nhớ loading rồi lỗi',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: CatalogProductImage(url: 'file:///private.png')),
        ),
      );
      expect(find.text('Chưa có ảnh sản phẩm'), findsOneWidget);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CatalogProductImage(
              provider: MemoryImage(Uint8List.fromList([1, 2, 3])),
            ),
          ),
        ),
      );
      expect(
        find.byKey(const ValueKey('catalog_image_loading')),
        findsOneWidget,
      );
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 80));
      });
      await tester.pumpAndSettle();
      expect(find.text('Không tải được ảnh sản phẩm'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Ảnh fixture PNG giải mã thành công, không truy cập URL mạng', (
    tester,
  ) async {
    final bytes = File('test/fixtures/complaint_sample.png').readAsBytesSync();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: CatalogProductImage(provider: MemoryImage(bytes))),
      ),
    );
    expect(find.byKey(const ValueKey('catalog_image_loading')), findsOneWidget);
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('catalog_image_loading')), findsNothing);
    expect(find.text('Không tải được ảnh sản phẩm'), findsNothing);
    expect(find.byType(RawImage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Phân trang Tải thêm lỗi rồi thử lại giữ trang trước và đúng query',
    (tester) async {
      var fail = true;
      final f = await ready(tester, (r) {
        final page = int.parse(r.url.queryParameters['page'] ?? '1');
        if (page == 2 && fail) return catalogResponse({}, 500);
        return productPageResponse(
          page == 1
              ? [
                  for (var i = 1; i <= 20; i++)
                    productJson(
                      id: '40000000-0000-4000-8000-${i.toString().padLeft(12, '0')}',
                      name: 'Hàng $i',
                    ),
                ]
              : [
                  productJson(
                    id: '40000000-0000-4000-8000-000000000021',
                    name: 'Hàng 21',
                  ),
                ],
          page: page,
          total: 21,
        );
      });
      await tester.pumpWidget(products(f, whole: true));
      await tester.pumpAndSettle();
      final more = find.byKey(const ValueKey('load_more_products'));
      await tester.scrollUntilVisible(
        more,
        450,
        scrollable: find.byType(Scrollable).first,
        maxScrolls: 40,
      );
      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Không tải được trang tiếp theo'),
        findsOneWidget,
      );
      fail = false;
      await tester.ensureVisible(more);
      await tester.drag(
        find.byKey(const ValueKey('product_list')),
        const Offset(0, -200),
      );
      await tester.pumpAndSettle();
      await tester.tap(more);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Hàng 21'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Hàng 21'), findsOneWidget);
      expect(more, findsNothing);
      expect(
        visibleRequests(f).map((r) => r.url.queryParameters['page']).toList(),
        ['1', '2', '2'],
      );
      expect(
        visibleRequests(
          f,
        ).every((r) => r.url.queryParameters['marketId'] == marketOne),
        isTrue,
      );
    },
  );
  testWidgets('Response trang cũ sau Search không trộn vào kết quả mới', (
    tester,
  ) async {
    final pending = Completer<http.Response>();
    final f = await ready(tester, (r) {
      if (r.url.queryParameters['search'] == 'mới') {
        return productPageResponse([productJson(name: 'Kết quả mới')]);
      }
      if (r.url.queryParameters['page'] == '2') return pending.future;
      return productPageResponse([
        for (var i = 1; i <= 20; i++)
          productJson(
            id: '40000000-0000-4000-8000-${i.toString().padLeft(12, '0')}',
            name: 'Hàng $i',
          ),
      ], total: 21);
    });
    await tester.pumpWidget(products(f, whole: true));
    await tester.pumpAndSettle();
    final more = find.byKey(const ValueKey('load_more_products'));
    await tester.scrollUntilVisible(
      more,
      450,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 40,
    );
    await tester.tap(more);
    await tester.pump();
    final field = find.byKey(const ValueKey('product_search'));
    await tester.scrollUntilVisible(
      field,
      -450,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 40,
    );
    await submit(tester, 'mới');
    await tester.pumpAndSettle();
    pending.complete(
      productPageResponse(
        [productJson(id: productTwo, name: 'Trang cũ')],
        page: 2,
        total: 21,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Kết quả mới'), findsOneWidget);
    expect(find.text('Trang cũ'), findsNothing);
    expect(find.byKey(const ValueKey('load_more_products')), findsNothing);
  });
  testWidgets('Trang sau trùng ID không tạo dòng trùng và giữ nút thử lại', (
    tester,
  ) async {
    final f = await ready(
      tester,
      (r) => r.url.queryParameters['page'] == '2'
          ? productPageResponse(
              [productJson(name: 'Không được thêm')],
              page: 2,
              total: 21,
            )
          : productPageResponse([
              for (var i = 1; i <= 20; i++)
                productJson(
                  id: '40000000-0000-4000-8000-${i.toString().padLeft(12, '0')}',
                ),
            ], total: 21),
    );
    await tester.pumpWidget(products(f, whole: true));
    await tester.pumpAndSettle();
    final more = find.byKey(const ValueKey('load_more_products'));
    await tester.scrollUntilVisible(
      more,
      450,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 40,
    );
    await tester.tap(more);
    await tester.pumpAndSettle();
    expect(find.text('Không được thêm'), findsNothing);
    expect(
      find.textContaining('Không tải được trang tiếp theo'),
      findsOneWidget,
    );
    expect(find.text('Thử tải thêm'), findsOneWidget);
  });
}
