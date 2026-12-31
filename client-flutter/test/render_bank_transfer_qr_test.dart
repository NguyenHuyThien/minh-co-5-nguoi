import 'dart:async';
import 'dart:convert';

import 'package:dichoho/main_render_ui.dart';
import 'package:dichoho/screens/cart_page.dart';
import 'package:dichoho/screens/customer_order_detail_page.dart';
import 'package:dichoho/screens/customer_order_list_page.dart';
import 'package:dichoho/screens/render_order_confirm_page.dart';
import 'package:dichoho/screens/shopper_order_detail_page.dart';
import 'package:dichoho/services/render_ui_client.dart';
import 'package:dichoho/services/token_store.dart';
import 'package:dichoho/widgets/viet_qr_code_box.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_test_support.dart';
import 'catalog_test_support.dart';
import 'order_read_test_support.dart';
import 'session_catalog_test_support.dart';

const _qrOrderId = orderTwo;
const _shopperId = 'e0000000-0000-4000-8000-000000000001';
const _paymentRef = 'DCH998877665544';
const _validVietQrPayload =
    '00020101021238560010A0000007270126000697043601120001234567890208QRIBFTTA53037045405620005802VN62190815DCH99887766554463046193';

Map<String, dynamic> _fakeBankTransferInfo({
  String amount = '62000.00',
  int amountVnd = 62000,
  String ref = _paymentRef,
  String? qrPayload = _validVietQrPayload,
}) => {
  'bank_bin': '970436',
  'bank_code': 'TESTBANK',
  'bank_name': 'Ngân hàng Thử nghiệm',
  'account_no': '000123456789',
  'account_name': 'BQL CHO THU NGHIEM',
  'amount': amount,
  'amount_vnd': amountVnd,
  'transfer_content': ref,
  'qr_payload': qrPayload,
};

Map<String, dynamic> _qrOrderSummaryJson({
  required String paymentStatus,
  String status = 'pending',
  String paymentMethod = 'bank_transfer',
  String? paymentReference = _paymentRef,
  String subtotal = '47000.00',
  String deliveryFee = '15000.00',
  String totalAmount = '62000.00',
  String? paymentConfirmedAt,
  String? paymentConfirmationNote,
  bool includeItemCount = true,
}) => {
  ...orderSummaryJson(
    id: _qrOrderId,
    marketId: marketOne,
    customerId: 'user-1',
    marketName: 'Chợ Bến Thành',
    deliveryAddress: '42 Lê Lợi, Quận 1',
    subtotal: subtotal,
    deliveryFee: deliveryFee,
    totalAmount: totalAmount,
    status: status,
    paymentStatus: paymentStatus,
    includeItemCount: includeItemCount,
  ),
  'payment_method': paymentMethod,
  'payment_reference': paymentReference,
  'payment_confirmed_at': paymentConfirmedAt,
  'payment_confirmation_note': paymentConfirmationNote,
};

Map<String, dynamic> _qrOrderDetailJson({
  required String paymentStatus,
  String status = 'pending',
  String paymentMethod = 'bank_transfer',
  String? paymentReference = _paymentRef,
  bool includeBankTransferInfo = true,
  String? qrPayload = _validVietQrPayload,
  String? paymentConfirmedAt,
  String? paymentConfirmationNote,
}) => {
  'data': {
    ..._qrOrderSummaryJson(
      paymentStatus: paymentStatus,
      status: status,
      paymentMethod: paymentMethod,
      paymentReference: paymentReference,
      paymentConfirmedAt: paymentConfirmedAt,
      paymentConfirmationNote: paymentConfirmationNote,
      includeItemCount: false,
    ),
    if (includeBankTransferInfo && paymentMethod == 'bank_transfer')
      'bank_transfer_info': _fakeBankTransferInfo(qrPayload: qrPayload)
    else
      'bank_transfer_info': null,
    'items': [
      {
        ...orderItemJson(
          orderId: _qrOrderId,
          marketId: marketOne,
          productName: 'Cải ngọt hữu cơ',
          unitPrice: '23500.00',
          quantity: 2,
          lineTotal: '47000.00',
        ),
        'stall_name': 'Sạp Rau A01',
      },
    ],
    'status_history': [
      orderHistoryJson(
        orderId: _qrOrderId,
        oldStatus: null,
        newStatus: status,
        note: 'Đơn hàng được tạo',
      ),
    ],
  },
};

http.Response _baseCatalog(http.Request request) {
  final path = request.url.path;
  if (path == '/health') {
    return jsonResponse({
      'thanhCong': true,
      'duLieu': {'trangThai': 'OK'},
    });
  }
  if (path == '/api/auth/login') {
    return jsonResponse({'token': fixtureToken, 'user': userJson()});
  }
  if (path == '/api/auth/me') {
    return jsonResponse({'user': userJson()});
  }
  if (path == '/api/markets') {
    return catalogResponse([
      {...marketJson(id: marketOne), 'name': 'Chợ Bến Thành'},
    ]);
  }
  if (path == '/api/markets/$marketOne/areas') {
    return catalogResponse([areaJson(id: areaOne, marketId: marketOne)]);
  }
  if (path == '/api/stalls') {
    return catalogResponse([
      {
        ...stallJson(id: stallOne, marketId: marketOne, areaId: areaOne),
        'name': 'Sạp Rau A01',
      },
    ]);
  }
  if (path == '/api/products') {
    return productPageResponse([
      {
        ...productJson(
          id: productOne,
          marketId: marketOne,
          stallId: stallOne,
          name: 'Cải ngọt hữu cơ',
          price: '22000.00',
          stock: 10,
        ),
        'stall_name': 'Sạp Rau A01',
      },
    ]);
  }
  if (path == '/api/products/$productOne') {
    return catalogResponse({
      ...productJson(
        id: productOne,
        marketId: marketOne,
        stallId: stallOne,
        name: 'Cải ngọt hữu cơ',
        price: '22000.00',
        stock: 10,
      ),
      'stall_name': 'Sạp Rau A01',
    });
  }
  if (path == '/api/orders/mine') {
    return orderPageResponse(const []);
  }
  return jsonResponse({'error': 'Unexpected ${request.method} $path'}, 500);
}

Future<void> _openConfirm(
  WidgetTester tester,
  FutureOr<http.Response> Function(http.Request) handler,
) async {
  SharedPreferences.setMockInitialValues({});
  await tester.pumpWidget(
    buildRenderUi(
      clientFactory: () => MockClient((r) async => handler(r)),
      tokenStore: RenderRamTokenStore(),
      allowOrderCreation: true,
      now: () => DateTime.utc(2026, 12, 26, 0, 0),
    ),
  );
  await tester.pumpAndSettle();

  await tester.enterText(
    find.byKey(const ValueKey('login_email')),
    'khach@example.com',
  );
  await tester.enterText(
    find.byKey(const ValueKey('login_password')),
    'test-only-value',
  );
  await tester.pumpAndSettle();
  await tapKey(tester, 'login_submit');

  await tapKey(tester, 'api_choose_market');
  await tapKey(tester, 'market_$marketOne');
  await tapKey(tester, 'render_tab_categories');
  await tapKey(tester, 'area_$areaOne');
  await tapKey(tester, 'stall_$stallOne');
  final prodList = find.byKey(const ValueKey('product_list'));
  await tester.scrollUntilVisible(
    find.byKey(const ValueKey('product_$productOne')),
    200,
    scrollable: find
        .descendant(of: prodList, matching: find.byType(Scrollable))
        .first,
  );
  await tapKey(tester, 'product_$productOne');
  await tester.scrollUntilVisible(
    find.byKey(const ValueKey('add_to_cart')),
    180,
    scrollable: find.byType(Scrollable).first,
  );
  await tapKey(tester, 'add_to_cart');
  await tapKey(tester, 'open_cart');
  expect(find.byType(CartPage), findsOneWidget);
  await tapKey(tester, 'open_api_order_confirm');
  expect(find.byType(RenderOrderConfirmPage), findsOneWidget);
}

Future<void> _openCustomerOrderDetailDirect(
  WidgetTester tester,
  FutureOr<http.Response> Function(http.Request) handler,
) async {
  SharedPreferences.setMockInitialValues({
    SharedPreferencesTokenStore.key: fixtureToken,
  });
  await tester.pumpWidget(
    buildRenderUi(
      clientFactory: () => MockClient((r) async => handler(r)),
      tokenStore: RenderSessionTokenStore(),
      allowOrderCreation: true,
      now: () => DateTime.utc(2026, 12, 26, 0, 0),
    ),
  );
  await tester.pumpAndSettle();
  await tapKey(tester, 'render_tab_orders');
  await tapKey(tester, 'customer_order_$_qrOrderId');
  expect(find.byType(CustomerOrderDetailPage), findsOneWidget);
}

void main() {
  test(
    'buildVietQrMatrix tạo ma trận QR hợp lệ cho payload VietQR và trả null an toàn khi rỗng/quá dài',
    () {
      final matrix = buildVietQrMatrix(_validVietQrPayload);
      expect(matrix, isNotNull);
      expect(matrix!.moduleCount, greaterThanOrEqualTo(21));
      // Ba góc định vị QR (trên-trái, trên-phải, dưới-trái) phải là module tối.
      expect(matrix.isDark(0, 0), isTrue);
      expect(matrix.isDark(0, matrix.moduleCount - 1), isTrue);
      expect(matrix.isDark(matrix.moduleCount - 1, 0), isTrue);

      // Các trường hợp thiếu hoặc vượt dung lượng QR không ném lỗi.
      expect(buildVietQrMatrix(null), isNull);
      expect(buildVietQrMatrix(''), isNull);
      expect(buildVietQrMatrix('   '), isNull);
      expect(buildVietQrMatrix('A' * 4000), isNull);
    },
  );

  testWidgets(
    'VietQrCodeBox vẽ mã VietQR cục bộ không tràn màn hình nhỏ 320x568 145% và chuyển dự phòng khi lỗi payload',
    (tester) async {
      setSmallScreen(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 568),
              textScaler: TextScaler.linear(1.45),
            ),
            child: const Scaffold(
              body: SingleChildScrollView(
                padding: EdgeInsets.all(16),
                child: Column(
                  children: [
                    VietQrCodeBox(
                      qrPayload: _validVietQrPayload,
                      amountText: '62.000 ₫',
                      reference: _paymentRef,
                      bankLabel: 'Ngân hàng Thử nghiệm (TESTBANK)',
                    ),
                    SizedBox(height: 12),
                    VietQrCodeBox(
                      qrPayload: '',
                      amountText: '62.000 ₫',
                      reference: _paymentRef,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('bank_transfer_qr_code')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('bank_transfer_qr_canvas')),
        findsOneWidget,
      );
      final paint = tester.widget<CustomPaint>(
        find.byKey(const ValueKey('bank_transfer_qr_canvas')),
      );
      expect(paint.painter, isA<VietQrPainter>());
      final painter = paint.painter! as VietQrPainter;
      expect(painter.quietZoneModules, 4);
      expect(painter.qrImage.moduleCount, greaterThanOrEqualTo(21));

      expect(
        find.byKey(const ValueKey('bank_transfer_qr_unavailable')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Khách chọn chuyển khoản QR -> vẽ VietQR tại chỗ từ payload backend, sao chép thông tin -> làm mới sau BQL xác nhận paid',
    (tester) async {
      setSmallScreen(tester);
      final copiedTexts = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'Clipboard.setData') {
              final args = call.arguments as Map<dynamic, dynamic>;
              copiedTexts.add(args['text'] as String);
            }
            return null;
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      var isPaid = false;
      Map<String, dynamic>? sentBody;

      await _openConfirm(tester, (r) {
        if (r.method == 'POST' && r.url.path == '/api/orders') {
          sentBody =
              jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
          return jsonResponse(
            _qrOrderDetailJson(paymentStatus: 'pending'),
            201,
          );
        }
        if (r.method == 'GET' && r.url.path == '/api/orders/mine') {
          return orderPageResponse([
            _qrOrderSummaryJson(
              paymentStatus: isPaid ? 'paid' : 'pending',
              paymentConfirmedAt: isPaid ? '2026-12-26T01:15:00.000Z' : null,
            ),
          ]);
        }
        if (r.method == 'GET' && r.url.path == '/api/orders/mine/$_qrOrderId') {
          return jsonResponse(
            _qrOrderDetailJson(
              paymentStatus: isPaid ? 'paid' : 'pending',
              paymentConfirmedAt: isPaid ? '2026-12-26T01:15:00.000Z' : null,
              paymentConfirmationNote: isPaid ? 'Đã khớp sao kê' : null,
            ),
          );
        }
        return _baseCatalog(r);
      });

      // Chọn địa chỉ + khung giờ + phương thức Chuyển khoản ngân hàng (QR)
      final scroll = find
          .descendant(
            of: find.byKey(const ValueKey('render_order_confirm_scroll')),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.enterText(
        find.byKey(const ValueKey('order_delivery_address')),
        '42 Lê Lợi, Quận 1',
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('open_delivery_slot_picker')),
        180,
        scrollable: scroll,
      );
      await tapKey(tester, 'open_delivery_slot_picker');
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('slot_option_2026-12-26T10:00+07:00')),
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await tapKey(tester, 'slot_option_2026-12-26T10:00+07:00');

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('payment_method_bank_transfer')),
        180,
        scrollable: scroll,
      );
      await tapKey(tester, 'payment_method_bank_transfer');
      await tapKey(tester, 'submit_api_order');

      expect(sentBody, isNotNull);
      expect(sentBody!['paymentMethod'], 'bank_transfer');
      expect(find.byType(CustomerOrderListPage), findsOneWidget);
      expect(find.textContaining('Chuyển khoản QR'), findsOneWidget);
      expect(find.textContaining(_paymentRef), findsOneWidget);

      // Mở chi tiết đơn QR đang chờ thanh toán
      await tapKey(tester, 'open_highlighted_order_detail');
      expect(find.byType(CustomerOrderDetailPage), findsOneWidget);

      final detailScroll = find
          .descendant(
            of: find.byKey(const ValueKey('customer_order_detail_list')),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('bank_transfer_qr_code')),
        180,
        scrollable: detailScroll,
      );
      // Xác nhận đã bỏ thông báo chờ duyệt cũ và vẽ đúng VietQR tại chỗ.
      expect(
        find.byKey(const ValueKey('bank_transfer_qr_render_pending_note')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('bank_transfer_qr_canvas')),
        findsOneWidget,
      );
      final qrPaint = tester.widget<CustomPaint>(
        find.byKey(const ValueKey('bank_transfer_qr_canvas')),
      );
      final qrPainter = qrPaint.painter! as VietQrPainter;
      final expectedMatrix = buildVietQrMatrix(_validVietQrPayload)!;
      expect(qrPainter.qrImage.moduleCount, expectedMatrix.moduleCount);
      expect(qrPainter.qrImage.isDark(0, 0), expectedMatrix.isDark(0, 0));

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('copy_bank_account_no')),
        160,
        scrollable: detailScroll,
      );
      expect(
        find.textContaining('Ngân hàng Thử nghiệm (TESTBANK)'),
        findsWidgets,
      );
      expect(find.text('BQL CHO THU NGHIEM'), findsOneWidget);
      expect(find.text('000123456789'), findsOneWidget);
      expect(find.text('62.000 ₫'), findsWidgets);
      expect(find.text(_paymentRef), findsOneWidget);

      // Sao chép STK, số tiền, mã đối soát và toàn bộ thông tin
      await tapKey(tester, 'copy_bank_account_no');
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('copy_bank_amount')),
        160,
        scrollable: detailScroll,
      );
      await tapKey(tester, 'copy_bank_amount');
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('copy_bank_transfer_content')),
        160,
        scrollable: detailScroll,
      );
      await tapKey(tester, 'copy_bank_transfer_content');
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('copy_bank_transfer_all')),
        160,
        scrollable: detailScroll,
      );
      await tapKey(tester, 'copy_bank_transfer_all');

      expect(copiedTexts, contains('000123456789'));
      expect(copiedTexts, contains('62000'));
      expect(copiedTexts, contains(_paymentRef));
      expect(
        copiedTexts.any(
          (entry) =>
              entry.contains('000123456789') &&
              entry.contains('62000 VND') &&
              entry.contains(_paymentRef),
        ),
        isTrue,
      );

      // BQL xác nhận nhận tiền trên backend -> chờ SnackBar sao chép ẩn rồi bấm Làm mới trạng thái thanh toán
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      isPaid = true;
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('refresh_payment_status_button')),
        160,
        scrollable: detailScroll,
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('refresh_payment_status_button')),
      );
      await tester.pumpAndSettle();
      await tapKey(tester, 'refresh_payment_status_button');
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('customer_order_payment_confirmed_banner')),
        -160,
        scrollable: detailScroll,
      );

      expect(
        find.byKey(const ValueKey('customer_order_payment_confirmed_banner')),
        findsOneWidget,
      );
      expect(
        find.textContaining('BQL đã xác nhận nhận đủ tiền chuyển khoản.'),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('customer_order_paid_cancel_notice')),
        findsOneWidget,
      );
      expect(find.textContaining('liên hệ Ban quản lý chợ'), findsOneWidget);
      expect(find.byKey(const ValueKey('bank_transfer_qr_code')), findsNothing);
      expect(
        find.byKey(const ValueKey('refresh_payment_status_button')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Backend trả 503 BANK_TRANSFER_NOT_CONFIGURED: hiện thông báo rõ ràng, vẫn đổi về Tiền mặt đặt đơn thành công',
    (tester) async {
      setSmallScreen(tester);
      final submittedBodies = <Map<String, dynamic>>[];

      await _openConfirm(tester, (r) {
        if (r.method == 'POST' && r.url.path == '/api/orders') {
          final body =
              jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
          submittedBodies.add(body);
          if (body['paymentMethod'] == 'bank_transfer') {
            // Khớp thực tế backend/src/middleware/error.middleware.js (chỉ trả {error}, không có field code).
            return jsonResponse({
              'error': 'Bank transfer QR payment is currently not configured',
            }, 503);
          }
          return jsonResponse(
            _qrOrderDetailJson(
              paymentStatus: 'pending',
              paymentMethod: 'cash',
              paymentReference: null,
              includeBankTransferInfo: false,
            ),
            201,
          );
        }
        if (r.method == 'GET' && r.url.path == '/api/orders/mine') {
          return orderPageResponse([
            _qrOrderSummaryJson(
              paymentStatus: 'pending',
              paymentMethod: 'cash',
              paymentReference: null,
            ),
          ]);
        }
        if (r.method == 'GET' && r.url.path == '/api/orders/mine/$_qrOrderId') {
          return jsonResponse(
            _qrOrderDetailJson(
              paymentStatus: 'pending',
              paymentMethod: 'cash',
              paymentReference: null,
              includeBankTransferInfo: false,
            ),
          );
        }
        return _baseCatalog(r);
      });

      final scroll = find
          .descendant(
            of: find.byKey(const ValueKey('render_order_confirm_scroll')),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.enterText(
        find.byKey(const ValueKey('order_delivery_address')),
        '42 Lê Lợi',
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('open_delivery_slot_picker')),
        180,
        scrollable: scroll,
      );
      await tapKey(tester, 'open_delivery_slot_picker');
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('slot_option_2026-12-26T10:00+07:00')),
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await tapKey(tester, 'slot_option_2026-12-26T10:00+07:00');
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('payment_method_bank_transfer')),
        180,
        scrollable: scroll,
      );
      await tapKey(tester, 'payment_method_bank_transfer');
      await tapKey(tester, 'submit_api_order');

      expect(find.byType(RenderOrderConfirmPage), findsOneWidget);
      expect(
        find.textContaining(
          'Thanh toán chuyển khoản QR hiện chưa được cấu hình',
        ),
        findsOneWidget,
      );

      // Đổi về Tiền mặt: gửi đơn không kèm paymentMethod và chi tiết đơn không hiện thẻ QR.
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('payment_method_cash')),
        180,
        scrollable: scroll,
      );
      await tapKey(tester, 'payment_method_cash');
      await tapKey(tester, 'submit_api_order');

      expect(submittedBodies, hasLength(2));
      expect(submittedBodies.first['paymentMethod'], 'bank_transfer');
      expect(submittedBodies.last.containsKey('paymentMethod'), isFalse);
      expect(find.byType(CustomerOrderListPage), findsOneWidget);

      await tapKey(tester, 'open_highlighted_order_detail');
      expect(find.byType(CustomerOrderDetailPage), findsOneWidget);
      expect(
        find.byKey(const ValueKey('customer_order_bank_transfer_card')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Backend production trả 503 với code BANK_TRANSFER_NOT_CONFIGURED (ẩn error nội bộ): mở khóa guard, giữ giỏ và đổi sang Tiền mặt thành công',
    (tester) async {
      setSmallScreen(tester);
      final submittedBodies = <Map<String, dynamic>>[];

      await _openConfirm(tester, (r) {
        if (r.method == 'POST' && r.url.path == '/api/orders') {
          final body =
              jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
          submittedBodies.add(body);
          if (body['paymentMethod'] == 'bank_transfer') {
            return jsonResponse({
              'error': 'Internal Server Error',
              'code': 'BANK_TRANSFER_NOT_CONFIGURED',
            }, 503);
          }
          return jsonResponse(
            _qrOrderDetailJson(
              paymentStatus: 'pending',
              paymentMethod: 'cash',
              paymentReference: null,
              includeBankTransferInfo: false,
            ),
            201,
          );
        }
        if (r.method == 'GET' && r.url.path == '/api/orders/mine') {
          return orderPageResponse([
            _qrOrderSummaryJson(
              paymentStatus: 'pending',
              paymentMethod: 'cash',
              paymentReference: null,
            ),
          ]);
        }
        if (r.method == 'GET' && r.url.path == '/api/orders/mine/$_qrOrderId') {
          return jsonResponse(
            _qrOrderDetailJson(
              paymentStatus: 'pending',
              paymentMethod: 'cash',
              paymentReference: null,
              includeBankTransferInfo: false,
            ),
          );
        }
        return _baseCatalog(r);
      });

      final scroll = find
          .descendant(
            of: find.byKey(const ValueKey('render_order_confirm_scroll')),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.enterText(
        find.byKey(const ValueKey('order_delivery_address')),
        '42 Lê Lợi',
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('open_delivery_slot_picker')),
        180,
        scrollable: scroll,
      );
      await tapKey(tester, 'open_delivery_slot_picker');
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('slot_option_2026-12-26T10:00+07:00')),
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await tapKey(tester, 'slot_option_2026-12-26T10:00+07:00');
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('payment_method_bank_transfer')),
        180,
        scrollable: scroll,
      );
      await tapKey(tester, 'payment_method_bank_transfer');
      await tapKey(tester, 'submit_api_order');

      expect(find.byType(RenderOrderConfirmPage), findsOneWidget);
      expect(
        find.byKey(const ValueKey('order_uncertain_banner')),
        findsNothing,
      );
      expect(
        find.textContaining(
          'Thanh toán chuyển khoản QR hiện chưa được cấu hình',
        ),
        findsOneWidget,
      );
      final submitAfter503 = tester.widget<FilledButton>(
        find.byKey(const ValueKey('submit_api_order')),
      );
      expect(submitAfter503.onPressed, isNotNull);

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('payment_method_cash')),
        180,
        scrollable: scroll,
      );
      await tapKey(tester, 'payment_method_cash');
      expect(
        find.byKey(const ValueKey('order_submit_local_error')),
        findsNothing,
      );
      await tapKey(tester, 'submit_api_order');

      expect(submittedBodies, hasLength(2));
      expect(submittedBodies.first['paymentMethod'], 'bank_transfer');
      expect(submittedBodies.last.containsKey('paymentMethod'), isFalse);
      expect(find.byType(CustomerOrderListPage), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    '503 chung JSON (không có code hoặc code hệ thống) trên bank_transfer: giữ khóa chống gửi trùng kể cả khi đổi phương thức',
    (tester) async {
      setSmallScreen(tester);
      var postCount = 0;

      await _openConfirm(tester, (r) {
        if (r.method == 'POST' && r.url.path == '/api/orders') {
          postCount++;
          return jsonResponse({'error': 'Internal Server Error'}, 503);
        }
        return _baseCatalog(r);
      });

      final scroll = find
          .descendant(
            of: find.byKey(const ValueKey('render_order_confirm_scroll')),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.enterText(
        find.byKey(const ValueKey('order_delivery_address')),
        '42 Lê Lợi',
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('open_delivery_slot_picker')),
        180,
        scrollable: scroll,
      );
      await tapKey(tester, 'open_delivery_slot_picker');
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('slot_option_2026-12-26T10:00+07:00')),
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await tapKey(tester, 'slot_option_2026-12-26T10:00+07:00');
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('payment_method_bank_transfer')),
        180,
        scrollable: scroll,
      );
      await tapKey(tester, 'payment_method_bank_transfer');
      await tapKey(tester, 'submit_api_order');

      expect(postCount, 1);
      expect(find.byType(RenderOrderConfirmPage), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('order_uncertain_banner')),
        -180,
        scrollable: scroll,
      );
      expect(
        find.byKey(const ValueKey('order_uncertain_banner')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('order_submit_local_error')),
        findsNothing,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const ValueKey('submit_api_order')),
            )
            .onPressed,
        isNull,
      );

      // Chuyển sang Tiền mặt KHÔNG mở khóa OrderSubmitGuard vì kết quả 503 chung chưa rõ.
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('payment_method_cash')),
        180,
        scrollable: scroll,
      );
      await tapKey(tester, 'payment_method_cash');
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const ValueKey('submit_api_order')),
            )
            .onPressed,
        isNull,
      );
      expect(postCount, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    '503 dạng HTML (proxy/cold-start) trên bank_transfer: giữ khóa chống gửi trùng',
    (tester) async {
      setSmallScreen(tester);
      var postCount = 0;

      await _openConfirm(tester, (r) {
        if (r.method == 'POST' && r.url.path == '/api/orders') {
          postCount++;
          return http.Response(
            '<html><body>503 Service Unavailable</body></html>',
            503,
            headers: {'content-type': 'text/html; charset=utf-8'},
          );
        }
        return _baseCatalog(r);
      });

      final scroll = find
          .descendant(
            of: find.byKey(const ValueKey('render_order_confirm_scroll')),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.enterText(
        find.byKey(const ValueKey('order_delivery_address')),
        '42 Lê Lợi',
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('open_delivery_slot_picker')),
        180,
        scrollable: scroll,
      );
      await tapKey(tester, 'open_delivery_slot_picker');
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('slot_option_2026-12-26T10:00+07:00')),
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await tapKey(tester, 'slot_option_2026-12-26T10:00+07:00');
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('payment_method_bank_transfer')),
        180,
        scrollable: scroll,
      );
      await tapKey(tester, 'payment_method_bank_transfer');
      await tapKey(tester, 'submit_api_order');

      expect(postCount, 1);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('order_uncertain_banner')),
        -180,
        scrollable: scroll,
      );
      expect(
        find.byKey(const ValueKey('order_uncertain_banner')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const ValueKey('submit_api_order')),
            )
            .onPressed,
        isNull,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Đơn Tiền mặt gặp 503 (kể cả mang code BANK_TRANSFER_NOT_CONFIGURED): luôn khóa chống gửi trùng',
    (tester) async {
      setSmallScreen(tester);
      var postCount = 0;

      await _openConfirm(tester, (r) {
        if (r.method == 'POST' && r.url.path == '/api/orders') {
          postCount++;
          return jsonResponse({
            'error': 'Internal Server Error',
            'code': 'BANK_TRANSFER_NOT_CONFIGURED',
          }, 503);
        }
        return _baseCatalog(r);
      });

      final scroll = find
          .descendant(
            of: find.byKey(const ValueKey('render_order_confirm_scroll')),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.enterText(
        find.byKey(const ValueKey('order_delivery_address')),
        '42 Lê Lợi',
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('open_delivery_slot_picker')),
        180,
        scrollable: scroll,
      );
      await tapKey(tester, 'open_delivery_slot_picker');
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('slot_option_2026-12-26T10:00+07:00')),
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await tapKey(tester, 'slot_option_2026-12-26T10:00+07:00');
      await tapKey(tester, 'submit_api_order');

      expect(postCount, 1);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('order_uncertain_banner')),
        -180,
        scrollable: scroll,
      );
      expect(
        find.byKey(const ValueKey('order_uncertain_banner')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('order_submit_local_error')),
        findsNothing,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const ValueKey('submit_api_order')),
            )
            .onPressed,
        isNull,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Đơn QR thiếu bank_transfer_info từ máy chủ: hiện cảnh báo thiếu cấu hình nhưng vẫn giữ số tiền, mã đối soát và sao chép',
    (tester) async {
      setSmallScreen(tester);
      await _openCustomerOrderDetailDirect(tester, (r) {
        if (r.method == 'GET' && r.url.path == '/api/orders/mine') {
          return orderPageResponse([
            _qrOrderSummaryJson(paymentStatus: 'pending'),
          ]);
        }
        if (r.method == 'GET' && r.url.path == '/api/orders/mine/$_qrOrderId') {
          return jsonResponse(
            _qrOrderDetailJson(
              paymentStatus: 'pending',
              includeBankTransferInfo: false,
            ),
          );
        }
        return _baseCatalog(r);
      });

      final detailScroll = find
          .descendant(
            of: find.byKey(const ValueKey('customer_order_detail_list')),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('bank_transfer_missing_info_banner')),
        180,
        scrollable: detailScroll,
      );
      expect(
        find.byKey(const ValueKey('bank_transfer_missing_info_banner')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('bank_transfer_qr_code')), findsNothing);
      expect(
        find.byKey(const ValueKey('copy_bank_transfer_all')),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('copy_bank_amount')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('copy_bank_transfer_content')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('refresh_payment_status_button')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Đơn QR có thông tin tài khoản nhưng thiếu qr_payload: hiện trạng thái dự phòng QR và vẫn cho sao chép đầy đủ',
    (tester) async {
      setSmallScreen(tester);
      await _openCustomerOrderDetailDirect(tester, (r) {
        if (r.method == 'GET' && r.url.path == '/api/orders/mine') {
          return orderPageResponse([
            _qrOrderSummaryJson(paymentStatus: 'pending'),
          ]);
        }
        if (r.method == 'GET' && r.url.path == '/api/orders/mine/$_qrOrderId') {
          return jsonResponse(
            _qrOrderDetailJson(
              paymentStatus: 'pending',
              includeBankTransferInfo: true,
              qrPayload: '',
            ),
          );
        }
        return _baseCatalog(r);
      });

      final detailScroll = find
          .descendant(
            of: find.byKey(const ValueKey('customer_order_detail_list')),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('bank_transfer_qr_unavailable')),
        180,
        scrollable: detailScroll,
      );
      expect(
        find.byKey(const ValueKey('bank_transfer_qr_unavailable')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('bank_transfer_qr_code')), findsNothing);
      expect(find.text('000123456789'), findsOneWidget);
      expect(find.text(_paymentRef), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('copy_bank_transfer_all')),
        160,
        scrollable: detailScroll,
      );
      expect(
        find.byKey(const ValueKey('copy_bank_transfer_all')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Đơn QR đã hủy: ẩn mã VietQR và nút làm mới thanh toán, hiện thông báo không cần chuyển khoản',
    (tester) async {
      setSmallScreen(tester);
      await _openCustomerOrderDetailDirect(tester, (r) {
        if (r.method == 'GET' && r.url.path == '/api/orders/mine') {
          return orderPageResponse([
            _qrOrderSummaryJson(paymentStatus: 'pending', status: 'cancelled'),
          ]);
        }
        if (r.method == 'GET' && r.url.path == '/api/orders/mine/$_qrOrderId') {
          return jsonResponse(
            _qrOrderDetailJson(paymentStatus: 'pending', status: 'cancelled'),
          );
        }
        return _baseCatalog(r);
      });

      final detailScroll = find
          .descendant(
            of: find.byKey(const ValueKey('customer_order_detail_list')),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('customer_order_bank_transfer_card')),
        180,
        scrollable: detailScroll,
      );
      expect(
        find.textContaining(
          'Đơn hàng đã bị hủy nên không cần thực hiện chuyển khoản',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('bank_transfer_qr_code')), findsNothing);
      expect(
        find.byKey(const ValueKey('refresh_payment_status_button')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Shopper xem đơn QR đã thanh toán: hiển thị Cần thu tiền mặt 0 ₫ và nhắc không thu tiền khách',
    (tester) async {
      setSmallScreen(tester);
      SharedPreferences.setMockInitialValues({
        SharedPreferencesTokenStore.key: fixtureToken,
      });
      await tester.pumpWidget(
        buildRenderUi(
          clientFactory: () => MockClient((r) async {
            if (r.url.path == '/api/auth/me') {
              return jsonResponse({
                'user': userJson(id: _shopperId, role: 'shopper'),
              });
            }
            if (r.url.path == '/api/orders/assigned') {
              return orderPageResponse([
                {
                  ..._qrOrderSummaryJson(
                    paymentStatus: 'paid',
                    status: 'ready',
                    paymentConfirmedAt: '2026-12-26T01:15:00.000Z',
                  ),
                  'shopper_id': _shopperId,
                  'customer_name': 'Nguyễn Minh Anh',
                  'customer_phone': '0909123456',
                  'market_address': 'Quận 1',
                },
              ]);
            }
            if (r.url.path == '/api/orders/$_qrOrderId') {
              return jsonResponse({
                'data': {
                  ...(_qrOrderDetailJson(
                        paymentStatus: 'paid',
                        status: 'ready',
                        paymentConfirmedAt: '2026-12-26T01:15:00.000Z',
                      )['data']
                      as Map<String, dynamic>),
                  'shopper_id': _shopperId,
                  'customer_name': 'Nguyễn Minh Anh',
                  'customer_phone': '0909123456',
                  'market_address': 'Quận 1',
                },
              });
            }
            return _baseCatalog(r);
          }),
          tokenStore: RenderSessionTokenStore(),
        ),
      );
      await tester.pumpAndSettle();

      await tapKey(tester, 'shopper_order_$_qrOrderId');
      expect(find.byType(ShopperOrderDetailPage), findsOneWidget);

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('shopper_collect_zero_qr_paid')),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Cần thu tiền mặt khi giao'), findsOneWidget);
      expect(find.text('0 ₫'), findsOneWidget);
      expect(find.text('Chuyển khoản QR'), findsOneWidget);
      expect(
        find.textContaining('Không thu tiền mặt của khách.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
