import 'dart:async';
import 'dart:convert';
import 'package:dichoho/screens/api_session_page.dart';
import 'package:dichoho/screens/login_page.dart';
import 'package:dichoho/screens/register_page.dart';
import 'package:dichoho/state/session_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'auth_test_support.dart';
import 'session_catalog_test_support.dart';

Future<void> _enter(WidgetTester tester, String key, String text) async {
  final field = find.byKey(ValueKey(key));
  await tester.ensureVisible(field);
  await tester.pumpAndSettle();
  await tester.enterText(field, text);
  await tester.pumpAndSettle();
}

Future<void> _togglePasswordVisibility(WidgetTester tester, String key) async {
  final toggle = find.descendant(
    of: find.byKey(ValueKey(key)),
    matching: find.byType(IconButton),
  );
  await tester.ensureVisible(toggle);
  await tester.pumpAndSettle();
  await tester.tap(toggle);
  await tester.pumpAndSettle();
}

String _textValue(WidgetTester tester, String key) =>
    tester.widget<TextFormField>(find.byKey(ValueKey(key))).controller!.text;

bool _isObscured(WidgetTester tester, String key) => tester
    .widget<TextField>(
      find.descendant(
        of: find.byKey(ValueKey(key)),
        matching: find.byType(TextField),
      ),
    )
    .obscureText;

Future<void> _fillRegister(
  WidgetTester tester, {
  String name = 'Trịnh Thanh Toàn',
  String email = 'new-user@example.invalid',
  String phone = '0901234567',
  String password = 'Password123',
  String confirm = 'Password123',
}) async {
  for (final entry in {
    'register_name': name,
    'register_email': email,
    'register_phone': phone,
    'register_password': password,
    'register_confirm': confirm,
  }.entries) {
    await _enter(tester, entry.key, entry.value);
  }
}

Future<void> _focusAndExpectVisible(
  WidgetTester tester,
  String key, {
  required double maxBottom,
}) async {
  final field = find.byKey(ValueKey(key));
  final editableFinder = find.descendant(
    of: field,
    matching: find.byType(EditableText),
  );
  final editableState = tester.state<EditableTextState>(editableFinder);
  if (!editableState.widget.focusNode.hasFocus) {
    await tester.showKeyboard(editableFinder);
    await tester.pumpAndSettle();
  }

  final appBar = find.byType(AppBar);
  final minTop = appBar.evaluate().isEmpty
      ? 0.0
      : tester.getBottomLeft(appBar).dy;
  final viewport = find
      .ancestor(of: field, matching: find.byType(Scrollable))
      .first;
  final viewportRect = tester.getRect(viewport);
  final visibleTop = viewportRect.top > minTop ? viewportRect.top : minTop;
  final visibleBottom = viewportRect.bottom < maxBottom
      ? viewportRect.bottom
      : maxBottom;

  expect(editableState.widget.focusNode.hasFocus, isTrue);
  expect(editableState.textEditingValue.selection.isValid, isTrue);

  final editableRect = tester.getRect(editableFinder);
  final visibleEditable = editableRect.intersect(
    Rect.fromLTRB(
      viewportRect.left,
      visibleTop,
      viewportRect.right,
      visibleBottom,
    ),
  );
  expect(visibleEditable.height, greaterThan(0));
  expect(visibleEditable.width, greaterThan(0));
  expect(editableRect.top, greaterThanOrEqualTo(visibleTop));
  expect(editableRect.bottom, lessThanOrEqualTo(visibleBottom));

  final renderEditable = editableState.renderEditable;
  final caret = renderEditable.getLocalRectForCaret(
    editableState.textEditingValue.selection.extent,
  );
  final caretTop = renderEditable.localToGlobal(caret.topLeft).dy;
  final caretBottom = renderEditable.localToGlobal(caret.bottomRight).dy;
  expect(caretTop, greaterThanOrEqualTo(visibleTop));
  expect(caretBottom, lessThanOrEqualTo(visibleBottom));
  expect(caretBottom, greaterThan(caretTop));
}

void main() {
  testWidgets(
    'Đăng nhập nhánh API 320x568: bàn phím giả, xoay ngang thấy ô nhập/con trỏ, 401 giữ form rồi login mở ApiSessionPage',
    (tester) async {
      setSmallScreen(tester);
      var loginCalls = 0;
      final harness = SessionCatalogHarness(
        authHandler: (request) {
          if (request.url.path.endsWith('/login')) {
            loginCalls++;
            if (loginCalls == 1) {
              return jsonResponse({'error': 'Invalid credentials'}, 401);
            }
            return jsonResponse({
              'token': fixtureToken,
              'user': userJson(id: 'customer-a'),
            });
          }
          return jsonResponse({'error': 'Unexpected auth path'}, 404);
        },
        catalogHandler: defaultCatalog,
      );

      await tester.pumpWidget(harness.buildApp());
      await tester.pumpAndSettle();
      expect(find.byType(LoginPage), findsOneWidget);
      expect(harness.catalogTransports, isEmpty);

      await _enter(tester, 'login_email', 'customer-a@example.invalid');
      await _enter(tester, 'login_password', 'wrong-pass');
      await _togglePasswordVisibility(tester, 'login_password');
      expect(_isObscured(tester, 'login_password'), isFalse);

      // Màn dọc 320x568 mở bàn phím giả: AppBar vẫn hiện, ô nhập/con trỏ nằm trên bàn phím.
      tester.view.viewInsets = const FakeViewPadding(bottom: 283);
      await tester.pumpAndSettle();
      expect(find.byType(AppBar), findsOneWidget);
      await _focusAndExpectVisible(tester, 'login_password', maxBottom: 285);
      expect(tester.takeException(), isNull);

      // Xoay ngang 568x320 với bàn phím giả: ẩn AppBar, giữ dữ liệu/hiện mật khẩu, thấy ô nhập/con trỏ.
      tester.view.physicalSize = const Size(568, 320);
      tester.view.viewInsets = const FakeViewPadding(bottom: 214);
      await tester.pumpAndSettle();
      expect(find.byType(AppBar), findsNothing);
      await _focusAndExpectVisible(tester, 'login_password', maxBottom: 106);
      await _focusAndExpectVisible(tester, 'login_email', maxBottom: 106);
      expect(_textValue(tester, 'login_email'), 'customer-a@example.invalid');
      expect(_textValue(tester, 'login_password'), 'wrong-pass');
      expect(_isObscured(tester, 'login_password'), isFalse);
      expect(tester.takeException(), isNull);

      // Đóng bàn phím và xoay dọc lại: khôi phục AppBar, giữ nguyên form.
      tester.view.resetViewInsets();
      FocusManager.instance.primaryFocus?.unfocus();
      tester.view.physicalSize = const Size(320, 568);
      await tester.pumpAndSettle();
      expect(find.byType(AppBar), findsOneWidget);
      expect(_textValue(tester, 'login_email'), 'customer-a@example.invalid');
      expect(_textValue(tester, 'login_password'), 'wrong-pass');
      expect(_isObscured(tester, 'login_password'), isFalse);

      // Submit lần 1 trả 401: giữ form, chưa lưu token/chưa tạo catalog client.
      await tapKey(tester, 'login_submit');
      expect(find.byType(LoginPage), findsOneWidget);
      expect(find.byKey(const ValueKey('auth_error')), findsOneWidget);
      expect(find.text('Email hoặc mật khẩu không đúng.'), findsOneWidget);
      expect(_textValue(tester, 'login_email'), 'customer-a@example.invalid');
      expect(_textValue(tester, 'login_password'), 'wrong-pass');
      expect(harness.tokens.writes, 0);
      expect(harness.catalogTransports, isEmpty);

      // Sửa mật khẩu khi có thông báo lỗi + bàn phím giả rồi đăng nhập thành công.
      tester.view.viewInsets = const FakeViewPadding(bottom: 283);
      await tester.pumpAndSettle();
      await _enter(tester, 'login_password', 'password123');
      await _focusAndExpectVisible(tester, 'login_password', maxBottom: 285);
      tester.view.resetViewInsets();
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();

      await tapKey(tester, 'login_submit');
      expect(find.byType(ApiSessionPage), findsOneWidget);
      expect(harness.tokens.token, fixtureToken);
      expect(harness.catalogTransports, hasLength(1));
      expect(harness.createdRevisions, [harness.session!.sessionRevision]);
      expect(harness.catalogTransports.single.closeCalls, 0);

      await tester.pumpWidget(const SizedBox());
      expect(harness.catalogTransports.single.closeCalls, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Đăng ký nhánh API 320x568: bàn phím giả, xoay ngang giữ 5 trường/hiện mật khẩu, thấy ô nhập/con trỏ, 409 giữ form rồi 201 trả email',
    (tester) async {
      setSmallScreen(tester);
      var registerCalls = 0;
      Map<String, dynamic>? lastPayload;
      final harness = SessionCatalogHarness(
        authHandler: (request) {
          if (request.url.path.endsWith('/register')) {
            registerCalls++;
            lastPayload = jsonDecode(request.body) as Map<String, dynamic>;
            if (registerCalls == 1) {
              return jsonResponse({'error': 'Email already exists'}, 409);
            }
            return jsonResponse({'user': userJson(id: 'fresh-user')}, 201);
          }
          return jsonResponse({'error': 'Unexpected auth path'}, 404);
        },
        catalogHandler: defaultCatalog,
      );

      await tester.pumpWidget(harness.buildApp());
      await tester.pumpAndSettle();

      await _enter(tester, 'login_email', 'old@example.invalid');
      await _enter(tester, 'login_password', 'old-secret');
      await tapKey(tester, 'open_register');
      expect(find.byType(RegisterPage), findsOneWidget);

      await _fillRegister(tester, email: 'dup-user@example.invalid');
      await _togglePasswordVisibility(tester, 'register_password');
      await _togglePasswordVisibility(tester, 'register_confirm');
      expect(_isObscured(tester, 'register_password'), isFalse);
      expect(_isObscured(tester, 'register_confirm'), isFalse);

      // Màn dọc 320x568 mở bàn phím giả: AppBar hiện, trường xác nhận mật khẩu thấy rõ.
      tester.view.viewInsets = const FakeViewPadding(bottom: 283);
      await tester.pumpAndSettle();
      expect(find.byType(AppBar), findsOneWidget);
      await _focusAndExpectVisible(tester, 'register_confirm', maxBottom: 285);
      expect(tester.takeException(), isNull);

      // Xoay ngang 568x320 với bàn phím giả: ẩn AppBar, giữ đủ 5 trường và thấy ô nhập/con trỏ.
      tester.view.physicalSize = const Size(568, 320);
      tester.view.viewInsets = const FakeViewPadding(bottom: 214);
      await tester.pumpAndSettle();
      expect(find.byType(AppBar), findsNothing);
      await _focusAndExpectVisible(tester, 'register_confirm', maxBottom: 106);
      await _focusAndExpectVisible(tester, 'register_password', maxBottom: 106);
      expect(_textValue(tester, 'register_name'), 'Trịnh Thanh Toàn');
      expect(_textValue(tester, 'register_email'), 'dup-user@example.invalid');
      expect(_textValue(tester, 'register_phone'), '0901234567');
      expect(_textValue(tester, 'register_password'), 'Password123');
      expect(_textValue(tester, 'register_confirm'), 'Password123');
      expect(_isObscured(tester, 'register_password'), isFalse);
      expect(_isObscured(tester, 'register_confirm'), isFalse);
      expect(tester.takeException(), isNull);

      // Đóng bàn phím, xoay dọc lại: khôi phục AppBar và gửi đăng ký lần 1 nhận 409.
      tester.view.resetViewInsets();
      FocusManager.instance.primaryFocus?.unfocus();
      tester.view.physicalSize = const Size(320, 568);
      await tester.pumpAndSettle();
      expect(find.byType(AppBar), findsOneWidget);

      await tapKey(tester, 'register_submit');
      expect(find.byType(RegisterPage), findsOneWidget);
      expect(find.byKey(const ValueKey('auth_error')), findsOneWidget);
      expect(
        find.text(
          'Email hoặc số điện thoại đã được sử dụng. Vui lòng kiểm tra lại.',
        ),
        findsOneWidget,
      );
      expect(_textValue(tester, 'register_name'), 'Trịnh Thanh Toàn');
      expect(_textValue(tester, 'register_email'), 'dup-user@example.invalid');
      expect(_textValue(tester, 'register_phone'), '0901234567');
      expect(_textValue(tester, 'register_password'), 'Password123');
      expect(_textValue(tester, 'register_confirm'), 'Password123');
      expect(harness.tokens.writes, 0);
      expect(harness.catalogTransports, isEmpty);

      // Sửa email với bàn phím giả rồi gửi lần 2 nhận 201: trả email về đăng nhập, xóa mật khẩu cũ, không tạo phiên.
      tester.view.viewInsets = const FakeViewPadding(bottom: 283);
      await tester.pumpAndSettle();
      await _enter(tester, 'register_email', 'fresh-user@example.invalid');
      await _focusAndExpectVisible(tester, 'register_email', maxBottom: 285);
      tester.view.resetViewInsets();
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();

      await tapKey(tester, 'register_submit');
      expect(lastPayload?['role'], 'customer');
      expect(lastPayload?['email'], 'fresh-user@example.invalid');
      expect(find.byType(RegisterPage), findsNothing);
      expect(find.byType(LoginPage), findsOneWidget);
      expect(
        find.text('Đăng ký thành công. Vui lòng đăng nhập.'),
        findsOneWidget,
      );
      expect(_textValue(tester, 'login_email'), 'fresh-user@example.invalid');
      expect(_textValue(tester, 'login_password'), isEmpty);
      expect(find.text('Vui lòng nhập mật khẩu'), findsNothing);
      expect(tester.testTextInput.isVisible, isFalse);
      await tapKey(tester, 'login_submit');
      expect(find.text('Vui lòng nhập mật khẩu'), findsOneWidget);
      expect(harness.session!.status, SessionStatus.signedOut);
      expect(harness.tokens.writes, 0);
      expect(harness.catalogTransports, isEmpty);

      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Back hệ thống từ đăng ký nhánh API khi mở bàn phím giả ở màn ngang 568x320 giữ nguyên dữ liệu đăng nhập',
    (tester) async {
      setSmallScreen(tester);
      var authCalls = 0;
      final harness = SessionCatalogHarness(
        authHandler: (_) {
          authCalls++;
          return jsonResponse({'error': 'Unexpected auth call'}, 500);
        },
        catalogHandler: defaultCatalog,
      );

      await tester.pumpWidget(harness.buildApp());
      await tester.pumpAndSettle();

      await _enter(tester, 'login_email', 'keep-me@example.invalid');
      await _enter(tester, 'login_password', 'keep-secret');
      await _togglePasswordVisibility(tester, 'login_password');
      expect(_isObscured(tester, 'login_password'), isFalse);

      await tapKey(tester, 'open_register');
      expect(find.byType(RegisterPage), findsOneWidget);
      await _fillRegister(tester, email: 'draft-discard@example.invalid');

      // Xoay ngang + bàn phím giả (AppBar ẩn), bấm Back hệ thống trực tiếp.
      tester.view.physicalSize = const Size(568, 320);
      tester.view.viewInsets = const FakeViewPadding(bottom: 214);
      await tester.pumpAndSettle();
      expect(find.byType(AppBar), findsNothing);
      await _focusAndExpectVisible(tester, 'register_confirm', maxBottom: 106);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.byType(RegisterPage), findsNothing);
      expect(find.byType(LoginPage), findsOneWidget);
      for (final field in tester.widgetList<EditableText>(
        find.byType(EditableText),
      )) {
        expect(
          field.focusNode.hasFocus,
          isFalse,
          reason: 'Back không được đưa con trỏ vào ô đăng nhập',
        );
      }
      expect(tester.testTextInput.hasAnyClients, isFalse);
      expect(tester.testTextInput.isVisible, isFalse);
      expect(find.byType(AppBar), findsNothing);
      expect(_textValue(tester, 'login_email'), 'keep-me@example.invalid');
      expect(_textValue(tester, 'login_password'), 'keep-secret');
      expect(_isObscured(tester, 'login_password'), isFalse);

      // Đóng bàn phím, xoay dọc lại: AppBar hiện lại và dữ liệu đăng nhập vẫn giữ nguyên.
      tester.view.resetViewInsets();
      FocusManager.instance.primaryFocus?.unfocus();
      tester.view.physicalSize = const Size(320, 568);
      await tester.pumpAndSettle();
      expect(find.byType(AppBar), findsOneWidget);
      expect(_textValue(tester, 'login_email'), 'keep-me@example.invalid');
      expect(_textValue(tester, 'login_password'), 'keep-secret');
      expect(_isObscured(tester, 'login_password'), isFalse);

      // Mở lại đăng ký rồi quay về bằng nút "Đã có tài khoản? Đăng nhập".
      await tapKey(tester, 'open_register');
      await _enter(tester, 'register_name', 'Bản nháp hủy');
      final backButton = find.text('Đã có tài khoản? Đăng nhập');
      await tester.ensureVisible(backButton);
      await tester.pumpAndSettle();
      await tester.tap(backButton);
      await tester.pumpAndSettle();

      expect(find.byType(RegisterPage), findsNothing);
      expect(find.byType(LoginPage), findsOneWidget);
      expect(_textValue(tester, 'login_email'), 'keep-me@example.invalid');
      expect(_textValue(tester, 'login_password'), 'keep-secret');
      expect(_isObscured(tester, 'login_password'), isFalse);
      expect(authCalls, 0);
      expect(harness.tokens.writes, 0);
      expect(harness.catalogTransports, isEmpty);

      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Back hệ thống từ đăng ký nhánh API khi request đang chờ ở màn ngang nhỏ không lỗi và giữ dữ liệu đăng nhập',
    (tester) async {
      setSmallScreen(tester);
      final pending = Completer<http.Response>();
      var registerCalls = 0;
      final harness = SessionCatalogHarness(
        authHandler: (request) {
          if (request.url.path.endsWith('/register')) {
            registerCalls++;
            return pending.future;
          }
          return jsonResponse({'error': 'Unexpected auth path'}, 404);
        },
        catalogHandler: defaultCatalog,
      );

      await tester.pumpWidget(harness.buildApp());
      await tester.pumpAndSettle();

      await _enter(tester, 'login_email', 'stay@example.invalid');
      await _enter(tester, 'login_password', 'stay-pass');
      await tapKey(tester, 'open_register');
      expect(find.byType(RegisterPage), findsOneWidget);

      await _fillRegister(tester, email: 'late-user@example.invalid');
      final submit = find.byKey(const ValueKey('register_submit'));
      await tester.ensureVisible(submit);
      await tester.pumpAndSettle();
      await tester.tap(submit);
      await tester.pump();

      expect(registerCalls, 1);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(tester.widget<FilledButton>(submit).onPressed, isNull);

      // Xoay ngang khi request đang chờ rồi bấm Back hệ thống.
      tester.view.physicalSize = const Size(568, 320);
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pump();
      // Chờ hoạt ảnh đóng route, tránh pumpAndSettle khi vòng tải vẫn chạy.
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();

      expect(find.byType(RegisterPage), findsNothing);
      expect(find.byType(LoginPage), findsOneWidget);

      // Response 201 đến muộn sau khi đã Back không ghi đè form đăng nhập.
      pending.complete(jsonResponse({'user': userJson(id: 'late-user')}, 201));
      await tester.pumpAndSettle();

      expect(_textValue(tester, 'login_email'), 'stay@example.invalid');
      expect(_textValue(tester, 'login_password'), 'stay-pass');
      expect(
        find.text('Đăng ký thành công. Vui lòng đăng nhập.'),
        findsNothing,
      );
      expect(harness.session!.status, SessionStatus.signedOut);
      expect(harness.tokens.writes, 0);
      expect(harness.catalogTransports, isEmpty);

      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Đăng ký nhánh API 320x568 khi có lỗi validator: ô nhập/con trỏ vẫn thấy trên bàn phím giả ở dọc/ngang và không gửi HTTP',
    (tester) async {
      setSmallScreen(tester);
      var authCalls = 0;
      final harness = SessionCatalogHarness(
        authHandler: (_) {
          authCalls++;
          return jsonResponse({'error': 'Unexpected auth call'}, 500);
        },
        catalogHandler: defaultCatalog,
      );

      await tester.pumpWidget(harness.buildApp());
      await tester.pumpAndSettle();

      await tapKey(tester, 'open_register');
      expect(find.byType(RegisterPage), findsOneWidget);

      await _fillRegister(
        tester,
        name: 'A',
        email: 'sai-dinh-dang',
        phone: '09',
        password: '123',
        confirm: '456',
      );
      await tapKey(tester, 'register_submit');
      expect(authCalls, 0);
      expect(
        find.text('Nhập 10 chữ số bắt đầu bằng 0 hoặc dạng +84'),
        findsOneWidget,
      );
      expect(find.text('Mật khẩu xác nhận không khớp'), findsOneWidget);

      // Dọc 320x568 + bàn phím giả khi có lỗi validator nhiều dòng.
      tester.view.viewInsets = const FakeViewPadding(bottom: 283);
      await tester.pumpAndSettle();
      expect(find.byType(AppBar), findsOneWidget);
      await _focusAndExpectVisible(tester, 'register_phone', maxBottom: 285);
      await _focusAndExpectVisible(tester, 'register_confirm', maxBottom: 285);
      expect(tester.takeException(), isNull);

      // Ngang 568x320 + bàn phím giả khi có lỗi validator.
      tester.view.physicalSize = const Size(568, 320);
      tester.view.viewInsets = const FakeViewPadding(bottom: 214);
      await tester.pumpAndSettle();
      expect(find.byType(AppBar), findsNothing);
      await _focusAndExpectVisible(tester, 'register_phone', maxBottom: 106);
      await _focusAndExpectVisible(tester, 'register_confirm', maxBottom: 106);
      expect(_textValue(tester, 'register_phone'), '09');
      expect(_textValue(tester, 'register_confirm'), '456');
      expect(tester.takeException(), isNull);

      // Đóng bàn phím, xoay dọc lại: giữ dữ liệu nhập dở, không gửi request.
      tester.view.resetViewInsets();
      FocusManager.instance.primaryFocus?.unfocus();
      tester.view.physicalSize = const Size(320, 568);
      await tester.pumpAndSettle();
      expect(find.byType(AppBar), findsOneWidget);
      expect(_textValue(tester, 'register_name'), 'A');
      expect(_textValue(tester, 'register_email'), 'sai-dinh-dang');
      expect(_textValue(tester, 'register_phone'), '09');
      expect(authCalls, 0);
      expect(harness.tokens.writes, 0);
      expect(harness.catalogTransports, isEmpty);

      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    },
  );
}
