import 'dart:async';

import 'package:dichoho/main_render_ui.dart';
import 'package:dichoho/models/api_order.dart';
import 'package:dichoho/models/cart_item.dart';
import 'package:dichoho/models/product.dart';
import 'package:dichoho/screens/customer_order_detail_page.dart';
import 'package:dichoho/screens/shopper_order_detail_page.dart';
import 'package:dichoho/services/api_config.dart';
import 'package:dichoho/services/catalog_http_client.dart';
import 'package:dichoho/services/order_create_service.dart';
import 'package:dichoho/services/render_ui_client.dart';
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

const _stallTwo = '30000000-0000-4000-8000-000000000002';
const _productTwo = '40000000-0000-4000-8000-000000000002';
const _shopperId = 'e0000000-0000-4000-8000-000000000001';
const _refundOne = '90000000-0000-4000-8000-000000000001';

http.Response _baseResponse(http.Request request) {
  final path = request.url.path;
  if (path == '/health') {
    return jsonResponse({
      'thanhCong': true,
      'duLieu': {'trangThai': 'OK'},
    });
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
        'stall_code': 'A01',
      },
      {
        ...stallJson(
          id: _stallTwo,
          marketId: marketOne,
          areaId: areaOne,
          status: 'locked',
        ),
        'name': 'Sạp Cá B02',
        'stall_code': 'B02',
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
          price: '30000.00',
        ),
        'stall_name': 'Sạp Rau A01',
      },
    ]);
  }
  return jsonResponse({'error': 'Unexpected path $path'}, 404);
}

Future<void> _openCustomerOrder(
  WidgetTester tester,
  String orderId,
  FutureOr<http.Response> Function(http.Request request) handler,
) async {
  SharedPreferences.setMockInitialValues({
    SharedPreferencesTokenStore.key: fixtureToken,
  });
  await tester.pumpWidget(
    buildRenderUi(
      clientFactory: () => MockClient((r) async => handler(r)),
      tokenStore: RenderSessionTokenStore(),
    ),
  );
  await tester.pumpAndSettle();

  await tapKey(tester, 'render_tab_orders');
  await tester.pumpAndSettle();
  await tapKey(tester, 'customer_order_$orderId');
  await tester.pumpAndSettle();
  expect(find.byType(CustomerOrderDetailPage), findsOneWidget);
}

void main() {
  test(
    'ApiOrder / ApiOrderItem / ApiOrderRefund parse đầy đủ C03 và tương thích ngược payload cũ',
    () {
      final legacyOrder = ApiOrder.fromJson(orderSummaryJson());
      expect(legacyOrder.originalSubtotalMinor, isNull);
      expect(legacyOrder.originalTotalMinor, isNull);
      expect(legacyOrder.paidAmountMinor, isNull);
      expect(legacyOrder.manualReviewRequired, isFalse);
      expect(legacyOrder.refundSummary, isNull);
      expect(legacyOrder.hasAdjustedTotal, isFalse);

      final legacyItem = ApiOrderItem.fromJson(orderItemJson());
      expect(legacyItem.itemStatus, 'active');
      expect(legacyItem.isExcludedStallLocked, isFalse);
      expect(legacyItem.excludedReason, isNull);

      final c03Order = ApiOrder.fromJson({
        ...orderSummaryJson(
          subtotal: '60000.00',
          deliveryFee: '15000.00',
          totalAmount: '75000.00',
          paymentStatus: 'paid',
        ),
        'payment_method': 'bank_transfer',
        'original_subtotal': '100000.00',
        'original_total_amount': '115000.00',
        'paid_amount': '115000.00',
        'manual_review_required': true,
        'manual_review_reason': 'Sạp khóa trong khi đang đi chợ',
        'manual_review_at': '2026-12-31T04:00:00.000Z',
        'refund_summary': {
          'pending_count': 1,
          'completed_count': 0,
          'pending_amount': '40000.00',
          'completed_amount': '0.00',
        },
      });
      expect(c03Order.hasAdjustedTotal, isTrue);
      expect(c03Order.originalTotalMinor, 11500000);
      expect(c03Order.paidAmountMinor, 11500000);
      expect(c03Order.manualReviewRequired, isTrue);
      expect(c03Order.refundSummary?.hasPending, isTrue);
      expect(c03Order.refundSummary?.pendingAmountMinor, 4000000);

      final excludedItem = ApiOrderItem.fromJson({
        ...orderItemJson(id: itemTwo, stallId: _stallTwo),
        'item_status': 'excluded_stall_locked',
        'excluded_reason': 'BQL tạm khóa kiểm tra ATTP',
        'excluded_at': '2026-12-31T03:55:00.000Z',
      });
      expect(excludedItem.isExcludedStallLocked, isTrue);
      expect(excludedItem.excludedReason, 'BQL tạm khóa kiểm tra ATTP');

      final refund = ApiOrderRefund.fromJson({
        'id': _refundOne,
        'order_id': orderOne,
        'market_id': marketOne,
        'refund_type': 'partial',
        'trigger_source': 'stall_locked_partial',
        'trigger_stall_id': _stallTwo,
        'amount': '40000.00',
        'status': 'pending_manual',
        'reason': 'Hoàn phần món thuộc sạp bị khóa',
        'created_at': '2026-12-31T03:55:00.000Z',
      });
      expect(refund.isPartial, isTrue);
      expect(refund.isPendingManual, isTrue);
      expect(refund.amountMinor, 4000000);
    },
  );

  test(
    'Ca 1: POST /api/orders trả 409 STALL_NOT_APPROVED khi giỏ cũ có sạp vừa khóa -> từ chối rõ ràng, không đổi giỏ',
    () async {
      final tokens = MemoryTokenStore()..token = fixtureToken;
      final session = fixtureSession(tokens, (request) {
        if (request.url.path == '/api/auth/me') {
          return jsonResponse({'user': userJson()});
        }
        return jsonResponse({'error': 'Unexpected'}, 404);
      });
      await session.restoreSession();
      final client = CatalogHttpClient(
        session: session,
        config: ApiConfig(
          baseUri: Uri.parse('https://fixture.example.invalid/'),
        ),
        client: MockClient((request) async {
          if (request.method == 'POST' && request.url.path == '/api/orders') {
            return jsonResponse({
              'error': 'One or more stalls are not approved',
              'code': 'STALL_NOT_APPROVED',
            }, 409);
          }
          return _baseResponse(request);
        }),
      );
      final service = OrderCreateService(client);
      const lockedProduct = Product(
        id: _productTwo,
        marketId: marketOne,
        stallId: _stallTwo,
        name: 'Cá thu tươi',
        unit: 'kg',
        priceVnd: 40000,
        stallName: 'Sạp Cá B02',
        description: 'Cá thu tươi mỗi ngày',
        inStock: true,
        stockQuantity: 10,
      );

      await expectLater(
        () => service.createOrder(
          marketId: marketOne,
          deliveryAddress: '12 Nguyễn Huệ, Q1',
          deliverySlot: DateTime.utc(2026, 12, 31, 3, 0),
          items: [
            CartItem(id: 'line-locked', product: lockedProduct, quantity: 1),
          ],
        ),
        throwsA(
          isA<OrderCreateFailure>()
              .having((e) => e.kind, 'kind', OrderCreateFailureKind.conflict)
              .having((e) => e.statusCode, 'statusCode', 409)
              .having(
                (e) => e.message,
                'message',
                contains('Giỏ hàng vẫn được giữ nguyên'),
              ),
        ),
      );
    },
  );

  testWidgets(
    'Ca 2: Đơn QR đã thanh toán bị hủy toàn bộ do khóa sạp -> hiện khoản chờ hoàn 55.000 ₫ (gồm phí) và cập nhật Đã hoàn tiền sau khi BQL xác nhận',
    (tester) async {
      setSmallScreen(tester);
      var refundCompleted = false;

      Map<String, dynamic> buildOrderPayload() => {
        ...orderSummaryJson(
          id: orderTwo,
          status: 'cancelled',
          paymentStatus: refundCompleted ? 'refunded' : 'paid',
          subtotal: '0.00',
          deliveryFee: '15000.00',
          totalAmount: '0.00',
          includeItemCount: false,
        ),
        'payment_method': 'bank_transfer',
        'payment_reference': 'DCHCA2TEST001',
        'payment_confirmed_at': '2026-12-31T02:30:00.000Z',
        'original_subtotal': '40000.00',
        'original_total_amount': '55000.00',
        'paid_amount': '55000.00',
        'cancellation_reason': 'Toàn bộ món trong đơn thuộc gian hàng bị khóa',
        'refund_summary': {
          'pending_count': refundCompleted ? 0 : 1,
          'completed_count': refundCompleted ? 1 : 0,
          'pending_amount': refundCompleted ? '0.00' : '55000.00',
          'completed_amount': refundCompleted ? '55000.00' : '0.00',
        },
        'items': [
          {
            ...orderItemJson(
              id: itemTwo,
              orderId: orderTwo,
              productId: _productTwo,
              stallId: _stallTwo,
              productName: 'Cá thu tươi',
              unitPrice: '40000.00',
              quantity: 1,
              lineTotal: '40000.00',
            ),
            'stall_name': 'Sạp Cá B02',
            'stall_status': 'locked',
            'item_status': 'excluded_stall_locked',
            'excluded_reason': 'Sạp tạm ngưng do kiểm tra vệ sinh',
            'excluded_at': '2026-12-31T03:00:00.000Z',
          },
        ],
        'status_history': [
          orderHistoryJson(
            id: historyOne,
            orderId: orderTwo,
            oldStatus: null,
            newStatus: 'pending',
            note: 'Đơn hàng được tạo',
          ),
          orderHistoryJson(
            id: historyTwo,
            orderId: orderTwo,
            oldStatus: 'pending',
            newStatus: 'cancelled',
            note: 'Tự hủy do toàn bộ sạp trong đơn bị khóa',
          ),
        ],
        'refunds': [
          {
            'id': _refundOne,
            'order_id': orderTwo,
            'market_id': marketOne,
            'refund_type': 'full',
            'trigger_source': 'stall_locked_cancel',
            'trigger_stall_id': _stallTwo,
            'amount': '55000.00',
            'status': refundCompleted ? 'completed' : 'pending_manual',
            'reason':
                'Hoàn toàn bộ tiền đơn QR (gồm phí giao hàng) do khóa sạp',
            'created_at': '2026-12-31T03:00:00.000Z',
            if (refundCompleted) 'completed_at': '2026-12-31T03:20:00.000Z',
            if (refundCompleted) 'completed_by_name': 'BQL Chợ Bến Thành',
            if (refundCompleted) 'external_reference': 'FT-DEMO-20261231-01',
            if (refundCompleted)
              'completion_note': 'Đã chuyển khoản hoàn thủ công cho khách',
          },
        ],
      };

      await _openCustomerOrder(tester, orderTwo, (r) {
        if (r.url.path == '/api/orders/mine') {
          return orderPageResponse([
            {
              ...orderSummaryJson(
                id: orderTwo,
                status: 'cancelled',
                paymentStatus: refundCompleted ? 'refunded' : 'paid',
                subtotal: '0.00',
                deliveryFee: '15000.00',
                totalAmount: '0.00',
              ),
              'payment_method': 'bank_transfer',
            },
          ]);
        }
        if (r.url.path == '/api/orders/mine/$orderTwo') {
          return jsonResponse({'data': buildOrderPayload()});
        }
        return _baseResponse(r);
      });

      final scroll = find
          .descendant(
            of: find.byKey(const ValueKey('customer_order_detail_list')),
            matching: find.byType(Scrollable),
          )
          .first;

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('customer_excluded_items_section')),
        180,
        scrollable: scroll,
      );
      expect(find.text('Cá thu tươi'), findsOneWidget);
      expect(find.text('Đã loại (sạp khóa)'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('customer_order_refunds_card')),
        180,
        scrollable: scroll,
      );
      expect(find.text('Hoàn toàn phần · 55.000 ₫'), findsOneWidget);
      expect(find.text('Chờ BQL hoàn thủ công'), findsOneWidget);

      // Giả lập BQL hoàn tất hoàn tiền thủ công rồi khách kéo làm mới từ đầu trang
      refundCompleted = true;
      tester.state<ScrollableState>(scroll).position.jumpTo(0);
      await tester.pumpAndSettle();
      await tester.fling(
        find.byKey(const ValueKey('customer_order_summary_card')),
        const Offset(0, 360),
        1000,
      );
      await tester.pumpAndSettle();
      // Kéo lại xuống cuối để kiểm tra thẻ hoàn tiền đã cập nhật
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('customer_order_refund_$_refundOne')),
        200,
        scrollable: scroll,
      );
      expect(
        find.text('Mã tham chiếu hoàn: FT-DEMO-20261231-01'),
        findsOneWidget,
      );
      expect(find.text('Người xác nhận: BQL Chợ Bến Thành'), findsOneWidget);
      expect(
        find.text('Ghi chú hoàn: Đã chuyển khoản hoàn thủ công cho khách'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Ca 3 (Khách - QR paid): Loại riêng món sạp khóa, giữ nguyên phí 15.000 ₫, giữ lịch sử món bị loại và hiện hoàn một phần 40.000 ₫',
    (tester) async {
      setSmallScreen(tester);
      await _openCustomerOrder(tester, orderOne, (r) {
        if (r.url.path == '/api/orders/mine') {
          return orderPageResponse([
            {
              ...orderSummaryJson(
                id: orderOne,
                status: 'confirmed',
                paymentStatus: 'paid',
                subtotal: '60000.00',
                deliveryFee: '15000.00',
                totalAmount: '75000.00',
              ),
              'payment_method': 'bank_transfer',
            },
          ]);
        }
        if (r.url.path == '/api/orders/mine/$orderOne') {
          return jsonResponse({
            'data': {
              ...orderSummaryJson(
                id: orderOne,
                status: 'confirmed',
                paymentStatus: 'paid',
                subtotal: '60000.00',
                deliveryFee: '15000.00',
                totalAmount: '75000.00',
                includeItemCount: false,
              ),
              'payment_method': 'bank_transfer',
              'payment_reference': 'DCHCA3QR001',
              'payment_confirmed_at': '2026-12-31T02:00:00.000Z',
              'original_subtotal': '100000.00',
              'original_total_amount': '115000.00',
              'paid_amount': '115000.00',
              'refund_summary': {
                'pending_count': 1,
                'completed_count': 0,
                'pending_amount': '40000.00',
                'completed_amount': '0.00',
              },
              'items': [
                {
                  ...orderItemJson(
                    id: itemOne,
                    orderId: orderOne,
                    productId: productOne,
                    stallId: stallOne,
                    productName: 'Cải ngọt hữu cơ',
                    unitPrice: '30000.00',
                    quantity: 2,
                    lineTotal: '60000.00',
                  ),
                  'stall_name': 'Sạp Rau A01',
                  'item_status': 'active',
                },
                {
                  ...orderItemJson(
                    id: itemTwo,
                    orderId: orderOne,
                    productId: _productTwo,
                    stallId: _stallTwo,
                    productName: 'Cá thu tươi',
                    unitPrice: '40000.00',
                    quantity: 1,
                    lineTotal: '40000.00',
                  ),
                  'stall_name': 'Sạp Cá B02',
                  'stall_status': 'locked',
                  'item_status': 'excluded_stall_locked',
                  'excluded_reason': 'Khóa sạp tạm thời',
                  'excluded_at': '2026-12-31T02:30:00.000Z',
                },
              ],
              'status_history': [
                orderHistoryJson(
                  id: historyOne,
                  orderId: orderOne,
                  newStatus: 'confirmed',
                  note: 'Loại món thuộc Sạp Cá B02 do sạp bị khóa',
                ),
              ],
              'refunds': [
                {
                  'id': _refundOne,
                  'order_id': orderOne,
                  'market_id': marketOne,
                  'refund_type': 'partial',
                  'trigger_source': 'stall_locked_partial',
                  'trigger_stall_id': _stallTwo,
                  'amount': '40000.00',
                  'status': 'pending_manual',
                  'reason':
                      'Hoàn đúng tiền món bị loại (không đổi phí giao hàng)',
                  'created_at': '2026-12-31T02:30:00.000Z',
                },
              ],
            },
          });
        }
        return _baseResponse(r);
      });

      final scroll = find
          .descendant(
            of: find.byKey(const ValueKey('customer_order_detail_list')),
            matching: find.byType(Scrollable),
          )
          .first;

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('customer_active_items_section')),
        180,
        scrollable: scroll,
      );
      expect(find.text('Món còn giao (1)'), findsOneWidget);
      expect(find.text('Cải ngọt hữu cơ'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('customer_excluded_items_section')),
        180,
        scrollable: scroll,
      );
      expect(find.text('Món đã loại do sạp bị khóa (1)'), findsOneWidget);
      expect(find.text('Cá thu tươi'), findsOneWidget);
      expect(find.text('Lý do loại món: Khóa sạp tạm thời'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('customer_order_money_card')),
        180,
        scrollable: scroll,
      );
      expect(
        find.byKey(const ValueKey('customer_order_original_total_row')),
        findsOneWidget,
      );
      expect(find.text('115.000 ₫'), findsAtLeastNWidgets(1));
      expect(find.text('15.000 ₫'), findsOneWidget);
      expect(find.text('75.000 ₫'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('customer_order_paid_amount_row')),
        findsOneWidget,
      );

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('customer_order_refunds_card')),
        180,
        scrollable: scroll,
      );
      expect(find.text('Hoàn một phần · 40.000 ₫'), findsOneWidget);
      expect(find.text('Chờ BQL hoàn thủ công'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Ca 3 (Shopper - Tiền mặt): Tách rõ món cần mua và món đã loại (Không mua), giảm đúng tiền cần thu xuống 75.000 ₫, không tạo hoàn tiền',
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
                  ...orderSummaryJson(
                    id: orderOne,
                    status: 'ready',
                    paymentStatus: 'pending',
                    subtotal: '60000.00',
                    deliveryFee: '15000.00',
                    totalAmount: '75000.00',
                  ),
                  'shopper_id': _shopperId,
                  'payment_method': 'cash',
                  'customer_name': 'Trần Gia Huy',
                  'customer_phone': '0901234567',
                },
              ]);
            }
            if (r.url.path == '/api/orders/$orderOne') {
              return jsonResponse({
                'data': {
                  ...orderSummaryJson(
                    id: orderOne,
                    status: 'ready',
                    paymentStatus: 'pending',
                    subtotal: '60000.00',
                    deliveryFee: '15000.00',
                    totalAmount: '75000.00',
                    includeItemCount: false,
                  ),
                  'shopper_id': _shopperId,
                  'payment_method': 'cash',
                  'original_subtotal': '100000.00',
                  'original_total_amount': '115000.00',
                  'customer_name': 'Trần Gia Huy',
                  'customer_phone': '0901234567',
                  'items': [
                    {
                      ...orderItemJson(
                        id: itemOne,
                        orderId: orderOne,
                        productName: 'Cải ngọt hữu cơ',
                        unitPrice: '30000.00',
                        quantity: 2,
                        lineTotal: '60000.00',
                      ),
                      'stall_name': 'Sạp Rau A01',
                      'item_status': 'active',
                    },
                    {
                      ...orderItemJson(
                        id: itemTwo,
                        orderId: orderOne,
                        productId: _productTwo,
                        stallId: _stallTwo,
                        productName: 'Cá thu tươi',
                        unitPrice: '40000.00',
                        quantity: 1,
                        lineTotal: '40000.00',
                      ),
                      'stall_name': 'Sạp Cá B02',
                      'stall_code': 'B02',
                      'stall_status': 'locked',
                      'item_status': 'excluded_stall_locked',
                      'excluded_reason': 'Khóa sạp kiểm tra',
                    },
                  ],
                  'status_history': [
                    orderHistoryJson(
                      id: historyOne,
                      orderId: orderOne,
                      newStatus: 'ready',
                    ),
                  ],
                  'refunds': const <Object>[],
                },
              });
            }
            return _baseResponse(r);
          }),
          tokenStore: RenderSessionTokenStore(),
        ),
      );
      await tester.pumpAndSettle();

      await tapKey(tester, 'shopper_order_$orderOne');
      await tester.pumpAndSettle();
      expect(find.byType(ShopperOrderDetailPage), findsOneWidget);

      final scroll = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('shopper_active_items_section')),
        200,
        scrollable: scroll,
      );
      expect(find.text('Món cần đi chợ (1)'), findsOneWidget);
      expect(find.text('Cải ngọt hữu cơ'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('shopper_excluded_items_section')),
        200,
        scrollable: scroll,
      );
      expect(
        find.text('Món đã loại do sạp khóa — Không mua (1)'),
        findsOneWidget,
      );
      expect(find.text('Không mua · Sạp bị khóa'), findsOneWidget);
      expect(find.text('Cá thu tươi'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('shopper_order_original_total_row')),
        200,
        scrollable: scroll,
      );
      expect(find.text('115.000 ₫'), findsOneWidget);
      expect(find.text('75.000 ₫'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('shopper_order_refund_info')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Đơn đang đi chợ (shopping) bị khóa sạp: hiện cảnh báo BQL rà thủ công, giữ nguyên tất cả món và tổng tiền 115.000 ₫',
    (tester) async {
      setSmallScreen(tester);
      await _openCustomerOrder(tester, orderOne, (r) {
        if (r.url.path == '/api/orders/mine') {
          return orderPageResponse([
            orderSummaryJson(
              id: orderOne,
              status: 'shopping',
              paymentStatus: 'paid',
              subtotal: '100000.00',
              deliveryFee: '15000.00',
              totalAmount: '115000.00',
            ),
          ]);
        }
        if (r.url.path == '/api/orders/mine/$orderOne') {
          return jsonResponse({
            'data': {
              ...orderSummaryJson(
                id: orderOne,
                status: 'shopping',
                paymentStatus: 'paid',
                subtotal: '100000.00',
                deliveryFee: '15000.00',
                totalAmount: '115000.00',
                includeItemCount: false,
              ),
              'payment_method': 'bank_transfer',
              'manual_review_required': true,
              'manual_review_reason':
                  'Sạp Cá B02 bị khóa khi shopper đang đi chợ',
              'manual_review_at': '2026-12-31T03:30:00.000Z',
              'items': [
                {
                  ...orderItemJson(
                    id: itemOne,
                    orderId: orderOne,
                    productName: 'Cải ngọt hữu cơ',
                    unitPrice: '30000.00',
                    quantity: 2,
                    lineTotal: '60000.00',
                  ),
                  'stall_name': 'Sạp Rau A01',
                  'item_status': 'active',
                },
                {
                  ...orderItemJson(
                    id: itemTwo,
                    orderId: orderOne,
                    productId: _productTwo,
                    stallId: _stallTwo,
                    productName: 'Cá thu tươi',
                    unitPrice: '40000.00',
                    quantity: 1,
                    lineTotal: '40000.00',
                  ),
                  'stall_name': 'Sạp Cá B02',
                  'item_status': 'active',
                },
              ],
              'status_history': [
                orderHistoryJson(
                  id: historyOne,
                  orderId: orderOne,
                  newStatus: 'shopping',
                  note: 'Cần BQL rà soát thủ công do sạp bị khóa',
                ),
              ],
              'refunds': const <Object>[],
            },
          });
        }
        return _baseResponse(r);
      });

      final scroll = find
          .descendant(
            of: find.byKey(const ValueKey('customer_order_detail_list')),
            matching: find.byType(Scrollable),
          )
          .first;

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('customer_order_manual_review_banner')),
        180,
        scrollable: scroll,
      );
      expect(
        find.byKey(const ValueKey('customer_order_manual_review_banner')),
        findsOneWidget,
      );
      expect(
        find.textContaining('Sạp Cá B02 bị khóa khi shopper đang đi chợ'),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('customer_excluded_items_section')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('customer_order_refunds_card')),
        findsNothing,
      );
      await tester.scrollUntilVisible(
        find.text('Món đã đặt (2)'),
        180,
        scrollable: scroll,
      );
      expect(find.text('Món đã đặt (2)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Shopper xem đơn đang đi chợ (shopping) có manual_review_required: hiện cảnh báo không tự trả hàng lại sạp, vẫn giữ đủ 2 món và cho phép tiếp tục giao',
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
                  ...orderSummaryJson(
                    id: orderOne,
                    status: 'shopping',
                    paymentStatus: 'paid',
                    subtotal: '100000.00',
                    deliveryFee: '15000.00',
                    totalAmount: '115000.00',
                  ),
                  'shopper_id': _shopperId,
                  'payment_method': 'bank_transfer',
                  'customer_name': 'Trần Gia Huy',
                  'customer_phone': '0901234567',
                },
              ]);
            }
            if (r.url.path == '/api/orders/$orderOne') {
              return jsonResponse({
                'data': {
                  ...orderSummaryJson(
                    id: orderOne,
                    status: 'shopping',
                    paymentStatus: 'paid',
                    subtotal: '100000.00',
                    deliveryFee: '15000.00',
                    totalAmount: '115000.00',
                    includeItemCount: false,
                  ),
                  'shopper_id': _shopperId,
                  'payment_method': 'bank_transfer',
                  'manual_review_required': true,
                  'manual_review_reason': 'Khóa sạp khi đang đi chợ',
                  'customer_name': 'Trần Gia Huy',
                  'customer_phone': '0901234567',
                  'items': [
                    {
                      ...orderItemJson(
                        id: itemOne,
                        orderId: orderOne,
                        productName: 'Cải ngọt hữu cơ',
                        unitPrice: '30000.00',
                        quantity: 2,
                        lineTotal: '60000.00',
                      ),
                      'stall_name': 'Sạp Rau A01',
                      'item_status': 'active',
                    },
                    {
                      ...orderItemJson(
                        id: itemTwo,
                        orderId: orderOne,
                        productId: _productTwo,
                        stallId: _stallTwo,
                        productName: 'Cá thu tươi',
                        unitPrice: '40000.00',
                        quantity: 1,
                        lineTotal: '40000.00',
                      ),
                      'stall_name': 'Sạp Cá B02',
                      'item_status': 'active',
                    },
                  ],
                  'status_history': [
                    orderHistoryJson(
                      id: historyOne,
                      orderId: orderOne,
                      newStatus: 'shopping',
                    ),
                  ],
                  'refunds': const <Object>[],
                },
              });
            }
            return _baseResponse(r);
          }),
          tokenStore: RenderSessionTokenStore(),
        ),
      );
      await tester.pumpAndSettle();

      await tapKey(tester, 'shopper_order_$orderOne');
      await tester.pumpAndSettle();
      expect(find.byType(ShopperOrderDetailPage), findsOneWidget);
      expect(
        find.byKey(const ValueKey('shopper_order_manual_review_banner')),
        findsOneWidget,
      );
      expect(
        find.textContaining('Không tự hoàn hàng đã mua lại sạp'),
        findsOneWidget,
      );
      expect(find.text('Chuyển sang Đang giao'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('shopper_excluded_items_section')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
