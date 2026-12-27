import 'dart:async';
import 'dart:io';

import 'package:dichoho/main_render_ui.dart';
import 'package:dichoho/screens/catalog_product_detail_page.dart';
import 'package:dichoho/screens/product_list_page.dart';
import 'package:dichoho/widgets/catalog_product_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_test_support.dart';
import 'catalog_test_support.dart';
import 'session_catalog_test_support.dart';

const _pSuccess = '40000000-0000-4000-8000-000000000101';
const _pLoading = '40000000-0000-4000-8000-000000000102';
const _pError404 = '40000000-0000-4000-8000-000000000103';
const _pCorrupt = '40000000-0000-4000-8000-000000000104';
const _pMissing = '40000000-0000-4000-8000-000000000105';
const _pCleartext = '40000000-0000-4000-8000-000000000106';
const _pUserInfo = '40000000-0000-4000-8000-000000000107';

const _supabaseUrl =
    'https://tmyugfowiqoitjrrfeoa.supabase.co/storage/v1/object/public/product-images/catalog/sample-1.png';
const _cdnQueryUrl =
    'https://cdn.fixture.invalid/shop/files/bamboo.png?v=1706804079&width=1500';
const _loadingUrl = 'https://cdn.fixture.invalid/products/slow-loading.png';
const _error404Url = 'https://cdn.fixture.invalid/products/not-found.png';
const _corruptUrl = 'https://cdn.fixture.invalid/products/corrupt-bytes.png';

class _CapturedImageRequest {
  _CapturedImageRequest({
    required this.uri,
    required this.headers,
    required this.cookieCount,
  });

  final Uri uri;
  final Map<String, List<String>> headers;
  final int cookieCount;
}

class _FakeHttpHeaders implements HttpHeaders {
  final Map<String, List<String>> values = <String, List<String>>{};

  @override
  void add(String name, Object value, {bool preserveHeaderCase = false}) {
    final key = preserveHeaderCase ? name : name.toLowerCase();
    values.putIfAbsent(key, () => <String>[]).add(value.toString());
  }

  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {
    final key = preserveHeaderCase ? name : name.toLowerCase();
    values[key] = <String>[value.toString()];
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

class _FakeImageHttpResponse extends Stream<List<int>>
    implements HttpClientResponse {
  _FakeImageHttpResponse({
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

class _FakeImageHttpRequest implements HttpClientRequest {
  _FakeImageHttpRequest({required this.uri, required this.onClose});

  @override
  final Uri uri;

  @override
  final _FakeHttpHeaders headers = _FakeHttpHeaders();

  @override
  final List<Cookie> cookies = <Cookie>[];

  final Future<HttpClientResponse> Function(_FakeImageHttpRequest request)
  onClose;

  @override
  Future<HttpClientResponse> close() => onClose(this);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeImageHttpClient implements HttpClient {
  _FakeImageHttpClient(this._responder);

  final Future<HttpClientResponse> Function(_FakeImageHttpRequest request)
  _responder;

  @override
  bool autoUncompress = true;

  @override
  Future<HttpClientRequest> getUrl(Uri url) async =>
      _FakeImageHttpRequest(uri: url, onClose: _responder);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ImageNetworkHarness {
  _ImageNetworkHarness({required this.pngBytes, this.pendingStreamFor});

  final List<int> pngBytes;
  final StreamController<List<int>>? Function(Uri uri, int attempt)?
  pendingStreamFor;
  final List<_CapturedImageRequest> requests = <_CapturedImageRequest>[];
  final Map<String, int> _attemptsByUrl = <String, int>{};
  final List<StreamController<List<int>>> _openedStreams =
      <StreamController<List<int>>>[];

  void install() {
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
    debugNetworkImageHttpClientProvider = () => _FakeImageHttpClient(_handle);
  }

  void dispose() {
    debugNetworkImageHttpClientProvider = null;
    for (final controller in _openedStreams) {
      if (!controller.isClosed) {
        unawaited(controller.close());
      }
    }
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
  }

  Future<HttpClientResponse> _handle(_FakeImageHttpRequest request) async {
    final copiedHeaders = <String, List<String>>{
      for (final entry in request.headers.values.entries)
        entry.key: List<String>.from(entry.value),
    };
    requests.add(
      _CapturedImageRequest(
        uri: request.uri,
        headers: copiedHeaders,
        cookieCount: request.cookies.length,
      ),
    );
    final url = request.uri.toString();
    final attempt = (_attemptsByUrl[url] ?? 0) + 1;
    _attemptsByUrl[url] = attempt;
    final pending = pendingStreamFor?.call(request.uri, attempt);
    if (pending != null) {
      _openedStreams.add(pending);
      return _FakeImageHttpResponse(
        statusCode: HttpStatus.ok,
        contentLength: pngBytes.length,
        stream: pending.stream,
      );
    }
    if (url == _error404Url) {
      return _FakeImageHttpResponse(
        statusCode: HttpStatus.notFound,
        contentLength: 0,
        stream: const Stream<List<int>>.empty(),
      );
    }
    if (url == _corruptUrl) {
      const badBytes = <int>[1, 2, 3, 4, 5, 6];
      return _FakeImageHttpResponse(
        statusCode: HttpStatus.ok,
        contentLength: badBytes.length,
        stream: Stream<List<int>>.value(badBytes),
      );
    }
    if (url == _supabaseUrl || url == _cdnQueryUrl) {
      return _FakeImageHttpResponse(
        statusCode: HttpStatus.ok,
        contentLength: pngBytes.length,
        stream: Stream<List<int>>.value(pngBytes),
      );
    }
    return _FakeImageHttpResponse(
      statusCode: HttpStatus.notFound,
      contentLength: 0,
      stream: const Stream<List<int>>.empty(),
    );
  }
}

Future<void> _withFakeImages({
  required List<int> pngBytes,
  StreamController<List<int>>? Function(Uri uri, int attempt)? pendingStreamFor,
  required Future<void> Function(_ImageNetworkHarness harness) body,
}) async {
  final harness = _ImageNetworkHarness(
    pngBytes: pngBytes,
    pendingStreamFor: pendingStreamFor,
  )..install();
  try {
    await body(harness);
  } finally {
    harness.dispose();
  }
}

Future<void> _settleImages(WidgetTester tester) async {
  await tester.runAsync(() async {
    await Future<void>.delayed(const Duration(milliseconds: 120));
  });
  await tester.pumpAndSettle();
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

Future<void> _chooseMarket(WidgetTester tester) async {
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
}

Map<String, dynamic> _productRow({
  required String id,
  required String name,
  required Object? imageUrl,
  bool inStock = true,
  String description = 'Rau sạch hái trong ngày.',
}) => {
  ...productJson(
    id: id,
    name: name,
    price: '25000.00',
    stock: inStock ? 10 : 0,
  ),
  'description': description,
  'image_url': imageUrl,
};

http.Response _catalogApi(
  http.Request request, {
  required List<Map<String, dynamic>> products,
  required List<String> apiCalls,
  required List<bool> policyChecks,
}) {
  final url = request.url;
  final isPublic = url.path == '/health' || url.path == '/api/auth/login';
  policyChecks.add(
    url.origin == 'https://minh-co-5-nguoi.onrender.com' &&
        !request.followRedirects &&
        request.headers['Authorization'] ==
            (isPublic ? null : 'Bearer $fixtureToken'),
  );
  apiCalls.add(url.path);
  switch (url.path) {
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
      return catalogResponse([marketJson()]);
    case '/api/markets/$marketOne/areas':
      return catalogResponse([areaJson()]);
    case '/api/stalls':
      return catalogResponse([stallJson()]);
    case '/api/products':
      final query = (url.queryParameters['search'] ?? '').trim().toLowerCase();
      final filtered = query.isEmpty
          ? products
          : products
                .where(
                  (row) =>
                      (row['name'] as String).toLowerCase().contains(query),
                )
                .toList();
      return productPageResponse(filtered, total: filtered.length);
    default:
      for (final row in products) {
        if (url.path == '/api/products/${row['id']}') {
          return catalogResponse(row);
        }
      }
      return jsonResponse({'error': 'Unexpected path ${url.path}'}, 404);
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  final samplePng = File(
    'test/fixtures/complaint_sample.png',
  ).readAsBytesSync();

  test(
    'CatalogProductImage.resolvePublicUrl chỉ nhận URL HTTPS công khai sạch',
    () {
      expect(CatalogProductImage.resolvePublicUrl(_supabaseUrl), _supabaseUrl);
      expect(
        CatalogProductImage.resolvePublicUrl('  $_cdnQueryUrl  '),
        _cdnQueryUrl,
      );
      for (final rejected in <String?>[
        null,
        '',
        '   ',
        'file:///private.png',
        'http://cleartext.invalid/product.png',
        'https://user:secret@cdn.fixture.invalid/product.png',
        'javascript:alert(1)',
        '/relative/path.png',
      ]) {
        expect(CatalogProductImage.resolvePublicUrl(rejected), isNull);
      }
    },
  );

  testWidgets(
    'Render UI qua buildRenderUi: danh sách + tìm kiếm hiển thị thành công, lỗi 404/hỏng, thiếu/http/userinfo URL và tách hoàn toàn khỏi token/cookie phiên',
    (tester) async {
      await _withFakeImages(
        pngBytes: samplePng,
        body: (imageHarness) async {
          final apiCalls = <String>[];
          final policyChecks = <bool>[];
          final rows = <Map<String, dynamic>>[
            _productRow(
              id: _pSuccess,
              name: 'Cua thịt Supabase',
              imageUrl: _supabaseUrl,
            ),
            _productRow(
              id: _pError404,
              name: 'Đũa lỗi 404',
              imageUrl: _error404Url,
            ),
            _productRow(
              id: _pCorrupt,
              name: 'Muỗng ảnh hỏng',
              imageUrl: _corruptUrl,
            ),
            _productRow(id: _pMissing, name: 'Rau chưa có ảnh', imageUrl: null),
            _productRow(
              id: _pCleartext,
              name: 'Món HTTP cleartext',
              imageUrl: 'http://cleartext.invalid/forbidden.png',
            ),
            _productRow(
              id: _pUserInfo,
              name: 'Món URL chứa userinfo',
              imageUrl: 'https://user:pass@cdn.fixture.invalid/secret.png',
            ),
          ];

          await _signInRenderUi(
            tester,
            (r) => _catalogApi(
              r,
              products: rows,
              apiCalls: apiCalls,
              policyChecks: policyChecks,
            ),
          );
          await _chooseMarket(tester);
          await _settleImages(tester);
          await tapKey(tester, 'render_tab_categories');
          await tapKey(tester, 'area_$areaOne');
          await tester.tap(find.byKey(const ValueKey('stall_$stallOne')));
          await tester.pump();
          await _settleImages(tester);

          expect(find.byType(ProductListPage), findsOneWidget);

          // 1. Ảnh Supabase thành công trên thẻ danh sách.
          final successCard = find.byKey(const ValueKey('product_$_pSuccess'));
          expect(successCard, findsOneWidget);
          expect(
            find.descendant(of: successCard, matching: find.byType(RawImage)),
            findsOneWidget,
          );
          final thumbSize = tester.getSize(
            find.descendant(
              of: successCard,
              matching: find.byType(CatalogProductImage),
            ),
          );
          expect(thumbSize, const Size(84, 84));

          // 2. Ảnh lỗi 404 và ảnh corrupt dùng errorBuilder với cùng kích thước ổn định.
          final errorCard = find.byKey(const ValueKey('product_$_pError404'));
          expect(
            find.descendant(of: errorCard, matching: find.text('Lỗi ảnh')),
            findsOneWidget,
          );
          expect(
            tester.getSize(
              find.descendant(
                of: errorCard,
                matching: find.byType(CatalogProductImage),
              ),
            ),
            const Size(84, 84),
          );

          final listScroll = find
              .descendant(
                of: find.byKey(const ValueKey('product_list')),
                matching: find.byType(Scrollable),
              )
              .first;

          await tester.scrollUntilVisible(
            find.byKey(const ValueKey('product_$_pCorrupt')),
            200,
            scrollable: listScroll,
          );
          await _settleImages(tester);
          expect(
            find.descendant(
              of: find.byKey(const ValueKey('product_$_pCorrupt')),
              matching: find.text('Lỗi ảnh'),
            ),
            findsOneWidget,
          );

          // 3. Thiếu URL, HTTP cleartext và URL userInfo dùng placeholder, không tải mạng.
          for (final id in [_pMissing, _pCleartext, _pUserInfo]) {
            final card = find.byKey(ValueKey('product_$id'));
            await tester.scrollUntilVisible(card, 200, scrollable: listScroll);
            await tester.pumpAndSettle();
            expect(
              find.descendant(of: card, matching: find.text('Chưa có ảnh')),
              findsOneWidget,
            );
            expect(
              tester.getSize(
                find.descendant(
                  of: card,
                  matching: find.byType(CatalogProductImage),
                ),
              ),
              const Size(84, 84),
            );
          }

          // 4. Tìm kiếm chung luồng (tìm theo tên + tìm toàn chợ) vẫn hiển thị ảnh từ URL backend.
          await tester.scrollUntilVisible(
            find.byKey(const ValueKey('product_search')),
            -300,
            scrollable: listScroll,
          );
          await tester.pumpAndSettle();
          await tester.enterText(
            find.byKey(const ValueKey('product_search')),
            'Cua',
          );
          await tapKey(tester, 'submit_product_search');
          await _settleImages(tester);
          expect(
            find.byKey(const ValueKey('product_$_pSuccess')),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: find.byKey(const ValueKey('product_$_pSuccess')),
              matching: find.byType(RawImage),
            ),
            findsOneWidget,
          );

          // Mở luồng tìm toàn chợ từ ProductListPage.
          await tapKey(tester, 'search_whole_market');
          await _settleImages(tester);
          expect(find.text('Tìm sản phẩm'), findsOneWidget);
          expect(
            find.descendant(
              of: find.byKey(const ValueKey('product_$_pSuccess')),
              matching: find.byType(RawImage),
            ),
            findsOneWidget,
          );

          // 5. Xác minh cách ly bảo mật: RenderUiHttpClient không hề nhận yêu cầu ảnh,
          // và mọi yêu cầu ảnh công khai đều không có Authorization / Cookie.
          expect(policyChecks, isNotEmpty);
          expect(policyChecks.every((ok) => ok), isTrue);
          expect(
            apiCalls.any(
              (path) =>
                  path.contains('product-images') || path.endsWith('.png'),
            ),
            isFalse,
          );
          expect(imageHarness.requests, isNotEmpty);
          for (final req in imageHarness.requests) {
            expect(req.uri.scheme, 'https');
            expect(req.uri.userInfo, isEmpty);
            expect(req.headers.containsKey('authorization'), isFalse);
            expect(req.headers.containsKey('cookie'), isFalse);
            expect(req.cookieCount, 0);
          }
          expect(
            imageHarness.requests.any(
              (r) => r.uri.toString().contains('cleartext'),
            ),
            isFalse,
          );
          expect(
            imageHarness.requests.any(
              (r) => r.uri.toString().contains('secret'),
            ),
            isFalse,
          );
          expect(tester.takeException(), isNull);
        },
      );
    },
  );

  testWidgets(
    'Render UI Chi tiết & Danh sách: kiểm chứng trạng thái loadingBuilder (chunk progress) -> thành công giữ nguyên kích thước, lỗi 404 và thiếu URL',
    (tester) async {
      final listChunk = StreamController<List<int>>();
      final detailChunk = StreamController<List<int>>();
      await _withFakeImages(
        pngBytes: samplePng,
        pendingStreamFor: (uri, attempt) {
          if (uri.toString() == _loadingUrl && attempt == 1) return listChunk;
          if (uri.toString() == _cdnQueryUrl && attempt == 2) {
            return detailChunk;
          }
          return null;
        },
        body: (imageHarness) async {
          final apiCalls = <String>[];
          final policyChecks = <bool>[];
          final rows = <Map<String, dynamic>>[
            _productRow(
              id: _pLoading,
              name: 'Cà chua tải chậm',
              imageUrl: _loadingUrl,
            ),
            _productRow(
              id: _pSuccess,
              name: 'Đũa tre CDN query',
              imageUrl: _cdnQueryUrl,
            ),
            _productRow(
              id: _pError404,
              name: 'Chổi lỗi ảnh',
              imageUrl: _error404Url,
            ),
            _productRow(
              id: _pMissing,
              name: 'Hành thiếu ảnh',
              imageUrl: null,
              inStock: false,
            ),
          ];

          await _signInRenderUi(
            tester,
            (r) => _catalogApi(
              r,
              products: rows,
              apiCalls: apiCalls,
              policyChecks: policyChecks,
            ),
          );
          await tapKey(tester, 'api_choose_market');
          final marketCard = find.byKey(const ValueKey('market_$marketOne'));
          if (marketCard.evaluate().isEmpty) {
            await tester.scrollUntilVisible(
              marketCard,
              200,
              scrollable: find.byType(Scrollable).first,
            );
          }
          // Chọn chợ sẽ tải ngay danh sách sản phẩm trên Trang chủ;
          // không pumpAndSettle vì CircularProgressIndicator đang xoay ở ảnh tải chậm.
          await tester.tap(marketCard);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));

          final homeScroll = find.byType(Scrollable).first;
          final loadingCard = find.byKey(const ValueKey('product_$_pLoading'));
          if (loadingCard.evaluate().isEmpty) {
            await tester.drag(homeScroll, const Offset(0, -350));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 200));
          }

          // Đẩy một phần byte để kích hoạt loadingBuilder thật với ImageChunkEvent.
          listChunk.add(samplePng.sublist(0, 16));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 40)),
          );
          await tester.pump();

          expect(
            find.descendant(
              of: loadingCard,
              matching: find.byKey(const ValueKey('catalog_image_loading')),
            ),
            findsOneWidget,
          );
          final loadingThumbSize = tester.getSize(
            find.descendant(
              of: loadingCard,
              matching: find.byType(CatalogProductImage),
            ),
          );
          expect(loadingThumbSize, const Size(84, 84));

          // Hoàn tất stream ảnh danh sách -> chuyển sang RawImage không đổi kích thước.
          listChunk.add(samplePng.sublist(16));
          await listChunk.close();
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 120)),
          );
          await tester.pump();
          expect(
            find.descendant(of: loadingCard, matching: find.byType(RawImage)),
            findsOneWidget,
          );
          expect(
            tester.getSize(
              find.descendant(
                of: loadingCard,
                matching: find.byType(CatalogProductImage),
              ),
            ),
            loadingThumbSize,
          );

          // Mở Chi tiết sản phẩm có URL CDN chứa query đang tải chậm -> kiểm tra loadingBuilder % -> thành công.
          final successCard = find.byKey(const ValueKey('product_$_pSuccess'));
          await tester.scrollUntilVisible(
            successCard,
            200,
            scrollable: homeScroll,
          );
          await _settleImages(tester);
          await tester.tap(successCard);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
          expect(find.byType(CatalogProductDetailPage), findsOneWidget);

          detailChunk.add(samplePng.sublist(0, samplePng.length ~/ 2));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 40)),
          );
          await tester.pump();

          final detailPage = find.byType(CatalogProductDetailPage);
          final heroFinder = find.descendant(
            of: detailPage,
            matching: find.byType(CatalogProductImage),
          );
          expect(heroFinder, findsOneWidget);
          expect(
            find.descendant(
              of: heroFinder,
              matching: find.byKey(const ValueKey('catalog_image_loading')),
            ),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: heroFinder,
              matching: find.textContaining('Đang tải ảnh'),
            ),
            findsOneWidget,
          );
          final heroLoadingSize = tester.getSize(heroFinder);
          expect(heroLoadingSize.height, 228);

          detailChunk.add(samplePng.sublist(samplePng.length ~/ 2));
          await detailChunk.close();
          await _settleImages(tester);

          expect(
            find.descendant(of: heroFinder, matching: find.byType(RawImage)),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: heroFinder,
              matching: find.byKey(const ValueKey('catalog_image_loading')),
            ),
            findsNothing,
          );
          expect(tester.getSize(heroFinder), heroLoadingSize);

          // Quay về danh sách Trang chủ, mở Chi tiết sản phẩm lỗi 404.
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          final errorCard = find.byKey(const ValueKey('product_$_pError404'));
          await tester.scrollUntilVisible(
            errorCard,
            200,
            scrollable: homeScroll,
          );
          await tapKey(tester, 'product_$_pError404');
          await _settleImages(tester);
          expect(find.text('Không tải được ảnh sản phẩm'), findsOneWidget);
          expect(tester.getSize(heroFinder).height, 228);

          // Quay về danh sách Trang chủ, mở Chi tiết sản phẩm thiếu URL.
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          final missingCard = find.byKey(const ValueKey('product_$_pMissing'));
          await tester.scrollUntilVisible(
            missingCard,
            200,
            scrollable: homeScroll,
          );
          await tapKey(tester, 'product_$_pMissing');
          await tester.pumpAndSettle();
          expect(find.text('Chưa có ảnh sản phẩm'), findsOneWidget);
          expect(tester.getSize(heroFinder).height, 228);

          // Mọi yêu cầu ảnh đều sạch không token/cookie; RenderUiHttpClient giữ nguyên chính sách.
          expect(policyChecks.every((ok) => ok), isTrue);
          for (final req in imageHarness.requests) {
            expect(req.headers.containsKey('authorization'), isFalse);
            expect(req.headers.containsKey('cookie'), isFalse);
            expect(req.cookieCount, 0);
          }
          expect(tester.takeException(), isNull);
        },
      );
    },
  );

  testWidgets(
    'Render UI màn hẹp 320x568 chữ 145%: danh sách, tìm kiếm và chi tiết ảnh thành công/lỗi/thiếu không tràn, thao tác thêm giỏ ổn định',
    (tester) async {
      setSmallScreen(tester);
      tester.platformDispatcher.textScaleFactorTestValue = 1.45;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await _withFakeImages(
        pngBytes: samplePng,
        body: (imageHarness) async {
          final apiCalls = <String>[];
          final policyChecks = <bool>[];
          final rows = <Map<String, dynamic>>[
            _productRow(
              id: _pSuccess,
              name: 'Cua thịt Cà Mau tươi sống loại 1 đóng dây gọn',
              imageUrl: _supabaseUrl,
              description: 'Cua tươi mỗi sáng, chắc thịt, cân đúng ký tại sạp.',
            ),
            _productRow(
              id: _pError404,
              name: 'Đũa tre tự nhiên hộp 10 đôi',
              imageUrl: _error404Url,
            ),
            _productRow(
              id: _pMissing,
              name: 'Rau cải ngọt hữu cơ tươi sạch',
              imageUrl: null,
            ),
          ];

          await _signInRenderUi(
            tester,
            (r) => _catalogApi(
              r,
              products: rows,
              apiCalls: apiCalls,
              policyChecks: policyChecks,
            ),
          );
          await _chooseMarket(tester);
          await _settleImages(tester);
          await tapKey(tester, 'render_tab_categories');
          await tester.scrollUntilVisible(
            find.byKey(const ValueKey('area_$areaOne')),
            180,
            scrollable: find.byType(Scrollable).first,
          );
          await tapKey(tester, 'area_$areaOne');
          final stallCard = find.byKey(const ValueKey('stall_$stallOne'));
          await tester.scrollUntilVisible(
            stallCard,
            180,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.ensureVisible(stallCard);
          await tester.pumpAndSettle();
          await tester.tap(stallCard);
          await tester.pump();
          await _settleImages(tester);

          // Kiểm tra danh sách có cả ảnh thành công, lỗi và thiếu trên màn hẹp chữ lớn.
          final listScroll = find
              .descendant(
                of: find.byKey(const ValueKey('product_list')),
                matching: find.byType(Scrollable),
              )
              .first;
          for (final id in [_pSuccess, _pError404, _pMissing]) {
            await tester.scrollUntilVisible(
              find.byKey(ValueKey('product_$id')),
              180,
              scrollable: listScroll,
            );
            await tester.pumpAndSettle();
            final size = tester.getSize(
              find.descendant(
                of: find.byKey(ValueKey('product_$id')),
                matching: find.byType(CatalogProductImage),
              ),
            );
            expect(size, const Size(84, 84));
          }

          // Tìm kiếm trên màn hẹp rồi mở Chi tiết sản phẩm ảnh thành công.
          await tester.scrollUntilVisible(
            find.byKey(const ValueKey('product_search')),
            -240,
            scrollable: listScroll,
          );
          await tester.pumpAndSettle();
          await tester.enterText(
            find.byKey(const ValueKey('product_search')),
            'Cua',
          );
          await tapKey(tester, 'submit_product_search');
          await _settleImages(tester);

          await tester.scrollUntilVisible(
            find.byKey(const ValueKey('product_$_pSuccess')),
            180,
            scrollable: listScroll,
          );
          await tapKey(tester, 'product_$_pSuccess');
          await _settleImages(tester);
          final detailPage = find.byType(CatalogProductDetailPage);
          expect(detailPage, findsOneWidget);
          final heroFinder = find.descendant(
            of: detailPage,
            matching: find.byType(CatalogProductImage),
          );
          final heroSize = tester.getSize(heroFinder);
          expect(heroSize.height, 196);
          expect(
            find.descendant(of: heroFinder, matching: find.byType(RawImage)),
            findsOneWidget,
          );

          // Cuộn xuống thêm vào giỏ vẫn hoạt động bình thường trên màn hẹp chữ lớn.
          final detailScroll = find.byType(Scrollable).first;
          await tester.scrollUntilVisible(
            find.byKey(const ValueKey('add_to_cart')),
            200,
            scrollable: detailScroll,
          );
          await tapKey(tester, 'add_to_cart');
          expect(
            find.textContaining('Đã thêm Cua thịt Cà Mau'),
            findsOneWidget,
          );
          // Chờ SnackBar tự ẩn để không che thẻ sản phẩm cuối trên màn hẹp 320x568.
          await tester.pump(const Duration(seconds: 5));
          await tester.pumpAndSettle();

          // Kiểm tra thêm chi tiết lỗi ảnh và thiếu ảnh ở 320x568 chữ 145%.
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          await tester.scrollUntilVisible(
            find.byKey(const ValueKey('product_search')),
            -240,
            scrollable: listScroll,
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byTooltip('Xóa tìm kiếm'));
          await _settleImages(tester);

          await tester.scrollUntilVisible(
            find.byKey(const ValueKey('product_$_pError404')),
            180,
            scrollable: listScroll,
          );
          await tapKey(tester, 'product_$_pError404');
          await _settleImages(tester);
          expect(find.text('Không tải được ảnh sản phẩm'), findsOneWidget);
          expect(tester.getSize(heroFinder).height, 196);

          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          await tester.scrollUntilVisible(
            find.byKey(const ValueKey('product_$_pMissing')),
            180,
            scrollable: listScroll,
          );
          await tapKey(tester, 'product_$_pMissing');
          await tester.pumpAndSettle();
          expect(find.text('Chưa có ảnh sản phẩm'), findsOneWidget);
          expect(tester.getSize(heroFinder).height, 196);

          expect(policyChecks.every((ok) => ok), isTrue);
          expect(tester.takeException(), isNull);
        },
      );
    },
  );

  testWidgets(
    'Hồi quy 15.2 chỉ đọc (!hasApiCart): không phát yêu cầu ảnh mạng khi sản phẩm có image_url',
    (tester) async {
      await _withFakeImages(
        pngBytes: samplePng,
        body: (imageHarness) async {
          final row = _productRow(
            id: productOne,
            name: 'Cải xanh chỉ đọc',
            imageUrl: _supabaseUrl,
          );
          final harness = SessionCatalogHarness(
            authHandler: (r) => r.url.path.endsWith('/me')
                ? jsonResponse({'user': userJson()})
                : jsonResponse({'error': 'Unexpected'}, 404),
            catalogHandler: (r) {
              final path = r.url.path;
              if (path.endsWith('/markets')) {
                return catalogResponse([marketJson()]);
              }
              if (path.endsWith('/areas')) {
                return catalogResponse([areaJson()]);
              }
              if (path.endsWith('/stalls')) {
                return catalogResponse([stallJson()]);
              }
              if (path.endsWith('/products/$productOne')) {
                return catalogResponse(row);
              }
              if (path.endsWith('/products')) {
                return productPageResponse([row]);
              }
              return jsonResponse({'error': 'Unexpected'}, 404);
            },
          )..tokens.token = fixtureToken;

          await tester.pumpWidget(harness.buildApp());
          await tester.pumpAndSettle();
          await _chooseMarket(tester);
          await tapKey(tester, 'api_open_directory');
          await tapKey(tester, 'area_$areaOne');
          await tapKey(tester, 'stall_$stallOne');
          await tapKey(tester, 'product_$productOne');

          expect(find.byType(CatalogProductDetailPage), findsOneWidget);
          expect(find.byType(CatalogProductImage), findsNothing);
          expect(imageHarness.requests, isEmpty);
          expect(tester.takeException(), isNull);
        },
      );
    },
  );
}
