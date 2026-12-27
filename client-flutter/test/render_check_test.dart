import 'dart:async';
import 'package:dichoho/render_check.dart';
import 'package:dichoho/services/api_config.dart';
import 'package:dichoho/services/catalog_http_client.dart';
import 'package:dichoho/state/session_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'auth_test_support.dart';
import 'catalog_test_support.dart';

const _areaTwo = '20000000-0000-4000-8000-000000000002';
const _areaMarketTwo = '20000000-0000-4000-8000-000000000003';
const _stallLocked = '30000000-0000-4000-8000-000000000003';
const _stallMarketTwo = '30000000-0000-4000-8000-000000000004';
const _stallOrphan = '30000000-0000-4000-8000-000000000005';
const _areaOrphan = '20000000-0000-4000-8000-000000000099';

String _productId(int index) =>
    '40000000-0000-4000-8000-${index.toString().padLeft(12, '0')}';

Map<String, dynamic> _stallRow({
  required String id,
  required String marketId,
  required String areaId,
  String name = 'Gian rau',
  String status = 'approved',
}) => {
  ...stallJson(id: id, marketId: marketId, areaId: areaId, status: status),
  'name': name,
};

Map<String, dynamic> _productRow({
  required String id,
  required String marketId,
  required String areaId,
  required String stallId,
  String stallName = 'Gian rau',
  String name = 'Cải xanh',
  Object price = '18000.00',
  int stock = 10,
}) => {
  ...productJson(
    id: id,
    marketId: marketId,
    stallId: stallId,
    name: name,
    price: price,
    stock: stock,
  ),
  'area_id': areaId,
  'stall_name': stallName,
};

class _CheckFixture {
  _CheckFixture({
    required FutureOr<http.Response> Function(http.Request) authHandler,
    required FutureOr<http.Response> Function(http.Request) catalogHandler,
  }) : _catalogHandler = catalogHandler {
    session = fixtureSession(tokens, (request) {
      authRequests.add(request);
      return authHandler(request);
    });
  }

  final MemoryTokenStore tokens = MemoryTokenStore();
  final List<http.Request> authRequests = [];
  final List<http.Request> catalogRequests = [];
  final FutureOr<http.Response> Function(http.Request) _catalogHandler;
  late final SessionController session;
  CatalogHttpClient? client;

  Future<CatalogHttpClient> signIn({
    String email = 'user-1@example.invalid',
  }) async {
    await session.restoreSession();
    final ok = await session.login(
      email: email,
      password: 'fixture-only-password',
    );
    expect(ok, isTrue);
    return createClient();
  }

  CatalogHttpClient createClient() {
    final created = CatalogHttpClient(
      client: MockClient((request) async {
        catalogRequests.add(request);
        return _catalogHandler(request);
      }),
      config: ApiConfig(
        baseUri: Uri.parse('https://catalog.fixture.invalid/root/'),
      ),
      session: session,
    );
    client = created;
    return created;
  }

  void dispose() {
    client?.close();
    session.dispose();
  }
}

http.Response _defaultAuth(http.Request request) {
  if (request.url.path.endsWith('/login')) {
    return jsonResponse({'token': fixtureToken, 'user': userJson()});
  }
  if (request.url.path.endsWith('/me')) {
    return jsonResponse({'user': userJson()});
  }
  return jsonResponse({'error': 'Unexpected auth path'}, 404);
}

void main() {
  test(
    'checkCustomer xác minh /me, nhiều chợ/khu/sạp, phân trang 20 và đối chiếu 1 chi tiết mỗi chợ',
    () async {
      final marketOneProducts = List<Map<String, dynamic>>.generate(28, (i) {
        final inSecondArea = i.isOdd;
        return _productRow(
          id: _productId(i + 1),
          marketId: marketOne,
          areaId: inSecondArea ? _areaTwo : areaOne,
          stallId: inSecondArea ? stallTwo : stallOne,
          stallName: inSecondArea ? 'Gian thịt' : 'Gian rau',
          name: 'Sản phẩm M1-${i + 1}',
          price: '${18000 + i * 1000}.00',
          stock: 8 + i % 10,
        );
      });
      final marketTwoProducts = [
        _productRow(
          id: _productId(101),
          marketId: marketTwo,
          areaId: _areaMarketTwo,
          stallId: _stallMarketTwo,
          stallName: 'Gian khô',
          name: 'Sản phẩm M2-1',
          price: '35000.00',
          stock: 12,
        ),
        _productRow(
          id: _productId(102),
          marketId: marketTwo,
          areaId: _areaMarketTwo,
          stallId: _stallMarketTwo,
          stallName: 'Gian khô',
          name: 'Sản phẩm M2-2',
          price: '42000.00',
          stock: 9,
        ),
      ];
      final byId = {
        for (final row in [...marketOneProducts, ...marketTwoProducts])
          row['id'] as String: row,
      };
      final marketOneStalls = [
        _stallRow(
          id: stallOne,
          marketId: marketOne,
          areaId: areaOne,
          name: 'Gian rau',
        ),
        _stallRow(
          id: stallTwo,
          marketId: marketOne,
          areaId: _areaTwo,
          name: 'Gian thịt',
        ),
        _stallRow(
          id: _stallLocked,
          marketId: marketOne,
          areaId: areaOne,
          name: 'Gian khóa',
          status: 'locked',
        ),
      ];
      final marketTwoStalls = [
        _stallRow(
          id: _stallMarketTwo,
          marketId: marketTwo,
          areaId: _areaMarketTwo,
          name: 'Gian khô',
        ),
      ];

      final fixture = _CheckFixture(
        authHandler: _defaultAuth,
        catalogHandler: (request) {
          final path = request.url.path;
          final query = request.url.queryParameters;
          if (path.endsWith('/markets')) {
            return catalogResponse([
              marketJson(id: marketOne),
              marketJson(id: marketTwo),
            ]);
          }
          if (path.endsWith('/markets/$marketOne/areas')) {
            return catalogResponse([
              areaJson(id: areaOne, marketId: marketOne),
              areaJson(id: _areaTwo, marketId: marketOne),
            ]);
          }
          if (path.endsWith('/markets/$marketTwo/areas')) {
            return catalogResponse([
              areaJson(id: _areaMarketTwo, marketId: marketTwo),
            ]);
          }
          if (path.endsWith('/stalls')) {
            final marketId = query['marketId'];
            final areaId = query['areaId'];
            final source = marketId == marketOne
                ? marketOneStalls
                : marketTwoStalls;
            final filtered = areaId == null
                ? source
                : source.where((s) => s['area_id'] == areaId).toList();
            return catalogResponse(filtered);
          }
          if (path.endsWith('/products')) {
            final marketId = query['marketId'];
            final page = int.parse(query['page'] ?? '1');
            final limit = int.parse(query['limit'] ?? '20');
            final all = marketId == marketOne
                ? marketOneProducts
                : marketTwoProducts;
            final start = (page - 1) * limit;
            final end = start + limit > all.length ? all.length : start + limit;
            return productPageResponse(
              all.sublist(start, end),
              page: page,
              limit: limit,
              total: all.length,
            );
          }
          final segments = request.url.pathSegments;
          if (segments.length >= 2 &&
              segments[segments.length - 2] == 'products') {
            final detail = byId[segments.last];
            if (detail != null) return catalogResponse(detail);
          }
          return jsonResponse({'error': 'Unexpected path $path'}, 404);
        },
      );
      addTearDown(fixture.dispose);

      final client = await fixture.signIn();
      final verified = await checkCustomer(fixture.session, client);

      expect(verified, 2);
      final meRequests = fixture.authRequests
          .where((r) => r.url.path.endsWith('/me'))
          .toList();
      expect(meRequests, hasLength(1));
      expect(
        meRequests.single.headers['Authorization'],
        'Bearer $fixtureToken',
      );

      final productPageRequests = fixture.catalogRequests
          .where((r) => r.url.path.endsWith('/products'))
          .toList();
      expect(productPageRequests, hasLength(3));
      expect(
        productPageRequests.every(
          (r) => r.url.queryParameters['limit'] == '20',
        ),
        isTrue,
      );
      final detailRequests = fixture.catalogRequests
          .where(
            (r) =>
                r.url.pathSegments.length >= 2 &&
                r.url.pathSegments[r.url.pathSegments.length - 2] == 'products',
          )
          .toList();
      expect(detailRequests, hasLength(2));
      expect(fixture.session.status, SessionStatus.signedIn);
      expect(client.hasAccess, isTrue);
    },
  );

  test(
    'checkCustomer ném StateError khi phiên chưa signedIn, client đã đóng hoặc khác phiên',
    () async {
      final fixture = _CheckFixture(
        authHandler: _defaultAuth,
        catalogHandler: (_) => fail('Không được gọi catalog khi phiên sai'),
      );
      addTearDown(fixture.dispose);

      // Chưa đăng nhập.
      await fixture.session.restoreSession();
      final unauthClient = fixture.createClient();
      addTearDown(unauthClient.close);
      await expectLater(
        checkCustomer(fixture.session, unauthClient),
        throwsStateError,
      );

      // Đã đăng nhập nhưng client đã đóng.
      final closedClient = await fixture.signIn();
      closedClient.close();
      await expectLater(
        checkCustomer(fixture.session, closedClient),
        throwsStateError,
      );

      // Client gắn với SessionController khác.
      final otherFixture = _CheckFixture(
        authHandler: _defaultAuth,
        catalogHandler: (_) => fail('Không được gọi catalog khi lệch phiên'),
      );
      addTearDown(otherFixture.dispose);
      final otherClient = await otherFixture.signIn();
      await expectLater(
        checkCustomer(fixture.session, otherClient),
        throwsStateError,
      );
    },
  );

  test(
    'checkCustomer ném StateError chung khi /me lệch id, email, role hoặc status không active',
    () async {
      final mismatchUsers = <Map<String, dynamic>>[
        userJson(id: 'user-other'),
        {...userJson(), 'email': 'other@example.invalid'},
        userJson(role: 'merchant'),
        userJson(status: 'locked'),
        userJson(status: null),
      ];

      for (final mePayload in mismatchUsers) {
        final fixture = _CheckFixture(
          authHandler: (request) {
            if (request.url.path.endsWith('/login')) {
              return jsonResponse({'token': fixtureToken, 'user': userJson()});
            }
            if (request.url.path.endsWith('/me')) {
              return jsonResponse({'user': mePayload});
            }
            return jsonResponse({'error': 'Unexpected'}, 404);
          },
          catalogHandler: (_) =>
              fail('Không được gọi catalog khi /me không khớp'),
        );
        addTearDown(fixture.dispose);

        final client = await fixture.signIn();
        await expectLater(
          checkCustomer(fixture.session, client),
          throwsA(
            isA<StateError>()
                .having(
                  (e) => e.message,
                  'message',
                  isNot(contains(fixtureToken)),
                )
                .having(
                  (e) => e.message,
                  'message',
                  isNot(contains('user-1@example.invalid')),
                ),
          ),
        );
        expect(fixture.catalogRequests, isEmpty);
      }
    },
  );

  test(
    'checkCustomer ném StateError khi rỗng chợ, khu, sạp approved hoặc sản phẩm công khai',
    () async {
      final scenarios = <http.Response Function(http.Request)>[
        // Chợ rỗng.
        (request) {
          if (request.url.path.endsWith('/markets')) return catalogResponse([]);
          return jsonResponse({'error': 'Unexpected'}, 404);
        },
        // Khu rỗng.
        (request) {
          if (request.url.path.endsWith('/markets')) {
            return catalogResponse([marketJson()]);
          }
          if (request.url.path.endsWith('/areas')) return catalogResponse([]);
          return jsonResponse({'error': 'Unexpected'}, 404);
        },
        // Chỉ có sạp locked (0 sạp approved).
        (request) {
          if (request.url.path.endsWith('/markets')) {
            return catalogResponse([marketJson()]);
          }
          if (request.url.path.endsWith('/areas')) {
            return catalogResponse([areaJson()]);
          }
          if (request.url.path.endsWith('/stalls')) {
            return catalogResponse([
              _stallRow(
                id: _stallLocked,
                marketId: marketOne,
                areaId: areaOne,
                status: 'locked',
              ),
            ]);
          }
          return jsonResponse({'error': 'Unexpected'}, 404);
        },
        // Không có sản phẩm công khai.
        (request) {
          if (request.url.path.endsWith('/markets')) {
            return catalogResponse([marketJson()]);
          }
          if (request.url.path.endsWith('/areas')) {
            return catalogResponse([areaJson()]);
          }
          if (request.url.path.endsWith('/stalls')) {
            return catalogResponse([
              _stallRow(id: stallOne, marketId: marketOne, areaId: areaOne),
            ]);
          }
          if (request.url.path.endsWith('/products')) {
            return productPageResponse([]);
          }
          return jsonResponse({'error': 'Unexpected'}, 404);
        },
      ];

      for (final handler in scenarios) {
        final fixture = _CheckFixture(
          authHandler: _defaultAuth,
          catalogHandler: handler,
        );
        addTearDown(fixture.dispose);
        final client = await fixture.signIn();
        await expectLater(
          checkCustomer(fixture.session, client),
          throwsStateError,
        );
      }
    },
  );

  test(
    'checkCustomer ném StateError khi sản phẩm trùng ID giữa các trang hoặc total đổi giữa các trang',
    () async {
      final pageOne = List<Map<String, dynamic>>.generate(
        20,
        (i) => _productRow(
          id: _productId(i + 1),
          marketId: marketOne,
          areaId: areaOne,
          stallId: stallOne,
          name: 'SP ${i + 1}',
        ),
      );
      // Trang 2 chứa lại ID đầu tiên của trang 1.
      final pageTwoDuplicate = [
        pageOne.first,
        ...List<Map<String, dynamic>>.generate(
          7,
          (i) => _productRow(
            id: _productId(21 + i),
            marketId: marketOne,
            areaId: areaOne,
            stallId: stallOne,
            name: 'SP ${21 + i}',
          ),
        ),
      ];
      final pageTwoDrifted = List<Map<String, dynamic>>.generate(
        5,
        (i) => _productRow(
          id: _productId(21 + i),
          marketId: marketOne,
          areaId: areaOne,
          stallId: stallOne,
          name: 'SP ${21 + i}',
        ),
      );

      for (final duplicateMode in [true, false]) {
        final fixture = _CheckFixture(
          authHandler: _defaultAuth,
          catalogHandler: (request) {
            final path = request.url.path;
            if (path.endsWith('/markets')) {
              return catalogResponse([marketJson()]);
            }
            if (path.endsWith('/areas')) {
              return catalogResponse([areaJson()]);
            }
            if (path.endsWith('/stalls')) {
              return catalogResponse([
                _stallRow(id: stallOne, marketId: marketOne, areaId: areaOne),
              ]);
            }
            if (path.endsWith('/products')) {
              final page = int.parse(
                request.url.queryParameters['page'] ?? '1',
              );
              if (page == 1) {
                return productPageResponse(
                  pageOne,
                  page: 1,
                  limit: 20,
                  total: 28,
                );
              }
              return duplicateMode
                  ? productPageResponse(
                      pageTwoDuplicate,
                      page: 2,
                      limit: 20,
                      total: 28,
                    )
                  : productPageResponse(
                      pageTwoDrifted,
                      page: 2,
                      limit: 20,
                      total: 25,
                    );
            }
            return jsonResponse({'error': 'Unexpected'}, 404);
          },
        );
        addTearDown(fixture.dispose);
        final client = await fixture.signIn();
        await expectLater(
          checkCustomer(fixture.session, client),
          throwsStateError,
        );
      }
    },
  );

  test(
    'checkCustomer ném StateError khi sản phẩm sai quan hệ gian hàng/khu hoặc chi tiết không khớp danh sách',
    () async {
      // Trường hợp 1: sản phẩm gắn vào sạp thuộc khu không nằm trong /markets/:id/areas.
      final orphanFixture = _CheckFixture(
        authHandler: _defaultAuth,
        catalogHandler: (request) {
          final path = request.url.path;
          final query = request.url.queryParameters;
          if (path.endsWith('/markets')) return catalogResponse([marketJson()]);
          if (path.endsWith('/areas')) return catalogResponse([areaJson()]);
          if (path.endsWith('/stalls')) {
            if (query['areaId'] == areaOne) {
              return catalogResponse([
                _stallRow(id: stallOne, marketId: marketOne, areaId: areaOne),
              ]);
            }
            return catalogResponse([
              _stallRow(id: stallOne, marketId: marketOne, areaId: areaOne),
              _stallRow(
                id: _stallOrphan,
                marketId: marketOne,
                areaId: _areaOrphan,
                name: 'Gian ngoài khu',
              ),
            ]);
          }
          if (path.endsWith('/products')) {
            return productPageResponse([
              _productRow(
                id: productOne,
                marketId: marketOne,
                areaId: _areaOrphan,
                stallId: _stallOrphan,
                stallName: 'Gian ngoài khu',
              ),
            ]);
          }
          return jsonResponse({'error': 'Unexpected'}, 404);
        },
      );
      addTearDown(orphanFixture.dispose);
      final orphanClient = await orphanFixture.signIn();
      await expectLater(
        checkCustomer(orphanFixture.session, orphanClient),
        throwsStateError,
      );

      // Trường hợp 2: chi tiết sản phẩm khác giá so với danh sách.
      final detailMismatchFixture = _CheckFixture(
        authHandler: _defaultAuth,
        catalogHandler: (request) {
          final path = request.url.path;
          if (path.endsWith('/markets')) return catalogResponse([marketJson()]);
          if (path.endsWith('/areas')) return catalogResponse([areaJson()]);
          if (path.endsWith('/stalls')) {
            return catalogResponse([
              _stallRow(id: stallOne, marketId: marketOne, areaId: areaOne),
            ]);
          }
          if (path.endsWith('/products/$productTwo')) {
            return catalogResponse(
              _productRow(
                id: productTwo,
                marketId: marketOne,
                areaId: areaOne,
                stallId: stallOne,
                price: '99000.00',
              ),
            );
          }
          if (path.endsWith('/products')) {
            return productPageResponse([
              _productRow(
                id: productTwo,
                marketId: marketOne,
                areaId: areaOne,
                stallId: stallOne,
                price: '18000.00',
              ),
            ]);
          }
          return jsonResponse({'error': 'Unexpected'}, 404);
        },
      );
      addTearDown(detailMismatchFixture.dispose);
      final detailClient = await detailMismatchFixture.signIn();
      await expectLater(
        checkCustomer(detailMismatchFixture.session, detailClient),
        throwsStateError,
      );
    },
  );
}
