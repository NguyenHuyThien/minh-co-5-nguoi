import 'dart:async';
import 'package:dichoho/main.dart';
import 'package:dichoho/screens/api_session_page.dart';
import 'package:dichoho/screens/catalog_product_detail_page.dart';
import 'package:dichoho/screens/login_page.dart';
import 'package:dichoho/screens/product_list_page.dart';
import 'package:dichoho/screens/session_gate.dart';
import 'package:dichoho/services/mock_market_service.dart';
import 'package:dichoho/services/mock_product_service.dart';
import 'package:dichoho/state/cart_scope.dart';
import 'package:dichoho/state/session_controller.dart';
import 'package:dichoho/state/session_scope.dart';
import 'package:dichoho/widgets/cart_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'auth_test_support.dart';
import 'catalog_test_support.dart';
import 'session_catalog_test_support.dart';

Future<void> _loginFromForm(
  WidgetTester tester, {
  String email = 'customer-a@example.invalid',
}) async {
  final emailField = find.byKey(const ValueKey('login_email'));
  final passwordField = find.byKey(const ValueKey('login_password'));
  await tester.ensureVisible(emailField);
  await tester.enterText(emailField, email);
  await tester.ensureVisible(passwordField);
  await tester.enterText(passwordField, 'password123');
  await tester.pump();
  await tapKey(tester, 'login_submit');
}

Future<void> _openMarket(
  WidgetTester tester,
  SessionCatalogHarness harness,
) async {
  harness.tokens.token = fixtureToken;
  await tester.pumpWidget(harness.buildApp());
  await tester.pumpAndSettle();
  await tapKey(tester, 'api_choose_market');
  await tapKey(tester, 'market_$marketOne');
}

Future<void> _openProduct(WidgetTester tester) async {
  final list = find.byKey(const ValueKey('product_list'));
  await tester.scrollUntilVisible(
    find.byKey(const ValueKey('product_$productOne')),
    100,
    scrollable: find
        .descendant(of: list, matching: find.byType(Scrollable))
        .first,
  );
  await tapKey(tester, 'product_$productOne');
}

void main() {
  testWidgets(
    'Danh mục phiên API màn ngang nhỏ mở được từng cấp và Back về đúng chợ',
    (tester) async {
      setSmallScreen(tester);
      final harness = SessionCatalogHarness(
        authHandler: (_) => jsonResponse({'user': userJson()}),
        catalogHandler: defaultCatalog,
      );
      await _openMarket(tester, harness);
      tester.view.physicalSize = const Size(568, 320);
      await tester.pumpAndSettle();
      await tapKey(tester, 'api_open_directory');
      await tapKey(tester, 'area_$areaOne');
      await tapKey(tester, 'stall_$stallOne');
      await _openProduct(tester);
      expect(find.byType(CatalogProductDetailPage), findsOneWidget);
      await tester.ensureVisible(find.text('Cải xanh chi tiết'));
      await tester.pumpAndSettle();
      expect(find.text('Cải xanh chi tiết').hitTestable(), findsOneWidget);
      tester.view.physicalSize = const Size(320, 568);
      await tester.pumpAndSettle();
      for (final key in [
        'product_$productOne',
        'stall_$stallOne',
        'area_$areaOne',
        'api_selected_market',
      ]) {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byKey(ValueKey(key)), findsOneWidget);
      }
      expect(find.text('Chợ $marketOne'), findsOneWidget);
      expect(harness.catalogTransports.single.closeCalls, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Tìm toàn chợ qua phiên API giữ con trỏ khi xoay, chỉ gửi khi Search và Back giữ chợ',
    (tester) async {
      setSmallScreen(tester);
      final searches = <String?>[];
      final harness = SessionCatalogHarness(
        authHandler: (_) => jsonResponse({'user': userJson()}),
        catalogHandler: (request) {
          if (request.url.path.endsWith('/products')) {
            searches.add(request.url.queryParameters['search']);
          }
          return defaultCatalog(request);
        },
      );
      await _openMarket(tester, harness);
      await tapKey(tester, 'api_search_products');
      final search = find.byKey(const ValueKey('product_search'));
      await tester.enterText(search, 'Cải');
      tester.view.viewInsets = const FakeViewPadding(bottom: 283);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('submit_product_search')).hitTestable(),
        findsOneWidget,
      );
      tester.view.physicalSize = const Size(568, 320);
      tester.view.viewInsets = const FakeViewPadding(bottom: 214);
      await tester.pumpAndSettle();
      final input = tester.state<EditableTextState>(find.byType(EditableText));
      expect(input.widget.focusNode.hasFocus, isTrue);
      expect(input.textEditingValue.text, 'Cải');
      final editor = input.renderEditable;
      final caret = editor.getLocalRectForCaret(
        input.textEditingValue.selection.extent,
      );
      expect(editor.localToGlobal(caret.topLeft).dy, greaterThanOrEqualTo(24));
      expect(
        editor.localToGlobal(caret.bottomRight).dy,
        lessThanOrEqualTo(106),
      );
      expect(searches, [null]);
      await tester.testTextInput.receiveAction(TextInputAction.search);
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      expect(searches, [null, 'Cải']);
      expect(input.widget.focusNode.hasFocus, isFalse);
      expect(find.text('Kết quả cho: Cải'), findsOneWidget);
      await _openProduct(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(search).controller!.text, 'Cải');
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText))
            .focusNode
            .hasFocus,
        isFalse,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Chợ $marketOne'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'MyApp mặc định giữ demo; có sessionFactory không catalogClientFactory giữ auth-only',
    (tester) async {
      await tester.pumpWidget(const MyApp());
      await tester.pumpAndSettle();
      expect(find.byType(SessionScope), findsNothing);
      expect(find.byType(ApiSessionPage), findsNothing);
      expect(find.byType(LoginPage), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      final tokens = MemoryTokenStore();
      await tester.pumpWidget(
        MyApp(
          sessionFactory: () => fixtureSession(
            tokens,
            (_) => jsonResponse({'token': fixtureToken, 'user': userJson()}),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _loginFromForm(tester);
      expect(find.text('Tài khoản khách hàng'), findsOneWidget);
      expect(find.byType(ApiSessionPage), findsNothing);
      expect(find.byKey(const ValueKey('api_choose_market')), findsNothing);
      expect(find.byKey(const ValueKey('session_recheck')), findsOneWidget);
      expect(find.byKey(const ValueKey('session_logout')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Nhánh API vẫn nhận thông báo từ ScaffoldMessenger gốc của ứng dụng',
    (tester) async {
      final harness = SessionCatalogHarness(
        authHandler: (_) =>
            jsonResponse({'token': fixtureToken, 'user': userJson()}),
        catalogHandler: defaultCatalog,
      );
      await tester.pumpWidget(harness.buildApp());
      await tester.pumpAndSettle();
      await _loginFromForm(tester);
      final rootMessenger = ScaffoldMessenger.of(
        tester.element(find.byType(SessionGate)),
      );
      rootMessenger.showSnackBar(
        const SnackBar(content: Text('Thông báo từ ứng dụng')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Thông báo từ ứng dụng'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      expect(harness.catalogTransports.single.closeCalls, 1);
    },
  );

  testWidgets(
    'Factory chỉ tạo sau signedIn; login đi hết chuỗi danh mục chỉ đọc và giữ nguyên giỏ demo',
    (tester) async {
      final harness = SessionCatalogHarness(
        authHandler: (_) =>
            jsonResponse({'token': fixtureToken, 'user': userJson()}),
        catalogHandler: defaultCatalog,
      );
      await tester.pumpWidget(harness.buildApp());
      await tester.pumpAndSettle();
      expect(harness.catalogTransports, isEmpty);

      final cart = CartScope.maybeOf(tester.element(find.byType(SessionGate)))!;
      final demoMarket = MockMarketService.sampleMarkets.first;
      cart.selectMarket(demoMarket);
      cart.add(
        market: demoMarket,
        product: MockProductService.sampleProducts.first,
        note: 'Giỏ mẫu giữ nguyên',
      );
      final demoRevision = cart.revision;

      await _loginFromForm(tester);
      expect(find.byType(ApiSessionPage), findsOneWidget);
      expect(harness.catalogTransports, hasLength(1));
      expect(harness.createdRevisions, [harness.session!.sessionRevision]);
      expect(find.text('Chưa chọn chợ'), findsOneWidget);

      await tapKey(tester, 'api_choose_market');
      await tapKey(tester, 'market_$marketOne');
      expect(find.text('Chợ $marketOne'), findsOneWidget);
      expect(cart.market!.id, demoMarket.id);

      await tapKey(tester, 'api_open_directory');
      expect(find.byType(CartButton), findsNothing);
      await tapKey(tester, 'area_$areaOne');
      expect(find.byType(CartButton), findsNothing);
      await tapKey(tester, 'stall_$stallOne');
      expect(find.byType(CartButton), findsNothing);
      expect(find.text('Cải xanh API'), findsOneWidget);
      await tapKey(tester, 'product_$productOne');
      expect(find.byType(CatalogProductDetailPage), findsOneWidget);
      expect(find.text('Cải xanh chi tiết'), findsOneWidget);
      expect(find.text('Giá: 22.000 ₫ / kg'), findsOneWidget);
      expect(find.byType(CartButton), findsNothing);
      expect(find.textContaining('Thêm vào giỏ'), findsNothing);

      expect(cart.revision, demoRevision);
      expect(cart.items.single.note, 'Giỏ mẫu giữ nguyên');
      expect(harness.catalogTransports.single.closeCalls, 0);

      await tester.pumpWidget(const SizedBox());
      expect(harness.catalogTransports.single.closeCalls, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Khôi phục phiên chỉ tạo catalog client sau khi /me trả 200', (
    tester,
  ) async {
    final mePending = Completer<http.Response>();
    final harness = SessionCatalogHarness(
      authHandler: (_) => mePending.future,
      catalogHandler: defaultCatalog,
    )..tokens.token = fixtureToken;

    await tester.pumpWidget(harness.buildApp());
    await tester.pump();
    await tester.pump();
    expect(harness.catalogTransports, isEmpty);
    expect(find.byType(ApiSessionPage), findsNothing);

    mePending.complete(jsonResponse({'user': userJson()}));
    await tester.pumpAndSettle();
    expect(find.byType(ApiSessionPage), findsOneWidget);
    expect(harness.catalogTransports, hasLength(1));

    await tester.pumpWidget(const SizedBox());
    expect(harness.catalogTransports.single.closeCalls, 1);
  });

  testWidgets(
    'Back hệ thống pop màn con trong nested Navigator; hủy chọn chợ giữ nguyên chợ đã chọn',
    (tester) async {
      final harness = SessionCatalogHarness(
        authHandler: (_) =>
            jsonResponse({'token': fixtureToken, 'user': userJson()}),
        catalogHandler: defaultCatalog,
      );
      await tester.pumpWidget(harness.buildApp());
      await tester.pumpAndSettle();
      await _loginFromForm(tester);

      await tapKey(tester, 'api_choose_market');
      await tapKey(tester, 'market_$marketOne');
      expect(find.text('Chợ $marketOne'), findsOneWidget);

      await tapKey(tester, 'api_choose_market');
      expect(find.byKey(const ValueKey('market_$marketTwo')), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('api_selected_market')), findsOneWidget);
      expect(find.text('Chợ $marketOne'), findsOneWidget);

      await tapKey(tester, 'api_open_directory');
      await tapKey(tester, 'area_$areaOne');
      expect(find.byKey(const ValueKey('stall_$stallOne')), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('area_$areaOne')), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('api_selected_market')), findsOneWidget);
      expect(
        tester
            .widget<PopScope<void>>(
              find.descendant(
                of: find.byType(ApiSessionPage),
                matching: find.byType(PopScope<void>),
              ),
            )
            .canPop,
        isTrue,
      );
      expect(harness.catalogTransports.single.closeCalls, 0);

      await tester.pumpWidget(const SizedBox());
      expect(harness.catalogTransports.single.closeCalls, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    '401 ở màn sản phẩm sâu tháo ApiSessionPage, đóng client 1 lần, không lọt SnackBar và giữ giỏ demo',
    (tester) async {
      var productStatus = 200;
      final harness = SessionCatalogHarness(
        authHandler: (_) =>
            jsonResponse({'token': fixtureToken, 'user': userJson()}),
        catalogHandler: (request) {
          if (request.url.path.endsWith('/products') && productStatus != 200) {
            return jsonResponse({'error': 'fixture'}, productStatus);
          }
          return defaultCatalog(request);
        },
      );
      await tester.pumpWidget(harness.buildApp());
      await tester.pumpAndSettle();

      final cart = CartScope.maybeOf(tester.element(find.byType(SessionGate)))!;
      final demoMarket = MockMarketService.sampleMarkets.first;
      cart.selectMarket(demoMarket);
      cart.add(
        market: demoMarket,
        product: MockProductService.sampleProducts.first,
      );

      await _loginFromForm(tester);
      await tapKey(tester, 'api_choose_market');
      await tapKey(tester, 'market_$marketOne');
      await tapKey(tester, 'api_search_products');
      expect(find.byType(ProductListPage), findsOneWidget);

      // Tạo SnackBar lỗi refresh trên ScaffoldMessenger cục bộ trước khi hết phiên.
      productStatus = 500;
      await tester
          .widget<RefreshIndicator>(find.byType(RefreshIndicator))
          .onRefresh();
      await tester.pump();
      expect(
        find.text('Không làm mới được danh mục. Dữ liệu cũ được giữ lại.'),
        findsOneWidget,
      );

      productStatus = 401;
      await tester
          .widget<RefreshIndicator>(find.byType(RefreshIndicator))
          .onRefresh();
      await tester.pumpAndSettle();

      expect(find.byType(ApiSessionPage), findsNothing);
      expect(find.byType(ProductListPage), findsNothing);
      expect(find.byType(LoginPage), findsOneWidget);
      expect(
        find.text('Không làm mới được danh mục. Dữ liệu cũ được giữ lại.'),
        findsNothing,
      );
      expect(harness.tokens.token, isNull);
      expect(harness.catalogTransports, hasLength(1));
      expect(harness.catalogTransports.single.closeCalls, 1);
      expect(cart.items, hasLength(1));

      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    '401 khi failClear=true tháo host, đóng client 1 lần và khóa tại checkFailed',
    (tester) async {
      var failUnauthorized = false;
      final harness = SessionCatalogHarness(
        authHandler: (_) =>
            jsonResponse({'token': fixtureToken, 'user': userJson()}),
        catalogHandler: (request) {
          if (request.url.path.endsWith('/products') && failUnauthorized) {
            return jsonResponse({'error': 'Invalid authentication token'}, 401);
          }
          return defaultCatalog(request);
        },
      );
      await tester.pumpWidget(harness.buildApp());
      await tester.pumpAndSettle();
      await _loginFromForm(tester);
      await tapKey(tester, 'api_choose_market');
      await tapKey(tester, 'market_$marketOne');
      await tapKey(tester, 'api_search_products');

      harness.tokens.failClear = true;
      failUnauthorized = true;
      await tester
          .widget<RefreshIndicator>(find.byType(RefreshIndicator))
          .onRefresh();
      await tester.pumpAndSettle();

      expect(find.byType(ApiSessionPage), findsNothing);
      expect(
        find.text('Chưa đăng xuất hoàn tất. Các thao tác API đang bị khóa.'),
        findsOneWidget,
      );
      expect(harness.catalogTransports.single.closeCalls, 1);

      harness.tokens.failClear = false;
      await tapKey(tester, 'retry_session');
      expect(find.byType(LoginPage), findsOneWidget);
      expect(harness.catalogTransports, hasLength(1));
      expect(harness.tokens.token, isNull);

      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    '403 khi làm mới danh mục giữ cache cũ, giữ token/phiên và hiện SnackBar cục bộ',
    (tester) async {
      var forbidden = false;
      final harness = SessionCatalogHarness(
        authHandler: (_) =>
            jsonResponse({'token': fixtureToken, 'user': userJson()}),
        catalogHandler: (request) {
          if (request.url.path.endsWith('/products') && forbidden) {
            return jsonResponse({'error': 'Account not active'}, 403);
          }
          return defaultCatalog(request);
        },
      );
      await tester.pumpWidget(harness.buildApp());
      await tester.pumpAndSettle();
      await _loginFromForm(tester);
      await tapKey(tester, 'api_choose_market');
      await tapKey(tester, 'market_$marketOne');
      await tapKey(tester, 'api_search_products');
      expect(find.text('Cải xanh API'), findsOneWidget);

      forbidden = true;
      await tester
          .widget<RefreshIndicator>(find.byType(RefreshIndicator))
          .onRefresh();
      await tester.pump();

      expect(find.byType(ApiSessionPage), findsOneWidget);
      expect(find.text('Cải xanh API'), findsOneWidget);
      expect(
        find.text('Không làm mới được danh mục. Dữ liệu cũ được giữ lại.'),
        findsOneWidget,
      );
      expect(harness.tokens.token, fixtureToken);
      expect(harness.catalogTransports.single.closeCalls, 0);

      await tester.pumpWidget(const SizedBox());
      expect(harness.catalogTransports.single.closeCalls, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'session_recheck (200/403/500) đóng client cũ đúng 1 lần và tạo client mới theo revision',
    (tester) async {
      var meStatus = 200;
      final harness = SessionCatalogHarness(
        authHandler: (request) {
          if (request.url.path.endsWith('/me')) {
            return meStatus == 200
                ? jsonResponse({'user': userJson()})
                : jsonResponse({'error': 'fixture'}, meStatus);
          }
          return jsonResponse({'token': fixtureToken, 'user': userJson()});
        },
        catalogHandler: defaultCatalog,
      );
      await tester.pumpWidget(harness.buildApp());
      await tester.pumpAndSettle();
      await _loginFromForm(tester);
      await tapKey(tester, 'api_choose_market');
      await tapKey(tester, 'market_$marketOne');
      expect(find.text('Chợ $marketOne'), findsOneWidget);

      // Recheck 200: đổi revision -> đóng client 0, tạo client 1, xóa chợ cũ.
      await tapKey(tester, 'session_recheck');
      expect(harness.catalogTransports, hasLength(2));
      expect(harness.catalogTransports[0].closeCalls, 1);
      expect(harness.catalogTransports[1].closeCalls, 0);
      expect(
        harness.createdRevisions[1],
        greaterThan(harness.createdRevisions[0]),
      );
      expect(find.text('Chưa chọn chợ'), findsOneWidget);

      // Recheck 403 -> checkFailed, đóng client 1, giữ token.
      meStatus = 403;
      await tapKey(tester, 'session_recheck');
      expect(find.byType(ApiSessionPage), findsNothing);
      expect(find.byKey(const ValueKey('retry_session')), findsOneWidget);
      expect(harness.catalogTransports[1].closeCalls, 1);
      expect(harness.tokens.token, fixtureToken);

      // Retry 500 -> vẫn checkFailed, không tạo client mới.
      meStatus = 500;
      await tapKey(tester, 'retry_session');
      expect(harness.catalogTransports, hasLength(2));
      expect(find.byKey(const ValueKey('retry_session')), findsOneWidget);

      // Retry 200 -> tạo client 2 và mở lại danh mục.
      meStatus = 200;
      await tapKey(tester, 'retry_session');
      expect(find.byType(ApiSessionPage), findsOneWidget);
      expect(harness.catalogTransports, hasLength(3));
      expect(harness.catalogTransports[2].closeCalls, 0);

      await tester.pumpWidget(const SizedBox());
      expect(harness.catalogTransports[2].closeCalls, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Logout rồi login user B: đóng client A, xóa chợ A; response 200/401 muộn của A không ảnh hưởng B',
    (tester) async {
      var activeUserId = 'user-a';
      final lateResponses = <Completer<http.Response>>[];
      var holdAreas = false;
      final harness = SessionCatalogHarness(
        authHandler: (_) => jsonResponse({
          'token': fixtureToken,
          'user': userJson(id: activeUserId),
        }),
        catalogHandler: (request) {
          if (holdAreas && request.url.path.endsWith('/areas')) {
            final pending = Completer<http.Response>();
            lateResponses.add(pending);
            return pending.future;
          }
          return defaultCatalog(request);
        },
      );
      await tester.pumpWidget(harness.buildApp());
      await tester.pumpAndSettle();

      final cart = CartScope.maybeOf(tester.element(find.byType(SessionGate)))!;
      final demoMarket = MockMarketService.sampleMarkets.first;
      cart.selectMarket(demoMarket);
      cart.add(
        market: demoMarket,
        product: MockProductService.sampleProducts.first,
      );

      await _loginFromForm(tester, email: 'user-a@example.invalid');
      await tapKey(tester, 'api_choose_market');
      await tapKey(tester, 'market_$marketOne');

      // Mở danh mục đang chờ response rồi đăng xuất đồng thời.
      holdAreas = true;
      final openDirectory = find.byKey(const ValueKey('api_open_directory'));
      await tester.ensureVisible(openDirectory);
      await tester.pump();
      await tester.tap(openDirectory);
      await tester.pump();
      await tester.pump();
      expect(lateResponses, hasLength(1));

      final logout = harness.session!.logout();
      await tester.pump();
      await logout;
      await tester.pumpAndSettle();
      expect(find.byType(LoginPage), findsOneWidget);
      expect(harness.catalogTransports[0].closeCalls, 1);

      // Đăng nhập user B rồi mới hoàn tất response 200 và 401 đến muộn của user A.
      holdAreas = false;
      activeUserId = 'user-b';
      await _loginFromForm(tester, email: 'user-b@example.invalid');
      expect(find.byType(ApiSessionPage), findsOneWidget);
      expect(find.text('Chưa chọn chợ'), findsOneWidget);
      expect(harness.catalogTransports, hasLength(2));

      lateResponses.single.complete(jsonResponse({'error': 'expired'}, 401));
      await tester.pumpAndSettle();
      expect(harness.session!.status, SessionStatus.signedIn);
      expect(harness.session!.user!.id, 'user-b');
      expect(harness.catalogTransports[1].closeCalls, 0);

      // Kiểm tra thêm response 200 đến muộn sau logout của user B.
      holdAreas = true;
      await tapKey(tester, 'api_choose_market');
      await tapKey(tester, 'market_$marketTwo');
      await tester.ensureVisible(openDirectory);
      await tester.pump();
      await tester.tap(openDirectory);
      await tester.pump();
      await tester.pump();
      expect(lateResponses, hasLength(2));

      final logoutB = harness.session!.logout();
      await tester.pump();
      await logoutB;
      await tester.pumpAndSettle();
      expect(harness.catalogTransports[1].closeCalls, 1);

      lateResponses.last.complete(
        catalogResponse([areaJson(marketId: marketTwo)]),
      );
      await tester.pumpAndSettle();
      expect(find.byType(LoginPage), findsOneWidget);
      expect(cart.items, hasLength(1));

      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    },
  );
}
