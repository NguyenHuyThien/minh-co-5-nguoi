import 'dart:io';

import 'package:dichoho/main.dart';
import 'package:dichoho/main_render.dart';
import 'package:dichoho/main_render_ui.dart';
import 'package:dichoho/render_probe.dart';
import 'package:dichoho/screens/cart_page.dart';
import 'package:dichoho/screens/demo_home_page.dart';
import 'package:dichoho/screens/login_page.dart';
import 'package:dichoho/services/mock_market_service.dart';
import 'package:dichoho/services/mock_product_service.dart';
import 'package:dichoho/state/cart_scope.dart';
import 'package:dichoho/state/session_scope.dart';
import 'package:dichoho/theme/app_theme.dart';
import 'package:dichoho/widgets/render_ui_surfaces.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_test_support.dart';
import 'session_catalog_test_support.dart';

class _BlockingHttpOverrides extends HttpOverrides {
  int attempts = 0;

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    attempts++;
    throw StateError('Luồng Demo main.dart không được mở HTTP.');
  }
}

Future<void> _tapByKey(WidgetTester tester, String key) async {
  final finder = find.byKey(ValueKey(key));
  final scrollables = find.byType(Scrollable);
  if (scrollables.evaluate().isNotEmpty) {
    if (finder.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        finder,
        220,
        scrollable: scrollables.first,
        maxScrolls: 40,
      );
    } else {
      final ancestorScroll = find.ancestor(
        of: finder,
        matching: find.byType(Scrollable),
      );
      if (ancestorScroll.evaluate().isNotEmpty) {
        await tester.dragUntilVisible(
          finder,
          ancestorScroll.first,
          const Offset(0, -180),
        );
      }
    }
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'Nhóm 6A: main.dart (MyApp) đồng bộ theme sạch, pill Demo · Dữ liệu mẫu, 0 HTTP, không tạo phiên và không chạm SharedPreferences',
    (tester) async {
      final prefsCalls = <String>[];
      const prefsChannel = MethodChannel(
        'plugins.flutter.io/shared_preferences',
      );
      const prefsLegacyChannel = MethodChannel(
        'plugins.flutter.io/shared_preferences_android',
      );
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(prefsChannel, (call) async {
        prefsCalls.add(call.method);
        throw StateError('Demo không được truy cập SharedPreferences.');
      });
      messenger.setMockMethodCallHandler(prefsLegacyChannel, (call) async {
        prefsCalls.add(call.method);
        throw StateError('Demo không được truy cập SharedPreferences.');
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(prefsChannel, null);
        messenger.setMockMethodCallHandler(prefsLegacyChannel, null);
      });

      final httpGuard = _BlockingHttpOverrides();
      await HttpOverrides.runZoned(() async {
        await tester.pumpWidget(const MyApp());
        await tester.pumpAndSettle();

        final myApp = tester.widget<MyApp>(find.byType(MyApp));
        expect(myApp.sessionFactory, isNull);
        expect(myApp.catalogClientFactory, isNull);
        expect(myApp.loginOptions, isNull);
        expect(myApp.allowOrderCreation, isFalse);

        final loginContext = tester.element(find.byType(LoginPage));
        expect(SessionScope.maybeOf(loginContext), isNull);
        expect(AppTheme.isRenderTheme(loginContext), isFalse);
        expect(
          Theme.of(loginContext).scaffoldBackgroundColor,
          RenderDesignTokens.creamBackground,
        );
        expect(
          Theme.of(loginContext).colorScheme.primary,
          RenderDesignTokens.deepGreen,
        );

        // Lối Demo cũ vẫn giữ nguyên tiêu đề "· Demo" và hoạt động offline.
        final market = MockMarketService.sampleMarkets.first;
        await _tapByKey(tester, 'open_market_demo');
        expect(find.text('Chọn chợ · Demo'), findsOneWidget);
        await _tapByKey(tester, 'market_${market.id}');
        expect(find.byType(LoginPage), findsOneWidget);
        expect(find.text('Chợ mẫu đã chọn: ${market.name}'), findsOneWidget);

        // Lối Demo đầy đủ dùng pill nhận diện "Demo · Dữ liệu mẫu" và giữ mọi nhãn mẫu.
        await _tapByKey(tester, 'open_full_demo');
        expect(find.byType(DemoHomePage), findsOneWidget);
        expect(find.text('Đi chợ · Demo'), findsOneWidget);

        final pillFinder = find.byKey(const ValueKey('demo_mode_badge'));
        expect(pillFinder, findsOneWidget);
        final pill = tester.widget<RenderStatusPill>(pillFinder);
        expect(pill.label, 'Demo · Dữ liệu mẫu');
        expect(pill.icon, Icons.science_outlined);
        expect(pill.backgroundColor, RenderDesignTokens.warningSurface);
        expect(pill.foregroundColor, RenderDesignTokens.warningForeground);
        expect(find.text('Demo · Dữ liệu mẫu'), findsOneWidget);

        await _tapByKey(tester, 'demo_search_products');
        expect(find.text('Tìm sản phẩm · Demo'), findsOneWidget);
        expect(find.textContaining('Giá mẫu:'), findsWidgets);
        final product = MockProductService.sampleProducts.first;
        await _tapByKey(tester, 'product_${product.id}');
        expect(find.text('Chi tiết sản phẩm · Demo'), findsOneWidget);
        await _tapByKey(tester, 'add_to_cart');
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();

        await _tapByKey(tester, 'demo_tab_cart');
        expect(find.text('Giỏ hàng · Demo'), findsOneWidget);
        expect(find.text('Tiếp tục checkout · Demo'), findsOneWidget);

        await _tapByKey(tester, 'demo_tab_orders');
        expect(find.text('Đơn hàng · Demo'), findsOneWidget);

        await _tapByKey(tester, 'exit_demo_home');
        expect(find.byType(LoginPage), findsOneWidget);
        expect(tester.takeException(), isNull);
      }, createHttpClient: httpGuard.createHttpClient);

      expect(httpGuard.attempts, 0);
      expect(prefsCalls, isEmpty);
    },
  );

  testWidgets(
    'Nhóm 6A: DemoHomePage ổn định trên màn hẹp 320x568 chữ 145% qua cả 3 tab và nút Back',
    (tester) async {
      setSmallScreen(tester);
      tester.platformDispatcher.textScaleFactorTestValue = 1.45;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await tester.pumpWidget(const MyApp());
      await tester.pumpAndSettle();
      await _tapByKey(tester, 'open_full_demo');

      expect(find.byKey(const ValueKey('demo_mode_badge')), findsOneWidget);
      expect(find.text('Demo · Dữ liệu mẫu'), findsOneWidget);
      expect(find.text('Đi chợ · Demo'), findsOneWidget);
      expect(tester.takeException(), isNull);

      final market = MockMarketService.sampleMarkets.first;
      final product = MockProductService.sampleProducts.first;
      CartScope.maybeOf(
        tester.element(find.byType(DemoHomePage)),
      )!.add(market: market, product: product);
      await tester.pumpAndSettle();
      expect(find.text(market.name), findsWidgets);

      await _tapByKey(tester, 'demo_tab_cart');
      expect(find.text('Giỏ hàng · Demo'), findsOneWidget);
      expect(find.byKey(const ValueKey('demo_mode_badge')), findsOneWidget);
      final checkoutCta = find.text('Tiếp tục checkout · Demo');
      await tester.scrollUntilVisible(
        checkoutCta,
        180,
        scrollable: find
            .descendant(
              of: find.byType(CartPage),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(checkoutCta, findsOneWidget);

      await _tapByKey(tester, 'demo_tab_orders');
      expect(find.text('Đơn hàng · Demo'), findsOneWidget);
      expect(find.byKey(const ValueKey('demo_mode_badge')), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Đi chợ · Demo'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Nhóm 6A: Bảo toàn cả hai entry Render (main_render_ui và main_render) không hồi quy',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(
        buildRenderUi(
          clientFactory: () => MockClient((request) async {
            if (request.url.path == '/health') {
              return jsonResponse({
                'thanhCong': true,
                'duLieu': {'trangThai': 'OK'},
              });
            }
            return defaultCatalog(request);
          }),
        ),
      );
      await tester.pumpAndSettle();

      final renderCtx = tester.element(find.byType(LoginPage));
      expect(AppTheme.isRenderTheme(renderCtx), isTrue);
      expect(
        tester.widget<MyApp>(find.byType(MyApp)).allowOrderCreation,
        isFalse,
      );
      expect(find.byKey(const ValueKey('demo_mode_badge')), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();

      final probe = RenderProbe(
        transport: () => MockClient((request) async {
          if (request.url.path == '/health') {
            return jsonResponse({
              'thanhCong': true,
              'duLieu': {'trangThai': 'OK'},
            });
          }
          return jsonResponse({'error': 'blocked'}, 404);
        }),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: RenderForm(probe: probe, report: (_) async {}),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Đi Chợ Hộ · Render'), findsOneWidget);
      expect(find.text('HTTP 200'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
