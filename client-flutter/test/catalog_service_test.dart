import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:dichoho/models/catalog_failure.dart';
import 'package:dichoho/models/product.dart';
import 'package:dichoho/models/product_page.dart';
import 'package:dichoho/models/stall.dart';

import 'package:dichoho/utils/catalog_json.dart';
import 'auth_test_support.dart';
import 'catalog_test_support.dart';

void main() {
  late CatalogFixture f;
  setUp(() => f = CatalogFixture());
  tearDown(() => f.dispose());
  final failure = throwsA(isA<CatalogFailure>());
  Product parse(Map<String, dynamic> j, {String status = 'approved'}) =>
      Product.fromJson(
        j,
        verifiedStall: Stall.fromJson(stallJson(status: status)),
      );

  test(
    'Product xác minh từ Stall riêng, không cần stall_status giả trong JSON',
    () {
      final p = parse(productJson());
      expect(p.marketId, marketOne);
      expect(p.stallStatus, 'approved');
      expect(p.unit, 'kg');
      expect(p.priceVnd, 18000);
      expect(p.inStock, isTrue);
      expect(productJson().containsKey('stall_status'), isFalse);
      expect(parse(productJson(), status: 'locked').inStock, isFalse);
      expect(
        parse(productJson(stock: 0)..['is_in_stock'] = true).inStock,
        isFalse,
      );
    },
  );
  test(
    'Schema Product thiếu/sai trường và sai quan hệ không sinh dữ liệu mặc định',
    () {
      for (final key in [
        'id',
        'market_id',
        'stall_id',
        'stall_name',
        'name',
        'price',
        'unit',
        'status',
        'stock_quantity',
        'is_in_stock',
      ]) {
        expect(() => parse(productJson()..remove(key)), failure, reason: key);
      }
      for (final patch in [
        {'stock_quantity': '3'},
        {'description': 1},
        {'is_in_stock': 1},
        {'status': 'unknown'},
        {'market_id': marketTwo},
        {'stall_id': stallTwo},
      ]) {
        expect(() => parse(productJson()..addAll(patch)), failure);
      }
    },
  );
  test(
    'Giá nguyên int/double/chuỗi đọc chính xác; từ chối phần lẻ/âm/tràn',
    () {
      for (final value in [
        18000,
        18000.0,
        '18000',
        '18000.00',
        ' 18000.000 ',
      ]) {
        expect(CatalogJson.price(value), 18000);
      }
      expect(CatalogJson.price('9007199254740991.00'), CatalogJson.exactLimit);
      for (final value in [
        null,
        true,
        '',
        -1,
        '-1',
        0.1,
        '18000.01',
        '1e4',
        double.nan,
        double.infinity,
        9007199254740992,
      ]) {
        expect(() => CatalogJson.price(value), failure);
      }
    },
  );
  test('Ảnh thiếu/sai URL dùng placeholder; URL HTTP hợp lệ được giữ', () {
    for (final value in [
      null,
      1,
      '',
      'file:///private.png',
      'https://user:secret@host.invalid/a.png',
    ]) {
      expect(parse(productJson()..['image_url'] = value).imageUrl, isNull);
    }
    expect(
      parse(
        productJson()..['image_url'] = 'https://image.invalid/a.png',
      ).imageUrl,
      'https://image.invalid/a.png',
    );
  });
  test('Danh sách chợ đọc data, status active, Bearer đúng prefix', () async {
    await f.initialize((r) {
      expect(r.url.path, '/root/api/markets');
      expect(r.url.queryParameters, {'status': 'active'});
      expect(r.headers['Authorization'], 'Bearer $fixtureToken');
      return catalogResponse([
        marketJson(),
        marketJson(id: marketTwo, status: 'inactive'),
      ]);
    });
    expect((await f.services.markets.getMarkets()).single.id, marketOne);
  });
  test(
    'Envelope sai shape/ID trùng/UUID sai không được fallback sang mảng cũ',
    () async {
      Object body = [];
      await f.initialize((_) => jsonResponse(body));
      for (final invalid in [
        [],
        {'data': null},
        {
          'data': [null],
        },
        {
          'data': [marketJson(), marketJson()],
        },
        {
          'data': [marketJson(id: 'm1')],
        },
        {
          'data': [marketJson()..['address'] = null],
        },
      ]) {
        body = invalid;
        await expectLater(f.services.markets.getMarkets(), failure);
      }
    },
  );
  test('Khu vực đúng chợ và sai chợ bị lỗi cả lượt', () async {
    var wrong = false;
    await f.initialize((r) {
      expect(r.url.path, '/root/api/markets/$marketOne/areas');
      return catalogResponse([
        areaJson(),
        if (wrong) areaJson(id: marketTwo, marketId: marketTwo),
      ]);
    });
    expect((await f.services.directory.getAreas(marketOne)).single.id, areaOne);
    wrong = true;
    await expectLater(f.services.directory.getAreas(marketOne), failure);
  });
  test(
    'Gian hàng dùng camelCase, chỉ trả approved và kiểm tra phạm vi',
    () async {
      var wrong = false;
      await f.initialize((r) {
        expect(r.url.queryParameters, {
          'marketId': marketOne,
          'areaId': areaOne,
        });
        return catalogResponse([
          stallJson(),
          stallJson(id: stallTwo, status: 'locked'),
          if (wrong) stallJson(id: productTwo, marketId: marketTwo),
        ]);
      });
      expect(
        (await f.services.directory.getStalls(marketOne, areaOne)).single.id,
        stallOne,
      );
      wrong = true;
      await expectLater(
        f.services.directory.getStalls(marketOne, areaOne),
        failure,
      );
    },
  );
  test('UUID chỉ ở HTTP; ID không hợp lệ bị chặn trước gửi', () async {
    await f.initialize((_) => catalogResponse([]));
    for (final id in ['m1', '', '..', '/foo']) {
      await expectLater(f.services.directory.getAreas(id), failure);
      await expectLater(f.services.products.getProducts(marketId: id), failure);
    }
    expect(f.requests, isEmpty);
  });
  test(
    'Danh mục sản phẩm dùng search/stallId/marketId/page/limit, xác minh bằng GET stalls',
    () async {
      await f.initialize((r) {
        if (r.url.path.endsWith('/stalls')) {
          expect(r.url.queryParameters, {'marketId': marketOne});
          return catalogResponse([stallJson()]);
        }
        expect(r.url.queryParameters, {
          'marketId': marketOne,
          'stallId': stallOne,
          'search': 'CẢI xanh & tươi',
          'page': '1',
          'limit': '20',
        });
        return productPageResponse([
          productJson(),
          productJson(id: productTwo, stock: 0),
        ]);
      });
      final page = await f.services.products.getPage(
        marketId: marketOne,
        stallId: stallOne,
        query: ' CẢI xanh & tươi ',
      );
      expect(page.items, hasLength(2));
      expect(page.items.last.inStock, isFalse);
      expect(f.requests, hasLength(2));
    },
  );
  test(
    'Từ khóa trống bỏ search; trang rỗng không cần xác minh gian hàng',
    () async {
      await f.initialize((_) => productPageResponse([]));
      final page = await f.services.products.getPage(
        marketId: marketOne,
        query: ' ',
      );
      expect(page.items, isEmpty);
      expect(page.pagination.totalPages, 0);
      expect(f.requests.single.url.queryParameters, {
        'marketId': marketOne,
        'page': '1',
        'limit': '20',
      });
    },
  );
  test(
    'Sản phẩm thuộc gian hàng khóa/ẩn bị lọc sau khi xác minh, không giả approved',
    () async {
      await f.initialize(
        (r) => r.url.path.endsWith('/stalls')
            ? catalogResponse([
                stallJson(status: 'locked'),
                stallJson(id: stallTwo),
              ])
            : productPageResponse([
                productJson(),
                productJson(
                  id: productTwo,
                  stallId: stallTwo,
                  status: 'hidden',
                ),
              ]),
      );
      final page = await f.services.products.getPage(
        marketId: marketOne,
        query: '',
      );
      expect(page.items, isEmpty);
      expect(page.pagination.total, 2);
    },
  );
  test(
    'Thiếu gian hàng hoặc lỗi tải gian hàng làm lỗi cả lượt sản phẩm',
    () async {
      var code = 200;
      await f.initialize(
        (r) => r.url.path.endsWith('/stalls')
            ? catalogResponse([], code)
            : productPageResponse([productJson()]),
      );
      await expectLater(
        f.services.products.getProducts(marketId: marketOne),
        failure,
      );
      code = 500;
      await expectLater(
        f.services.products.getProducts(marketId: marketOne),
        failure,
      );
    },
  );
  test(
    'Sai chợ/gian hàng/khu vực trong Product không bị bỏ qua âm thầm',
    () async {
      Map<String, dynamic> row = productJson();
      await f.initialize(
        (r) => r.url.path.endsWith('/stalls')
            ? catalogResponse([stallJson()])
            : productPageResponse([row]),
      );
      for (final patch in [
        {'market_id': marketTwo},
        {'stall_id': stallTwo},
        {'area_id': marketTwo},
        {'id': 'p1'},
      ]) {
        row = productJson()..addAll(patch);
        await expectLater(
          f.services.products.getProducts(
            marketId: marketOne,
            stallId: stallOne,
          ),
          failure,
        );
      }
    },
  );
  test(
    'Chi tiết data đọc lại giá, kiểm tra ID/chợ/gian hàng và trạng thái',
    () async {
      Map<String, dynamic> row = productJson(price: 21000);
      var locked = false;
      await f.initialize(
        (r) => r.url.path.endsWith('/stalls')
            ? catalogResponse([
                stallJson(status: locked ? 'locked' : 'approved'),
              ])
            : catalogResponse(row),
      );
      Future<Product> detail() => f.services.products.getProduct(
        id: productOne,
        marketId: marketOne,
        stallId: stallOne,
      );
      expect((await detail()).priceVnd, 21000);
      for (final patch in [
        {'id': productTwo},
        {'market_id': marketTwo},
        {'stall_id': stallTwo},
        {'status': 'hidden'},
      ]) {
        row = productJson()..addAll(patch);
        await expectLater(detail(), failure);
      }
      row = productJson();
      locked = true;
      await expectLater(detail(), failure);
    },
  );
  test('Phân trang đúng metadata, số dòng và page tiếp theo', () async {
    await f.initialize(
      (r) => r.url.path.endsWith('/stalls')
          ? catalogResponse([stallJson()])
          : productPageResponse(
              [
                productJson(
                  id: r.url.queryParameters['page'] == '1'
                      ? productOne
                      : productTwo,
                ),
              ],
              page: int.parse(r.url.queryParameters['page']!),
              limit: 1,
              total: 2,
            ),
    );
    final first = await f.services.products.getPage(
      marketId: marketOne,
      query: '',
      limit: 1,
    );
    final second = await f.services.products.getPage(
      marketId: marketOne,
      query: '',
      limit: 1,
      page: 2,
    );
    expect(first.pagination.hasNext, isTrue);
    expect(second.pagination.hasNext, isFalse);
    expect(second.items.single.id, productTwo);
  });
  test(
    'Metadata thiếu/sai kiểu/limit0/tổng/số trang/số dòng bất nhất bị từ chối',
    () {
      for (final data in [
        null,
        {'page': 1, 'limit': 0, 'total': 1, 'totalPages': 1},
        {'page': 1, 'limit': 20, 'total': 1, 'totalPages': 2},
        {'page': '1', 'limit': 20, 'total': 1, 'totalPages': 1},
        {'page': 2, 'limit': 20, 'total': 1, 'totalPages': 1},
        {'page': 1, 'limit': 20, 'total': 0, 'totalPages': 0},
        {'page': 1, 'limit': 20, 'total': 21, 'totalPages': 2},
      ]) {
        expect(
          () => ProductPagination.fromJson(data, page: 1, limit: 20, rows: 1),
          failure,
        );
      }
    },
  );
  test('Page/limit request không hợp lệ không gửi HTTP', () async {
    await f.initialize((_) => productPageResponse([]));
    for (final config in [
      [0, 20],
      [1, 0],
      [1, 101],
    ]) {
      await expectLater(
        f.services.products.getPage(
          marketId: marketOne,
          query: '',
          page: config[0],
          limit: config[1],
        ),
        failure,
      );
    }
    expect(f.requests, isEmpty);
  });
  test('403/404/500 giữ phiên, không lộ nội dung server', () async {
    var code = 500;
    await f.initialize(
      (_) => jsonResponse({'error': 'PRIVATE', 'stack': 'PRIVATE'}, code),
    );
    for (final status in [403, 404, 500]) {
      code = status;
      try {
        await f.services.markets.getMarkets();
        fail('Phải lỗi');
      } on CatalogFailure catch (e) {
        expect(e.statusCode, status);
        expect(e.message, isNot(contains('PRIVATE')));
      }
      expect(f.session.accessToken, fixtureToken);
    }
  });
  test('401 kết thúc đúng phiên, không gửi thêm sau hết phiên', () async {
    await f.initialize((_) => jsonResponse({}, 401));
    await expectLater(f.services.markets.getMarkets(), failure);
    expect(f.session.accessToken, isNull);
    expect(f.tokens.token, isNull);
    await expectLater(f.services.markets.getMarkets(), failure);
    expect(f.requests, hasLength(1));
  });
  test('Chưa đăng nhập/đóng client không gửi HTTP', () async {
    await f.initialize((_) => catalogResponse([]), login: false);
    await expectLater(f.services.markets.getMarkets(), failure);
    f.client!.close();
    await expectLater(f.services.markets.getMarkets(), failure);
    expect(f.requests, isEmpty);
  });
  test('Timeout/lỗi mạng giữ token và cho thử lại', () async {
    final pending = Completer<http.Response>();
    var network = false;
    await f.initialize((_) {
      if (network) throw http.ClientException('PRIVATE');
      return pending.future;
    }, timeout: const Duration(milliseconds: 5));
    await expectLater(f.services.markets.getMarkets(), failure);
    network = true;
    await expectLater(f.services.markets.getMarkets(), failure);
    expect(f.session.accessToken, fixtureToken);
    pending.complete(catalogResponse([]));
  });
  test('Phản hồi cũ 200 sau logout không trả dữ liệu', () async {
    final pending = Completer<http.Response>();
    await f.initialize((_) => pending.future);
    final request = f.services.markets.getMarkets();
    final checked = expectLater(request, failure);
    await f.session.logout();
    pending.complete(catalogResponse([marketJson()]));
    await checked;
  });
  test(
    '401 cũ không đăng xuất người mới dù token fixture giống nhau',
    () async {
      final pending = Completer<http.Response>();
      await f.initialize((_) => pending.future);
      final request = f.services.markets.getMarkets();
      final checked = expectLater(request, failure);
      await f.session.logout();
      f.userId = 'user-2';
      await f.session.login(
        email: 'next@example.invalid',
        password: 'fixture-only',
      );
      pending.complete(jsonResponse({}, 401));
      await checked;
      expect(f.session.user?.id, 'user-2');
      expect(f.session.accessToken, fixtureToken);
    },
  );
  test(
    '401 trong lúc xác minh Stall khóa phiên; không trả Product đã tải',
    () async {
      await f.initialize(
        (r) => r.url.path.endsWith('/stalls')
            ? jsonResponse({}, 401)
            : productPageResponse([productJson()]),
      );
      await expectLater(
        f.services.products.getProducts(marketId: marketOne),
        failure,
      );
      expect(f.session.accessToken, isNull);
    },
  );
  test('Xóa token lỗi vẫn khóa danh mục; đăng xuất thử lại được', () async {
    await f.initialize((_) => jsonResponse({}, 401));
    f.tokens.failClear = true;
    await expectLater(f.services.markets.getMarkets(), failure);
    expect(f.session.accessToken, isNull);
    expect(f.session.logoutPending, isTrue);
    f.tokens.failClear = false;
    await f.session.logout();
    expect(f.tokens.token, isNull);
  });
}
