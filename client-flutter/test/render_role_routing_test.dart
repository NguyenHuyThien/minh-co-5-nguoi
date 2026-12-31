import 'dart:async';
import 'dart:convert';

import 'package:dichoho/main.dart';
import 'package:dichoho/main_render_ui.dart';
import 'package:dichoho/screens/api_session_page.dart';
import 'package:dichoho/screens/login_page.dart';
import 'package:dichoho/screens/merchant_session_page.dart';
import 'package:dichoho/screens/shopper_session_page.dart';
import 'package:dichoho/services/render_ui_client.dart';
import 'package:dichoho/services/token_store.dart';
import 'package:dichoho/state/session_scope.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_test_support.dart';
import 'order_read_test_support.dart';
import 'session_catalog_test_support.dart';

const _appOne = '70000000-0000-4000-8000-000000000001';
const _shopperUserId = 'e0000000-0000-4000-8000-000000000001';
const _merchantUserId = 'd0000000-0000-4000-8000-000000000001';

Future<void> _loginWithRole(
  WidgetTester tester, {
  required String role,
  String? meRole,
  String id = 'user-role-1',
  String email = 'role.test@example.invalid',
}) async {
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
          return jsonResponse({
            'token': fixtureToken,
            'user': {...userJson(id: id, role: role), 'email': email},
          });
        }
        if (path == '/api/auth/me') {
          return jsonResponse({
            'user': {...userJson(id: id, role: meRole ?? role), 'email': email},
          });
        }
        if (path == '/api/orders/assigned') {
          return jsonResponse({
            'data': const <Object>[],
            'pagination': {'page': 1, 'limit': 20, 'total': 0, 'totalPages': 0},
          });
        }
        if (path == '/api/stall-applications/mine') {
          return jsonResponse({
            'data': const <Object>[],
            'pagination': {'page': 1, 'limit': 20, 'total': 0, 'totalPages': 0},
          });
        }
        return defaultCatalog(request);
      }),
    ),
  );
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const ValueKey('login_email')), email);
  await tester.enterText(
    find.byKey(const ValueKey('login_password')),
    'SecretPass123',
  );
  await tester.pumpAndSettle();
  await tapKey(tester, 'login_submit');
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'RenderUiHttpClient cho phép đúng allowlist shopper/merchant và chặn route admin/sai method/gửi trùng',
    () async {
      final tokens = RenderRamTokenStore();
      await tokens.write(fixtureToken);
      var sent = 0;
      Completer<http.Response>? patchGate;
      Completer<http.Response>? appPostGate;

      final client = RenderUiHttpClient(
        inner: MockClient((request) async {
          sent++;
          expect(request.followRedirects, isFalse);
          if (request.method == 'PATCH' && patchGate != null) {
            return patchGate.future;
          }
          if (request.method == 'POST' &&
              request.url.path == '/api/stall-applications' &&
              appPostGate != null) {
            return appPostGate.future;
          }
          return jsonResponse({'ok': true});
        }),
        tokens: tokens,
      );
      addTearDown(client.close);

      const authHeader = {'Authorization': 'Bearer $fixtureToken'};

      // Shopper & Merchant routes hợp lệ với Bearer.
      final allowedGets = [
        '/api/orders/assigned?page=1&limit=20',
        '/api/orders/assigned?page=1&limit=20&status=ready',
        '/api/orders/$orderOne',
        '/api/stall-applications/mine?page=1&limit=20',
        '/api/stall-applications/mine?page=1&limit=20&status=pending',
        '/api/stall-applications/mine/$_appOne',
      ];
      for (final path in allowedGets) {
        final res = await client.get(
          renderUiOrigin.resolve(path),
          headers: authHeader,
        );
        expect(res.statusCode, 200);
      }
      expect(sent, allowedGets.length);

      // Chặn thiếu Bearer hoặc Bearer sai.
      final sentBeforeBlocked = sent;
      for (final path in allowedGets) {
        await expectLater(
          client.get(renderUiOrigin.resolve(path)),
          throwsStateError,
        );
        await expectLater(
          client.get(
            renderUiOrigin.resolve(path),
            headers: const {'Authorization': 'Bearer wrong-token'},
          ),
          throwsStateError,
        );
      }

      // Chặn route admin, query lạ, method lạ, assign/cancel/approve/reject.
      for (final path in [
        '/api/orders',
        '/api/orders/$orderOne?extra=1',
        '/api/orders/assigned?page=1&limit=20&unknown=1',
        '/api/orders/assigned?page=0&limit=20',
        '/api/stall-applications',
        '/api/stall-applications/$_appOne',
        '/api/stall-applications/mine?page=1&limit=20&status=invalid',
        '/api/stall-applications/mine/$_appOne?extra=1',
      ]) {
        await expectLater(
          client.get(renderUiOrigin.resolve(path), headers: authHeader),
          throwsStateError,
        );
      }
      for (final path in [
        '/api/orders/$orderOne/assign',
        '/api/orders/$orderOne/cancel',
        '/api/orders/$orderOne/status?dup=1',
        '/api/stall-applications/$_appOne/approve',
        '/api/stall-applications/$_appOne/reject',
      ]) {
        await expectLater(
          client.patch(
            renderUiOrigin.resolve(path),
            headers: authHeader,
            body: jsonEncode({'status': 'shopping'}),
          ),
          throwsStateError,
        );
      }
      await expectLater(
        client.post(
          renderUiOrigin.resolve('/api/stall-applications?extra=1'),
          headers: authHeader,
        ),
        throwsStateError,
      );
      await expectLater(
        client.delete(
          renderUiOrigin.resolve('/api/stall-applications/mine/$_appOne'),
          headers: authHeader,
        ),
        throwsStateError,
      );
      expect(sent, sentBeforeBlocked);

      // Chặn gửi đồng thời PATCH /api/orders/:id/status và POST /api/stall-applications.
      patchGate = Completer<http.Response>();
      final firstPatch = client.patch(
        renderUiOrigin.resolve('/api/orders/$orderOne/status'),
        headers: authHeader,
        body: jsonEncode({'status': 'shopping'}),
      );
      await expectLater(
        client.patch(
          renderUiOrigin.resolve('/api/orders/$orderOne/status'),
          headers: authHeader,
          body: jsonEncode({'status': 'shopping'}),
        ),
        throwsStateError,
      );
      patchGate.complete(jsonResponse({'data': {}}));
      await firstPatch;

      appPostGate = Completer<http.Response>();
      final firstPost = client.post(
        renderUiOrigin.resolve('/api/stall-applications'),
        headers: authHeader,
        body: jsonEncode({'requestedStallName': 'Sạp A'}),
      );
      await expectLater(
        client.post(
          renderUiOrigin.resolve('/api/stall-applications'),
          headers: authHeader,
          body: jsonEncode({'requestedStallName': 'Sạp A'}),
        ),
        throwsStateError,
      );
      appPostGate.complete(jsonResponse({'data': {}}, 201));
      await firstPost;
    },
  );

  testWidgets(
    'Render UI điều hướng đúng theo role customer, shopper, merchant và chặn admin',
    (tester) async {
      // 1. Customer -> ApiSessionPage.
      await _loginWithRole(tester, role: 'customer', id: 'cust-1');
      expect(find.byType(ApiSessionPage), findsOneWidget);
      expect(find.byType(ShopperSessionPage), findsNothing);
      expect(find.byType(MerchantSessionPage), findsNothing);
      await tapKey(tester, 'render_tab_profile');
      await tapKey(tester, 'session_logout');
      await tapKey(tester, 'confirm_session_logout');
      expect(find.byType(LoginPage), findsOneWidget);

      // 2. Shopper -> ShopperSessionPage + khôi phục phiên sau khởi động lại + đăng xuất.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await _loginWithRole(tester, role: 'shopper', id: _shopperUserId);
      expect(find.byType(ShopperSessionPage), findsOneWidget);
      expect(find.byType(ApiSessionPage), findsNothing);
      expect(find.byKey(const ValueKey('shopper_navigation')), findsOneWidget);
      await tapKey(tester, 'shopper_tab_profile');
      expect(find.text('Tài khoản người đi chợ hộ'), findsOneWidget);
      await tapKey(tester, 'session_logout');
      await tapKey(tester, 'confirm_session_logout');
      expect(find.byType(LoginPage), findsOneWidget);
      final prefsAfterShopper = await SharedPreferences.getInstance();
      expect(
        prefsAfterShopper.getString(SharedPreferencesTokenStore.key),
        isNull,
      );

      // 3. Merchant -> MerchantSessionPage + tab Cá nhân + đăng xuất.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await _loginWithRole(tester, role: 'merchant', id: _merchantUserId);
      expect(find.byType(MerchantSessionPage), findsOneWidget);
      expect(find.byType(ApiSessionPage), findsNothing);
      expect(find.byKey(const ValueKey('merchant_navigation')), findsOneWidget);
      await tapKey(tester, 'merchant_tab_profile');
      expect(find.text('Tài khoản tiểu thương'), findsOneWidget);
      await tapKey(tester, 'session_logout');
      await tapKey(tester, 'confirm_session_logout');
      expect(find.byType(LoginPage), findsOneWidget);

      // 4. Admin bị chặn tuyệt đối, không lưu token.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await _loginWithRole(tester, role: 'admin', id: 'admin-1');
      expect(find.byType(LoginPage), findsOneWidget);
      expect(find.byKey(const ValueKey('auth_error')), findsOneWidget);
      expect(find.byType(ApiSessionPage), findsNothing);
      expect(find.byType(ShopperSessionPage), findsNothing);
      expect(find.byType(MerchantSessionPage), findsNothing);
      final prefsAdmin = await SharedPreferences.getInstance();
      expect(prefsAdmin.getString(SharedPreferencesTokenStore.key), isNull);

      // 5. Login trả customer nhưng /me trả shopper -> từ chối, không lưu token.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await _loginWithRole(
        tester,
        role: 'customer',
        meRole: 'shopper',
        id: 'mismatch-1',
      );
      expect(find.byType(LoginPage), findsOneWidget);
      expect(find.byKey(const ValueKey('auth_error')), findsOneWidget);
      final prefsMismatch = await SharedPreferences.getInstance();
      expect(prefsMismatch.getString(SharedPreferencesTokenStore.key), isNull);
    },
  );

  testWidgets(
    'Demo MyApp giữ hoàn toàn độc lập với token Render của mọi role',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        SharedPreferencesTokenStore.key: fixtureToken,
      });
      await tester.pumpWidget(const MyApp());
      await tester.pumpAndSettle();
      expect(find.byType(SessionScope), findsNothing);
      expect(find.byKey(const ValueKey('open_full_demo')), findsOneWidget);
    },
  );
}
