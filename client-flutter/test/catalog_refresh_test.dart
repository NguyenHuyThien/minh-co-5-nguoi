import 'dart:async';
import 'package:dichoho/models/market.dart';
import 'package:dichoho/screens/market_area_page.dart';
import 'package:dichoho/screens/market_selection_page.dart';
import 'package:dichoho/screens/stall_list_page.dart';
import 'package:dichoho/screens/product_list_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'auth_test_support.dart';
import 'catalog_test_support.dart';

const _old = 'Danh mục trước khi làm mới';
const _new = 'Danh mục sau khi làm mới';
const _kept = 'Không làm mới được danh mục. Dữ liệu cũ được giữ lại.';
const _pages = <String, Widget Function(CatalogFixture)>{
  'chợ': _markets,
  'khu vực': _areas,
  'gian hàng': _stalls,
  'sản phẩm': _products,
};
Widget _markets(CatalogFixture f) => MarketSelectionPage(catalog: f.services);
Widget _areas(CatalogFixture f) =>
    MarketAreaPage(market: f.market, catalog: f.services);
Widget _stalls(CatalogFixture f) =>
    StallListPage(market: f.market, area: f.area, catalog: f.services);
Widget _products(CatalogFixture f) =>
    ProductListPage(market: f.market, stall: f.stall, catalog: f.services);

bool _verification(String page, http.Request r) =>
    page == 'sản phẩm' && r.url.path.endsWith('/stalls');
http.Response _data(
  String page, {
  String name = _old,
  bool empty = false,
  String marketId = marketOne,
}) {
  final row = switch (page) {
    'chợ' => marketJson(id: marketId),
    'khu vực' => areaJson(marketId: marketId),
    'gian hàng' => stallJson(marketId: marketId),
    _ => productJson(marketId: marketId),
  }..['name'] = name;
  return page == 'sản phẩm'
      ? productPageResponse(empty ? [] : [row])
      : catalogResponse(empty ? [] : [row]);
}

Future<CatalogFixture> _open(
  WidgetTester tester,
  Widget Function(CatalogFixture) page,
  FutureOr<http.Response> Function(http.Request) handler,
) async {
  final f = CatalogFixture();
  addTearDown(f.dispose);
  final initialized = f.initialize(handler);
  await tester.pump();
  await initialized;
  await tester.pumpWidget(MaterialApp(home: page(f)));
  await tester.pumpAndSettle();
  return f;
}

Future<void> _pull(WidgetTester tester) async {
  await tester.drag(find.byType(RefreshIndicator), const Offset(0, 400));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 250));
}

Future<void> _refresh(WidgetTester tester) =>
    tester.widget<RefreshIndicator>(find.byType(RefreshIndicator)).onRefresh();

const _last = '40000000-0000-4000-8000-000000000021';
List<Map<String, dynamic>> _firstPage() => [
  for (var i = 1; i <= 20; i++)
    productJson(
      id: '40000000-0000-4000-8000-${i.toString().padLeft(12, '0')}',
      name: 'Cũ $i',
    ),
];
Future<void> _scrollTo(WidgetTester tester, Key key, double step) async {
  await tester.scrollUntilVisible(
    find.byKey(key),
    step,
    scrollable: find.byType(Scrollable).first,
    maxScrolls: 60,
  );
  await tester.pump();
}

void main() {
  for (final entry in _pages.entries) {
    final page = entry.key;
    testWidgets(
      '$page: kéo danh sách ngắn, giữ dữ liệu lúc chờ và thay sau thành công',
      (tester) async {
        final pending = Completer<http.Response>();
        var calls = 0;
        await _open(tester, entry.value, (r) {
          if (_verification(page, r)) return catalogResponse([stallJson()]);
          calls++;
          return calls == 1 ? _data(page) : pending.future;
        });
        await _pull(tester);
        expect(calls, 2);
        expect(find.text(_old), findsOneWidget);
        pending.complete(_data(page, name: _new));
        await tester.pumpAndSettle();
        expect(find.text(_new), findsOneWidget);
        expect(find.text(_old), findsNothing);
        expect(find.text(_kept), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      '$page: lỗi refresh giữ dữ liệu, SnackBar; kéo lại được và không gọi chồng',
      (tester) async {
        var calls = 0;
        final pending = Completer<http.Response>();
        await _open(tester, entry.value, (r) {
          if (_verification(page, r)) return catalogResponse([stallJson()]);
          calls++;
          return switch (calls) {
            1 => _data(page),
            2 => pending.future,
            _ => _data(page, name: _new),
          };
        });
        final first = _refresh(tester);
        final second = _refresh(tester);
        await tester.pump();
        expect(calls, 2);
        pending.completeError(http.ClientException('PRIVATE'));
        await first;
        await second;
        await tester.pump();
        expect(find.text(_old), findsOneWidget);
        expect(find.text(_kept), findsOneWidget);
        expect(find.textContaining('PRIVATE'), findsNothing);
        await _refresh(tester);
        await tester.pump();
        expect(calls, 3);
        expect(find.text(_new), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('$page: danh sách rỗng vẫn kéo làm mới được', (tester) async {
      var calls = 0;
      await _open(tester, entry.value, (r) {
        if (_verification(page, r)) return catalogResponse([stallJson()]);
        return ++calls == 1
            ? _data(page, empty: true)
            : _data(page, name: _new);
      });
      await _pull(tester);
      await tester.pumpAndSettle();
      expect(calls, 2);
      expect(find.text(_new), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'Refresh 401 che dữ liệu cũ, xóa token và không báo giữ dữ liệu',
    (tester) async {
      var calls = 0;
      final f = await _open(
        tester,
        _markets,
        (_) => ++calls == 1
            ? _data('chợ')
            : jsonResponse({'error': 'Invalid authentication token'}, 401),
      );
      await _refresh(tester);
      await tester.pumpAndSettle();
      expect(f.tokens.token, isNull);
      expect(find.text(_old), findsNothing);
      expect(find.text(_kept), findsNothing);
      expect(find.byType(RefreshIndicator), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Refresh trả sai chợ giữ danh sách cũ, không hiển thị dữ liệu sai',
    (tester) async {
      var calls = 0;
      await _open(
        tester,
        _areas,
        (_) => ++calls == 1
            ? _data('khu vực')
            : _data('khu vực', marketId: marketTwo, name: 'Sai chợ'),
      );
      await _refresh(tester);
      await tester.pump();
      expect(find.text(_old), findsOneWidget);
      expect(find.text('Sai chợ'), findsNothing);
      expect(find.text(_kept), findsOneWidget);
    },
  );

  testWidgets(
    'Đổi chợ khi refresh đang chờ: bỏ response và SnackBar của phạm vi cũ',
    (tester) async {
      final pending = Completer<http.Response>();
      var calls = 0;
      final f = await _open(tester, _areas, (r) {
        calls++;
        if (r.url.path.contains(marketTwo)) {
          return _data('khu vực', marketId: marketTwo, name: 'Chợ mới');
        }
        return calls == 1 ? _data('khu vực') : pending.future;
      });
      final refreshing = _refresh(tester);
      await tester.pump();
      await tester.pumpWidget(
        MaterialApp(
          home: MarketAreaPage(
            market: Market.fromJson(marketJson(id: marketTwo)),
            catalog: f.services,
          ),
        ),
      );
      await tester.pumpAndSettle();
      pending.completeError(http.ClientException('late'));
      await refreshing;
      await tester.pumpAndSettle();
      expect(find.text('Chợ mới'), findsOneWidget);
      expect(find.text(_old), findsNothing);
      expect(find.text(_kept), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Back khi refresh đang chờ: không setState/SnackBar sau dispose',
    (tester) async {
      final pending = Completer<http.Response>();
      var calls = 0;
      final f = await _open(
        tester,
        _markets,
        (_) => ++calls == 1 ? _data('chợ') : pending.future,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.push<void>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => MarketSelectionPage(catalog: f.services),
                  ),
                ),
                child: const Text('Mở danh mục'),
              ),
            ),
          ),
        ),
      );
      calls = 0;
      await tester.tap(find.text('Mở danh mục'));
      await tester.pumpAndSettle();
      final refreshing = _refresh(tester);
      await tester.pageBack();
      await tester.pumpAndSettle();
      pending.completeError(http.ClientException('late'));
      await refreshing;
      await tester.pumpAndSettle();
      expect(find.text('Mở danh mục'), findsOneWidget);
      expect(find.text(_kept), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Tải đầu còn chờ không gọi chồng; sau lỗi đầu vẫn kéo để thử lại được',
    (tester) async {
      final pending = Completer<http.Response>();
      var calls = 0;
      final f = CatalogFixture();
      addTearDown(f.dispose);
      final initialized = f.initialize(
        (_) => ++calls == 1 ? pending.future : _data('chợ', name: _new),
      );
      await tester.pump();
      await initialized;
      await tester.pumpWidget(MaterialApp(home: _markets(f)));
      await tester.pump();
      final first = _refresh(tester);
      final second = _refresh(tester);
      expect(calls, 1);
      pending.complete(jsonResponse({'error': 'PRIVATE'}, 500));
      await first;
      await second;
      await tester.pumpAndSettle();
      expect(
        find.text('Không tải được danh sách chợ. Vui lòng thử lại.'),
        findsOneWidget,
      );
      await _pull(tester);
      await tester.pumpAndSettle();
      expect(calls, 2);
      expect(find.text(_new), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Làm mới thành công với mảng rỗng phải xóa danh sách cũ', (
    tester,
  ) async {
    var calls = 0;
    await _open(
      tester,
      _markets,
      (_) => ++calls == 1 ? _data('chợ') : _data('chợ', empty: true),
    );
    await _refresh(tester);
    await tester.pumpAndSettle();
    expect(find.text(_old), findsNothing);
    expect(find.text('Chưa có chợ đang hoạt động.'), findsOneWidget);
    expect(find.text(_kept), findsNothing);
  });

  testWidgets(
    'Sản phẩm đã tải hai trang: refresh lỗi giữ cả hai, thành công thay bằng trang 1',
    (tester) async {
      var mode = 'old';
      final f = await _open(tester, _products, (r) {
        if (_verification('sản phẩm', r)) return catalogResponse([stallJson()]);
        expect(r.url.queryParameters['marketId'], marketOne);
        expect(r.url.queryParameters['stallId'], stallOne);
        if (mode == 'error') return jsonResponse({'error': 'PRIVATE'}, 500);
        if (mode == 'new') {
          return productPageResponse([productJson(name: _new)]);
        }
        return r.url.queryParameters['page'] == '2'
            ? productPageResponse(
                [productJson(id: _last, name: 'Cũ 21')],
                page: 2,
                total: 21,
              )
            : productPageResponse(_firstPage(), total: 21);
      });
      await _scrollTo(tester, const ValueKey('load_more_products'), 450);
      await tester.tap(find.byKey(const ValueKey('load_more_products')));
      await tester.pumpAndSettle();
      await _scrollTo(tester, const ValueKey('product_$_last'), 300);
      expect(find.text('Cũ 21'), findsOneWidget);
      await _scrollTo(tester, const ValueKey('product_search'), -500);
      mode = 'error';
      await _refresh(tester);
      await tester.pump();
      expect(find.text(_kept), findsOneWidget);
      await _scrollTo(tester, const ValueKey('product_$_last'), 450);
      expect(find.text('Cũ 21'), findsOneWidget);
      expect(find.byKey(const ValueKey('load_more_products')), findsNothing);
      await _scrollTo(tester, const ValueKey('product_search'), -500);
      mode = 'new';
      await _refresh(tester);
      await tester.pumpAndSettle();
      expect(find.text(_new), findsOneWidget);
      expect(find.text('Cũ 1'), findsNothing);
      expect(find.byKey(const ValueKey('load_more_products')), findsNothing);
      expect(
        f.requests
            .where((r) => r.url.path.endsWith('/products'))
            .map((r) => r.url.queryParameters['page']),
        ['1', '2', '1', '1'],
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Đổi từ khóa trong lúc refresh: giữ query mới, bỏ items/metadata của refresh cũ',
    (tester) async {
      final pending = Completer<http.Response>();
      var refreshing = false;
      final f = await _open(tester, _products, (r) {
        if (_verification('sản phẩm', r)) return catalogResponse([stallJson()]);
        final query = r.url.queryParameters['search'];
        if (query == 'Mới') {
          return productPageResponse([productJson(name: _new)]);
        }
        return refreshing
            ? pending.future
            : productPageResponse([productJson(name: _old)]);
      });
      await tester.enterText(
        find.byKey(const ValueKey('product_search')),
        'Cũ',
      );
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      refreshing = true;
      final refresh = _refresh(tester);
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('product_search')),
        'Mới',
      );
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      pending.complete(productPageResponse(_firstPage(), total: 21));
      await refresh;
      await tester.pumpAndSettle();
      expect(find.text('Kết quả cho: Mới'), findsOneWidget);
      expect(find.text(_new), findsOneWidget);
      expect(find.text('Cũ 1'), findsNothing);
      expect(find.byKey(const ValueKey('load_more_products')), findsNothing);
      expect(find.text(_kept), findsNothing);
      expect(
        f.requests
            .where((r) => r.url.path.endsWith('/products'))
            .map((r) => r.url.queryParameters['search']),
        [null, 'Cũ', 'Cũ', 'Mới'],
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Refresh vô hiệu trang tải thêm đang chờ, response cũ không nối lại',
    (tester) async {
      final pending = Completer<http.Response>();
      var firstPageCalls = 0;
      await _open(tester, _products, (r) {
        if (_verification('sản phẩm', r)) return catalogResponse([stallJson()]);
        if (r.url.queryParameters['page'] == '2') return pending.future;
        return ++firstPageCalls == 1
            ? productPageResponse(_firstPage(), total: 21)
            : productPageResponse([productJson(name: _new)]);
      });
      await _scrollTo(tester, const ValueKey('load_more_products'), 450);
      await tester.tap(find.byKey(const ValueKey('load_more_products')));
      await tester.pump();
      await _refresh(tester);
      await tester.pumpAndSettle();
      pending.complete(
        productPageResponse(
          [productJson(id: _last, name: 'Đến muộn')],
          page: 2,
          total: 21,
        ),
      );
      await tester.pumpAndSettle();
      await _scrollTo(tester, const ValueKey('product_search'), -500);
      expect(find.text(_new), findsOneWidget);
      expect(find.text('Đến muộn'), findsNothing);
      expect(find.byKey(const ValueKey('load_more_products')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Refresh sản phẩm 403 giữ cache cũ, giữ token/phiên và hiện SnackBar',
    (tester) async {
      var calls = 0;
      final f = await _open(tester, _products, (r) {
        if (_verification('sản phẩm', r)) return catalogResponse([stallJson()]);
        return ++calls == 1
            ? _data('sản phẩm')
            : jsonResponse({'error': 'Account not active'}, 403);
      });
      await _refresh(tester);
      await tester.pump();
      expect(find.text(_old), findsOneWidget);
      expect(find.text(_kept), findsOneWidget);
      expect(f.tokens.token, fixtureToken);
      expect(f.tokens.clears, 0);
      expect(f.session.accessToken, fixtureToken);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Demo không có RefreshIndicator hoặc request HTTP', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: MarketSelectionPage()));
    await tester.pumpAndSettle();
    expect(find.byType(RefreshIndicator), findsNothing);
    expect(find.byKey(const ValueKey('market_scenario')), findsOneWidget);
  });
}
