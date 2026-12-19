import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:dichoho/models/auth_failure.dart';
import 'package:dichoho/models/auth_user.dart';
import 'package:dichoho/services/api_config.dart';
import 'package:dichoho/services/token_store.dart';
import 'package:dichoho/state/session_controller.dart';
import 'auth_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('User UTF-8, full_name, phone null và không giữ mật khẩu', () {
    final json = userJson()..['password_hash'] = 'not-a-user-field';
    final user = AuthUser.fromJson(json);
    expect(user.fullName, 'Trịnh Thanh Toàn');
    expect(user.phone, isNull);
    expect(user.role, 'customer');
  });
  test('User và token thiếu trường/sai kiểu bị từ chối', () {
    for (final key in ['id', 'email', 'full_name', 'role']) {
      final json = userJson()..remove(key);
      expect(() => AuthUser.fromJson(json), throwsA(isA<AuthFailure>()));
    }
    expect(
      () => AuthUser.fromJson(userJson()..['phone'] = 123),
      throwsA(isA<AuthFailure>()),
    );
    for (final token in [null, '', 'has space', 'bad\r\nheader', 123]) {
      expect(
        () => LoginResult.fromJson({'token': token, 'user': userJson()}),
        throwsA(isA<AuthFailure>()),
      );
    }
  });
  test('Config giữ prefix, chuẩn hóa dấu / và từ chối URL sai', () {
    expect(
      ApiConfig(
        baseUri: Uri.parse('https://fixture.example.invalid/v1'),
      ).endpoint('login').toString(),
      'https://fixture.example.invalid/v1/api/auth/login',
    );
    for (final value in [
      'relative',
      'file:///tmp',
      'https://user:password@fixture.example.invalid',
      'https://fixture.example.invalid/?key=x',
    ]) {
      expect(
        () => ApiConfig(baseUri: Uri.parse(value)),
        throwsA(isA<AuthFailure>()),
      );
    }
    expect(
      () => ApiConfig(
        baseUri: Uri.parse('https://fixture.example.invalid'),
        authPath: 'https://wrong.invalid',
      ),
      throwsA(isA<AuthFailure>()),
    );
  });
  test(
    'Đăng ký gửi đúng JSON customer, UTF-8, không xác nhận mật khẩu',
    () async {
      final service = fixtureAuth((request) {
        expect(request.url.path, '/api/auth/register');
        expect(request.method, 'POST');
        final body = jsonDecode(request.body) as Map;
        expect(body['role'], 'customer');
        expect(body['full_name'], 'Toàn');
        expect(body['email'], 'toan@example.invalid');
        expect(body['phone'], '0901234567');
        expect(body['password'], ' password-kept ');
        expect(body.containsKey('confirmPassword'), isFalse);
        expect(body.keys.length, 5);
        return jsonResponse({'user': userJson()}, 201);
      });
      addTearDown(service.close);
      expect(
        (await service.register(
          fullName: ' Toàn ',
          email: ' toan@example.invalid ',
          phone: '0901234567',
          password: ' password-kept ',
        )).fullName,
        'Trịnh Thanh Toàn',
      );
    },
  );
  test('Login không gắn Bearer; /me có Bearer và đọc đúng JSON', () async {
    final service = fixtureAuth((request) {
      if (request.url.path.endsWith('/login')) {
        expect(request.headers.containsKey('authorization'), isFalse);
        return jsonResponse({'token': fixtureToken, 'user': userJson()});
      }
      expect(request.url.path, '/api/auth/me');
      expect(request.method, 'GET');
      expect(request.headers['authorization'], 'Bearer $fixtureToken');
      return jsonResponse({'user': userJson()});
    });
    addTearDown(service.close);
    final result = await service.login(
      email: 'a@example.invalid',
      password: 'password',
    );
    expect((await service.getCurrentUser(result.token)).id, result.user.id);
  });
  test('HTTP lỗi có phân loại, không suy đoán lỗi 500 từ thông báo', () async {
    final expected = {
      400: AuthFailureKind.validation,
      401: AuthFailureKind.invalidCredentials,
      403: AuthFailureKind.forbidden,
      409: AuthFailureKind.conflict,
      429: AuthFailureKind.rateLimited,
      500: AuthFailureKind.server,
    };
    for (final entry in expected.entries) {
      final service = fixtureAuth(
        (_) => jsonResponse({
          'error': 'Invalid credentials; sensitive fixture stack',
          'code': 'FIXTURE',
        }, entry.key),
      );
      try {
        await service.login(email: 'a@example.invalid', password: 'password');
        fail('Phải trả lỗi');
      } on AuthFailure catch (failure) {
        expect(failure.kind, entry.value);
        expect(failure.statusCode, entry.key);
        expect(failure.backendCode, 'FIXTURE');
        expect(failure.message.contains('sensitive'), isFalse);
      } finally {
        service.close();
      }
    }
  });
  test(
    '401 /me khác 401 login; lỗi JSON/HTML không lộ nội dung server',
    () async {
      final unauthorized = fixtureAuth(
        (_) => jsonResponse({'error': 'bad token'}, 401),
      );
      addTearDown(unauthorized.close);
      await expectLater(
        unauthorized.getCurrentUser(fixtureToken),
        throwsA(
          isA<AuthFailure>().having(
            (e) => e.kind,
            'kind',
            AuthFailureKind.unauthorized,
          ),
        ),
      );
      for (final body in ['not-json', '[]', '{"user":null}']) {
        final service = fixtureAuth((_) => http.Response(body, 200));
        await expectLater(
          service.getCurrentUser(fixtureToken),
          throwsA(
            isA<AuthFailure>().having(
              (e) => e.kind,
              'kind',
              AuthFailureKind.invalidResponse,
            ),
          ),
        );
        service.close();
      }
    },
  );
  test('Timeout và lỗi mạng chỉ dùng MockClient', () async {
    final pending = Completer<http.Response>();
    final timeout = fixtureAuth(
      (_) => pending.future,
      timeout: const Duration(milliseconds: 5),
    );
    addTearDown(timeout.close);
    await expectLater(
      timeout.login(email: 'a@example.invalid', password: 'password'),
      throwsA(
        isA<AuthFailure>().having(
          (e) => e.kind,
          'kind',
          AuthFailureKind.timeout,
        ),
      ),
    );
    pending.complete(jsonResponse({'token': fixtureToken, 'user': userJson()}));
    final network = fixtureAuth(
      (_) => throw http.ClientException('fixture offline'),
    );
    addTearDown(network.close);
    await expectLater(
      network.getCurrentUser(fixtureToken),
      throwsA(
        isA<AuthFailure>().having(
          (e) => e.kind,
          'kind',
          AuthFailureKind.network,
        ),
      ),
    );
  });
  test('SharedPreferences chỉ lưu token, không ghi đè dữ liệu khác', () async {
    SharedPreferences.setMockInitialValues({'unrelated': 'keep'});
    final store = SharedPreferencesTokenStore();
    expect(await store.read(), isNull);
    await store.write(fixtureToken);
    expect(await store.read(), fixtureToken);
    await store.clear();
    expect(await store.read(), isNull);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys(), {'unrelated'});
  });

  group('SessionController', () {
    late MemoryTokenStore tokens;
    late SessionController session;
    setUp(() {
      tokens = MemoryTokenStore();
    });
    tearDown(() => session.dispose());
    Future<void> signedOut(
      FutureOr<http.Response> Function(http.Request) handler, {
      void Function()? clear,
    }) async {
      session = fixtureSession(tokens, handler, clear: clear);
      await session.restoreSession();
    }

    test('Không có token không gọi /me', () async {
      var calls = 0;
      await signedOut((_) {
        calls++;
        throw StateError('Không được gọi');
      });
      expect(calls, 0);
      expect(session.status, SessionStatus.signedOut);
    });
    test('Đăng nhập phải lưu token xong mới có phiên và accessToken', () async {
      await signedOut(
        (_) => jsonResponse({'token': fixtureToken, 'user': userJson()}),
      );
      tokens.writeGate = Completer<void>();
      final login = session.login(
        email: 'user-1@example.invalid',
        password: 'password',
      );
      while (tokens.writes == 0) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(session.user, isNull);
      expect(session.accessToken, isNull);
      tokens.writeGate!.complete();
      expect(await login, isTrue);
      expect(session.status, SessionStatus.signedIn);
      expect(tokens.token, fixtureToken);
      expect(session.accessToken, fixtureToken);
    });
    test('Role khác customer hoặc user khóa không lưu token', () async {
      var role = 'merchant';
      String? status = 'active';
      await signedOut(
        (_) => jsonResponse({
          'token': fixtureToken,
          'user': userJson(role: role, status: status),
        }),
      );
      for (final value in ['merchant', 'shopper', 'admin']) {
        role = value;
        expect(
          await session.login(email: 'a@example.invalid', password: 'password'),
          isFalse,
        );
      }
      role = 'customer';
      status = 'locked';
      expect(
        await session.login(email: 'a@example.invalid', password: 'password'),
        isFalse,
      );
      expect(tokens.writes, 0);
      expect(session.user, isNull);
    });
    test('Login 401 giữ signedOut, không lưu hoặc xóa token', () async {
      await signedOut(
        (_) => jsonResponse({'error': 'Invalid credentials'}, 401),
      );
      expect(
        await session.login(email: 'a@example.invalid', password: 'password'),
        isFalse,
      );
      expect(session.failure!.kind, AuthFailureKind.invalidCredentials);
      expect(tokens.writes, 0);
      expect(tokens.clears, 0);
    });
    test('Lỗi write có thể ghi một phần: xóa token, không tạo phiên', () async {
      await signedOut(
        (_) => jsonResponse({'token': fixtureToken, 'user': userJson()}),
      );
      tokens.failWrite = true;
      tokens.partialWrite = true;
      expect(
        await session.login(email: 'a@example.invalid', password: 'password'),
        isFalse,
      );
      expect(tokens.token, isNull);
      expect(session.status, SessionStatus.signedOut);
      expect(session.failure!.kind, AuthFailureKind.storage);
    });
    test(
      'Lỗi write và clear cùng thất bại: khóa phiên, chỉ thử lại đăng xuất',
      () async {
        await signedOut(
          (_) => jsonResponse({'token': fixtureToken, 'user': userJson()}),
        );
        tokens.failWrite = true;
        tokens.partialWrite = true;
        tokens.failClear = true;
        expect(
          await session.login(email: 'a@example.invalid', password: 'password'),
          isFalse,
        );
        expect(session.status, SessionStatus.checkFailed);
        expect(session.logoutPending, isTrue);
        expect(session.accessToken, isNull);
        final reads = tokens.reads;
        await session.restoreSession();
        expect(tokens.reads, reads);
        tokens.failClear = false;
        await session.logout();
        expect(tokens.token, isNull);
        expect(session.status, SessionStatus.signedOut);
      },
    );
    test(
      'Khôi phục có token phải gọi /me, không chỉ tin token tồn tại',
      () async {
        tokens.token = fixtureToken;
        var calls = 0;
        session = fixtureSession(tokens, (_) {
          calls++;
          return jsonResponse({'user': userJson()});
        });
        await session.restoreSession();
        expect(calls, 1);
        expect(session.status, SessionStatus.signedIn);
        expect(tokens.writes, 0);
      },
    );
    test('Khôi phục 401 xóa token, cần đăng nhập lại', () async {
      tokens.token = fixtureToken;
      session = fixtureSession(
        tokens,
        (_) => jsonResponse({'error': 'expired'}, 401),
      );
      await session.restoreSession();
      expect(session.status, SessionStatus.signedOut);
      expect(tokens.token, isNull);
      expect(session.failure!.kind, AuthFailureKind.unauthorized);
    });
    test('Khôi phục 403/500/JSON sai/mạng giữ token và khóa API', () async {
      Object response = 403;
      tokens.token = fixtureToken;
      session = fixtureSession(tokens, (_) {
        if (response == 'network') {
          throw http.ClientException('offline fixture');
        }
        if (response == 'json') return http.Response('not-json', 200);
        if (response == 200) return jsonResponse({'user': userJson()});
        return jsonResponse({'error': 'fixture'}, response as int);
      });
      for (final value in [403, 500, 'json', 'network']) {
        response = value;
        await session.restoreSession();
        expect(session.status, SessionStatus.checkFailed);
        expect(tokens.token, fixtureToken);
        expect(tokens.clears, 0);
        expect(session.accessToken, isNull);
      }
      response = 200;
      await session.restoreSession();
      expect(session.status, SessionStatus.signedIn);
    });
    test('Đọc token lỗi không gọi API, thử lại được', () async {
      var calls = 0;
      tokens.failRead = true;
      session = fixtureSession(tokens, (_) {
        calls++;
        return jsonResponse({'user': userJson()});
      });
      await session.restoreSession();
      expect(session.failure!.kind, AuthFailureKind.storage);
      expect(session.status, SessionStatus.checkFailed);
      expect(calls, 0);
      tokens.failRead = false;
      await session.restoreSession();
      expect(session.status, SessionStatus.signedOut);
    });
    test(
      'Role sai trong /me không mở phiên; clear thất bại phải khóa',
      () async {
        tokens.token = fixtureToken;
        tokens.failClear = true;
        session = fixtureSession(
          tokens,
          (_) => jsonResponse({'user': userJson(role: 'admin')}),
        );
        await session.restoreSession();
        expect(session.user, isNull);
        expect(session.logoutPending, isTrue);
        expect(session.status, SessionStatus.checkFailed);
        tokens.failClear = false;
        await session.logout();
        expect(tokens.token, isNull);
      },
    );
    test('Đăng ký không tạo phiên hoặc ghi token', () async {
      await signedOut((_) => jsonResponse({'user': userJson()}, 201));
      expect(
        await session.register(
          fullName: 'Toàn',
          email: 'a@example.invalid',
          phone: '0901234567',
          password: 'password',
        ),
        isNotNull,
      );
      expect(session.status, SessionStatus.signedOut);
      expect(session.user, isNull);
      expect(tokens.writes, 0);
      expect(tokens.clears, 0);
    });
    test('Bấm login lặp chỉ gửi một request', () async {
      final response = Completer<http.Response>();
      var calls = 0;
      await signedOut((_) {
        calls++;
        return response.future;
      });
      final first = session.login(
        email: 'a@example.invalid',
        password: 'password',
      );
      expect(
        await session.login(email: 'a@example.invalid', password: 'password'),
        isFalse,
      );
      response.complete(
        jsonResponse({'token': fixtureToken, 'user': userJson()}),
      );
      expect(await first, isTrue);
      expect(calls, 1);
    });
    test('Logout khi login đang chờ: response cũ không ghi token', () async {
      final response = Completer<http.Response>();
      await signedOut((_) => response.future);
      final old = session.login(
        email: 'a@example.invalid',
        password: 'password',
      );
      await session.logout();
      response.complete(
        jsonResponse({'token': fixtureToken, 'user': userJson()}),
      );
      expect(await old, isFalse);
      expect(session.status, SessionStatus.signedOut);
      expect(tokens.token, isNull);
      expect(tokens.writes, 0);
    });
    test('Logout khi /me đang chờ: response cũ không khôi phục user', () async {
      tokens.token = fixtureToken;
      final response = Completer<http.Response>();
      session = fixtureSession(tokens, (_) => response.future);
      final old = session.restoreSession();
      while (tokens.reads == 0) {
        await Future<void>.delayed(Duration.zero);
      }
      await Future<void>.delayed(Duration.zero);
      await session.logout();
      response.complete(jsonResponse({'user': userJson()}));
      await old;
      expect(session.user, isNull);
      expect(tokens.token, isNull);
      expect(session.status, SessionStatus.signedOut);
    });
    test(
      'Logout xếp sau write đang chạy nên token không xuất hiện lại',
      () async {
        await signedOut(
          (_) => jsonResponse({'token': fixtureToken, 'user': userJson()}),
        );
        tokens.writeGate = Completer<void>();
        final old = session.login(
          email: 'a@example.invalid',
          password: 'password',
        );
        while (tokens.writes == 0) {
          await Future<void>.delayed(Duration.zero);
        }
        final logout = session.logout();
        expect(session.accessToken, isNull);
        tokens.writeGate!.complete();
        await Future.wait([old, logout]);
        expect(tokens.token, isNull);
        expect(session.user, isNull);
        expect(session.status, SessionStatus.signedOut);
      },
    );
    test(
      'Logout lỗi xóa không báo thành công; thử lại và chuyển tài khoản',
      () async {
        var id = 'first';
        final apiCache = <String>['old-order'];
        await signedOut(
          (_) =>
              jsonResponse({'token': fixtureToken, 'user': userJson(id: id)}),
          clear: apiCache.clear,
        );
        await session.login(
          email: 'first@example.invalid',
          password: 'password',
        );
        apiCache.add('first-private-order');
        tokens.failClear = true;
        await session.logout();
        expect(apiCache, isEmpty);
        expect(session.user, isNull);
        expect(session.status, SessionStatus.checkFailed);
        expect(session.logoutPending, isTrue);
        expect(
          await session.login(
            email: 'second@example.invalid',
            password: 'password',
          ),
          isFalse,
        );
        tokens.failClear = false;
        await session.logout();
        id = 'second';
        expect(
          await session.login(
            email: 'second@example.invalid',
            password: 'password',
          ),
          isTrue,
        );
        expect(session.user!.id, 'second');
        expect(apiCache, isEmpty);
      },
    );
    test('Khôi phục timeout giữ token và không mở luồng API', () async {
      tokens.token = fixtureToken;
      final response = Completer<http.Response>();
      session = fixtureSession(
        tokens,
        (_) => response.future,
        timeout: const Duration(milliseconds: 5),
      );
      await session.restoreSession();
      expect(session.status, SessionStatus.checkFailed);
      expect(session.failure!.kind, AuthFailureKind.timeout);
      expect(tokens.token, fixtureToken);
      expect(session.accessToken, isNull);
      response.complete(jsonResponse({'user': userJson()}));
    });
    test('Dispose khi login đang chờ không ghi token hoặc notify', () async {
      final response = Completer<http.Response>();
      await signedOut((_) => response.future);
      final old = session.login(
        email: 'a@example.invalid',
        password: 'password',
      );
      // Dùng controller riêng để tearDown không dispose lặp.
      final disposable = session;
      disposable.dispose();
      session = fixtureSession(MemoryTokenStore(), (_) => jsonResponse({}));
      response.complete(
        jsonResponse({'token': fixtureToken, 'user': userJson()}),
      );
      expect(await old, isFalse);
      expect(tokens.writes, 0);
    });
  });

  test(
    'Lỗi server 500 vẫn là server dù error có nội dung giống lỗi nghiệp vụ',
    () async {
      final tokens = MemoryTokenStore();
      var body = <String, dynamic>{};
      final session = fixtureSession(tokens, (_) => jsonResponse(body, 500));
      addTearDown(session.dispose);
      await session.restoreSession();
      for (final message in [
        'Invalid credentials',
        'Account not active',
        'Email already exists',
        'User not found',
      ]) {
        body = {'error': message, 'stack': 'PRIVATE'};
        try {
          if (message == 'Email already exists') {
            await session.auth.register(
              fullName: 'Toàn',
              email: 'toan@example.invalid',
              phone: '0901234567',
              password: 'fixture-password',
            );
          } else if (message == 'User not found') {
            await session.auth.getCurrentUser(fixtureToken);
          } else {
            await session.auth.login(
              email: 'toan@example.invalid',
              password: 'fixture-password',
            );
          }
          fail('Phải báo lỗi server');
        } on AuthFailure catch (error) {
          expect(error.kind, AuthFailureKind.server);
          expect(error.statusCode, 500);
          expect(error.backendCode, isNull);
          expect(error.message, isNot(contains('PRIVATE')));
        }
      }
      expect(tokens.writes, 0);
    },
  );
  test('Phòng vệ response /me 200 chứa user locked: không mở phiên', () async {
    final tokens = MemoryTokenStore()..token = fixtureToken;
    final session = fixtureSession(
      tokens,
      (_) => jsonResponse({'user': userJson(status: 'locked')}),
    );
    addTearDown(session.dispose);
    await session.restoreSession();
    expect(session.accessToken, isNull);
    expect(tokens.token, isNull);
  });
}
