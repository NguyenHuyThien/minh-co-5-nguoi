import 'package:dichoho/main_render_ui.dart';
import 'package:dichoho/services/render_ui_client.dart';
import 'package:dichoho/screens/api_session_page.dart';
import 'package:dichoho/screens/catalog_product_detail_page.dart';
import 'package:dichoho/state/session_scope.dart';
import 'package:dichoho/widgets/catalog_product_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_test_support.dart';
import 'catalog_test_support.dart';
import 'session_catalog_test_support.dart';

const _email = ValueKey('login_email');
const _password = ValueKey('login_password');
const _submit = ValueKey('login_submit');
const _lastProduct = '40000000-0000-4000-8000-000000000021';

Future<void> _fill(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(_email));
  await tester.enterText(find.byKey(_email), userJson()['email'] as String);
  await tester.ensureVisible(find.byKey(_password));
  await tester.enterText(find.byKey(_password), 'test-only-value');
  await tester.pumpAndSettle();
}

Future<void> _open(
  WidgetTester tester,
  http.Response Function(http.Request) respond,
) async {
  await tester.pumpWidget(
    buildRenderUi(clientFactory: () => MockClient((r) async => respond(r))),
  );
  await tester.pumpAndSettle();
}

http.Response _auth(http.Request request) {
  switch (request.url.path) {
    case '/health':
      return jsonResponse({
        'thanhCong': true,
        'duLieu': {'trangThai': 'OK'},
      });
    case '/api/auth/login':
      return jsonResponse({'token': fixtureToken, 'user': userJson()});
    case '/api/auth/me':
      return jsonResponse({'user': userJson()});
    default:
      return defaultCatalog(request);
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'Chặn host, phương thức và đường dẫn ngoài phạm vi trước khi gửi',
    () async {
      var sent = 0;
      final tokens = RenderRamTokenStore();
      final client = RenderUiHttpClient(
        inner: MockClient((r) async {
          sent++;
          return jsonResponse({});
        }),
        tokens: tokens,
      );
      addTearDown(client.close);
      for (final url in [
        Uri.parse('https://example.invalid/health'),
        renderUiOrigin.replace(scheme: 'http', path: '/health'),
        renderUiOrigin.replace(port: 444, path: '/health'),
        renderUiOrigin.resolve('/health?extra=1'),
        renderUiOrigin.resolve('/api/auth/me'),
        renderUiOrigin.resolve('/api/markets?status=active'),
        renderUiOrigin.resolve('/api/orders'),
      ]) {
        await expectLater(client.get(url), throwsStateError);
      }
      for (final path in [
        '/api/auth/register?extra=1',
        '/api/orders',
        '/api/auth/logout',
        '/api/auth/login?retry=1',
      ]) {
        await expectLater(
          client.post(renderUiOrigin.resolve(path)),
          throwsStateError,
        );
      }
      await expectLater(
        client.delete(renderUiOrigin.resolve('/api/products/$productOne')),
        throwsStateError,
      );
      expect(sent, 0);
    },
  );

  testWidgets(
    'Health lỗi khóa gửi, chỉ kiểm tra lại khi bấm, không gửi khi gõ Done',
    (tester) async {
      final calls = <String>[];
      await _open(tester, (r) {
        calls.add(r.url.path);
        if (calls.length == 1) return jsonResponse({}, 503);
        return _auth(r);
      });
      expect(
        tester.widget<FilledButton>(find.byKey(_submit)).onPressed,
        isNull,
      );
      await tapKey(tester, 'render_health_retry');
      await _fill(tester);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(calls, ['/health', '/health']);
      expect(
        tester.widget<FilledButton>(find.byKey(_submit)).onPressed,
        isNotNull,
      );
    },
  );

  testWidgets(
    'Render: chỉ nút gửi login, kiểm tra me rồi duyệt, thoát và mở lại',
    (tester) async {
      final calls = <String>[];
      final pages = <String?>[];
      var safe = true;
      http.Response handler(http.Request request) {
        final url = request.url;
        final public = url.path == '/health' || url.path == '/api/auth/login';
        safe &=
            url.origin == 'https://minh-co-5-nguoi.onrender.com' &&
            !request.followRedirects &&
            request.headers['Authorization'] ==
                (public ? null : 'Bearer $fixtureToken') &&
            request.method == (url.path == '/api/auth/login' ? 'POST' : 'GET');
        calls.add(url.path);
        if (url.path == '/api/products') {
          pages.add(url.queryParameters['page']);
          if (url.queryParameters['page'] == '2') {
            return productPageResponse(
              [productJson(id: _lastProduct)],
              page: 2,
              total: 21,
            );
          }
          if (url.queryParameters['search'] == null) {
            return productPageResponse([
              for (var i = 1; i <= 20; i++)
                productJson(
                  id: '40000000-0000-4000-8000-${i.toString().padLeft(12, '0')}',
                ),
            ], total: 21);
          }
        }
        if (url.path == '/api/products/$productOne') {
          return catalogResponse({
            ...productJson(),
            'image_url': 'https://example.invalid/p.png',
          });
        }
        return _auth(request);
      }

      await _open(tester, handler);
      expect(find.byKey(const ValueKey('open_register')), findsOneWidget);
      for (final key in [
        'open_full_demo',
        'open_market_demo',
        'open_orders_demo',
      ]) {
        expect(find.byKey(ValueKey(key)), findsNothing);
      }
      await _fill(tester);
      expect(calls, ['/health']);
      await tapKey(tester, 'login_submit');
      expect(calls, ['/health', '/api/auth/login', '/api/auth/me']);
      expect(find.byType(ApiSessionPage), findsOneWidget);
      final session = tester
          .widget<ApiSessionPage>(find.byType(ApiSessionPage))
          .session;
      await tapKey(tester, 'api_choose_market');
      await tapKey(tester, 'market_$marketOne');
      // Trang chủ tự nạp trang 1 ngay sau khi chọn chợ.
      expect(pages, ['1']);
      pages.clear();
      await tapKey(tester, 'render_tab_categories');
      await tapKey(tester, 'area_$areaOne');
      await tapKey(tester, 'stall_$stallOne');
      final list = find.byKey(const ValueKey('product_list'));
      final scrollable = find
          .descendant(of: list, matching: find.byType(Scrollable))
          .first;
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('load_more_products')),
        450,
        scrollable: scrollable,
        maxScrolls: 40,
      );
      await tapKey(tester, 'load_more_products');
      expect(pages, ['1', '2']);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('product_$productOne')),
        -450,
        scrollable: scrollable,
        maxScrolls: 40,
      );
      await tester.enterText(
        find.byKey(const ValueKey('product_search')),
        'Cải',
      );
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(pages, ['1', '2', '1']);
      await tester
          .widget<RefreshIndicator>(find.byType(RefreshIndicator))
          .onRefresh();
      await tester.pumpAndSettle();
      expect(pages, ['1', '2', '1', '1']);
      await tapKey(tester, 'product_$productOne');
      expect(find.byType(CatalogProductDetailPage), findsOneWidget);
      // C.2 #8: Chi tiết Render hiển thị CatalogProductImage tải công khai ngoài RenderUiHttpClient.
      expect(find.byType(CatalogProductImage), findsOneWidget);
      for (final key in [
        'product_$productOne',
        'stall_$stallOne',
        'area_$areaOne',
        'api_selected_market',
      ]) {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byKey(ValueKey(key)), findsOneWidget);
      }
      expect(session.accessToken != null, isTrue);
      await tapKey(tester, 'render_tab_profile');
      await tapKey(tester, 'session_logout');
      await tapKey(tester, 'confirm_session_logout');
      expect(session.accessToken == null, isTrue);
      expect(await session.tokens.read() == null, isTrue);
      expect(session.user == null, isTrue);
      expect(find.byKey(_submit), findsOneWidget);
      expect(calls.where((p) => p == '/api/auth/login'), hasLength(1));
      expect(safe, isTrue);
      calls.clear();
      await tester.pumpWidget(const SizedBox());
      await _open(tester, handler);
      expect(calls, ['/health']);
      expect(find.byKey(_email), findsOneWidget);
      expect(find.byType(ApiSessionPage), findsNothing);
    },
  );

  for (final bad in {
    'sai mã': userJson(id: 'different'),
    'sai vai trò': userJson(role: 'admin'),
    'bị khóa': userJson(status: 'locked'),
    'thiếu trạng thái': userJson(status: null),
    'sai email': {...userJson(), 'email': 'other@example.invalid'},
  }.entries) {
    testWidgets('Render từ chối me khi ${bad.key}', (tester) async {
      final calls = <String>[];
      await _open(tester, (r) {
        calls.add(r.url.path);
        if (r.url.path == '/api/auth/me') {
          return jsonResponse({'user': bad.value});
        }
        return _auth(r);
      });
      await _fill(tester);
      await tapKey(tester, 'login_submit');
      expect(calls, ['/health', '/api/auth/login', '/api/auth/me']);
      expect(find.byType(ApiSessionPage), findsNothing);
      expect(find.byKey(_submit), findsOneWidget);
      final session = tester
          .widget<SessionScope>(find.byType(SessionScope))
          .notifier!;
      expect(await session.tokens.read() == null, isTrue);
    });
  }

  testWidgets('Render khóa gửi trùng và xóa phiên nếu GET danh mục trả 401', (
    tester,
  ) async {
    final calls = <String>[];
    await _open(tester, (r) {
      calls.add(r.url.path);
      if (r.url.path == '/api/markets') return jsonResponse({}, 401);
      return _auth(r);
    });
    await _fill(tester);
    final button = tester.widget<FilledButton>(find.byKey(_submit)).onPressed!;
    button();
    button();
    await tester.pumpAndSettle();
    expect(calls, ['/health', '/api/auth/login', '/api/auth/me']);
    final session = tester
        .widget<ApiSessionPage>(find.byType(ApiSessionPage))
        .session;
    await tapKey(tester, 'api_choose_market');
    expect(calls.last, '/api/markets');
    expect(find.byType(ApiSessionPage), findsNothing);
    expect(find.byKey(_email), findsOneWidget);
    expect(session.user == null && session.accessToken == null, isTrue);
    expect(await session.tokens.read() == null, isTrue);
  });

  testWidgets(
    'Render lưu token bằng SharedPreferences qua khởi động lại và xóa sau đăng xuất',
    (tester) async {
      await _open(tester, _auth);
      await _fill(tester);
      await tapKey(tester, 'login_submit');
      final session = tester
          .widget<ApiSessionPage>(find.byType(ApiSessionPage))
          .session;
      expect(await session.tokens.read(), fixtureToken);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      // C.2 #1: hủy cây ứng dụng (khởi động lại) vẫn giữ token trong SharedPreferences và xác minh lại /me.
      final restartCalls = <String>[];
      await _open(tester, (r) {
        restartCalls.add(r.url.path);
        return _auth(r);
      });
      expect(restartCalls, contains('/api/auth/me'));
      expect(find.byType(ApiSessionPage), findsOneWidget);
      await tapKey(tester, 'render_tab_profile');
      await tapKey(tester, 'session_logout');
      await tapKey(tester, 'confirm_session_logout');
      expect(find.byKey(_submit), findsOneWidget);
      // Sau đăng xuất, khởi động lại bắt đầu với form trống và không gọi /me.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      final afterLogoutCalls = <String>[];
      await _open(tester, (r) {
        afterLogoutCalls.add(r.url.path);
        return _auth(r);
      });
      expect(afterLogoutCalls, ['/health']);
      expect(find.byKey(_submit), findsOneWidget);
      for (final key in [_email, _password]) {
        expect(
          tester
              .widget<TextFormField>(find.byKey(key))
              .controller!
              .text
              .isEmpty,
          isTrue,
        );
      }
    },
  );

  testWidgets('Render không tự thử lại hoặc theo redirect sau login', (
    tester,
  ) async {
    final calls = <String>[];
    await _open(tester, (r) {
      calls.add(r.url.path);
      if (r.method == 'POST') {
        return http.Response(
          '',
          307,
          headers: {'location': 'https://example.invalid/'},
        );
      }
      return _auth(r);
    });
    await _fill(tester);
    await tapKey(tester, 'login_submit');
    expect(calls, ['/health', '/api/auth/login']);
    expect(find.byKey(_submit), findsOneWidget);
    expect(find.byType(ApiSessionPage), findsNothing);
  });
}
