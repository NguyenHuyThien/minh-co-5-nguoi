import 'dart:async';
import 'dart:io';

import 'package:dichoho/main_render_ui.dart';
import 'package:dichoho/screens/api_session_page.dart';
import 'package:dichoho/screens/login_page.dart';
import 'package:dichoho/screens/register_page.dart';
import 'package:dichoho/widgets/render_ui_surfaces.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_test_support.dart';
import 'order_read_test_support.dart';
import 'session_catalog_test_support.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'LoginPage Render thể hiện đủ 3 trạng thái health (đang kết nối / lỗi + Thử lại / sẵn sàng) không phát request thừa',
    (tester) async {
      var healthCalls = 0;
      final firstHealth = Completer<http.Response>();

      await tester.pumpWidget(
        buildRenderUi(
          clientFactory: () => MockClient((request) async {
            if (request.url.path == '/health') {
              healthCalls++;
              if (healthCalls == 1) return firstHealth.future;
              return jsonResponse({
                'thanhCong': true,
                'duLieu': {'trangThai': 'OK'},
              });
            }
            return defaultCatalog(request);
          }),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // Trạng thái đang kết nối: khóa cả đăng nhập lẫn đăng ký, chỉ 1 GET /health.
      expect(healthCalls, 1);
      expect(find.byKey(const ValueKey('render_mode_banner')), findsOneWidget);
      expect(find.byType(RenderStatusPill), findsOneWidget);
      expect(find.text('Đang kết nối máy chủ…'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const ValueKey('login_submit')))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(find.byKey(const ValueKey('open_register')))
            .onPressed,
        isNull,
      );

      // Trạng thái lỗi 503: hiện nút Thử lại kết nối đạt chuẩn chạm >= 48dp, chưa gọi thêm /health.
      firstHealth.complete(jsonResponse({'error': 'Service unavailable'}, 503));
      await tester.pumpAndSettle();

      expect(healthCalls, 1);
      expect(find.text('Chưa kết nối được máy chủ'), findsOneWidget);
      final retryBtn = find.byKey(const ValueKey('render_health_retry'));
      expect(retryBtn, findsOneWidget);
      expect(tester.getRect(retryBtn).height, greaterThanOrEqualTo(48));

      // Bấm Thử lại kết nối -> phát đúng 1 GET /health mới -> chuyển sang sẵn sàng và mở khóa nút.
      await tapKey(tester, 'render_health_retry');
      expect(healthCalls, 2);
      expect(find.text('Đã kết nối máy chủ'), findsOneWidget);
      expect(find.textContaining('HTTP 200'), findsNothing);
      expect(find.byKey(const ValueKey('render_health_retry')), findsNothing);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const ValueKey('login_submit')))
            .onPressed,
        isNotNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(find.byKey(const ValueKey('open_register')))
            .onPressed,
        isNotNull,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'SessionGate Render ở 320x568 chữ 145%: rõ đang khôi phục, lỗi hiện chính Thử lại trên phụ Đăng xuất local',
    (tester) async {
      setSmallScreen(tester);
      tester.platformDispatcher.textScaleFactorTestValue = 1.45;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      SharedPreferences.setMockInitialValues({
        'dichoho.auth.token': fixtureToken,
      });

      final firstMe = Completer<http.Response>();
      var meCalls = 0;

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
            if (path == '/api/auth/me') {
              meCalls++;
              if (meCalls == 1) return firstMe.future;
              return jsonResponse({'user': userJson()});
            }
            if (path == '/api/orders/mine') {
              return orderPageResponse(const []);
            }
            return defaultCatalog(request);
          }),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // Trạng thái đang khôi phục phiên.
      expect(find.text('Đang khôi phục phiên'), findsOneWidget);
      expect(find.text('Đang kiểm tra phiên…'), findsOneWidget);
      expect(find.byType(RenderSurfaceCard), findsWidgets);
      expect(tester.takeException(), isNull);

      // Lỗi mạng: hiện RenderStatusStateView với nút chính Thử lại phía trên nút phụ Đăng xuất local.
      firstMe.completeError(const SocketException('offline.invalid'));
      await tester.pumpAndSettle();

      expect(find.byType(RenderStatusStateView), findsOneWidget);
      expect(find.byType(RenderInfoBanner), findsOneWidget);
      expect(find.text('Cần xác minh lại phiên'), findsOneWidget);
      expect(find.textContaining('API'), findsNothing);
      final retryBtn = find.byKey(const ValueKey('retry_session'));
      final logoutBtn = find.byKey(const ValueKey('session_failed_logout'));
      expect(retryBtn, findsOneWidget);
      expect(logoutBtn, findsOneWidget);

      await tester.scrollUntilVisible(
        logoutBtn,
        180,
        scrollable: find.byType(Scrollable).first,
      );
      final retryRect = tester.getRect(retryBtn);
      final logoutRect = tester.getRect(logoutBtn);
      expect(retryRect.height, greaterThanOrEqualTo(48));
      expect(logoutRect.height, greaterThanOrEqualTo(48));
      expect(retryRect.bottom, lessThanOrEqualTo(logoutRect.top));

      // Bấm Thử lại kiểm tra phiên -> phục hồi thành công vào ApiSessionPage.
      await tapKey(tester, 'retry_session');
      expect(find.byType(ApiSessionPage), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'LoginPage & RegisterPage Render ổn định ở 320x568 chữ 145%, mở bàn phím và xoay ngang 568x320',
    (tester) async {
      setSmallScreen(tester);
      tester.platformDispatcher.textScaleFactorTestValue = 1.45;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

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
            if (path == '/api/auth/register') {
              return jsonResponse({'user': userJson()}, 201);
            }
            return defaultCatalog(request);
          }),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(LoginPage), findsOneWidget);
      expect(find.byType(RenderSurfaceCard), findsWidgets);
      expect(find.byType(RenderSectionHeader), findsOneWidget);
      expect(find.byType(RenderInfoBanner), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Mở bàn phím trên màn dọc 320x568 chữ 145%: nút gửi vẫn cuộn tới và hiển thị trọn vẹn trên bàn phím.
      tester.view.viewInsets = const FakeViewPadding(bottom: 240);
      addTearDown(() => tester.view.viewInsets = const FakeViewPadding());
      await tester.pumpAndSettle();

      final loginSubmit = find.byKey(const ValueKey('login_submit'));
      await tester.scrollUntilVisible(
        loginSubmit,
        140,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.getRect(loginSubmit).bottom, lessThanOrEqualTo(328));
      expect(tester.takeException(), isNull);

      // Xoay ngang 568x320 kèm bàn phím: ô nhập và nút gửi vẫn thấy được, không tràn.
      tester.view.physicalSize = const Size(568, 320);
      tester.view.viewInsets = const FakeViewPadding(bottom: 140);
      await tester.pumpAndSettle();

      final loginEmail = find.byKey(const ValueKey('login_email'));
      await tester.ensureVisible(loginEmail);
      await tester.pumpAndSettle();
      expect(tester.getRect(loginEmail).bottom, lessThanOrEqualTo(180));
      expect(tester.takeException(), isNull);

      // Đóng bàn phím, quay lại dọc 320x568, mở RegisterPage và kiểm tra tương tự khi mở bàn phím + xoay ngang.
      tester.view.viewInsets = const FakeViewPadding();
      tester.view.physicalSize = const Size(320, 568);
      await tester.pumpAndSettle();

      final openRegister = find.byKey(const ValueKey('open_register'));
      await tester.scrollUntilVisible(
        openRegister,
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await tapKey(tester, 'open_register');
      expect(find.byType(RegisterPage), findsOneWidget);
      expect(find.byType(RenderSectionHeader), findsOneWidget);
      expect(find.textContaining('onrender.com'), findsNothing);

      // Mở bàn phím + xoay ngang trên RegisterPage.
      tester.view.physicalSize = const Size(568, 320);
      tester.view.viewInsets = const FakeViewPadding(bottom: 140);
      await tester.pumpAndSettle();
      expect(find.byType(AppBar), findsNothing);

      final regSubmit = find.byKey(const ValueKey('register_submit'));
      await tester.scrollUntilVisible(
        regSubmit,
        120,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.getRect(regSubmit).bottom, lessThanOrEqualTo(180));
      expect(tester.takeException(), isNull);

      // Đóng bàn phím và đăng ký trả email về LoginPage.
      tester.view.viewInsets = const FakeViewPadding();
      tester.view.physicalSize = const Size(320, 568);
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('register_name')),
        -180,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.enterText(
        find.byKey(const ValueKey('register_name')),
        'Trịnh Thanh Toàn',
      );
      await tester.enterText(
        find.byKey(const ValueKey('register_email')),
        userJson()['email'] as String,
      );
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('register_phone')),
        160,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.enterText(
        find.byKey(const ValueKey('register_phone')),
        '0901234567',
      );
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('register_password')),
        160,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.enterText(
        find.byKey(const ValueKey('register_password')),
        'MatKhau123',
      );
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('register_confirm')),
        160,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.enterText(
        find.byKey(const ValueKey('register_confirm')),
        'MatKhau123',
      );
      await tester.scrollUntilVisible(
        regSubmit,
        160,
        scrollable: find.byType(Scrollable).first,
      );
      await tapKey(tester, 'register_submit');

      expect(find.byType(LoginPage), findsOneWidget);
      expect(
        find.text('Đăng ký thành công. Vui lòng đăng nhập.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
