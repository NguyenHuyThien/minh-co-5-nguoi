import 'package:dichoho/main_render.dart';
import 'package:dichoho/render_probe.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'auth_test_support.dart';
import 'catalog_test_support.dart';

void main() {
  testWidgets('Chỉ nút bấm gửi một lần, xác minh Bearer và xóa phiên', (
    tester,
  ) async {
    var calls = 0;
    final paths=<String>[];
    final methods=<String>[];
    var redirects=0, wrongHost=0, wrongBearer=0;
    final probe = RenderProbe(
      transport: () => MockClient((r) async {
        calls++;
        paths.add(r.url.path);
        methods.add(r.method);
        if (r.followRedirects) redirects++;
        if (r.url.origin!=renderOrigin.origin) wrongHost++;
        final path = r.url.path;
        if (path == '/health') return jsonResponse({});
        if (path == '/api/auth/login') {
          return jsonResponse({'user': userJson(), 'token': fixtureToken});
        }
        if(r.headers['Authorization']!='Bearer $fixtureToken') wrongBearer++;
        if (path == '/api/auth/me') return jsonResponse({'user': userJson()});
        if (path == '/api/markets') return catalogResponse([marketJson()]);
        if (path.endsWith('/areas')) return catalogResponse([areaJson()]);
        if (path == '/api/stalls') return catalogResponse([stallJson()]);
        if (path == '/api/products') {
          return productPageResponse([productJson()]);
        }
        if (path == '/api/products/$productOne') {
          return catalogResponse(productJson());
        }
        throw StateError('route');
      }),
    );
    List<int>? report;
    await tester.pumpWidget(
      MaterialApp(
        home: RenderForm(
          probe: probe,
          report: (v) async {
            report = v;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(calls, 1);
    await tester.enterText(
      find.byType(TextField).first,
      'fixture@example.invalid',
    );
    await tester.enterText(find.byType(TextField).last, 'fixture-password');
    await tester.pump();
    expect(calls, 1);
    final button = tester
        .widget<FilledButton>(find.byType(FilledButton))
        .onPressed!;
    button();
    button();
    await tester.pumpAndSettle();
    expect([redirects,wrongHost,wrongBearer],[0,0,0]);
    expect(methods, ['GET','POST',...List.filled(8,'GET')]);
    expect(paths.take(3), ['/health','/api/auth/login','/api/auth/me']);
    expect(report, [10, 0, 1, 1, 8, 1, 1, 1, 1, 1, 1, 1, 1, 1]);
    expect(find.byType(TextField), findsNothing);
    expect(find.textContaining('fixture'), findsNothing);
    expect(find.textContaining(fixtureToken), findsNothing);
  });
  for (final status in [302, 401, 500]) {
    test('HTTP $status dừng và đóng phiên', () async {
      var sent = 0;
      final probe = RenderProbe(
        transport: () => MockClient((r) async {
          sent++;
          expect(r.followRedirects, isFalse);
          return jsonResponse({'error': 'fixture'}, status);
        }),
      );
      await probe.run('fixture@example.invalid', 'fixture-password');
      await probe.run('fixture@example.invalid', 'fixture-password');
      expect(sent, 1);
      expect(probe.counts.httpCodes, {status: 1});
      expect(probe.counts.cleared, 1);
      expect(probe.counts.completed, 0);
    });
  }
}
