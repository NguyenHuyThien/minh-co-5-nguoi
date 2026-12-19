import 'package:dichoho/screens/product_list_page.dart';
import 'package:dichoho/services/mock_market_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final query in ['Cải', 'không có sản phẩm này']) {
    testWidgets('Màn nhỏ thấy kết quả tìm "$query" khi bàn phím mở', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpWidget(
        MaterialApp(
          home: ProductListPage(market: MockMarketService.sampleMarkets.first),
        ),
      );
      await tester.pumpAndSettle();
      final search = find.byKey(const ValueKey('product_search'));
      await tester.enterText(search, query);
      tester.view.viewInsets = const FakeViewPadding(bottom: 283);
      await tester.pumpAndSettle();
      final result = query == 'Cải'
          ? find.text('Cải xanh')
          : find.text('Không tìm thấy sản phẩm mẫu phù hợp.');
      expect(result, findsOneWidget);
      final bounds = tester.getRect(result);
      expect(bounds.top, greaterThanOrEqualTo(0));
      expect(bounds.bottom, lessThanOrEqualTo(285));
      expect(find.text('Demo · Dữ liệu mẫu'), findsOneWidget);
      expect(tester.widget<TextField>(search).controller!.text, query);
      expect(tester.takeException(), isNull);
      tester.view.resetViewInsets();
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<EditableText>(
              find.descendant(of: search, matching: find.byType(EditableText)),
            )
            .focusNode
            .hasFocus,
        isFalse,
      );
      expect(find.text('Chợ Bình Minh'), findsOneWidget);
      expect(result, findsOneWidget);
    });
  }
}
