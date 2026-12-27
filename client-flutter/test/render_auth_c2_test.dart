import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dichoho/main.dart';
import 'package:dichoho/main_render_ui.dart';
import 'package:dichoho/screens/api_session_page.dart';
import 'package:dichoho/screens/login_page.dart';
import 'package:dichoho/screens/register_page.dart';
import 'package:dichoho/screens/session_gate.dart';
import 'package:dichoho/services/render_ui_client.dart';
import 'package:dichoho/services/token_store.dart';
import 'package:dichoho/state/session_controller.dart';
import 'package:dichoho/state/session_scope.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_test_support.dart';
import 'catalog_test_support.dart';
import 'order_read_test_support.dart';
import 'session_catalog_test_support.dart';

Future<void> _enter(WidgetTester tester, String key, String value) async {
  final finder = find.byKey(ValueKey(key));
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.enterText(finder, value);
  await tester.pumpAndSettle();
}

Future<void> _pumpRender(
  WidgetTester tester,
  FutureOr<http.Response> Function(http.Request) respond, {
  TokenStore? tokenStore,
  bool settle = true,
}) async {
  await tester.pumpWidget(
    buildRenderUi(
      clientFactory: () => MockClient((r) async => respond(r)),
      tokenStore: tokenStore,
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump();
  }
}

http.Response _baseRenderResponse(
  http.Request request, {
  String email = 'Toan.C2@example.invalid',
  String token = fixtureToken,
}) {
  final path = request.url.path;
  if (path == '/health') {
    return jsonResponse({
      'thanhCong': true,
      'duLieu': {'trangThai': 'OK'},
    });
  }
  if (path == '/api/auth/register') {
    final body = jsonDecode(request.body) as Map<String, dynamic>;
    return jsonResponse({
      'user': {
        ...userJson(id: 'customer-c2'),
        'full_name': body['full_name'],
        'email': body['email'],
        'phone': body['phone'],
        'role': 'customer',
        'status': 'active',
      },
    }, 201);
  }
  if (path == '/api/auth/login') {
    final body = jsonDecode(request.body) as Map<String, dynamic>;
    return jsonResponse({
      'token': token,
      'user': {
        ...userJson(id: 'customer-c2'),
        'email': body['email'],
        'role': 'customer',
        'status': 'active',
      },
    });
  }
  if (path == '/api/auth/me') {
    return jsonResponse({
      'user': {
        ...userJson(id: 'customer-c2'),
        'email': email,
        'role': 'customer',
        'status': 'active',
      },
    });
  }
  if (path == '/api/orders/mine') {
    return orderPageResponse([
      orderSummaryJson(
        id: orderOne,
        marketId: marketOne,
        customerId: 'customer-c2',
        marketName: 'Chợ Bến Thành',
      ),
    ]);
  }
  return defaultCatalog(request);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'C.2 #1 luồng đầy đủ: validate form, đăng ký theo hợp đồng (409/201 không lưu token), đăng nhập lưu SharedPreferences, khởi động lại khôi phục qua /me và giữ hành vi 3 tab',
    (tester) async {
      SharedPreferences.setMockInitialValues({'unrelated_pref': 'keep'});
      final calls = <String>[];
      Map<String, dynamic>? registerBody;
      var registerAttempt = 0;

      FutureOr<http.Response> handler(http.Request request) {
        calls.add('${request.method} ${request.url.path}');
        if (request.url.path == '/api/auth/register') {
          expect(request.headers.containsKey('authorization'), isFalse);
          expect(request.followRedirects, isFalse);
          registerBody = jsonDecode(request.body) as Map<String, dynamic>;
          registerAttempt++;
          if (registerAttempt == 1) {
            return jsonResponse({'error': 'Email already exists'}, 409);
          }
        }
        return _baseRenderResponse(request);
      }

      await _pumpRender(tester, handler);
      expect(find.byKey(const ValueKey('open_register')), findsOneWidget);
      expect(find.byKey(const ValueKey('open_full_demo')), findsNothing);

      // Form login chặn dữ liệu rỗng, 0 POST /api/auth/login.
      await tapKey(tester, 'login_submit');
      expect(find.text('Vui lòng nhập email'), findsOneWidget);
      expect(calls, ['GET /health']);

      // Mở RegisterPage ở chế độ Render.
      await tapKey(tester, 'open_register');
      expect(find.byType(RegisterPage), findsOneWidget);

      // Chặn gửi khi form đăng ký chưa hợp lệ.
      await tapKey(tester, 'register_submit');
      expect(find.text('Vui lòng nhập họ tên'), findsOneWidget);
      expect(calls, ['GET /health']);

      // Điền đủ 5 trường hợp lệ -> lần 1 nhận 409 giữ form, không lưu token.
      await _enter(tester, 'register_name', ' Trịnh Thanh Toàn ');
      await _enter(tester, 'register_email', ' Toan.C2@example.invalid ');
      await _enter(tester, 'register_phone', '0912345678');
      await _enter(tester, 'register_password', 'SecretPass123');
      await _enter(tester, 'register_confirm', 'SecretPass123');
      await tapKey(tester, 'register_submit');

      expect(find.byType(RegisterPage), findsOneWidget);
      expect(
        find.text(
          'Email hoặc số điện thoại đã được sử dụng. Vui lòng kiểm tra lại.',
        ),
        findsOneWidget,
      );
      final prefsAfter409 = await SharedPreferences.getInstance();
      expect(prefsAfter409.getString(SharedPreferencesTokenStore.key), isNull);

      // Lần 2 trả 201 -> trả email về đăng nhập, không tạo phiên và không ghi SharedPreferences.
      await tapKey(tester, 'register_submit');
      expect(find.byType(RegisterPage), findsNothing);
      expect(find.byType(LoginPage), findsOneWidget);
      expect(
        find.text('Đăng ký thành công. Vui lòng đăng nhập.'),
        findsOneWidget,
      );
      expect(registerBody, {
        'full_name': 'Trịnh Thanh Toàn',
        'email': 'Toan.C2@example.invalid',
        'phone': '0912345678',
        'password': 'SecretPass123',
        'role': 'customer',
      });
      expect(
        tester
            .widget<TextFormField>(find.byKey(const ValueKey('login_email')))
            .controller!
            .text,
        'Toan.C2@example.invalid',
      );
      expect(
        tester
            .widget<TextFormField>(find.byKey(const ValueKey('login_password')))
            .controller!
            .text,
        isEmpty,
      );
      final prefsAfterRegister = await SharedPreferences.getInstance();
      expect(prefsAfterRegister.getKeys(), {'unrelated_pref'});

      // Đăng nhập bằng email vừa đăng ký -> chỉ lưu token trong SharedPreferences (không lưu mật khẩu/email).
      await _enter(tester, 'login_password', 'SecretPass123');
      await tapKey(tester, 'login_submit');
      expect(find.byType(ApiSessionPage), findsOneWidget);
      expect(find.byKey(const ValueKey('render_navigation')), findsOneWidget);

      final prefsAfterLogin = await SharedPreferences.getInstance();
      expect(prefsAfterLogin.getKeys(), {
        'unrelated_pref',
        SharedPreferencesTokenStore.key,
      });
      expect(
        prefsAfterLogin.getString(SharedPreferencesTokenStore.key),
        fixtureToken,
      );
      for (final value in prefsAfterLogin.getKeys().map(
        (k) => prefsAfterLogin.get(k).toString(),
      )) {
        expect(value.contains('SecretPass123'), isFalse);
        expect(value.contains('Toan.C2@example.invalid'), isFalse);
      }

      // Giả lập khởi động lại ứng dụng: hủy cây widget cũ và mở lại buildRenderUi trên cùng SharedPreferences.
      calls.clear();
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();

      await _pumpRender(tester, handler);
      expect(calls, contains('GET /api/auth/me'));
      expect(calls.where((c) => c.contains('/login')), isEmpty);
      expect(find.byType(ApiSessionPage), findsOneWidget);
      expect(find.byKey(const ValueKey('render_navigation')), findsOneWidget);

      // Hồi quy 4 tab NavigationBar & giỏ AppBar sau khi khôi phục phiên.
      await tapKey(tester, 'open_cart');
      expect(find.text('Giỏ hàng đang trống.'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tapKey(tester, 'render_tab_orders');
      expect(find.text('Đơn hàng của tôi'), findsOneWidget);
      expect(calls, contains('GET /api/orders/mine'));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('home_address_reminder')),
        findsOneWidget,
      );

      // Đăng xuất qua tab Cá nhân (xác nhận) xóa token trong SharedPreferences (giữ khóa ngoài phạm vi) và khởi động lại không gọi /me.
      await tapKey(tester, 'render_tab_profile');
      await tapKey(tester, 'session_logout');
      await tapKey(tester, 'confirm_session_logout');
      expect(find.byType(LoginPage), findsOneWidget);
      final prefsAfterLogout = await SharedPreferences.getInstance();
      expect(prefsAfterLogout.getKeys(), {'unrelated_pref'});
      expect(
        prefsAfterLogout.getString(SharedPreferencesTokenStore.key),
        isNull,
      );

      calls.clear();
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await _pumpRender(tester, handler);
      expect(calls, ['GET /health']);
      expect(find.byType(LoginPage), findsOneWidget);
      expect(find.byType(ApiSessionPage), findsNothing);
    },
  );

  testWidgets(
    'Khởi động lại với token gặp 401 hoặc tài khoản không hợp lệ sẽ xóa token khỏi SharedPreferences',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        SharedPreferencesTokenStore.key: fixtureToken,
        'unrelated_pref': 'keep',
      });
      final calls = <String>[];

      await _pumpRender(tester, (request) {
        calls.add(request.url.path);
        if (request.url.path == '/api/auth/me') {
          return jsonResponse({'error': 'Invalid authentication token'}, 401);
        }
        return _baseRenderResponse(request);
      });

      expect(calls, contains('/api/auth/me'));
      expect(find.byType(LoginPage), findsOneWidget);
      expect(find.byKey(const ValueKey('auth_error')), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(SharedPreferencesTokenStore.key), isNull);
      expect(prefs.getString('unrelated_pref'), 'keep');

      // Khởi động lại lần nữa không gọi lại /me.
      calls.clear();
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await _pumpRender(tester, (request) {
        calls.add(request.url.path);
        return _baseRenderResponse(request);
      });
      expect(calls, ['/health']);
      expect(find.byType(LoginPage), findsOneWidget);

      // Trường hợp /me trả role khác customer (admin) cũng xóa token.
      SharedPreferences.setMockInitialValues({
        SharedPreferencesTokenStore.key: fixtureToken,
      });
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await _pumpRender(tester, (request) {
        if (request.url.path == '/api/auth/me') {
          return jsonResponse({'user': userJson(role: 'admin')});
        }
        return _baseRenderResponse(request);
      });
      expect(find.byType(LoginPage), findsOneWidget);
      final prefsAdmin = await SharedPreferences.getInstance();
      expect(prefsAdmin.getString(SharedPreferencesTokenStore.key), isNull);
    },
  );

  testWidgets(
    'Restore lỗi mạng (SocketException) giữ token, khóa truy cập, thử lại thành công và hỗ trợ đăng xuất local',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        SharedPreferencesTokenStore.key: fixtureToken,
      });
      var failNetwork = true;
      var meCalls = 0;

      await _pumpRender(tester, (request) {
        if (request.url.path == '/api/auth/me') {
          meCalls++;
          if (failNetwork) {
            throw const SocketException('render.example.invalid offline');
          }
        }
        return _baseRenderResponse(request);
      });

      expect(meCalls, 1);
      expect(find.byType(ApiSessionPage), findsNothing);
      expect(find.byKey(const ValueKey('retry_session')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('session_failed_logout')),
        findsOneWidget,
      );
      expect(find.textContaining('render.example.invalid'), findsNothing);
      final prefsDuringError = await SharedPreferences.getInstance();
      expect(
        prefsDuringError.getString(SharedPreferencesTokenStore.key),
        fixtureToken,
      );

      // Mạng phục hồi -> bấm Thử lại xác minh /me mở ApiSessionPage và 3 tab.
      failNetwork = false;
      await tapKey(tester, 'retry_session');
      expect(meCalls, 2);
      expect(find.byType(ApiSessionPage), findsOneWidget);
      expect(find.byKey(const ValueKey('render_navigation')), findsOneWidget);

      // Kiểm tra lại phiên ở tab Cá nhân gặp lỗi mạng -> chọn Đăng xuất xóa SharedPreferences mà không gọi /me.
      failNetwork = true;
      await tapKey(tester, 'render_tab_profile');
      await tapKey(tester, 'session_recheck');
      expect(
        find.byKey(const ValueKey('session_failed_logout')),
        findsOneWidget,
      );
      final callsBeforeLogout = meCalls;
      await tapKey(tester, 'session_failed_logout');
      expect(meCalls, callsBeforeLogout);
      expect(find.byType(LoginPage), findsOneWidget);
      final prefsAfterLogout = await SharedPreferences.getInstance();
      expect(
        prefsAfterLogout.getString(SharedPreferencesTokenStore.key),
        isNull,
      );
    },
  );

  testWidgets(
    'Phản hồi /me muộn sau logout và thao tác lưu/xóa token chồng nhau không làm sống lại phiên',
    (tester) async {
      // Kịch bản A: /me khi restore đang chờ thì logout -> /me trả 200 muộn không được mở phiên.
      SharedPreferences.setMockInitialValues({
        SharedPreferencesTokenStore.key: fixtureToken,
      });
      final lateMe = Completer<http.Response>();
      await _pumpRender(tester, (request) {
        if (request.url.path == '/api/auth/me') return lateMe.future;
        return _baseRenderResponse(request);
      }, settle: false);
      expect(find.byType(SessionGate), findsOneWidget);
      final sessionA = tester
          .widget<SessionScope>(find.byType(SessionScope))
          .notifier!;
      expect(sessionA.status, SessionStatus.checking);

      final logoutA = sessionA.logout();
      await tester.pump();
      lateMe.complete(
        _baseRenderResponse(
          http.Request('GET', renderUiOrigin.resolve('/api/auth/me')),
        ),
      );
      await logoutA;
      await tester.pumpAndSettle();

      expect(sessionA.status, SessionStatus.signedOut);
      expect(sessionA.accessToken, isNull);
      expect(find.byType(LoginPage), findsOneWidget);
      expect(find.byType(ApiSessionPage), findsNothing);
      final prefsA = await SharedPreferences.getInstance();
      expect(prefsA.getString(SharedPreferencesTokenStore.key), isNull);

      // Kịch bản B: lưu token đang chậm trong login thì logout chen vào -> xóa xếp sau, không sống lại phiên.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      final gatedStore = MemoryTokenStore()..writeGate = Completer<void>();
      await _pumpRender(
        tester,
        (request) => _baseRenderResponse(request),
        tokenStore: gatedStore,
      );
      final sessionB = tester
          .widget<SessionScope>(find.byType(SessionScope))
          .notifier!;
      await _enter(tester, 'login_email', 'Toan.C2@example.invalid');
      await _enter(tester, 'login_password', 'SecretPass123');
      await tester.tap(find.byKey(const ValueKey('login_submit')));
      await tester.pump();
      await tester.pump();
      expect(gatedStore.writes, 1);

      final logoutB = sessionB.logout();
      await tester.pump();
      gatedStore.writeGate!.complete();
      await logoutB;
      await tester.pumpAndSettle();

      expect(sessionB.status, SessionStatus.signedOut);
      expect(sessionB.accessToken, isNull);
      expect(gatedStore.token, isNull);
      expect(gatedStore.clears, greaterThanOrEqualTo(1));
      expect(find.byType(LoginPage), findsOneWidget);
      expect(find.byType(ApiSessionPage), findsNothing);
    },
  );

  test(
    'RenderSessionTokenStore xếp hàng tuần tự write/clear chồng nhau và RenderUiHttpClient khóa gửi đăng ký trùng/header lạ',
    () async {
      final backing = MemoryTokenStore()..writeGate = Completer<void>();
      final store = RenderSessionTokenStore(inner: backing);
      final genBefore = store.clearGeneration;
      store.stageVerifiedUser(
        token: fixtureToken,
        id: 'customer-c2',
        email: 'Toan.C2@example.invalid',
        expectedGeneration: genBefore,
      );

      final writeFuture = store.write(fixtureToken);
      final clearFuture = store.clear();
      expect(store.hasBoundIdentityFor(fixtureToken), isFalse);
      backing.writeGate!.complete();
      await Future.wait([writeFuture, clearFuture]);

      expect(await store.read(), isNull);
      expect(backing.token, isNull);
      expect(store.hasBoundIdentityFor(fixtureToken), isFalse);

      // RenderUiHttpClient chặn gửi trùng POST /api/auth/register, chặn Authorization header và chặn query.
      final pendingRegister = Completer<http.Response>();
      var registerSent = 0;
      final client = RenderUiHttpClient(
        inner: MockClient((r) {
          registerSent++;
          return pendingRegister.future;
        }),
        tokens: store,
      );
      addTearDown(client.close);

      await expectLater(
        client.post(
          renderUiOrigin.resolve('/api/auth/register'),
          headers: const {'Authorization': 'Bearer $fixtureToken'},
        ),
        throwsStateError,
      );
      await expectLater(
        client.post(renderUiOrigin.resolve('/api/auth/register?dup=1')),
        throwsStateError,
      );
      expect(registerSent, 0);

      final first = client.post(renderUiOrigin.resolve('/api/auth/register'));
      await expectLater(
        client.post(renderUiOrigin.resolve('/api/auth/register')),
        throwsStateError,
      );
      pendingRegister.complete(jsonResponse({'user': userJson()}, 201));
      await first;
      expect(registerSent, 1);
    },
  );

  testWidgets(
    'Rời màn Đăng ký khi request đang chờ không dùng context sau dispose và lỗi cũ không rò giữa Login/Register',
    (tester) async {
      final pending = Completer<http.Response>();
      await _pumpRender(tester, (request) {
        if (request.url.path == '/api/auth/login') {
          return jsonResponse({'error': 'Invalid credentials'}, 401);
        }
        if (request.url.path == '/api/auth/register') return pending.future;
        return _baseRenderResponse(request);
      });

      // Login 401 -> mở Register không mang theo lỗi login cũ.
      await _enter(tester, 'login_email', 'Toan.C2@example.invalid');
      await _enter(tester, 'login_password', 'WrongPass1');
      await tapKey(tester, 'login_submit');
      expect(find.byKey(const ValueKey('auth_error')), findsOneWidget);

      await tapKey(tester, 'open_register');
      expect(find.byType(RegisterPage), findsOneWidget);
      expect(find.byKey(const ValueKey('auth_error')), findsNothing);

      // Gửi đăng ký rồi bấm Back khi request chưa về -> phản hồi muộn không gây lỗi hoặc mở phiên.
      await _enter(tester, 'register_name', 'Trịnh Thanh Toàn');
      await _enter(tester, 'register_email', 'Toan.C2@example.invalid');
      await _enter(tester, 'register_phone', '0912345678');
      await _enter(tester, 'register_password', 'SecretPass123');
      await _enter(tester, 'register_confirm', 'SecretPass123');
      final submit = find.byKey(const ValueKey('register_submit'));
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pump();

      await tester.pageBack();
      await tester.pump(const Duration(milliseconds: 300));
      pending.complete(jsonResponse({'user': userJson()}, 201));
      await tester.pumpAndSettle();

      expect(find.byType(RegisterPage), findsNothing);
      expect(find.byType(LoginPage), findsOneWidget);
      expect(find.byType(ApiSessionPage), findsNothing);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(SharedPreferencesTokenStore.key), isNull);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Giao diện Render Login/Register/SessionGate ổn định ở 320x568 chữ 145% kèm bàn phím và tách biệt tuyệt đối với Demo MyApp',
    (tester) async {
      setSmallScreen(tester);
      tester.platformDispatcher.textScaleFactorTestValue = 1.45;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      // Demo mặc định hoàn toàn không đọc hay mở phiên dù SharedPreferences có sẵn token Render.
      SharedPreferences.setMockInitialValues({
        SharedPreferencesTokenStore.key: fixtureToken,
      });
      await tester.pumpWidget(const MyApp());
      await tester.pumpAndSettle();
      expect(find.byType(SessionScope), findsNothing);
      expect(find.byKey(const ValueKey('open_full_demo')), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Render SessionGate checkFailed ở 320x568 chữ 145%.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await _pumpRender(tester, (request) {
        if (request.url.path == '/api/auth/me') {
          throw const SocketException('offline');
        }
        return _baseRenderResponse(request);
      });
      expect(find.byKey(const ValueKey('retry_session')), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Đăng xuất local -> Render Login + Render Register với bàn phím mở ở 320x568 chữ 145%.
      await tapKey(tester, 'session_failed_logout');
      expect(find.byType(LoginPage), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tapKey(tester, 'open_register');
      expect(find.byType(RegisterPage), findsOneWidget);
      tester.view.viewInsets = const FakeViewPadding(bottom: 240);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
    },
  );
}
