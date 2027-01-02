import 'dart:async';
import 'dart:convert';

import 'package:dichoho/main_render_ui.dart';
import 'package:dichoho/models/catalog_failure.dart';
import 'package:dichoho/screens/login_page.dart';
import 'package:dichoho/screens/shopper_order_detail_page.dart';
import 'package:dichoho/screens/shopper_session_page.dart';
import 'package:dichoho/services/api_config.dart';
import 'package:dichoho/services/catalog_http_client.dart';
import 'package:dichoho/services/shopper_order_service.dart';
import 'package:dichoho/services/token_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_test_support.dart';
import 'catalog_test_support.dart';
import 'order_read_test_support.dart';
import 'session_catalog_test_support.dart';

const _shopperId = 'e0000000-0000-4000-8000-000000000001';
const _otherShopperId = 'e0000000-0000-4000-8000-000000000099';
const _orderReady = '60000000-0000-4000-8000-000000000101';
const _orderPreparing = '60000000-0000-4000-8000-000000000102';

Map<String, dynamic> _shopperOrderSummary({
  required String id,
  required String status,
  String paymentStatus = 'pending',
  String shopperId = _shopperId,
  bool manualReviewRequired = false,
  String? manualReviewReason,
}) => {
  ...orderSummaryJson(
    id: id,
    marketId: marketOne,
    customerId: 'customer-1',
    marketName: 'Chợ Bến Thành',
    status: status,
    paymentStatus: paymentStatus,
    subtotal: '82000.00',
    deliveryFee: '15000.00',
    totalAmount: '97000.00',
    itemCount: 1,
  ),
  'shopper_id': shopperId,
  'manual_review_required': manualReviewRequired,
  'manual_review_reason': ?manualReviewReason,
  if (manualReviewRequired) 'manual_review_at': '2027-01-02T03:00:00.000Z',
  'customer_name': 'Nguyễn Minh Anh',
  'customer_phone': '0909123456',
  'market_address': 'Quận 1, TP.HCM',
};

Map<String, dynamic> _shopperOrderDetail({
  required String id,
  required String status,
  required List<Map<String, dynamic>> history,
  String paymentStatus = 'pending',
  String shopperId = _shopperId,
  bool manualReviewRequired = false,
  String? manualReviewReason,
  List<Map<String, dynamic>>? items,
}) => {
  ..._shopperOrderSummary(
    id: id,
    status: status,
    paymentStatus: paymentStatus,
    shopperId: shopperId,
    manualReviewRequired: manualReviewRequired,
    manualReviewReason: manualReviewReason,
  ),
  'items':
      items ??
      [
        {
          ...orderItemJson(
            orderId: id,
            marketId: marketOne,
            productId: productOne,
            stallId: stallOne,
            productName: 'Cà rốt Đà Lạt',
            unitPrice: '41000.00',
            quantity: 2,
            lineTotal: '82000.00',
            note: 'Chọn củ tươi, không dập',
          ),
          'stall_name': 'Sạp Rau A01',
          'stall_code': 'A01',
          'area_name': 'Rau củ',
        },
      ],
  'status_history': history,
};

Future<void> _pumpShopperApp(
  WidgetTester tester,
  FutureOr<http.Response> Function(http.Request) handler,
) async {
  SharedPreferences.setMockInitialValues({
    SharedPreferencesTokenStore.key: fixtureToken,
  });
  await tester.pumpWidget(
    buildRenderUi(clientFactory: () => MockClient((r) async => handler(r))),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'Shopper xem đơn được gán, chi tiết và cập nhật tuần tự Đang đi chợ -> Đang giao -> Đã giao',
    (tester) async {
      var currentStatus = 'ready';
      var currentPayment = 'pending';
      final history = <Map<String, dynamic>>[
        orderHistoryJson(
          id: 'h-1',
          orderId: _orderReady,
          oldStatus: 'preparing',
          newStatus: 'ready',
          note: 'Đã chuẩn bị xong',
          createdAt: '2026-12-30T02:00:00.000Z',
        ),
      ];
      final patchPayloads = <Map<String, dynamic>>[];
      var assignedCalls = 0;

      await _pumpShopperApp(tester, (request) {
        final path = request.url.path;
        if (path == '/health') {
          return jsonResponse({
            'thanhCong': true,
            'duLieu': {'trangThai': 'OK'},
          });
        }
        if (path == '/api/auth/me') {
          return jsonResponse({
            'user': {
              ...userJson(id: _shopperId, role: 'shopper'),
              'full_name': 'Trần Đi Chợ',
              'email': 'shopper@example.invalid',
            },
          });
        }
        if (path == '/api/orders/assigned') {
          assignedCalls++;
          final statusFilter = request.url.queryParameters['status'];
          final all = [
            _shopperOrderSummary(
              id: _orderReady,
              status: currentStatus,
              paymentStatus: currentPayment,
            ),
            _shopperOrderSummary(id: _orderPreparing, status: 'preparing'),
          ];
          final filtered = statusFilter == null
              ? all
              : all.where((o) => o['status'] == statusFilter).toList();
          return jsonResponse({
            'data': filtered,
            'pagination': {
              'page': 1,
              'limit': 20,
              'total': filtered.length,
              'totalPages': filtered.isEmpty ? 0 : 1,
            },
          });
        }
        if (path == '/api/orders/$_orderReady' && request.method == 'GET') {
          return jsonResponse({
            'data': _shopperOrderDetail(
              id: _orderReady,
              status: currentStatus,
              paymentStatus: currentPayment,
              history: history,
            ),
          });
        }
        if (path == '/api/orders/$_orderPreparing' && request.method == 'GET') {
          return jsonResponse({
            'data': _shopperOrderDetail(
              id: _orderPreparing,
              status: 'preparing',
              history: const [],
            ),
          });
        }
        if (path == '/api/orders/$_orderReady/status' &&
            request.method == 'PATCH') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          patchPayloads.add(body);
          final nextStatus = body['status'] as String;
          final oldStatus = currentStatus;
          currentStatus = nextStatus;
          if (nextStatus == 'delivered') currentPayment = 'paid';
          history.add(
            orderHistoryJson(
              id: 'h-${history.length + 1}',
              orderId: _orderReady,
              oldStatus: oldStatus,
              newStatus: nextStatus,
              note: body['note'] as String?,
              createdAt: '2026-12-30T03:0${history.length}:00.000Z',
            ),
          );
          return jsonResponse({
            'data': _shopperOrderDetail(
              id: _orderReady,
              status: currentStatus,
              paymentStatus: currentPayment,
              history: history,
            ),
          });
        }
        return jsonResponse({'error': 'Unexpected $path'}, 404);
      });

      expect(find.byType(ShopperSessionPage), findsOneWidget);
      expect(
        find.byKey(const ValueKey('shopper_order_$_orderReady')),
        findsOneWidget,
      );
      expect(find.text('Nguyễn Minh Anh · 0909123456'), findsNWidgets(2));
      expect(find.text('Bước kế tiếp: Đang đi chợ'), findsOneWidget);

      // Lọc theo trạng thái "Sẵn sàng" -> chỉ còn 1 đơn ready.
      await tapKey(tester, 'shopper_filter_ready');
      expect(
        find.byKey(const ValueKey('shopper_order_$_orderReady')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('shopper_order_$_orderPreparing')),
        findsNothing,
      );

      // Mở chi tiết đơn ready.
      await tapKey(tester, 'shopper_order_$_orderReady');
      expect(find.byType(ShopperOrderDetailPage), findsOneWidget);
      final detailScrollable = find
          .descendant(
            of: find.byType(ShopperOrderDetailPage),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('Mã A01 · Sạp Rau A01 · Rau củ'),
        300,
        scrollable: detailScrollable,
      );
      expect(find.text('Mã A01 · Sạp Rau A01 · Rau củ'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Ghi chú: Chọn củ tươi, không dập'),
        200,
        scrollable: detailScrollable,
      );
      expect(find.text('Ghi chú: Chọn củ tươi, không dập'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('shopper_status_note')),
        -300,
        scrollable: detailScrollable,
      );

      // Bước 1: ready -> shopping (kèm ghi chú).
      await tester.enterText(
        find.byKey(const ValueKey('shopper_status_note')),
        'Đang chọn rau tại sạp A01',
      );
      await tester.pumpAndSettle();
      await tapKey(tester, 'shopper_advance_status_button');
      await tapKey(tester, 'confirm_shopper_status_update');
      expect(patchPayloads.last, {
        'status': 'shopping',
        'note': 'Đang chọn rau tại sạp A01',
      });
      expect(find.text('Chuyển sang Đang giao'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Đang chọn rau tại sạp A01'),
        300,
        scrollable: detailScrollable,
      );
      expect(find.text('Đang chọn rau tại sạp A01'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('shopper_advance_status_button')),
        -300,
        scrollable: detailScrollable,
      );

      // Bước 2: shopping -> delivering.
      await tapKey(tester, 'shopper_advance_status_button');
      await tapKey(tester, 'confirm_shopper_status_update');
      expect(patchPayloads.last, {'status': 'delivering'});
      expect(find.text('Xác nhận Đã giao'), findsOneWidget);

      // Bước 3: delivering -> delivered (server chuyển payment_status = paid).
      await tapKey(tester, 'shopper_advance_status_button');
      await tapKey(tester, 'confirm_shopper_status_update');
      expect(patchPayloads.last, {'status': 'delivered'});
      expect(
        find.byKey(const ValueKey('shopper_advance_status_button')),
        findsNothing,
      );
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('shopper_status_info_banner')),
        -300,
        scrollable: detailScrollable,
      );
      expect(
        find.byKey(const ValueKey('shopper_status_info_banner')),
        findsOneWidget,
      );
      expect(find.text('Đã thanh toán'), findsWidgets);

      // Back về danh sách tự làm mới lại danh sách được gán.
      final callsBeforeBack = assignedCalls;
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(assignedCalls, greaterThan(callsBeforeBack));

      // Chuyển về Tất cả, mở đơn đang ở trạng thái preparing -> không cho bấm chuyển bước.
      await tapKey(tester, 'shopper_filter_all');
      await tapKey(tester, 'shopper_order_$_orderPreparing');
      expect(
        find.byKey(const ValueKey('shopper_advance_status_button')),
        findsNothing,
      );
      expect(find.textContaining('Sẵn sàng lấy hàng'), findsOneWidget);
    },
  );

  testWidgets(
    'Shopper xử lý lỗi 409 khi chuyển trạng thái và tải lại, 401 hết phiên',
    (tester) async {
      var detailStatus = 'ready';
      var fail409 = true;
      var trigger401 = false;

      await _pumpShopperApp(tester, (request) {
        final path = request.url.path;
        if (path == '/health') {
          return jsonResponse({
            'thanhCong': true,
            'duLieu': {'trangThai': 'OK'},
          });
        }
        if (path == '/api/auth/me') {
          return jsonResponse({
            'user': userJson(id: _shopperId, role: 'shopper'),
          });
        }
        if (path == '/api/orders/assigned') {
          return jsonResponse({
            'data': [
              _shopperOrderSummary(id: _orderReady, status: detailStatus),
            ],
            'pagination': {'page': 1, 'limit': 20, 'total': 1, 'totalPages': 1},
          });
        }
        if (path == '/api/orders/$_orderReady' && request.method == 'GET') {
          return jsonResponse({
            'data': _shopperOrderDetail(
              id: _orderReady,
              status: detailStatus,
              history: const [],
            ),
          });
        }
        if (path == '/api/orders/$_orderReady/status' &&
            request.method == 'PATCH') {
          if (trigger401) {
            return jsonResponse({'error': 'Invalid authentication token'}, 401);
          }
          if (fail409) {
            detailStatus = 'cancelled';
            return jsonResponse({
              'error': 'Order has already ended',
              'code': 'ORDER_ALREADY_ENDED',
            }, 409);
          }
        }
        return jsonResponse({}, 404);
      });

      await tapKey(tester, 'shopper_order_$_orderReady');
      await tapKey(tester, 'shopper_advance_status_button');
      await tapKey(tester, 'confirm_shopper_status_update');

      expect(
        find.byKey(const ValueKey('shopper_status_update_error')),
        findsOneWidget,
      );
      expect(find.textContaining('kết thúc hoặc bị hủy'), findsOneWidget);

      // Tải lại đơn cập nhật đúng trạng thái cancelled từ máy chủ.
      await tapKey(tester, 'shopper_status_reload_after_error');
      expect(
        find.byKey(const ValueKey('shopper_advance_status_button')),
        findsNothing,
      );
      expect(find.textContaining('đã bị hủy'), findsOneWidget);

      // Kịch bản 401 khi cập nhật trạng thái -> hết phiên, xóa token và quay về LoginPage.
      detailStatus = 'ready';
      fail409 = false;
      trigger401 = true;
      await tapKey(tester, 'shopper_order_detail_refresh');
      await tapKey(tester, 'shopper_advance_status_button');
      await tapKey(tester, 'confirm_shopper_status_update');
      expect(find.byType(LoginPage), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(SharedPreferencesTokenStore.key), isNull);
    },
  );

  test(
    'ShopperOrderService từ chối đơn thuộc shopper khác (scope mismatch)',
    () async {
      final tokens = MemoryTokenStore()..token = fixtureToken;
      final session = fixtureSession(
        tokens,
        (_) =>
            jsonResponse({'user': userJson(id: _shopperId, role: 'shopper')}),
        allowedRoles: const {'shopper'},
      );
      addTearDown(session.dispose);
      await session.restoreSession();

      final httpClient = CatalogHttpClient(
        client: MockClient((request) async {
          if (request.url.path == '/api/orders/assigned') {
            return jsonResponse({
              'data': [
                _shopperOrderSummary(
                  id: _orderReady,
                  status: 'ready',
                  shopperId: _otherShopperId,
                ),
              ],
              'pagination': {
                'page': 1,
                'limit': 20,
                'total': 1,
                'totalPages': 1,
              },
            });
          }
          return jsonResponse({}, 404);
        }),
        config: ApiConfig(
          baseUri: Uri.parse('https://fixture.example.invalid/'),
        ),
        session: session,
        allowedRoles: const {'shopper'},
      );
      addTearDown(httpClient.close);

      final service = ShopperOrderService(httpClient);
      await expectLater(
        service.getAssignedOrders(),
        throwsA(
          isA<CatalogFailure>().having(
            (e) => e.kind,
            'kind',
            CatalogFailureKind.scopeMismatch,
          ),
        ),
      );
    },
  );

  testWidgets('Màn Shopper ổn định trên màn hẹp 320x568 chữ 145%', (
    tester,
  ) async {
    setSmallScreen(tester);
    tester.platformDispatcher.textScaleFactorTestValue = 1.45;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await _pumpShopperApp(tester, (request) {
      final path = request.url.path;
      if (path == '/health') {
        return jsonResponse({
          'thanhCong': true,
          'duLieu': {'trangThai': 'OK'},
        });
      }
      if (path == '/api/auth/me') {
        return jsonResponse({
          'user': userJson(id: _shopperId, role: 'shopper'),
        });
      }
      if (path == '/api/orders/assigned') {
        return jsonResponse({
          'data': [_shopperOrderSummary(id: _orderReady, status: 'ready')],
          'pagination': {'page': 1, 'limit': 20, 'total': 1, 'totalPages': 1},
        });
      }
      if (path == '/api/orders/$_orderReady') {
        return jsonResponse({
          'data': _shopperOrderDetail(
            id: _orderReady,
            status: 'ready',
            history: const [],
          ),
        });
      }
      return jsonResponse({}, 404);
    });

    expect(tester.takeException(), isNull);
    await tapKey(tester, 'shopper_order_$_orderReady');
    expect(find.byType(ShopperOrderDetailPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Shopper bị khóa tiến độ khi manual_review_required=true, tải lại vẫn khóa khi chưa gỡ cờ và tiếp tục được sau khi BQL gỡ cờ',
    (tester) async {
      var currentStatus = 'shopping';
      var manualReview = true;
      var detailGets = 0;
      final patchPayloads = <Map<String, dynamic>>[];

      await _pumpShopperApp(tester, (request) {
        final path = request.url.path;
        if (path == '/health') {
          return jsonResponse({
            'thanhCong': true,
            'duLieu': {'trangThai': 'OK'},
          });
        }
        if (path == '/api/auth/me') {
          return jsonResponse({
            'user': userJson(id: _shopperId, role: 'shopper'),
          });
        }
        if (path == '/api/orders/assigned') {
          return jsonResponse({
            'data': [
              _shopperOrderSummary(
                id: _orderReady,
                status: currentStatus,
                manualReviewRequired: manualReview,
              ),
            ],
            'pagination': {'page': 1, 'limit': 20, 'total': 1, 'totalPages': 1},
          });
        }
        if (path == '/api/orders/$_orderReady' && request.method == 'GET') {
          detailGets++;
          return jsonResponse({
            'data': _shopperOrderDetail(
              id: _orderReady,
              status: currentStatus,
              manualReviewRequired: manualReview,
              manualReviewReason: manualReview
                  ? 'Có gian hàng bị khóa, chờ BQL xử lý'
                  : null,
              history: const [],
            ),
          });
        }
        if (path == '/api/orders/$_orderReady/status' &&
            request.method == 'PATCH') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          patchPayloads.add(body);
          currentStatus = body['status'] as String;
          return jsonResponse({
            'data': _shopperOrderDetail(
              id: _orderReady,
              status: currentStatus,
              paymentStatus: currentStatus == 'delivered' ? 'paid' : 'pending',
              manualReviewRequired: false,
              history: const [],
            ),
          });
        }
        return jsonResponse({}, 404);
      });

      await tapKey(tester, 'shopper_order_$_orderReady');
      expect(detailGets, 1);
      expect(
        find.byKey(const ValueKey('shopper_manual_review_lock_notice')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('shopper_order_manual_review_banner')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('shopper_advance_status_button')),
        findsNothing,
      );
      expect(patchPayloads, isEmpty);

      // Tải lại khi BQL chưa gỡ cờ -> vẫn khóa, không gửi PATCH.
      await tapKey(tester, 'shopper_manual_review_reload_button');
      expect(detailGets, 2);
      expect(
        find.byKey(const ValueKey('shopper_advance_status_button')),
        findsNothing,
      );
      expect(patchPayloads, isEmpty);

      // BQL gỡ cờ manual_review_required -> tải lại mở khóa và cho tiếp tục giao.
      manualReview = false;
      await tapKey(tester, 'shopper_manual_review_reload_button');
      expect(detailGets, 3);
      expect(
        find.byKey(const ValueKey('shopper_manual_review_lock_notice')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('shopper_order_manual_review_banner')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('shopper_advance_status_button')),
        findsOneWidget,
      );

      await tapKey(tester, 'shopper_advance_status_button');
      await tapKey(tester, 'confirm_shopper_status_update');
      expect(patchPayloads, [
        {'status': 'delivering'},
      ]);
      expect(find.text('Xác nhận Đã giao'), findsOneWidget);

      await tapKey(tester, 'shopper_advance_status_button');
      await tapKey(tester, 'confirm_shopper_status_update');
      expect(patchPayloads, [
        {'status': 'delivering'},
        {'status': 'delivered'},
      ]);
      expect(
        find.byKey(const ValueKey('shopper_advance_status_button')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Shopper gặp 409 dữ liệu cũ không có code và chuỗi lỗi không gợi ý: tự GET lại chi tiết, khóa theo manual_review_required và không tự gửi lại PATCH',
    (tester) async {
      var serverManualReview = false;
      var detailGets = 0;
      var patchCalls = 0;

      await _pumpShopperApp(tester, (request) {
        final path = request.url.path;
        if (path == '/health') {
          return jsonResponse({
            'thanhCong': true,
            'duLieu': {'trangThai': 'OK'},
          });
        }
        if (path == '/api/auth/me') {
          return jsonResponse({
            'user': userJson(id: _shopperId, role: 'shopper'),
          });
        }
        if (path == '/api/orders/assigned') {
          return jsonResponse({
            'data': [_shopperOrderSummary(id: _orderReady, status: 'shopping')],
            'pagination': {'page': 1, 'limit': 20, 'total': 1, 'totalPages': 1},
          });
        }
        if (path == '/api/orders/$_orderReady' && request.method == 'GET') {
          detailGets++;
          return jsonResponse({
            'data': _shopperOrderDetail(
              id: _orderReady,
              status: 'shopping',
              manualReviewRequired: serverManualReview,
              manualReviewReason: serverManualReview
                  ? 'BQL vừa khóa sạp trên máy chủ'
                  : null,
              history: const [],
            ),
          });
        }
        if (path == '/api/orders/$_orderReady/status' &&
            request.method == 'PATCH') {
          patchCalls++;
          // Không có trường code và chuỗi lỗi cố tình mờ đục để chứng minh client không dò chuỗi.
          return jsonResponse({'error': 'Conflict'}, 409);
        }
        return jsonResponse({}, 404);
      });

      await tapKey(tester, 'shopper_order_$_orderReady');
      expect(detailGets, 1);
      expect(
        find.byKey(const ValueKey('shopper_advance_status_button')),
        findsOneWidget,
      );

      // Mở dialog xác nhận khi dữ liệu cũ chưa bị khóa; trên server BQL bật manual_review_required.
      await tapKey(tester, 'shopper_advance_status_button');
      expect(
        find.byKey(const ValueKey('confirm_shopper_status_update')),
        findsOneWidget,
      );
      serverManualReview = true;

      // Xác nhận từ dialog đang mở -> PATCH nhận 409 không có code -> tự GET lại chi tiết, khóa UI, 0 tự retry.
      await tapKey(tester, 'confirm_shopper_status_update');
      expect(patchCalls, 1);
      expect(detailGets, 2);
      expect(
        find.byKey(const ValueKey('shopper_advance_status_button')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('shopper_manual_review_lock_notice')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('shopper_order_manual_review_banner')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('shopper_status_update_error')),
        findsOneWidget,
      );
      expect(
        find.textContaining('BQL vừa khóa sạp trên máy chủ'),
        findsOneWidget,
      );

      // Kịch bản 409 không có code nhưng GET lại thấy manual_review_required=false -> không tự đoán lý do, không tự gửi lại PATCH.
      serverManualReview = false;
      await tapKey(tester, 'shopper_manual_review_reload_button');
      expect(detailGets, 3);
      expect(
        find.byKey(const ValueKey('shopper_advance_status_button')),
        findsOneWidget,
      );

      await tapKey(tester, 'shopper_advance_status_button');
      await tapKey(tester, 'confirm_shopper_status_update');
      expect(patchCalls, 2);
      expect(detailGets, 4);
      expect(
        find.byKey(const ValueKey('shopper_order_manual_review_banner')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('shopper_status_update_error')),
        findsOneWidget,
      );
      expect(
        find.textContaining('Dữ liệu đơn vừa được tải lại theo máy chủ'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Dialog xác nhận đang mở tự đóng hoặc chờ GET đang chạy khi nhận manual_review_required=true (0 PATCH), và 401 khi GET lại sau 409 thoát phiên an toàn',
    (tester) async {
      var detailGets = 0;
      var patchCalls = 0;
      var expireOnNextGet = false;
      Completer<http.Response>? pendingRefresh;

      await _pumpShopperApp(tester, (request) async {
        final path = request.url.path;
        if (path == '/health') {
          return jsonResponse({
            'thanhCong': true,
            'duLieu': {'trangThai': 'OK'},
          });
        }
        if (path == '/api/auth/me') {
          return jsonResponse({
            'user': userJson(id: _shopperId, role: 'shopper'),
          });
        }
        if (path == '/api/orders/assigned') {
          return jsonResponse({
            'data': [_shopperOrderSummary(id: _orderReady, status: 'shopping')],
            'pagination': {'page': 1, 'limit': 20, 'total': 1, 'totalPages': 1},
          });
        }
        if (path == '/api/orders/$_orderReady' && request.method == 'GET') {
          detailGets++;
          if (expireOnNextGet) {
            return jsonResponse({'error': 'Invalid authentication token'}, 401);
          }
          if (pendingRefresh != null) {
            final completer = pendingRefresh!;
            pendingRefresh = null;
            return completer.future;
          }
          return jsonResponse({
            'data': _shopperOrderDetail(
              id: _orderReady,
              status: 'shopping',
              manualReviewRequired: false,
              history: const [],
            ),
          });
        }
        if (path == '/api/orders/$_orderReady/status' &&
            request.method == 'PATCH') {
          patchCalls++;
          return jsonResponse({'error': 'Conflict'}, 409);
        }
        return jsonResponse({}, 404);
      });

      await tapKey(tester, 'shopper_order_$_orderReady');
      expect(detailGets, 1);

      // 1) Kích hoạt tải lại đang chờ, mở dialog xác nhận rồi GET hoàn tất với manual_review_required=true -> tự đóng dialog, 0 PATCH.
      final refreshCompleter = Completer<http.Response>();
      pendingRefresh = refreshCompleter;
      await tester.tap(
        find.byKey(const ValueKey('shopper_order_detail_refresh')),
      );
      await tester.pump();

      await tester.tap(
        find.byKey(const ValueKey('shopper_advance_status_button')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('confirm_shopper_status_update')),
        findsOneWidget,
      );

      refreshCompleter.complete(
        jsonResponse({
          'data': _shopperOrderDetail(
            id: _orderReady,
            status: 'shopping',
            manualReviewRequired: true,
            manualReviewReason: 'Đơn vừa chuyển sang chờ BQL rà soát',
            history: const [],
          ),
        }),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('confirm_shopper_status_update')),
        findsNothing,
      );
      expect(patchCalls, 0);
      expect(
        find.byKey(const ValueKey('shopper_manual_review_lock_notice')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('shopper_advance_status_button')),
        findsNothing,
      );

      // 2) Tải lại gỡ cờ, sau đó bấm Xác nhận TRONG LÚC GET pending -> đợi GET, khi GET trả manual_review_required=true => 0 PATCH.
      await tapKey(tester, 'shopper_manual_review_reload_button');
      expect(
        find.byKey(const ValueKey('shopper_advance_status_button')),
        findsOneWidget,
      );

      final confirmWhilePendingGet = Completer<http.Response>();
      pendingRefresh = confirmWhilePendingGet;
      await tester.tap(
        find.byKey(const ValueKey('shopper_order_detail_refresh')),
      );
      await tester.pump();

      await tester.tap(
        find.byKey(const ValueKey('shopper_advance_status_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('confirm_shopper_status_update')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Trong lúc GET đang chờ, không được gửi PATCH trên snapshot cũ và khóa bấm cập nhật lặp.
      expect(patchCalls, 0);
      expect(
        find.byKey(const ValueKey('confirm_shopper_status_update')),
        findsNothing,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const ValueKey('shopper_advance_status_button')),
            )
            .onPressed,
        isNull,
      );

      confirmWhilePendingGet.complete(
        jsonResponse({
          'data': _shopperOrderDetail(
            id: _orderReady,
            status: 'shopping',
            manualReviewRequired: true,
            manualReviewReason: 'Cờ rà soát vừa bật trong lúc tải lại',
            history: const [],
          ),
        }),
      );
      await tester.pumpAndSettle();
      expect(patchCalls, 0);
      expect(
        find.byKey(const ValueKey('shopper_manual_review_lock_notice')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('shopper_order_manual_review_banner')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('shopper_advance_status_button')),
        findsNothing,
      );

      // 3) Gỡ cờ rồi thử trường hợp PATCH 409 -> GET lại nhận 401 -> kết thúc phiên sạch, xóa token.
      await tapKey(tester, 'shopper_manual_review_reload_button');
      expect(
        find.byKey(const ValueKey('shopper_advance_status_button')),
        findsOneWidget,
      );
      await tapKey(tester, 'shopper_advance_status_button');
      expireOnNextGet = true;
      await tapKey(tester, 'confirm_shopper_status_update');

      expect(patchCalls, 1);
      expect(find.byType(LoginPage), findsOneWidget);
      expect(
        find.byKey(const ValueKey('confirm_shopper_status_update')),
        findsNothing,
      );
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(SharedPreferencesTokenStore.key), isNull);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Màn Shopper có manual_review_required, món active chờ BQL và removed_stall_locked ổn định ở 320x568 chữ 145%',
    (tester) async {
      setSmallScreen(tester);
      tester.platformDispatcher.textScaleFactorTestValue = 1.45;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await _pumpShopperApp(tester, (request) {
        final path = request.url.path;
        if (path == '/health') {
          return jsonResponse({
            'thanhCong': true,
            'duLieu': {'trangThai': 'OK'},
          });
        }
        if (path == '/api/auth/me') {
          return jsonResponse({
            'user': userJson(id: _shopperId, role: 'shopper'),
          });
        }
        if (path == '/api/orders/assigned') {
          return jsonResponse({
            'data': [
              _shopperOrderSummary(
                id: _orderReady,
                status: 'shopping',
                manualReviewRequired: true,
              ),
            ],
            'pagination': {'page': 1, 'limit': 20, 'total': 1, 'totalPages': 1},
          });
        }
        if (path == '/api/orders/$_orderReady') {
          return jsonResponse({
            'data': _shopperOrderDetail(
              id: _orderReady,
              status: 'shopping',
              manualReviewRequired: true,
              manualReviewReason: 'Còn món sạp khóa chờ BQL xử lý thủ công',
              history: const [],
              items: [
                {
                  ...orderItemJson(
                    id: itemOne,
                    orderId: _orderReady,
                    productName: 'Cà rốt Đà Lạt',
                    unitPrice: '41000.00',
                    quantity: 1,
                    lineTotal: '41000.00',
                  ),
                  'stall_name': 'Sạp Rau A01',
                  'stall_code': 'A01',
                  'stall_status': 'approved',
                  'is_deliverable': true,
                  'item_status': 'active',
                },
                {
                  ...orderItemJson(
                    id: itemTwo,
                    orderId: _orderReady,
                    productId: productTwo,
                    stallId: stallTwo,
                    productName: 'Cá thu tươi',
                    unitPrice: '41000.00',
                    quantity: 1,
                    lineTotal: '41000.00',
                  ),
                  'stall_name': 'Sạp Cá B02',
                  'stall_code': 'B02',
                  'stall_status': 'locked',
                  'stall_lock_reason': 'Tạm kiểm tra giấy phép',
                  'is_deliverable': false,
                  'item_status': 'active',
                },
                {
                  ...orderItemJson(
                    id: '70000000-0000-4000-8000-000000000003',
                    orderId: _orderReady,
                    productId: productTwo,
                    stallId: stallTwo,
                    productName: 'Tôm sú tươi',
                    unitPrice: '50000.00',
                    quantity: 1,
                    lineTotal: '50000.00',
                  ),
                  'stall_name': 'Sạp Hải Sản C03',
                  'stall_code': 'C03',
                  'stall_status': 'locked',
                  'is_deliverable': false,
                  'item_status': 'removed_stall_locked',
                  'removal_reason': 'BQL đã loại do sạp khóa',
                  'removed_at': '2027-01-02T03:20:00.000Z',
                },
              ],
            ),
          });
        }
        return jsonResponse({}, 404);
      });

      await tapKey(tester, 'shopper_order_$_orderReady');
      expect(find.byType(ShopperOrderDetailPage), findsOneWidget);
      expect(
        find.byKey(const ValueKey('shopper_manual_review_lock_notice')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('shopper_advance_status_button')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Chống gửi lặp khi PATCH/GET sau 409 đang chạy, khóa cập nhật dùng cache khi 409+GET 500 tới khi tải lại thành công và bỏ phản hồi muộn sau dispose',
    (tester) async {
      var detailGets = 0;
      var patchCalls = 0;
      var failGet500 = false;
      Completer<http.Response>? pendingPatch;
      Completer<http.Response>? pendingPost409Get;

      await _pumpShopperApp(tester, (request) async {
        final path = request.url.path;
        if (path == '/health') {
          return jsonResponse({
            'thanhCong': true,
            'duLieu': {'trangThai': 'OK'},
          });
        }
        if (path == '/api/auth/me') {
          return jsonResponse({
            'user': userJson(id: _shopperId, role: 'shopper'),
          });
        }
        if (path == '/api/orders/assigned') {
          return jsonResponse({
            'data': [_shopperOrderSummary(id: _orderReady, status: 'shopping')],
            'pagination': {'page': 1, 'limit': 20, 'total': 1, 'totalPages': 1},
          });
        }
        if (path == '/api/orders/$_orderReady' && request.method == 'GET') {
          detailGets++;
          if (pendingPost409Get != null) {
            final completer = pendingPost409Get!;
            pendingPost409Get = null;
            return completer.future;
          }
          if (failGet500) {
            return jsonResponse({'error': 'Internal Server Error'}, 500);
          }
          return jsonResponse({
            'data': _shopperOrderDetail(
              id: _orderReady,
              status: 'shopping',
              manualReviewRequired: false,
              history: const [],
            ),
          });
        }
        if (path == '/api/orders/$_orderReady/status' &&
            request.method == 'PATCH') {
          patchCalls++;
          if (pendingPatch != null) {
            final completer = pendingPatch!;
            pendingPatch = null;
            return completer.future;
          }
          return jsonResponse({'error': 'Conflict'}, 409);
        }
        return jsonResponse({}, 404);
      });

      await tapKey(tester, 'shopper_order_$_orderReady');
      expect(detailGets, 1);

      // 1) Trong lúc PATCH đang chạy: nút cập nhật và nút tải lại bị vô hiệu hóa, chống gửi lặp.
      final patchCompleter = Completer<http.Response>();
      pendingPatch = patchCompleter;
      failGet500 = true;

      await tapKey(tester, 'shopper_advance_status_button');
      await tester.tap(
        find.byKey(const ValueKey('confirm_shopper_status_update')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      final advanceButton = tester.widget<FilledButton>(
        find.byKey(const ValueKey('shopper_advance_status_button')),
      );
      final refreshButton = tester.widget<IconButton>(
        find.byKey(const ValueKey('shopper_order_detail_refresh')),
      );
      expect(advanceButton.onPressed, isNull);
      expect(refreshButton.onPressed, isNull);
      expect(patchCalls, 1);

      // PATCH trả 409 không có code -> GET lại gặp 500 -> giữ chi tiết cache nhưng KHÓA bước cập nhật, chỉ cho tải lại.
      patchCompleter.complete(jsonResponse({'error': 'Conflict'}, 409));
      await tester.pumpAndSettle();
      expect(patchCalls, 1);
      expect(detailGets, 2);
      expect(
        find.byKey(const ValueKey('shopper_status_update_error')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('shopper_status_reload_after_error')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('shopper_advance_status_button')),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('shopper_status_note')), findsNothing);
      expect(
        find.textContaining('tạm khóa cập nhật tiến độ cho đến khi tải lại'),
        findsOneWidget,
      );

      // Tải lại tiếp tục gặp 500 -> vẫn giữ khóa cập nhật trên cache, 0 PATCH mới.
      await tapKey(tester, 'shopper_status_reload_after_error');
      expect(detailGets, 3);
      expect(patchCalls, 1);
      expect(
        find.byKey(const ValueKey('shopper_advance_status_button')),
        findsNothing,
      );

      // Khi GET tải lại thành công -> mở khóa lại nút cập nhật.
      failGet500 = false;
      await tapKey(tester, 'shopper_status_reload_after_error');
      expect(detailGets, 4);
      expect(
        find.byKey(const ValueKey('shopper_advance_status_button')),
        findsOneWidget,
      );

      // 2) Thoát màn hình khi GET lại sau 409 đang chờ -> hoàn tất muộn không lỗi vòng đời.
      final getAfter409 = Completer<http.Response>();
      pendingPost409Get = getAfter409;

      await tapKey(tester, 'shopper_advance_status_button');
      await tester.tap(
        find.byKey(const ValueKey('confirm_shopper_status_update')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(patchCalls, 2);
      expect(detailGets, 5);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(ShopperOrderDetailPage), findsNothing);

      getAfter409.complete(
        jsonResponse({
          'data': _shopperOrderDetail(
            id: _orderReady,
            status: 'shopping',
            manualReviewRequired: true,
            history: const [],
          ),
        }),
      );
      await tester.pumpAndSettle();
      expect(patchCalls, 2);
      expect(tester.takeException(), isNull);
    },
  );
}
