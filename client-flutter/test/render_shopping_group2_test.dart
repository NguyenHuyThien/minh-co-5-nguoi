import 'dart:async';
import 'dart:io';

import 'package:dichoho/main_render_ui.dart';
import 'package:dichoho/screens/catalog_product_detail_page.dart';
import 'package:dichoho/screens/market_area_page.dart';
import 'package:dichoho/screens/market_selection_page.dart';
import 'package:dichoho/screens/product_list_page.dart';
import 'package:dichoho/screens/render_category_tab.dart';
import 'package:dichoho/screens/stall_list_page.dart';
import 'package:dichoho/services/market_location_service.dart';
import 'package:dichoho/services/mock_market_service.dart';
import 'package:dichoho/utils/market_distance.dart';
import 'package:dichoho/widgets/catalog_product_image.dart';
import 'package:dichoho/widgets/render_ui_surfaces.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_test_support.dart';
import 'catalog_test_support.dart';
import 'session_catalog_test_support.dart';

const _imgOk =
    'https://tmyugfowiqoitjrrfeoa.supabase.co/storage/v1/object/public/product-images/group2-ok.png';
const _imgErr = 'https://cdn.fixture.invalid/products/group2-404.png';

class _FixedLocationService implements MarketLocationService {
  _FixedLocationService(this.result);

  final MarketLocationResult result;

  @override
  Future<MarketLocationResult> getApproximateLocation() async => result;
}

class _FakeHttpHeaders implements HttpHeaders {
  final Map<String, List<String>> values = <String, List<String>>{};

  @override
  void add(String name, Object value, {bool preserveHeaderCase = false}) {
    values
        .putIfAbsent(name.toLowerCase(), () => <String>[])
        .add(value.toString());
  }

  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {
    values[name.toLowerCase()] = <String>[value.toString()];
  }

  @override
  void forEach(void Function(String name, List<String> values) action) {
    values.forEach(action);
  }

  @override
  List<String>? operator [](String name) => values[name.toLowerCase()];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeImageResponse extends Stream<List<int>>
    implements HttpClientResponse {
  _FakeImageResponse({
    required this.statusCode,
    required this.contentLength,
    required Stream<List<int>> stream,
  }) : _stream = stream;

  @override
  final int statusCode;

  @override
  final int contentLength;

  final Stream<List<int>> _stream;

  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => _stream.listen(
    onData,
    onError: onError,
    onDone: onDone,
    cancelOnError: cancelOnError,
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeImageRequest implements HttpClientRequest {
  _FakeImageRequest({required this.uri, required this.onClose});

  @override
  final Uri uri;

  @override
  final _FakeHttpHeaders headers = _FakeHttpHeaders();

  @override
  final List<Cookie> cookies = <Cookie>[];

  final Future<HttpClientResponse> Function(Uri uri) onClose;

  @override
  Future<HttpClientResponse> close() => onClose(uri);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeImageClient implements HttpClient {
  _FakeImageClient(this.onClose);

  final Future<HttpClientResponse> Function(Uri uri) onClose;

  @override
  bool autoUncompress = true;

  @override
  Future<HttpClientRequest> getUrl(Uri url) async =>
      _FakeImageRequest(uri: url, onClose: onClose);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _signInRenderUi(
  WidgetTester tester, {
  required http.Response Function(http.Request) respond,
  MarketLocationService? locationService,
}) async {
  await tester.pumpWidget(
    buildRenderUi(
      clientFactory: () => MockClient((request) async => respond(request)),
      locationService: locationService,
    ),
  );
  await tester.pumpAndSettle();
  final emailField = find.byKey(const ValueKey('login_email'));
  await tester.ensureVisible(emailField);
  await tester.enterText(emailField, userJson()['email'] as String);
  final passwordField = find.byKey(const ValueKey('login_password'));
  await tester.ensureVisible(passwordField);
  await tester.enterText(passwordField, 'fixture-password');
  await tester.pumpAndSettle();
  await tapKey(tester, 'login_submit');
}

Future<void> _settleImages(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 120)),
  );
  await tester.pumpAndSettle();
}

void main() {
  final samplePng = File(
    'test/fixtures/complaint_sample.png',
  ).readAsBytesSync();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
  });

  tearDown(() {
    debugNetworkImageHttpClientProvider = null;
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
  });

  testWidgets(
    'Nhóm 2 Render UI 320x568 chữ 145%: trọn luồng Đi chợ -> GPS chọn chợ -> Khu vực -> Gian hàng -> Sản phẩm (ảnh/bàn phím) -> Chi tiết (nút ±48dp + thêm giỏ) -> Back',
    (tester) async {
      setSmallScreen(tester);
      tester.platformDispatcher.textScaleFactorTestValue = 1.45;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      final imageRequests = <Uri>[];
      debugNetworkImageHttpClientProvider = () => _FakeImageClient((uri) async {
        imageRequests.add(uri);
        if (uri.toString() == _imgOk) {
          return _FakeImageResponse(
            statusCode: HttpStatus.ok,
            contentLength: samplePng.length,
            stream: Stream<List<int>>.value(samplePng),
          );
        }
        return _FakeImageResponse(
          statusCode: HttpStatus.notFound,
          contentLength: 0,
          stream: const Stream<List<int>>.empty(),
        );
      });
      try {
        final products = [
          {
            ...productJson(
              id: productOne,
              name: 'Cải ngọt hữu cơ tươi sáng sớm',
              price: '24000.00',
              stock: 8,
            ),
            'description': 'Rau hái mới trong ngày, cọng giòn.',
            'image_url': _imgOk,
          },
          {
            ...productJson(
              id: productTwo,
              name: 'Cà chua lỗi ảnh thử nghiệm',
              price: '18000.00',
              stock: 4,
            ),
            'image_url': _imgErr,
          },
        ];

        http.Response handler(http.Request request) {
          switch (request.url.path) {
            case '/health':
              return jsonResponse({
                'thanhCong': true,
                'duLieu': {'trangThai': 'OK'},
              });
            case '/api/auth/login':
              return jsonResponse({'token': fixtureToken, 'user': userJson()});
            case '/api/auth/me':
              return jsonResponse({'user': userJson()});
            case '/api/markets':
              return catalogResponse([
                {
                  ...marketJson(id: marketOne),
                  'name': 'Chợ Bến Thành',
                  'address': 'Lê Lợi, Quận 1, TP.HCM',
                  'latitude': 10.7725,
                  'longitude': 106.6980,
                },
                {
                  ...marketJson(id: marketTwo),
                  'name': 'Chợ Tân Định',
                  'address': 'Hai Bà Trưng, Quận 1, TP.HCM',
                  'latitude': 10.7894,
                  'longitude': 106.6897,
                },
              ]);
            case '/api/markets/$marketOne/areas':
              return catalogResponse([
                {
                  ...areaJson(id: areaOne, marketId: marketOne),
                  'name': 'Khu Rau Củ Tươi',
                  'description': 'Rau củ sạch từ Đà Lạt và miền Tây',
                },
              ]);
            case '/api/stalls':
              return catalogResponse([
                {
                  ...stallJson(
                    id: stallOne,
                    marketId: marketOne,
                    areaId: areaOne,
                  ),
                  'name': 'Sạp Cô Tư Rau Sạch',
                  'stall_code': 'A01',
                },
              ]);
            case '/api/products':
              return productPageResponse(products, total: products.length);
            case '/api/products/$productOne':
              return catalogResponse(products.first);
            default:
              return jsonResponse({
                'error': 'Unexpected ${request.url.path}',
              }, 404);
          }
        }

        await _signInRenderUi(
          tester,
          respond: handler,
          locationService: _FixedLocationService(
            const MarketLocationResult.ok(
              GeoPoint(latitude: 10.7726, longitude: 106.6981),
            ),
          ),
        );

        // 1. Tab Trang chủ dùng hệ SurfaceCard / SectionHeader / StatusPill + NavigationBar 4 tab.
        expect(find.byKey(const ValueKey('render_navigation')), findsOneWidget);
        expect(find.byType(RenderSurfaceCard), findsWidgets);
        expect(find.byType(RenderSectionHeader), findsWidgets);
        expect(find.text('Trang chủ'), findsOneWidget);
        expect(find.text('Danh mục'), findsOneWidget);
        expect(find.text('Đơn hàng'), findsOneWidget);
        expect(find.text('Cá nhân'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('api_selected_market')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        // 2. Chọn chợ + gợi ý gần nhất GPS bằng ListView.builder & RenderSurfaceCard.
        await tapKey(tester, 'api_choose_market');
        expect(find.byType(MarketSelectionPage), findsOneWidget);
        expect(find.byKey(const ValueKey('market_list')), findsOneWidget);
        expect(find.byType(RenderInfoBanner), findsOneWidget);
        await tapKey(tester, 'find_nearest_market');
        expect(
          find.byKey(const ValueKey('nearest_market_status')),
          findsOneWidget,
        );

        final marketListScroll = find
            .descendant(
              of: find.byKey(const ValueKey('market_list')),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('market_$marketOne')),
          180,
          scrollable: marketListScroll,
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('nearest_market_badge')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('market_distance_$marketOne')),
          findsOneWidget,
        );
        await tapKey(tester, 'market_$marketOne');
        expect(find.text('Chợ Bến Thành'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // 3. Tab Danh mục hiển thị lưới khu vực thực của chợ đã chọn.
        await _settleImages(tester);
        await tapKey(tester, 'render_tab_categories');
        expect(find.byType(RenderCategoryTab), findsOneWidget);
        final areaScroll = find.byType(Scrollable).first;
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('area_$areaOne')),
          180,
          scrollable: areaScroll,
        );
        expect(
          find.byKey(const ValueKey('category_area_grid')),
          findsOneWidget,
        );
        await tapKey(tester, 'area_$areaOne');
        expect(tester.takeException(), isNull);

        // 4. Gian hàng hiển thị mã sạp A01 + pill Đang hoạt động.
        expect(find.byType(StallListPage), findsOneWidget);
        expect(find.byKey(const ValueKey('stall_list')), findsOneWidget);
        final stallScroll = find
            .descendant(
              of: find.byKey(const ValueKey('stall_list')),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('stall_$stallOne')),
          180,
          scrollable: stallScroll,
        );
        expect(find.text('A01'), findsOneWidget);
        expect(find.text('Mã sạp: A01'), findsOneWidget);
        expect(find.text('Đang hoạt động'), findsOneWidget);
        await tapKey(tester, 'stall_$stallOne');
        await _settleImages(tester);
        expect(tester.takeException(), isNull);

        // 5. Danh sách sản phẩm: ảnh thành công, ảnh lỗi 404 và bàn phím mở trên 320x568.
        expect(find.byType(ProductListPage), findsOneWidget);
        expect(find.byKey(const ValueKey('product_list')), findsOneWidget);
        final productScroll = find
            .descendant(
              of: find.byKey(const ValueKey('product_list')),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('product_$productOne')),
          180,
          scrollable: productScroll,
        );
        await _settleImages(tester);
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('product_$productOne')),
            matching: find.byType(RawImage),
          ),
          findsOneWidget,
        );
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('product_$productTwo')),
          180,
          scrollable: productScroll,
        );
        await _settleImages(tester);
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('product_$productTwo')),
            matching: find.text('Lỗi ảnh'),
          ),
          findsOneWidget,
        );

        // Mở bàn phím trên màn hẹp chữ 145%: vẫn thấy ô tìm & nút Tìm kiếm, không tràn.
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('product_search')),
          -240,
          scrollable: productScroll,
        );
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('product_search')),
          'Cải',
        );
        tester.view.viewInsets = const FakeViewPadding(bottom: 260);
        await tester.pumpAndSettle();
        expect(find.text('Tìm sản phẩm'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('submit_product_search')).hitTestable(),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        tester.view.resetViewInsets();
        await tester.pumpAndSettle();

        // 6. Chi tiết SP: ảnh hero 196, nút tăng/giảm >= 48x48 dp, tăng số lượng và thêm giỏ.
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('product_$productOne')),
          180,
          scrollable: productScroll,
        );
        await tapKey(tester, 'product_$productOne');
        await _settleImages(tester);
        expect(find.byType(CatalogProductDetailPage), findsOneWidget);
        expect(tester.getSize(find.byType(CatalogProductImage)).height, 196);

        final detailScroll = find.byType(Scrollable).first;
        final incFinder = find.byKey(
          const ValueKey('product_quantity_increase'),
        );
        final decFinder = find.byKey(
          const ValueKey('product_quantity_decrease'),
        );
        await tester.scrollUntilVisible(
          incFinder,
          180,
          scrollable: detailScroll,
        );
        await tester.pumpAndSettle();

        final decSize = tester.getSize(decFinder);
        final incSize = tester.getSize(incFinder);
        expect(decSize.width, greaterThanOrEqualTo(48));
        expect(decSize.height, greaterThanOrEqualTo(48));
        expect(incSize.width, greaterThanOrEqualTo(48));
        expect(incSize.height, greaterThanOrEqualTo(48));

        await tapKey(tester, 'product_quantity_increase');
        expect(find.text('2 kg'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('add_to_cart')),
          180,
          scrollable: detailScroll,
        );
        await tapKey(tester, 'add_to_cart');
        expect(find.textContaining('Đã thêm Cải ngọt'), findsOneWidget);

        // 7. Back hệ thống lần lượt về tab Trang chủ giữ nguyên chợ & badge giỏ hàng trên AppBar.
        for (final expected in [
          ProductListPage,
          StallListPage,
          RenderCategoryTab,
        ]) {
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          expect(find.byType(expected), findsOneWidget);
        }
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('api_selected_market')),
          findsOneWidget,
        );
        expect(find.text('Chợ Bến Thành'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('open_cart')),
            matching: find.text('1'),
          ),
          findsOneWidget,
        );
        expect(imageRequests, isNotEmpty);
        expect(tester.takeException(), isNull);
      } finally {
        debugNetworkImageHttpClientProvider = null;
      }
    },
  );

  testWidgets(
    'Nhóm 2 Render UI: hộp thoại đổi chợ xóa giỏ + trạng thái lỗi RenderStatusStateView và thử lại',
    (tester) async {
      var marketCalls = 0;
      http.Response handler(http.Request request) {
        switch (request.url.path) {
          case '/health':
            return jsonResponse({
              'thanhCong': true,
              'duLieu': {'trangThai': 'OK'},
            });
          case '/api/auth/login':
            return jsonResponse({'token': fixtureToken, 'user': userJson()});
          case '/api/auth/me':
            return jsonResponse({'user': userJson()});
          case '/api/markets':
            marketCalls++;
            if (marketCalls == 1) {
              return jsonResponse({'error': 'Temporary error'}, 500);
            }
            return catalogResponse([
              {...marketJson(id: marketOne), 'name': 'Chợ Bến Thành'},
              {...marketJson(id: marketTwo), 'name': 'Chợ Tân Định'},
            ]);
          case '/api/stalls':
            return catalogResponse([stallJson()]);
          case '/api/products':
            return productPageResponse([productJson()]);
          case '/api/products/$productOne':
            return catalogResponse(productJson());
          default:
            return jsonResponse({'error': 'Unexpected'}, 404);
        }
      }

      await _signInRenderUi(tester, respond: handler);
      await tapKey(tester, 'api_choose_market');

      // Lỗi lần đầu dùng RenderStatusStateView + market_retry.
      expect(find.byType(RenderStatusStateView), findsOneWidget);
      await tapKey(tester, 'market_retry');
      await tapKey(tester, 'market_$marketOne');

      // Thêm 1 sản phẩm vào giỏ ngay từ danh sách Trang chủ.
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('product_$productOne')),
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await tapKey(tester, 'product_$productOne');
      await tapKey(tester, 'add_to_cart');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // Đổi sang chợ 2 -> Hủy giữ nguyên giỏ và chợ 1.
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('api_choose_market')),
        -220,
        scrollable: find.byType(Scrollable).first,
      );
      await tapKey(tester, 'api_choose_market');
      await tapKey(tester, 'market_$marketTwo');
      expect(find.text('Đổi chợ đang mua?'), findsOneWidget);
      await tester.tap(find.text('Hủy'));
      await tester.pumpAndSettle();
      expect(find.text('Chợ Bến Thành'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('open_cart')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );

      // Xác nhận đổi chợ -> chuyển sang Chợ Tân Định và xóa giỏ.
      await tapKey(tester, 'api_choose_market');
      await tapKey(tester, 'market_$marketTwo');
      await tapKey(tester, 'confirm_market_change');
      expect(find.text('Chợ Tân Định'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('open_cart')),
          matching: find.text('1'),
        ),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Nhóm 2 cách ly Demo & 15.2 chỉ đọc: Demo giữ selector mẫu, 15.2 không tải ảnh mạng',
    (tester) async {
      final imageRequests = <Uri>[];
      debugNetworkImageHttpClientProvider = () => _FakeImageClient((uri) async {
        imageRequests.add(uri);
        return _FakeImageResponse(
          statusCode: HttpStatus.ok,
          contentLength: samplePng.length,
          stream: Stream<List<int>>.value(samplePng),
        );
      });
      try {
        // 1. Demo giữ nguyên giao diện và selector kịch bản mẫu.
        await tester.pumpWidget(
          MaterialApp(home: MarketSelectionPage(service: null)),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('market_scenario')), findsOneWidget);
        expect(find.byType(RenderSurfaceCard), findsNothing);
        await tester.pumpWidget(
          MaterialApp(
            home: MarketAreaPage(market: MockMarketService.sampleMarkets.first),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(RenderSurfaceCard), findsNothing);

        // 2. Nhánh 15.2 chỉ đọc không dùng RenderSurfaceCard và không phát yêu cầu ảnh mạng.
        final harness = SessionCatalogHarness(
          authHandler: (_) => jsonResponse({'user': userJson()}),
          catalogHandler: (request) {
            final path = request.url.path;
            if (path.endsWith('/products/$productOne')) {
              return catalogResponse({
                ...productJson(id: productOne, name: 'Rau 15.2'),
                'image_url': _imgOk,
              });
            }
            if (path.endsWith('/products')) {
              return productPageResponse([
                {
                  ...productJson(id: productOne, name: 'Rau 15.2'),
                  'image_url': _imgOk,
                },
              ]);
            }
            return defaultCatalog(request);
          },
        )..tokens.token = fixtureToken;

        await tester.pumpWidget(harness.buildApp());
        await tester.pumpAndSettle();
        expect(find.byType(RenderSurfaceCard), findsNothing);
        await tapKey(tester, 'api_choose_market');
        await tapKey(tester, 'market_$marketOne');
        await tapKey(tester, 'api_open_directory');
        await tapKey(tester, 'area_$areaOne');
        await tapKey(tester, 'stall_$stallOne');
        await tapKey(tester, 'product_$productOne');
        expect(find.byType(CatalogProductDetailPage), findsOneWidget);
        expect(imageRequests, isEmpty);
        expect(tester.takeException(), isNull);
      } finally {
        debugNetworkImageHttpClientProvider = null;
      }
    },
  );
}
