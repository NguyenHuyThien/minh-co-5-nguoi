import 'dart:async';
import 'package:dichoho/main.dart';
import 'package:dichoho/services/api_config.dart';
import 'package:dichoho/services/catalog_http_client.dart';
import 'package:dichoho/state/session_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'auth_test_support.dart';
import 'catalog_test_support.dart';

class TrackingCatalogClient extends http.BaseClient {
  TrackingCatalogClient(this._inner);
  final http.Client _inner;
  int closeCalls = 0;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      _inner.send(request);

  @override
  void close() {
    closeCalls++;
    _inner.close();
    super.close();
  }
}

class SessionCatalogHarness {
  SessionCatalogHarness({
    required FutureOr<http.Response> Function(http.Request) authHandler,
    required FutureOr<http.Response> Function(http.Request) catalogHandler,
  }) : _authHandler = authHandler,
       _catalogHandler = catalogHandler;

  final MemoryTokenStore tokens = MemoryTokenStore();
  final List<TrackingCatalogClient> catalogTransports = [];
  final List<int> createdRevisions = [];
  final FutureOr<http.Response> Function(http.Request) _authHandler;
  final FutureOr<http.Response> Function(http.Request) _catalogHandler;
  SessionController? session;

  SessionController createSession() {
    final controller = fixtureSession(tokens, _authHandler);
    session = controller;
    return controller;
  }

  CatalogHttpClient createCatalog(SessionController controller) {
    final transport = TrackingCatalogClient(
      MockClient((request) async => _catalogHandler(request)),
    );
    catalogTransports.add(transport);
    createdRevisions.add(controller.sessionRevision);
    return CatalogHttpClient(
      client: transport,
      config: ApiConfig(
        baseUri: Uri.parse('https://catalog.fixture.invalid/root/'),
      ),
      session: controller,
    );
  }

  Widget buildApp() =>
      MyApp(sessionFactory: createSession, catalogClientFactory: createCatalog);
}

http.Response defaultCatalog(http.Request request) {
  final path = request.url.path;
  if (path.endsWith('/markets')) {
    return catalogResponse([marketJson(), marketJson(id: marketTwo)]);
  }
  if (path.endsWith('/areas')) {
    return catalogResponse([areaJson()]);
  }
  if (path.endsWith('/stalls')) {
    return catalogResponse([
      stallJson(marketId: request.url.queryParameters['marketId'] ?? marketOne),
    ]);
  }
  if (path.endsWith('/products/$productOne')) {
    return catalogResponse(
      productJson(name: 'Cải xanh chi tiết', price: '22000.00'),
    );
  }
  if (path.endsWith('/products')) {
    return productPageResponse([productJson(name: 'Cải xanh API')]);
  }
  return jsonResponse({'error': 'Unexpected path $path'}, 404);
}

Future<void> tapKey(WidgetTester tester, String key) async {
  final finder = find.byKey(ValueKey(key));
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void setSmallScreen(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(320, 568);
  tester.view.padding = const FakeViewPadding(top: 24);
  addTearDown(tester.view.resetPadding);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetViewInsets);
}
