import 'dart:async';
import 'dart:convert';
import 'package:dichoho/main.dart';
import 'package:dichoho/models/auth_failure.dart';
import 'package:dichoho/screens/login_page.dart';
import 'package:dichoho/screens/register_page.dart';
import 'package:dichoho/screens/session_gate.dart';
import 'package:dichoho/services/mock_market_service.dart';
import 'package:dichoho/services/mock_product_service.dart';
import 'package:dichoho/state/cart_scope.dart';
import 'package:dichoho/state/session_controller.dart';
import 'package:dichoho/state/session_scope.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'auth_test_support.dart';

Future<void> enter(WidgetTester tester, String key, String text) async {
  final finder = find.byKey(ValueKey(key));
  await tester.ensureVisible(finder);
  await tester.enterText(finder, text);
  await tester.pump();
}

Future<void> tapAuth(WidgetTester tester, String key) async {
  final finder = find.byKey(ValueKey(key));
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      finder,
      160,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  late MemoryTokenStore tokens;
  late SessionController session;
  setUp(() => tokens = MemoryTokenStore());
  tearDown(() => session.dispose());

  Future<void> show(
    WidgetTester tester,
    FutureOr<http.Response> Function(http.Request) handler, {
    bool restore = true,
  }) async {
    session = fixtureSession(tokens, handler);
    final restoring = restore ? session.restoreSession() : Future<void>.value();
    await tester.pumpWidget(
      SessionScope(
        controller: session,
        child: const MaterialApp(home: SessionGate()),
      ),
    );
    await tester.pumpAndSettle();
    await restoring;
  }

  Future<void> fillLogin(WidgetTester tester) async {
    await enter(tester, 'login_email', 'user-1@example.invalid');
    await enter(tester, 'login_password', 'password123');
  }

  Future<void> fillRegister(WidgetTester tester) async {
    for (final entry in {
      'register_name': 'Trịnh Thanh Toàn',
      'register_email': 'user-1@example.invalid',
      'register_phone': '0901234567',
      'register_password': 'password123',
      'register_confirm': 'password123',
    }.entries) {
      await enter(tester, entry.key, entry.value);
    }
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
  }

  testWidgets('Mặc định không có SessionScope, không tạo phiên hoặc gọi HTTP', (
    tester,
  ) async {
    session = fixtureSession(tokens, (_) {
      fail('Không được dùng client thử trong app mặc định');
    });
    await tester.pumpWidget(const MyApp());
    await fillLogin(tester);
    await tapAuth(tester, 'login_submit');
    expect(
      find.text('Chức năng đăng nhập đang chờ kết nối Backend.'),
      findsOneWidget,
    );
    expect(find.byType(SessionScope), findsNothing);
    expect(tokens.writes, 0);
  });
  testWidgets('Đăng nhập qua MockClient mở tài khoản; đăng xuất về form', (
    tester,
  ) async {
    await show(
      tester,
      (_) => jsonResponse({'token': fixtureToken, 'user': userJson()}),
    );
    await fillLogin(tester);
    await tapAuth(tester, 'login_submit');
    expect(find.text('Tài khoản khách hàng'), findsOneWidget);
    expect(find.text('Trịnh Thanh Toàn'), findsOneWidget);
    expect(tokens.token, fixtureToken);
    await tapAuth(tester, 'session_logout');
    expect(find.byType(LoginPage), findsOneWidget);
    expect(tokens.token, isNull);
  });
  testWidgets('Sai mật khẩu giữ email, không mở tài khoản hoặc ghi token', (
    tester,
  ) async {
    await show(
      tester,
      (_) => jsonResponse({'error': 'Invalid credentials'}, 401),
    );
    await fillLogin(tester);
    await tapAuth(tester, 'login_submit');
    expect(find.text('Email hoặc mật khẩu không đúng.'), findsOneWidget);
    expect(
      tester
          .widget<TextFormField>(find.byKey(const ValueKey('login_email')))
          .controller!
          .text,
      'user-1@example.invalid',
    );
    expect(session.status, SessionStatus.signedOut);
    expect(tokens.writes, 0);
  });
  testWidgets('Tài khoản khác role bị từ chối trước lưu token', (tester) async {
    await show(
      tester,
      (_) => jsonResponse({
        'token': fixtureToken,
        'user': userJson(role: 'admin'),
      }),
    );
    await fillLogin(tester);
    await tapAuth(tester, 'login_submit');
    expect(
      find.text('Tài khoản này không dành cho ứng dụng khách hàng.'),
      findsOneWidget,
    );
    expect(tokens.token, isNull);
  });
  testWidgets(
    'Đang gửi khóa form/nút và lối demo, bấm lặp không thêm request',
    (tester) async {
      final pending = Completer<http.Response>();
      var calls = 0;
      await show(tester, (_) {
        calls++;
        return pending.future;
      });
      await fillLogin(tester);
      final button = find.byKey(const ValueKey('login_submit'));
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pump();
      expect(tester.widget<FilledButton>(button).onPressed, isNull);
      expect(
        tester
            .widget<TextFormField>(find.byKey(const ValueKey('login_email')))
            .enabled,
        isFalse,
      );
      expect(
        tester
            .widget<OutlinedButton>(
              find.byKey(const ValueKey('open_market_demo')),
            )
            .onPressed,
        isNull,
      );
      expect(calls, 1);
      pending.complete(
        jsonResponse({'token': fixtureToken, 'user': userJson()}),
      );
      await tester.pumpAndSettle();
      expect(find.text('Tài khoản khách hàng'), findsOneWidget);
    },
  );
  testWidgets('Đăng ký thành công trả email, xóa mật khẩu và không tạo phiên', (
    tester,
  ) async {
    http.Request? captured;
    await show(tester, (request) {
      captured = request;
      return jsonResponse({'user': userJson()}, 201);
    });
    await enter(tester, 'login_password', 'old-password');
    await tapAuth(tester, 'open_register');
    await fillRegister(tester);
    await tapAuth(tester, 'register_submit');
    expect(find.byType(RegisterPage), findsNothing);
    expect(
      find.text('Đăng ký thành công. Vui lòng đăng nhập.'),
      findsOneWidget,
    );
    expect(
      tester
          .widget<TextFormField>(find.byKey(const ValueKey('login_email')))
          .controller!
          .text,
      'user-1@example.invalid',
    );
    expect(
      tester
          .widget<TextFormField>(find.byKey(const ValueKey('login_password')))
          .controller!
          .text,
      isEmpty,
    );
    expect(jsonDecode(captured!.body)['role'], 'customer');
    expect(session.user, isNull);
    expect(tokens.writes, 0);
  });
  testWidgets('Đăng ký email trùng hiển thị lỗi và giữ form', (tester) async {
    await show(
      tester,
      (_) => jsonResponse({'error': 'Email already exists'}, 409),
    );
    await tapAuth(tester, 'open_register');
    await fillRegister(tester);
    await tapAuth(tester, 'register_submit');
    expect(find.byType(RegisterPage), findsOneWidget);
    expect(
      find.text(
        'Email hoặc số điện thoại đã được sử dụng. Vui lòng kiểm tra lại.',
      ),
      findsOneWidget,
    );
    expect(tokens.writes, 0);
  });
  testWidgets('Restore lỗi mạng giữ token và retry xác minh được phiên', (
    tester,
  ) async {
    var calls = 0;
    tokens.token = fixtureToken;
    await show(tester, (_) {
      if (++calls == 1) throw http.ClientException('offline fixture');
      return jsonResponse({'user': userJson()});
    });
    expect(find.byKey(const ValueKey('retry_session')), findsOneWidget);
    expect(find.text('Tài khoản khách hàng'), findsNothing);
    expect(tokens.token, fixtureToken);
    await tapAuth(tester, 'retry_session');
    expect(find.text('Tài khoản khách hàng'), findsOneWidget);
  });
  testWidgets('401 /me trở về đăng nhập với token đã bị xóa', (tester) async {
    tokens.token = fixtureToken;
    await show(tester, (_) => jsonResponse({'error': 'expired'}, 401));
    expect(find.byType(LoginPage), findsOneWidget);
    expect(tokens.token, isNull);
    expect(session.failure!.kind, AuthFailureKind.unauthorized);
  });
  testWidgets('Login 429 giữ form, không tự retry hoặc mở phiên', (
    tester,
  ) async {
    var calls = 0;
    await show(tester, (_) {
      calls++;
      return jsonResponse({'error': 'Too many failed login attempts'}, 429);
    });
    await fillLogin(tester);
    await tapAuth(tester, 'login_submit');
    expect(
      find.text(
        'Bạn đã thử đăng nhập quá nhiều lần. Vui lòng chờ rồi thử lại.',
      ),
      findsOneWidget,
    );
    expect(find.byType(LoginPage), findsOneWidget);
    expect(
      tester
          .widget<TextFormField>(find.byKey(const ValueKey('login_email')))
          .controller!
          .text,
      'user-1@example.invalid',
    );
    await tester.pump(const Duration(seconds: 2));
    expect(calls, 1);
    expect(tokens.writes, 0);
  });
  testWidgets(
    'Kiểm tra lại phiên: /me 403 giữ token, retry mở phiên; có thể đăng xuất',
    (tester) async {
      var forbidden = false;
      var calls = 0;
      tokens.token = fixtureToken;
      await show(tester, (_) {
        calls++;
        return forbidden
            ? jsonResponse({'error': 'Account not active'}, 403)
            : jsonResponse({'user': userJson()});
      });
      forbidden = true;
      await tapAuth(tester, 'session_recheck');
      expect(session.status, SessionStatus.checkFailed);
      expect(session.accessToken, isNull);
      expect(tokens.token, fixtureToken);
      expect(tokens.clears, 0);
      expect(
        find.byKey(const ValueKey('session_failed_logout')),
        findsOneWidget,
      );
      forbidden = false;
      await tapAuth(tester, 'retry_session');
      expect(session.status, SessionStatus.signedIn);
      forbidden = true;
      await tapAuth(tester, 'session_recheck');
      final beforeLogout = calls;
      await tapAuth(tester, 'session_failed_logout');
      expect(find.byType(LoginPage), findsOneWidget);
      expect(tokens.token, isNull);
      expect(calls, beforeLogout);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'Xóa token lỗi khóa API, retry chỉ đăng xuất, không gọi lại /me',
    (tester) async {
      tokens.token = fixtureToken;
      var calls = 0;
      await show(tester, (_) {
        calls++;
        return jsonResponse({'user': userJson()});
      });
      tokens.failClear = true;
      await tapAuth(tester, 'session_logout');
      expect(
        find.text('Chưa đăng xuất hoàn tất. Các thao tác API đang bị khóa.'),
        findsOneWidget,
      );
      expect(find.text('Thử lại đăng xuất'), findsOneWidget);
      expect(session.accessToken, isNull);
      tokens.failClear = false;
      await tapAuth(tester, 'retry_session');
      expect(find.byType(LoginPage), findsOneWidget);
      expect(calls, 1);
      expect(tokens.token, isNull);
    },
  );
  testWidgets(
    'Rời Register khi request đang chờ không dùng context sau dispose',
    (tester) async {
      final pending = Completer<http.Response>();
      await show(tester, (_) => pending.future);
      await tapAuth(tester, 'open_register');
      await fillRegister(tester);
      final button = find.byKey(const ValueKey('register_submit'));
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pump();
      await tester.pageBack();
      await tester.pump(const Duration(milliseconds: 300));
      pending.complete(jsonResponse({'user': userJson()}, 201));
      await tester.pumpAndSettle();
      expect(find.byType(RegisterPage), findsNothing);
      expect(session.user, isNull);
      expect(tokens.writes, 0);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'Root sở hữu phiên inject trong test; logout không xóa giỏ demo',
    (tester) async {
      session = fixtureSession(MemoryTokenStore(), (_) => jsonResponse({}));
      final rootTokens = MemoryTokenStore();
      final rootSession = fixtureSession(
        rootTokens,
        (_) => jsonResponse({'token': fixtureToken, 'user': userJson()}),
      );
      await tester.pumpWidget(MyApp(sessionFactory: () => rootSession));
      await tester.pumpAndSettle();
      final cart = CartScope.maybeOf(tester.element(find.byType(SessionGate)))!;
      cart.add(
        market: MockMarketService.sampleMarkets.first,
        product: MockProductService.sampleProducts.first,
      );
      await fillLogin(tester);
      await tapAuth(tester, 'login_submit');
      await tapAuth(tester, 'session_logout');
      expect(cart.items.single.product.name, 'Cải xanh');
      expect(cart.market!.id, MockMarketService.sampleMarkets.first.id);
      expect(rootTokens.token, isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets('Giao diện auth có lỗi cuộn được khi màn hình nhỏ/bàn phím', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 600);
    tester.view.devicePixelRatio = 1;
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    await show(tester, (_) => jsonResponse({'error': 'bad'}, 401));
    await fillLogin(tester);
    await tapAuth(tester, 'login_submit');
    expect(find.text('Email hoặc mật khẩu không đúng.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'backend@1871c14: login 401 và register 409 giữ form, không tạo phiên',
    (tester) async {
      await show(
        tester,
        (r) => r.url.path.endsWith('/register')
            ? jsonResponse({'error': 'Email already exists'}, 409)
            : jsonResponse({'error': 'Invalid credentials'}, 401),
      );
      await fillLogin(tester);
      await tapAuth(tester, 'login_submit');
      expect(find.byType(LoginPage), findsOneWidget);
      expect(session.failure?.kind, AuthFailureKind.invalidCredentials);
      expect(find.text('Email hoặc mật khẩu không đúng.'), findsOneWidget);
      expect(find.textContaining('PRIVATE'), findsNothing);
      expect(tokens.writes, 0);
      await tester.tap(find.text('Chưa có tài khoản? Đăng ký'));
      await tester.pumpAndSettle();
      await fillRegister(tester);
      await tapAuth(tester, 'register_submit');
      expect(find.byType(RegisterPage), findsOneWidget);
      expect(tokens.writes, 0);
      expect(
        find.text(
          'Email hoặc số điện thoại đã được sử dụng. Vui lòng kiểm tra lại.',
        ),
        findsOneWidget,
      );
    },
  );
}
