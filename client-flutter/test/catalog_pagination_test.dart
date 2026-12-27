import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:dichoho/models/market.dart';
import 'package:dichoho/screens/product_list_page.dart';
import 'auth_test_support.dart';
import 'catalog_test_support.dart';

const _moreKey = ValueKey('load_more_products');
const _listKey = ValueKey('product_list');
const _lastId = '40000000-0000-4000-8000-000000000021';

List<Map<String, dynamic>> firstPage({String stallId = stallOne}) => [
  for (var i = 1; i <= 20; i++)
    productJson(
      id: '40000000-0000-4000-8000-${i.toString().padLeft(12, '0')}',
      name: 'Trang một $i',
      stallId: stallId,
    ),
];
List<http.Request> productRequests(CatalogFixture f) =>
    f.requests.where((r) => r.url.path.endsWith('/products')).toList();
Widget catalog(CatalogFixture f, {String marketId = marketOne}) => MaterialApp(
  home: ProductListPage(
    market: Market.fromJson(marketJson(id: marketId)),
    catalog: f.services,
  ),
);

Future<CatalogFixture> openCatalog(
  WidgetTester tester,
  FutureOr<http.Response> Function(http.Request) products, {
  List<Map<String, dynamic>> Function()? stalls,
}) async {
  final f = CatalogFixture();
  addTearDown(f.dispose);
  final initialized = f.initialize((r) {
    if (r.url.path.endsWith('/stalls')) {
      return catalogResponse(
        stalls?.call() ??
            [
              stallJson(
                marketId: r.url.queryParameters['marketId'] ?? marketOne,
              ),
            ],
      );
    }
    return products(r);
  });
  await tester.pump();
  await initialized;
  await tester.pumpWidget(catalog(f));
  await tester.pumpAndSettle();
  return f;
}

Future<void> revealMore(WidgetTester tester) async {
  await tester.scrollUntilVisible(
    find.byKey(_moreKey),
    450,
    scrollable: find.byType(Scrollable).first,
    maxScrolls: 40,
  );
  await tester.pumpAndSettle();
}

Future<void> revealFirst(WidgetTester tester) async {
  await tester.scrollUntilVisible(
    find.byKey(const ValueKey('product_$productOne')),
    -450,
    scrollable: find.byType(Scrollable).first,
    maxScrolls: 40,
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'Trang đầu toàn gian hàng khóa vẫn có Tải thêm và tìm thấy hàng trang sau',
    (tester) async {
      final f = await openCatalog(
        tester,
        (r) => r.url.queryParameters['page'] == '2'
            ? productPageResponse(
                [
                  productJson(
                    id: _lastId,
                    name: 'Hàng còn khả dụng',
                    stallId: stallTwo,
                  ),
                ],
                page: 2,
                total: 21,
              )
            : productPageResponse(firstPage(), total: 21),
        stalls: () => [stallJson(status: 'locked'), stallJson(id: stallTwo)],
      );
      expect(
        find.text('Chưa có sản phẩm trong phạm vi đã chọn.'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('product_$productOne')), findsNothing);
      await revealMore(tester);
      await tester.tap(find.byKey(_moreKey));
      await tester.pumpAndSettle();
      expect(find.text('Hàng còn khả dụng'), findsOneWidget);
      expect(find.byKey(_moreKey), findsNothing);
      expect(
        productRequests(f).map((r) => r.url.queryParameters['page']).toList(),
        ['1', '2'],
      );
      expect(
        f.requests.where((r) => r.url.path.endsWith('/stalls')),
        hasLength(2),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Tổng server đổi khi tải thêm: giữ trang trước, không ghép dữ liệu lệch snapshot',
    (tester) async {
      final f = await openCatalog(
        tester,
        (r) => r.url.queryParameters['page'] == '2'
            ? productPageResponse(
                [
                  productJson(id: _lastId, name: 'Không được ghép 21'),
                  productJson(
                    id: '40000000-0000-4000-8000-000000000022',
                    name: 'Không được ghép 22',
                  ),
                ],
                page: 2,
                total: 22,
              )
            : productPageResponse(firstPage(), total: 21),
      );
      await revealMore(tester);
      await tester.tap(find.byKey(_moreKey));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Không tải được trang tiếp theo'),
        findsOneWidget,
      );
      expect(find.text('Thử tải thêm'), findsOneWidget);
      expect(find.text('Không được ghép 21'), findsNothing);
      expect(find.text('Không được ghép 22'), findsNothing);
      await revealFirst(tester);
      expect(find.text('Trang một 1'), findsOneWidget);
      expect(
        productRequests(f).map((r) => r.url.queryParameters['page']).toList(),
        ['1', '2'],
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Rời màn hình khi trang sau còn chờ không setState sau dispose', (
    tester,
  ) async {
    final pending = Completer<http.Response>();
    final f = await openCatalog(
      tester,
      (r) => r.url.queryParameters['page'] == '2'
          ? pending.future
          : productPageResponse(firstPage(), total: 21),
    );
    await revealMore(tester);
    await tester.tap(find.byKey(_moreKey));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: Text('Đã rời danh mục'))),
    );
    pending.complete(
      productPageResponse(
        [productJson(id: _lastId, name: 'Phản hồi sau dispose')],
        page: 2,
        total: 21,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Đã rời danh mục'), findsOneWidget);
    expect(find.text('Phản hồi sau dispose'), findsNothing);
    expect(productRequests(f), hasLength(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Đổi chợ khi tải thêm: trở về trang 1 đúng chợ và bỏ trang cũ đến muộn',
    (tester) async {
      final pending = Completer<http.Response>();
      final f = await openCatalog(tester, (r) {
        if (r.url.queryParameters['marketId'] == marketTwo) {
          return productPageResponse([
            productJson(marketId: marketTwo, name: 'Hàng chợ mới'),
          ]);
        }
        return r.url.queryParameters['page'] == '2'
            ? pending.future
            : productPageResponse(firstPage(), total: 21);
      });
      await revealMore(tester);
      await tester.tap(find.byKey(_moreKey));
      await tester.pump();
      await tester.pumpWidget(catalog(f, marketId: marketTwo));
      await tester.pumpAndSettle();
      pending.complete(
        productPageResponse(
          [productJson(id: _lastId, name: 'Hàng chợ cũ đến muộn')],
          page: 2,
          total: 21,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Hàng chợ mới'), findsOneWidget);
      expect(find.text('Hàng chợ cũ đến muộn'), findsNothing);
      expect(find.byKey(_moreKey), findsNothing);
      expect(productRequests(f).last.url.queryParameters, {
        'marketId': marketTwo,
        'page': '1',
        'limit': '20',
      });
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    '401 khi tải thêm che cả trang cũ, xóa token và không cho gửi tiếp',
    (tester) async {
      final f = await openCatalog(
        tester,
        (r) => r.url.queryParameters['page'] == '2'
            ? jsonResponse({'error': 'Invalid authentication token'}, 401)
            : productPageResponse(firstPage(), total: 21),
      );
      await revealMore(tester);
      await tester.tap(find.byKey(_moreKey));
      await tester.pumpAndSettle();
      expect(f.session.accessToken, isNull);
      expect(f.tokens.token, isNull);
      expect(find.byType(ProductListPage), findsOneWidget);
      expect(find.byKey(_listKey), findsNothing);
      expect(find.byKey(_moreKey), findsNothing);
      expect(find.byType(TextField), findsNothing);
      expect(find.textContaining('Trang một'), findsNothing);
      expect(productRequests(f), hasLength(2));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Nhấn Tải thêm liên tiếp trước khi dựng frame chỉ gửi một request trang sau',
    (tester) async {
      final pending = Completer<http.Response>();
      final f = await openCatalog(
        tester,
        (r) => r.url.queryParameters['page'] == '2'
            ? pending.future
            : productPageResponse(firstPage(), total: 21),
      );
      await revealMore(tester);
      await tester.tap(find.byKey(_moreKey));
      await tester.tap(find.byKey(_moreKey));
      await tester.pump();
      expect(
        productRequests(f).where((r) => r.url.queryParameters['page'] == '2'),
        hasLength(1),
      );
      pending.complete(
        productPageResponse(
          [productJson(id: _lastId, name: 'Trang sau duy nhất')],
          page: 2,
          total: 21,
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Trang sau duy nhất'),
        250,
        scrollable: find.byType(Scrollable).first,
        maxScrolls: 40,
      );
      expect(find.text('Trang sau duy nhất'), findsOneWidget);
      expect(find.byKey(_moreKey), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'created_at bằng nhau, trang sau lặp ID: giữ trang trước và retry không nhân đôi',
    (tester) async {
      var duplicate = true;
      final f = await openCatalog(tester, (r) {
        if (r.url.queryParameters['page'] != '2') {
          return productPageResponse(
            firstPage()
                .map((row) => row..['created_at'] = '2026-11-01T00:00:00Z')
                .toList(),
            total: 21,
          );
        }
        return productPageResponse(
          [
            productJson(
              id: duplicate ? productOne : _lastId,
              name: 'Trang sau đã ổn định',
            )..['created_at'] = '2026-11-01T00:00:00Z',
          ],
          page: 2,
          total: 21,
        );
      });
      await revealMore(tester);
      await tester.tap(find.byKey(_moreKey));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Không tải được trang tiếp theo'),
        findsOneWidget,
      );
      expect(find.text('Trang sau đã ổn định'), findsNothing);
      await revealFirst(tester);
      expect(find.byKey(const ValueKey('product_$productOne')), findsOneWidget);
      duplicate = false;
      await revealMore(tester);
      await tester.tap(find.byKey(_moreKey));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('product_$_lastId')),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Trang sau đã ổn định'), findsOneWidget);
      expect(find.byKey(_moreKey), findsNothing);
      expect(productRequests(f).map((r) => r.url.queryParameters['page']), [
        '1',
        '2',
        '2',
      ]);
      await revealFirst(tester);
      expect(find.byKey(const ValueKey('product_$productOne')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Trang sau lọt chợ khác bị từ chối cả trang và giữ hàng đã tải', (
    tester,
  ) async {
    final f = await openCatalog(
      tester,
      (r) => r.url.queryParameters['page'] == '2'
          ? productPageResponse(
              [
                productJson(
                  id: _lastId,
                  marketId: marketTwo,
                  name: 'Hàng sai chợ',
                ),
              ],
              page: 2,
              total: 21,
            )
          : productPageResponse(firstPage(), total: 21),
    );
    await revealMore(tester);
    await tester.tap(find.byKey(_moreKey));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Không tải được trang tiếp theo'),
      findsOneWidget,
    );
    expect(find.text('Hàng sai chợ'), findsNothing);
    await revealFirst(tester);
    expect(find.text('Trang một 1'), findsOneWidget);
    expect(productRequests(f), hasLength(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Tổng server giảm khiến trang tiếp theo vượt totalPages: giữ trang trước và báo lỗi',
    (tester) async {
      final f = await openCatalog(
        tester,
        (r) => r.url.queryParameters['page'] == '2'
            ? productPageResponse([], page: 2, total: 20)
            : productPageResponse(firstPage(), total: 21),
      );
      await revealMore(tester);
      await tester.tap(find.byKey(_moreKey));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Không tải được trang tiếp theo'),
        findsOneWidget,
      );
      expect(find.text('Thử tải thêm'), findsOneWidget);
      await revealFirst(tester);
      expect(find.text('Trang một 1'), findsOneWidget);
      expect(
        productRequests(f).map((r) => r.url.queryParameters['page']).toList(),
        ['1', '2'],
      );
      expect(tester.takeException(), isNull);
    },
  );
}
