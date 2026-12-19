import 'dart:convert';
import 'package:dichoho/models/auth_failure.dart';
import 'package:dichoho/services/api_config.dart';
import 'package:dichoho/state/session_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'auth_test_support.dart';

// Response đại diện source backend@1871c14, không gọi server hoặc dùng JWT thật.
void main() {
  for (final entry in {
    401: ('Invalid credentials', AuthFailureKind.invalidCredentials),
    403: ('Account not active', AuthFailureKind.forbidden),
  }.entries) {
    test(
      'backend@1871c14: login ${entry.key} không có code, không lưu token',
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
      'backend@1871c14: register 409 ($error) dùng thông báo chung',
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
