import 'package:dichoho/models/catalog_failure.dart';
import 'package:dichoho/services/api_config.dart';
import 'package:dichoho/services/catalog_http_client.dart';
import 'package:dichoho/state/session_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'auth_test_support.dart';
import 'catalog_test_support.dart';

// Hợp đồng HTTP theo source backend@255259f (chưa xác nhận SHA deploy);
// tên chợ/đơn vị/dạng URL ảnh tham khảo dữ liệu mẫu main/seed, không phải dump DB thật.
// UUID/tồn/giá/domain (.invalid) dùng riêng cho test, không tải mạng và không có tài khoản seed.
const _marketThree = '10000000-0000-4000-8000-000000000003';
const _markets = {
  marketOne: 'Chợ Bến Thành',
  marketTwo: 'Chợ Tân Định',
  _marketThree: 'Chợ Bình Tây',
};
Map<String, dynamic> _marketRow(String id) => marketJson(id: id)
  ..addAll({
    'name': _markets[id],
    'latitude': null,
    'longitude': null,
    'description': 'Dữ liệu thử nghiệm',
  });
Map<String, dynamic> _stallRow(String marketId) =>
    stallJson(marketId: marketId)..addAll({
      'owner_id': '50000000-0000-4000-8000-000000000001',
      'occupancy_status': 'rented',
      'map_x': '12.50',
      'map_y': '20.00',
      'owner_name': 'Chủ sạp mẫu',
    });
Map<String, dynamic> _productRow(String marketId, {int stock = 3}) =>
    productJson(marketId: marketId, stock: stock)..addAll({
      'product_code': 'BT-A01-01',
      'stall_code': 'A01',
      'owner_id': '50000000-0000-4000-8000-000000000001',
      'owner_name': 'Chủ sạp mẫu',
      'rejection_reason': null,
      'created_at': '2026-11-01T00:00:00.000Z',
    });

void main() {
  late CatalogFixture f;
  setUp(() => f = CatalogFixture());
  tearDown(() => f.dispose());

  test(
    'Ba chợ mẫu (main/seed) đọc qua backend@255259f khi thiếu tọa độ, không tạo khoảng cách',
    () async {
      await f.initialize((r) {
        expect(r.url.path, '/root/api/markets');
        expect(r.url.queryParameters, {'status': 'active'});
        return catalogResponse([
          for (final id in _markets.keys) _marketRow(id),
        ]);
      });
      final markets = await f.services.markets.getMarkets();
      expect(markets.map((m) => m.id), _markets.keys);
      expect(markets.map((m) => m.name), _markets.values);
      expect(f.requests, hasLength(1));
    },
  );

  test(
    'Khu vực/sạp theo chợ: chỉ hiện approved, bỏ trường sơ đồ không dùng',
    () async {
      await f.initialize((r) {
        if (r.url.path.endsWith('/areas')) {
          expect(r.url.path, '/root/api/markets/$marketTwo/areas');
          return catalogResponse([areaJson(marketId: marketTwo)]);
        }
        expect(r.url.queryParameters, {
          'marketId': marketTwo,
          'areaId': areaOne,
        });
        return catalogResponse([
          _stallRow(marketTwo),
          stallJson(id: stallTwo, marketId: marketTwo, status: 'pending')
            ..['occupancy_status'] = 'vacant',
          stallJson(id: productOne, marketId: marketTwo, status: 'locked')
            ..['rejection_reason'] = 'Lý do mẫu',
          stallJson(id: productTwo, marketId: marketTwo, status: 'rejected'),
        ]);
      });
      final areas = await f.services.directory.getAreas(marketTwo);
      final stalls = await f.services.directory.getStalls(
        marketTwo,
        areas.single.id,
      );
      expect(stalls.single.id, stallOne);
      expect(stalls.single.marketId, marketTwo);
      expect(stalls.single.location, isEmpty);
    },
  );

  for (final marketId in _markets.keys) {
    test(
      'Tìm cùng tên trong ${_markets[marketId]} luôn giữ phạm vi và xác minh sạp',
      () async {
        await f.initialize((r) {
          if (r.url.path.endsWith('/stalls')) {
            expect(r.url.queryParameters, {'marketId': marketId});
            return catalogResponse([_stallRow(marketId)]);
          }
          expect(r.url.queryParameters, {
            'marketId': marketId,
            'search': 'Cải xanh',
            'page': '1',
            'limit': '20',
          });
          return productPageResponse([
            _productRow(marketId),
            _productRow(marketId, stock: 0)..['id'] = productTwo,
          ]);
        });
        final page = await f.services.products.getPage(
          marketId: marketId,
          query: ' Cải xanh ',
        );
        expect(page.items, hasLength(2));
        expect(
          page.items.every(
            (p) => p.marketId == marketId && p.stallStatus == 'approved',
          ),
          isTrue,
        );
        expect(page.items.first.priceVnd, 18000);
        expect(page.items.first.unit, 'kg');
        expect(page.items.last.inStock, isFalse);
        expect(page.pagination.total, 2);
        expect(f.requests, hasLength(2));
      },
    );
  }

  test(
    'Chi tiết sản phẩm vừa bị ẩn/khóa trả 404: không dùng dữ liệu cũ hoặc mock',
    () async {
      await f.initialize((r) {
        expect(r.url.path, '/root/api/products/$productOne');
        return jsonResponse({'error': 'Product not found'}, 404);
      });
      await expectLater(
        f.services.products.getProduct(id: productOne, marketId: marketOne),
        throwsA(
          isA<CatalogFailure>().having(
            (e) => e.kind,
            'kind',
            CatalogFailureKind.notFound,
          ),
        ),
      );
      expect(f.requests, hasLength(1));
      expect(f.tokens.token, fixtureToken);
    },
  );

  test(
    'Danh mục 403 không logout; kiểm tra /me thủ công khóa API và vô hiệu client cũ',
    () async {
      final tokens = MemoryTokenStore()..token = fixtureToken;
      var blocked = false;
      var meCalls = 0;
      final session = fixtureSession(tokens, (_) {
        meCalls++;
        return blocked
            ? jsonResponse({'error': 'Account not active'}, 403)
            : jsonResponse({'user': userJson()});
      });
      addTearDown(session.dispose);
      await session.restoreSession();
      var catalogCalls = 0;
      final client = CatalogHttpClient(
        client: MockClient((_) async {
          catalogCalls++;
          return jsonResponse({'error': 'Account not active'}, 403);
        }),
        config: ApiConfig(
          baseUri: Uri.parse('https://catalog.fixture.invalid/'),
        ),
        session: session,
      );
      addTearDown(client.close);
      await expectLater(
        client.get('api/products'),
        throwsA(
          isA<CatalogFailure>().having(
            (e) => e.kind,
            'kind',
            CatalogFailureKind.forbidden,
          ),
        ),
      );
      expect(session.status, SessionStatus.signedIn);
      expect(tokens.token, fixtureToken);
      expect(meCalls, 1); // Không tự gọi /me hoặc tự retry GET.
      blocked = true;
      await session.restoreSession();
      expect(session.status, SessionStatus.checkFailed);
      expect(session.accessToken, isNull);
      expect(tokens.token, fixtureToken);
      expect(tokens.clears, 0);
      await expectLater(
        client.get('api/products'),
        throwsA(isA<CatalogFailure>()),
      );
      blocked = false;
      await session.restoreSession();
      expect(session.status, SessionStatus.signedIn);
      expect(
        client.hasAccess,
        isFalse,
      ); // Phiên được xác minh lại phải tạo client mới.
      await expectLater(
        client.get('api/products'),
        throwsA(isA<CatalogFailure>()),
      );
      expect(catalogCalls, 1);
    },
  );

  for (final action in ['getPage', 'getProduct']) {
    test(
      'backend@255259f: $action gửi Bearer, nhận 401 sẽ hết phiên, xóa token và chặn gọi tiếp',
      () async {
        await f.initialize((r) {
          expect(r.method, 'GET');
          expect(
            r.url.path,
            action == 'getPage'
                ? '/root/api/products'
                : '/root/api/products/$productOne',
          );
          expect(r.headers['Authorization'], 'Bearer $fixtureToken');
          return jsonResponse({'error': 'Invalid authentication token'}, 401);
        });
        Future<Object?> call() => action == 'getPage'
            ? f.services.products.getPage(marketId: marketOne, query: '')
            : f.services.products.getProduct(
                id: productOne,
                marketId: marketOne,
              );
        await expectLater(
          call(),
          throwsA(
            isA<CatalogFailure>()
                .having((e) => e.kind, 'kind', CatalogFailureKind.unauthorized)
                .having((e) => e.statusCode, 'statusCode', 401),
          ),
        );
        expect(f.session.accessToken, isNull);
        expect(f.tokens.token, isNull);
        expect(f.tokens.clears, 1);
        expect(f.requests, hasLength(1));
        await expectLater(
          call(),
          throwsA(
            isA<CatalogFailure>().having(
              (e) => e.kind,
              'kind',
              CatalogFailureKind.staleSession,
            ),
          ),
        );
        expect(f.requests, hasLength(1));
      },
    );

    test(
      'backend@255259f: $action gửi Bearer, nhận 403 giữ token/phiên và không gọi /stalls',
      () async {
        await f.initialize((r) {
          expect(r.method, 'GET');
          expect(
            r.url.path,
            action == 'getPage'
                ? '/root/api/products'
                : '/root/api/products/$productOne',
          );
          expect(r.headers['Authorization'], 'Bearer $fixtureToken');
          return jsonResponse({'error': 'Account not active'}, 403);
        });
        final future = action == 'getPage'
            ? f.services.products.getPage(marketId: marketOne, query: '')
            : f.services.products.getProduct(
                id: productOne,
                marketId: marketOne,
              );
        await expectLater(
          future,
          throwsA(
            isA<CatalogFailure>()
                .having((e) => e.kind, 'kind', CatalogFailureKind.forbidden)
                .having((e) => e.statusCode, 'statusCode', 403),
          ),
        );
        expect(f.session.status, SessionStatus.signedIn);
        expect(f.session.accessToken, fixtureToken);
        expect(f.tokens.token, fixtureToken);
        expect(f.tokens.clears, 0);
        expect(f.requests, hasLength(1));
      },
    );
  }

  test(
    'backend@255259f: trường mới không giả stall_status, đọc đa đơn vị tiếng Việt và URL ảnh query/.JPG/.webp',
    () async {
      final samples = <(String, String, String?)>[
        (
          '40000000-0000-4000-8000-000000000011',
          'bó',
          'https://cdn.fixture.invalid/item.jpg?v=1706804079&width=1500',
        ),
        (
          '40000000-0000-4000-8000-000000000012',
          'cuộn',
          'https://cdn.fixture.invalid/product-70630.JPG',
        ),
        (
          '40000000-0000-4000-8000-000000000013',
          'kg',
          'https://storage.fixture.invalid/storage/v1/object/public/product-images/catalog/item-1.webp',
        ),
        ('40000000-0000-4000-8000-000000000014', 'vỉ', null),
        ('40000000-0000-4000-8000-000000000015', 'gói', null),
        ('40000000-0000-4000-8000-000000000016', 'hộp', null),
      ];
      final rawRows = [
        for (final sample in samples)
          _productRow(marketOne)
            ..['id'] = sample.$1
            ..['unit'] = sample.$2
            ..['image_url'] = sample.$3,
      ];
      expect(rawRows.every((row) => !row.containsKey('stall_status')), isTrue);
      await f.initialize((r) {
        if (r.url.path.endsWith('/stalls')) {
          expect(r.url.queryParameters, {'marketId': marketOne});
          return catalogResponse([_stallRow(marketOne)]);
        }
        return productPageResponse(rawRows);
      });
      final page = await f.services.products.getPage(
        marketId: marketOne,
        query: '',
      );
      expect(page.items, hasLength(samples.length));
      expect(
        page.items.map((p) => p.unit).toList(),
        samples.map((s) => s.$2).toList(),
      );
      expect(
        page.items.map((p) => p.imageUrl).toList(),
        samples.map((s) => s.$3).toList(),
      );
      expect(page.items.every((p) => p.stallStatus == 'approved'), isTrue);
      expect(
        f.requests.where((r) => r.url.path.endsWith('/stalls')),
        hasLength(1),
      );
    },
  );

  test(
    'backend@255259f: sản phẩm cùng created_at giữ thứ tự ID từ server qua phân trang',
    () async {
      final rows = [
        for (final id in [productOne, productTwo])
          _productRow(marketOne)
            ..['id'] = id
            ..['created_at'] = '2026-11-01T00:00:00.000Z'
            ..['description'] = null
            ..['image_url'] = null,
      ];
      await f.initialize(
        (r) => r.url.path.endsWith('/stalls')
            ? catalogResponse([_stallRow(marketOne)])
            : productPageResponse(
                [r.url.queryParameters['page'] == '1' ? rows.first : rows.last],
                page: int.parse(r.url.queryParameters['page']!),
                limit: 1,
                total: 2,
              ),
      );
      final first = await f.services.products.getPage(
        marketId: marketOne,
        query: ' Cải ',
        limit: 1,
      );
      final second = await f.services.products.getPage(
        marketId: marketOne,
        query: ' Cải ',
        page: 2,
        limit: 1,
      );
      expect([...first.items, ...second.items].map((p) => p.id), [
        productOne,
        productTwo,
      ]);
      expect(first.pagination.hasNext, isTrue);
      expect(second.pagination.hasNext, isFalse);
      expect(first.items.single.priceVnd, 18000);
      expect(
        f.requests
            .where((r) => r.url.path.endsWith('/products'))
            .every(
              (r) =>
                  r.url.queryParameters['marketId'] == marketOne &&
                  r.url.queryParameters['search'] == 'Cải',
            ),
        isTrue,
      );
    },
  );
}
