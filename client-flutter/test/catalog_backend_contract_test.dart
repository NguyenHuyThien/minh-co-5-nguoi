import 'package:dichoho/models/catalog_failure.dart';
import 'package:dichoho/services/api_config.dart';
import 'package:dichoho/services/catalog_http_client.dart';
import 'package:dichoho/state/session_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'auth_test_support.dart';
import 'catalog_test_support.dart';

// Fixture đại diện cấu trúc/quan hệ main@bc77f0c, không phải dump DB đang deploy.
// Tên chợ theo seed; UUID/tồn/giá dùng riêng cho test, không có tài khoản seed.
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
      'rejection_reason': null,
      'created_at': '2026-11-01T00:00:00.000Z',
    });

void main() {
  late CatalogFixture f;
  setUp(() => f = CatalogFixture());
  tearDown(() => f.dispose());

  test(
    'Ba chợ main@bc77f0c đọc được khi thiếu tọa độ, không tạo khoảng cách',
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
}
