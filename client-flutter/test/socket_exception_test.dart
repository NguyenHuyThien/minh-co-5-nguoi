import 'dart:async';
import 'dart:io';
import 'package:dichoho/models/auth_failure.dart';
import 'package:dichoho/models/catalog_failure.dart';
import 'package:dichoho/screens/market_selection_page.dart';
import 'package:dichoho/state/session_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'auth_test_support.dart';
import 'catalog_test_support.dart';

// MockClient ném lỗi trực tiếp; không mở socket hoặc gọi API thật.
const _socket = SocketException('fixture-private-host: connection refused');

void main() {
  for (final action in ['login', 'register', 'me']) {
    test(
      'SocketException ở $action được phân loại là lỗi mạng an toàn',
      () async {
        var calls = 0;
        final auth = fixtureAuth((_) {
          calls++;
          throw _socket;
        });
        addTearDown(auth.close);
        final request = switch (action) {
          'login' => auth.login(
            email: 'a@example.invalid',
            password: 'fixture',
          ),
          'register' => auth.register(
            fullName: 'Toàn',
            email: 'a@example.invalid',
            phone: '0901234567',
            password: 'fixture',
          ),
          _ => auth.getCurrentUser(fixtureToken),
        };
        await expectLater(
          request,
          throwsA(
            isA<AuthFailure>()
                .having((e) => e.kind, 'kind', AuthFailureKind.network)
                .having(
                  (e) => e.message,
                  'message',
                  'Không kết nối được hệ thống xác thực. Vui lòng kiểm tra mạng.',
                )
                .having((e) => e.statusCode, 'status', isNull),
          ),
        );
        expect(calls, 1); // Không tự gửi lại thao tác.
      },
    );
  }

  test('Login lỗi socket không mở phiên hoặc ghi token', () async {
    final tokens = MemoryTokenStore();
    final session = fixtureSession(tokens, (_) => throw _socket);
    addTearDown(session.dispose);
    await session.restoreSession();
    expect(
      await session.login(email: 'a@example.invalid', password: 'fixture'),
      isFalse,
    );
    expect(session.status, SessionStatus.signedOut);
    expect(session.failure?.kind, AuthFailureKind.network);
    expect(session.accessToken, isNull);
    expect(tokens.writes, 0);
  });

  test(
    'Socket khi khôi phục phiên giữ token, khóa truy cập và cho thử lại',
    () async {
      var calls = 0;
      final tokens = MemoryTokenStore()..token = fixtureToken;
      final session = fixtureSession(tokens, (_) {
        if (++calls == 1) throw _socket;
        return jsonResponse({'user': userJson()});
      });
      addTearDown(session.dispose);
      await session.restoreSession();
      expect(session.status, SessionStatus.checkFailed);
      expect(session.failure?.kind, AuthFailureKind.network);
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

  test('Danh mục lỗi socket giữ phiên và có thể tải lại thủ công', () async {
    final f = CatalogFixture();
    addTearDown(f.dispose);
    var calls = 0;
    await f.initialize((_) {
      if (++calls == 1) throw _socket;
      return catalogResponse([marketJson()]);
    });
    await expectLater(
      f.services.markets.getMarkets(),
      throwsA(
        isA<CatalogFailure>()
            .having((e) => e.kind, 'kind', CatalogFailureKind.network)
            .having(
              (e) => e.message,
              'message',
              'Không kết nối được danh mục. Vui lòng kiểm tra mạng.',
            ),
      ),
    );
    expect(calls, 1);
    expect(f.session.status, SessionStatus.signedIn);
    expect(f.tokens.token, fixtureToken);
    expect(f.tokens.clears, 0);
    expect(await f.services.markets.getMarkets(), hasLength(1));
    expect(calls, 2);
  });

  test('Socket đến sau logout không phục hồi phiên danh mục cũ', () async {
    final f = CatalogFixture();
    addTearDown(f.dispose);
    final response = Completer<http.Response>();
    await f.initialize((_) => response.future);
    final pending = f.services.markets.getMarkets();
    final checked = expectLater(
      pending,
      throwsA(
        isA<CatalogFailure>().having(
          (e) => e.kind,
          'kind',
          CatalogFailureKind.staleSession,
        ),
      ),
    );
    await f.session.logout();
    response.completeError(_socket);
    await checked;
    expect(f.session.status, SessionStatus.signedOut);
    expect(f.tokens.token, isNull);
  });

  testWidgets('Refresh lỗi socket giữ danh sách và thông báo, kéo lại được', (
    tester,
  ) async {
    final f = CatalogFixture();
    addTearDown(f.dispose);
    var calls = 0;
    final initialized = f.initialize((_) {
      if (++calls == 2) throw _socket;
      return catalogResponse([
        marketJson()..['name'] = calls == 1 ? 'Chợ trước' : 'Chợ sau',
      ]);
    });
    await tester.pump();
    await initialized;
    await tester.pumpWidget(
      MaterialApp(home: MarketSelectionPage(catalog: f.services)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Chợ trước'), findsOneWidget);
    await tester.drag(find.byType(RefreshIndicator), const Offset(0, 400));
    await tester.pumpAndSettle();
    expect(find.text('Chợ trước'), findsOneWidget);
    expect(
      find.text('Không làm mới được danh mục. Dữ liệu cũ được giữ lại.'),
      findsOneWidget,
    );
    expect(calls, 2);
    expect(f.session.status, SessionStatus.signedIn);
    await tester.drag(find.byType(RefreshIndicator), const Offset(0, 400));
    await tester.pumpAndSettle();
    expect(find.text('Chợ sau'), findsOneWidget);
    expect(find.text('Chợ trước'), findsNothing);
    expect(calls, 3);
    expect(tester.takeException(), isNull);
  });
}
