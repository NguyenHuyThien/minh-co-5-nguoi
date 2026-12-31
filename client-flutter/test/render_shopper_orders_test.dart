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
}) => {
  ..._shopperOrderSummary(
    id: id,
    status: status,
    paymentStatus: paymentStatus,
    shopperId: shopperId,
  ),
  'items': [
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
}
