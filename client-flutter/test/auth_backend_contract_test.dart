import 'dart:convert';
import 'package:dichoho/models/auth_failure.dart';
import 'package:dichoho/services/api_config.dart';
import 'package:dichoho/state/session_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'auth_test_support.dart';

// Response đại diện source backend@255259f (chưa xác nhận SHA deploy); không gọi server hoặc dùng JWT thật.
void main() {
  for (final entry in {
    401: ('Invalid credentials', AuthFailureKind.invalidCredentials),
    403: ('Account not active', AuthFailureKind.forbidden),
  }.entries) {
    test(
      'backend@255259f: login ${entry.key} không có code, không lưu token',
      () async {
        final tokens = MemoryTokenStore();
        final session = fixtureSession(
          tokens,
          (_) => jsonResponse({'error': entry.value.$1}, entry.key),
        );
        addTearDown(session.dispose);
        await session.restoreSession();
        expect(
          await session.login(
            email: 'Toan@example.invalid',
            password: 'fixture-password',
          ),
          isFalse,
        );
        expect(session.failure?.kind, entry.value.$2);
        expect(session.failure?.backendCode, isNull);
        expect(session.status, SessionStatus.signedOut);
        expect(tokens.writes, 0);
        expect(session.accessToken, isNull);
      },
    );
  }

  for (final error in ['Email already exists', 'Phone number already exists']) {
    test(
      'backend@255259f: register 409 ($error) dùng thông báo chung',
      () async {
        final tokens = MemoryTokenStore();
        final session = fixtureSession(
          tokens,
          (_) => jsonResponse({'error': error}, 409),
        );
        addTearDown(session.dispose);
        await session.restoreSession();
        final user = await session.register(
          fullName: 'Toàn',
          email: 'Toan@example.invalid',
          phone: '0901234567',
          password: 'fixture-password',
        );
        expect(user, isNull);
        expect(session.failure?.kind, AuthFailureKind.conflict);
        expect(
          session.failure?.message,
          'Email hoặc số điện thoại đã được sử dụng. Vui lòng kiểm tra lại.',
        );
        expect(session.failure?.backendCode, isNull);
        expect(tokens.writes, 0);
        expect(session.status, SessionStatus.signedOut);
      },
    );
  }

  test(
    '429 không tự gửi lại login; chỉ thao tác mới mới gửi request',
    () async {
      var calls = 0;
      final tokens = MemoryTokenStore();
      final session = fixtureSession(tokens, (_) {
        calls++;
        return jsonResponse({
          'error': 'Too many failed login attempts, please try again later',
        }, 429);
      });
      addTearDown(session.dispose);
      await session.restoreSession();
      expect(
        await session.login(
          email: 'a@example.invalid',
          password: 'fixture-password',
        ),
        isFalse,
      );
      expect(calls, 1);
      expect(session.failure?.kind, AuthFailureKind.rateLimited);
      expect(session.failure?.statusCode, 429);
      expect(tokens.writes, 0);
      expect(
        await session.login(
          email: 'a@example.invalid',
          password: 'fixture-password',
        ),
        isFalse,
      );
      expect(calls, 2);
    },
  );

  test(
    'Email giữ hoa/thường ở cả register/login, chỉ trim; mật khẩu không đổi',
    () async {
      final emails = <String>[];
      final service = fixtureAuth((request) {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        emails.add(body['email'] as String);
        expect(body['password'], ' fixture-password ');
        if (request.url.path.endsWith('/register')) {
          expect(body['role'], 'customer');
          return jsonResponse({
            'user': userJson()..['email'] = body['email'],
          }, 201);
        }
        if (body['email'] != 'Toan@Example.invalid') {
          return jsonResponse({'error': 'Invalid credentials'}, 401);
        }
        return jsonResponse({
          'token': fixtureToken,
          'user': userJson()..['email'] = body['email'],
        });
      });
      addTearDown(service.close);
      await service.register(
        fullName: 'Toàn',
        email: ' Toan@Example.invalid ',
        phone: '0901234567',
        password: ' fixture-password ',
      );
      await service.login(
        email: ' Toan@Example.invalid ',
        password: ' fixture-password ',
      );
      await expectLater(
        service.login(
          email: 'toan@example.invalid',
          password: ' fixture-password ',
        ),
        throwsA(
          isA<AuthFailure>().having(
            (e) => e.kind,
            'kind',
            AuthFailureKind.invalidCredentials,
          ),
        ),
      );
      expect(emails, [
        'Toan@Example.invalid',
        'Toan@Example.invalid',
        'toan@example.invalid',
      ]);
    },
  );

  test(
    'backend@255259f: /me 500 giữ token, khóa truy cập; retry hợp lệ khôi phục phiên',
    () async {
      var calls = 0;
      final tokens = MemoryTokenStore()..token = fixtureToken;
      final session = fixtureSession(
        tokens,
        (_) => ++calls == 1
            ? jsonResponse({'error': 'Internal Server Error'}, 500)
            : jsonResponse({'user': userJson()}),
      );
      addTearDown(session.dispose);
      await session.restoreSession();
      expect(session.failure?.kind, AuthFailureKind.server);
      expect(session.failure?.statusCode, 500);
      expect(session.failure?.backendCode, isNull);
      expect(session.status, SessionStatus.checkFailed);
      expect(session.accessToken, isNull);
      expect(tokens.token, fixtureToken);
      expect(tokens.clears, 0);
      expect(calls, 1);
      await session.restoreSession();
      expect(session.status, SessionStatus.signedIn);
      expect(session.accessToken, fixtureToken);
      expect(calls, 2);
    },
  );

  test(
    'backend@255259f: luồng register → login → /me → logout chỉ xóa local',
    () async {
      final paths = <String>[];
      final tokens = MemoryTokenStore();
      final session = fixtureSession(tokens, (request) {
        paths.add(request.url.path);
        if (request.url.path.endsWith('/me')) {
          expect(request.headers['authorization'], 'Bearer $fixtureToken');
          return jsonResponse({'user': userJson()});
        }
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['email'], 'Toan@Example.invalid');
        expect(body['password'], ' fixture-password ');
        if (request.url.path.endsWith('/register')) {
          expect(body['role'], 'customer');
          expect(body['phone'], '0901234567');
          expect(body.containsKey('confirm_password'), isFalse);
          expect(body.containsKey('confirmPassword'), isFalse);
          return jsonResponse({'user': userJson()}, 201);
        }
        return jsonResponse({'token': fixtureToken, 'user': userJson()});
      });
      addTearDown(session.dispose);
      await session.restoreSession();
      expect(
        await session.register(
          fullName: 'Toàn',
          email: ' Toan@Example.invalid ',
          phone: '0901234567',
          password: ' fixture-password ',
        ),
        isNotNull,
      );
      expect(tokens.writes, 0);
      expect(session.status, SessionStatus.signedOut);
      expect(
        await session.login(
          email: ' Toan@Example.invalid ',
          password: ' fixture-password ',
        ),
        isTrue,
      );
      expect(tokens.writes, 1);
      await session.restoreSession();
      expect(session.status, SessionStatus.signedIn);
      final beforeLogout = paths.length;
      await session.logout();
      expect(tokens.token, isNull);
      expect(session.status, SessionStatus.signedOut);
      expect(paths.length, beforeLogout);
      expect(paths, ['/api/auth/register', '/api/auth/login', '/api/auth/me']);
    },
  );

  test(
    'Cấu hình host gốc tạo đúng /api/auth; timeout Render chỉ là cấu hình thử',
    () {
      final config = ApiConfig(
        baseUri: Uri.parse('https://render.fixture.invalid/'),
        timeout: const Duration(seconds: 90),
      );
      expect(config.endpoint('login').path, '/api/auth/login');
      expect(config.resolvePath('api/products').path, '/api/products');
      expect(config.timeout, const Duration(seconds: 90));
    },
  );
}
