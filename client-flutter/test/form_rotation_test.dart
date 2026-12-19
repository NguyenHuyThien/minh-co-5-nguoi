import 'package:dichoho/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _enter(WidgetTester tester, String key, String text) async {
  final field = find.byKey(ValueKey(key));
  await tester.ensureVisible(field);
  await tester.enterText(field, text);
  await tester.pumpAndSettle();
}

void main() {
  for (final register in [false, true]) {
    testWidgets(
      'Ô nhập ${register ? 'đăng ký' : 'đăng nhập'} nhìn thấy khi bàn phím chiếm màn ngang nhỏ',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(320, 568);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetViewInsets);
        await tester.pumpWidget(const MyApp());
        if (register) {
          final open = find.byKey(const ValueKey('open_register'));
          await tester.ensureVisible(open);
          await tester.pumpAndSettle();
          await tester.tap(open);
          await tester.pumpAndSettle();
        }
        final key = register ? 'register_password' : 'login_password';
        await _enter(tester, key, 'fixture-password');
        tester.view.physicalSize = const Size(568, 320);
        tester.view.viewInsets = const FakeViewPadding(bottom: 214);
        await tester.pumpAndSettle();
        expect(find.byType(AppBar), findsNothing);
        final field = find.byKey(ValueKey(key));
        await tester.ensureVisible(field);
        await tester.pumpAndSettle();
        final editable = find.descendant(
          of: field,
          matching: find.byType(EditableText),
        );
        final state = tester.state<EditableTextState>(editable);
        final caret = state.renderEditable.getLocalRectForCaret(
          state.textEditingValue.selection.extent,
        );
        final bottom = state.renderEditable.localToGlobal(caret.bottomRight).dy;
        expect(bottom, lessThanOrEqualTo(106));
        expect(bottom, greaterThan(0));
        expect(tester.takeException(), isNull);
        tester.view.resetViewInsets();
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        expect(find.byType(AppBar), findsOneWidget);
        expect(
          tester.widget<TextFormField>(field).controller!.text,
          'fixture-password',
        );
      },
    );
  }
  for (final register in [false, true]) {
    testWidgets(
      'Xoay dọc/ngang giữ ${register ? 'đăng ký' : 'đăng nhập'} và bàn phím không tràn',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(360, 640);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetViewInsets);
        await tester.pumpWidget(const MyApp());
        if (register) {
          final open = find.byKey(const ValueKey('open_register'));
          await tester.ensureVisible(open);
          await tester.pumpAndSettle();
          await tester.tap(open);
          await tester.pumpAndSettle();
        }
        final fields = register
            ? {
                'register_name': 'Trịnh Thanh Toàn',
                'register_email': 'toan@example.invalid',
                'register_phone': '0901234567',
                'register_password': 'fixture-password',
                'register_confirm': 'fixture-password',
              }
            : {
                'login_email': 'toan@example.invalid',
                'login_password': 'fixture-password',
              };
        for (final entry in fields.entries) {
          await _enter(tester, entry.key, entry.value);
        }
        final passwordKey = register ? 'register_password' : 'login_password';
        final password = find.byKey(ValueKey(passwordKey));
        await tester.ensureVisible(password);
        await tester.pumpAndSettle();
        final toggle = find.descendant(
          of: password,
          matching: find.byType(IconButton),
        );
        await tester.tap(toggle);
        await tester.pumpAndSettle();
        for (final size in [const Size(640, 360), const Size(360, 640)]) {
          // Đổi metrics trên cùng cây Widget, không tạo lại ứng dụng.
          tester.view.physicalSize = size;
          tester.view.viewInsets = const FakeViewPadding(bottom: 120);
          await tester.pumpAndSettle();
          for (final entry in fields.entries) {
            final field = find.byKey(ValueKey(entry.key));
            await tester.ensureVisible(field);
            await tester.pumpAndSettle();
            expect(
              tester.widget<TextFormField>(field).controller!.text,
              entry.value,
            );
          }
          final input = find.descendant(
            of: password,
            matching: find.byType(TextField),
          );
          expect(tester.widget<TextField>(input).obscureText, isFalse);
          expect(tester.takeException(), isNull);
        }
        tester.view.resetViewInsets();
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        final submit = find.byKey(
          ValueKey(register ? 'register_submit' : 'login_submit'),
        );
        await tester.ensureVisible(submit);
        await tester.pumpAndSettle();
        await tester.tap(submit);
        await tester.pumpAndSettle();
        expect(
          find.text(
            register
                ? 'Chức năng đăng ký đang chờ kết nối Backend.'
                : 'Chức năng đăng nhập đang chờ kết nối Backend.',
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
}
