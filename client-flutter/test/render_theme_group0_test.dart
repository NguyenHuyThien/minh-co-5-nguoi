import 'package:dichoho/main.dart';
import 'package:dichoho/main_render_ui.dart';
import 'package:dichoho/models/api_order.dart';
import 'package:dichoho/screens/api_session_page.dart';
import 'package:dichoho/screens/login_page.dart';
import 'package:dichoho/services/api_config.dart';
import 'package:dichoho/services/auth_service.dart';
import 'package:dichoho/services/catalog_http_client.dart';
import 'package:dichoho/state/session_controller.dart';
import 'package:dichoho/theme/app_theme.dart';
import 'package:dichoho/widgets/cart_button.dart';
import 'package:dichoho/widgets/cart_note_dialog.dart';
import 'package:dichoho/widgets/catalog_refresh_list.dart';
import 'package:dichoho/widgets/customer_order_widgets.dart';
import 'package:dichoho/widgets/render_ui_surfaces.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_test_support.dart';
import 'catalog_test_support.dart';
import 'order_read_test_support.dart';
import 'session_catalog_test_support.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('CustomerOrderPalette giữ tương thích 1-1 với RenderDesignTokens', () {
    expect(
      CustomerOrderPalette.creamBackground,
      RenderDesignTokens.creamBackground,
    );
    expect(CustomerOrderPalette.cardSurface, RenderDesignTokens.cardSurface);
    expect(
      CustomerOrderPalette.softCreamTint,
      RenderDesignTokens.softCreamTint,
    );
    expect(CustomerOrderPalette.cardBorder, RenderDesignTokens.cardBorder);
    expect(
      CustomerOrderPalette.hairlineDivider,
      RenderDesignTokens.hairlineDivider,
    );
    expect(CustomerOrderPalette.deepGreen, RenderDesignTokens.deepGreen);
    expect(
      CustomerOrderPalette.deepGreenDark,
      RenderDesignTokens.deepGreenDark,
    );
    expect(
      CustomerOrderPalette.softGreenSurface,
      RenderDesignTokens.softGreenSurface,
    );
    expect(
      CustomerOrderPalette.softGreenBorder,
      RenderDesignTokens.softGreenBorder,
    );
    expect(CustomerOrderPalette.inkPrimary, RenderDesignTokens.inkPrimary);
    expect(CustomerOrderPalette.inkSecondary, RenderDesignTokens.inkSecondary);
    expect(CustomerOrderPalette.errorSurface, RenderDesignTokens.errorSurface);
    expect(CustomerOrderPalette.errorBorder, RenderDesignTokens.errorBorder);
    expect(
      CustomerOrderPalette.errorForeground,
      RenderDesignTokens.errorForeground,
    );
    expect(
      CustomerOrderPalette.tabularFigures,
      RenderDesignTokens.tabularFigures,
    );
  });

  testWidgets(
    'buildRenderUi áp dụng AppTheme.render(), còn Demo và nhánh 15.2 giữ tách biệt',
    (tester) async {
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

      final renderContext = tester.element(find.byType(LoginPage));
      final renderTheme = Theme.of(renderContext);
      expect(AppTheme.isRenderTheme(renderContext), isTrue);
      expect(
        renderTheme.scaffoldBackgroundColor,
        RenderDesignTokens.creamBackground,
      );
      expect(renderTheme.colorScheme.primary, RenderDesignTokens.deepGreen);
      expect(
        renderTheme.navigationBarTheme.backgroundColor,
        RenderDesignTokens.cardSurface,
      );
      expect(
        renderTheme.dialogTheme.backgroundColor,
        RenderDesignTokens.cardSurface,
      );
      expect(
        renderTheme.snackBarTheme.backgroundColor,
        RenderDesignTokens.inkPrimary,
      );
      expect(
        tester.widget<MyApp>(find.byType(MyApp)).allowOrderCreation,
        isFalse,
      );

      // Demo mặc định giữ AppTheme.demo() tách biệt.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await tester.pumpWidget(const MyApp());
      await tester.pumpAndSettle();

      final demoContext = tester.element(find.byType(LoginPage));
      expect(AppTheme.isRenderTheme(demoContext), isFalse);

      // Nhánh 15.2 chỉ đọc (loginOptions == null) cũng giữ AppTheme.demo().
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      final client = MockClient((r) async => defaultCatalog(r));
      addTearDown(client.close);
      final config = ApiConfig(baseUri: Uri.parse('https://example.invalid'));
      await tester.pumpWidget(
        MyApp(
          sessionFactory: () => SessionController(
            auth: AuthService(client: client, config: config),
            tokens: MemoryTokenStore(),
          ),
          catalogClientFactory: (session) => CatalogHttpClient(
            client: client,
            config: config,
            session: session,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final readOnlyContext = tester.element(find.byType(LoginPage));
      expect(AppTheme.isRenderTheme(readOnlyContext), isFalse);
    },
  );

  testWidgets(
    'buildRenderUi dùng CartButton chuẩn 48x48, Badge theo token và cập nhật số món',
    (tester) async {
      await tester.pumpWidget(
        buildRenderUi(
          clientFactory: () => MockClient((request) async {
            final path = request.url.path;
            if (path == '/health') {
              return jsonResponse({
                'thanhCong': true,
                'duLieu': {'trangThai': 'OK'},
              });
            }
            if (path == '/api/auth/login') {
              return jsonResponse({'token': fixtureToken, 'user': userJson()});
            }
            if (path == '/api/auth/me') {
              return jsonResponse({'user': userJson()});
            }
            if (path == '/api/orders/mine') {
              return orderPageResponse(const []);
            }
            return defaultCatalog(request);
          }),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('login_email')),
        userJson()['email'] as String,
      );
      await tester.enterText(
        find.byKey(const ValueKey('login_password')),
        'test-only-value',
      );
      await tapKey(tester, 'login_submit');
      expect(find.byType(ApiSessionPage), findsOneWidget);

      final cartBtn = find.byKey(const ValueKey('open_cart'));
      expect(cartBtn, findsOneWidget);
      final rect = tester.getRect(cartBtn);
      expect(rect.width, greaterThanOrEqualTo(48));
      expect(rect.height, greaterThanOrEqualTo(48));

      final emptyBadge = tester.widget<Badge>(
        find.descendant(of: cartBtn, matching: find.byType(Badge)),
      );
      expect(emptyBadge.backgroundColor, RenderDesignTokens.softCreamTint);
      expect(emptyBadge.textColor, RenderDesignTokens.inkSecondary);

      await tapKey(tester, 'api_choose_market');
      await tapKey(tester, 'market_$marketOne');
      await tapKey(tester, 'render_tab_categories');
      await tapKey(tester, 'area_$areaOne');
      await tapKey(tester, 'stall_$stallOne');
      await tapKey(tester, 'product_$productOne');
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('add_to_cart')),
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await tapKey(tester, 'add_to_cart');

      final filledBadge = tester.widget<Badge>(
        find.descendant(
          of: find.byType(CartButton),
          matching: find.byType(Badge),
        ),
      );
      expect(filledBadge.backgroundColor, RenderDesignTokens.deepGreen);
      expect(filledBadge.textColor, Colors.white);
      expect(find.text('1'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'CartNoteDialog trong AppTheme.render() ổn định 320x568 chữ 145% khi mở bàn phím',
    (tester) async {
      setSmallScreen(tester);
      tester.platformDispatcher.textScaleFactorTestValue = 1.45;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      String? saved;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.render(),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () async {
                    saved = await showDialog<String>(
                      context: context,
                      builder: (_) =>
                          const CartNoteDialog(initialNote: 'Ban đầu'),
                    );
                  },
                  child: const Text('Sửa ghi chú'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Sửa ghi chú'));
      await tester.pumpAndSettle();
      expect(find.byType(RenderSectionHeader), findsOneWidget);

      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      addTearDown(() => tester.view.viewInsets = const FakeViewPadding());
      await tester.pumpAndSettle();

      final field = find.byKey(const ValueKey('edit_cart_note'));
      await tester.enterText(field, '  Chọn củ nhỏ  ');
      await tester.ensureVisible(field);
      await tester.pumpAndSettle();

      final viewport = find
          .ancestor(of: field, matching: find.byType(Scrollable))
          .first;
      final visible = tester.getRect(field).intersect(tester.getRect(viewport));
      expect(visible.height, greaterThanOrEqualTo(48));

      final save = find.byKey(const ValueKey('save_cart_note'));
      expect(tester.getRect(save).bottom, lessThanOrEqualTo(288));

      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(saved, 'Chọn củ nhỏ');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'CatalogRefreshList dùng màu Render, SnackBar lỗi rõ nét và giữ nguyên nhánh Demo',
    (tester) async {
      var failRefresh = true;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.render(),
          home: Scaffold(
            body: CatalogRefreshList<String>(
              enabled: true,
              future: Future<List<String>>.value(const ['Chợ Bến Thành']),
              onRefresh: () async {
                if (failRefresh) throw Exception('offline');
                return const ['Chợ Bến Thành'];
              },
              builder: (context, snapshot) {
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                return ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: [
                    for (final item in snapshot.data!)
                      ListTile(title: Text(item)),
                  ],
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final indicator = tester.widget<RefreshIndicator>(
        find.byType(RefreshIndicator),
      );
      expect(indicator.color, RenderDesignTokens.deepGreen);
      expect(indicator.backgroundColor, RenderDesignTokens.cardSurface);

      await tester.fling(find.text('Chợ Bến Thành'), const Offset(0, 320), 800);
      await tester.pumpAndSettle();
      expect(
        find.text('Không làm mới được danh mục. Dữ liệu cũ được giữ lại.'),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.wifi_off_outlined), findsOneWidget);

      // Nhánh Demo (enabled: false) không bọc RefreshIndicator.
      failRefresh = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.demo(),
          home: Scaffold(
            body: CatalogRefreshList<String>(
              enabled: false,
              future: Future<List<String>>.value(const ['Chợ mẫu']),
              onRefresh: () async => const ['Chợ mẫu'],
              builder: (context, snapshot) => Text(snapshot.data?.first ?? ''),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(RefreshIndicator), findsNothing);
      expect(find.text('Chợ mẫu'), findsOneWidget);
    },
  );

  testWidgets(
    'Widget đơn hàng tái dùng RenderSurfaceCard/Pill/Banner/StateView ổn định 320x568 chữ 145%',
    (tester) async {
      setSmallScreen(tester);
      tester.platformDispatcher.textScaleFactorTestValue = 1.45;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      final order = ApiOrder.fromJson(
        orderSummaryJson(
          id: orderOne,
          marketId: marketOne,
          customerId: 'user-1',
        ),
      );
      var tapped = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.render(),
          home: Scaffold(
            appBar: buildCustomerOrderAppBar('Đơn hàng của tôi'),
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(RenderDesignTokens.spaceLg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const CustomerOrderReadOnlyBanner(
                    message: 'Thông tin cập nhật từ máy chủ.',
                    trailingLabel: 'Tổng: 1 đơn',
                  ),
                  const SizedBox(height: RenderDesignTokens.spaceMd),
                  CustomerOrderCard(
                    order: order,
                    highlighted: true,
                    onTap: () => tapped = true,
                  ),
                  const SizedBox(height: RenderDesignTokens.spaceMd),
                  const CustomerOrderSectionCard(
                    title: 'Chi tiết giao hàng',
                    icon: Icons.local_shipping_outlined,
                    child: Text('42 Lê Lợi, Quận 1'),
                  ),
                  const SizedBox(height: RenderDesignTokens.spaceMd),
                  CustomerOrderStateView(
                    icon: Icons.inbox_outlined,
                    iconBackground: RenderDesignTokens.softCreamTint,
                    iconColor: RenderDesignTokens.deepGreen,
                    title: 'Chưa có đơn hàng nào',
                    message: 'Đơn hàng mới sẽ hiển thị tại đây.',
                    action: OutlinedButton(
                      onPressed: () {},
                      child: const Text('Quay lại đi chợ'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(RenderSurfaceCard), findsWidgets);
      expect(find.byType(RenderStatusPill), findsWidgets);
      expect(find.byType(RenderSectionHeader), findsOneWidget);
      expect(find.byType(RenderInfoBanner), findsOneWidget);
      expect(find.byType(RenderStatusStateView), findsOneWidget);

      await tester.tap(find.byKey(ValueKey('customer_order_$orderOne')));
      await tester.pumpAndSettle();
      expect(tapped, isTrue);
      expect(tester.takeException(), isNull);
    },
  );
}
