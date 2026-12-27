import 'dart:async';

import 'package:dichoho/models/catalog_failure.dart';
import 'package:dichoho/services/order_read_service.dart';
import 'package:dichoho/state/session_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'auth_test_support.dart';
import 'catalog_test_support.dart';
import 'order_read_test_support.dart';

// Hợp đồng đọc đơn hàng GET /api/orders/mine và /api/orders/mine/:id theo
// source backend@255259f (chưa xác nhận SHA deploy); chỉ dùng MockClient.
DateTime _asUtc(Object? value) {
  if (value is DateTime) return value.toUtc();
  if (value is String) return DateTime.parse(value).toUtc();
  fail('Kỳ vọng DateTime hoặc chuỗi ISO, nhận $value');
}

void main() {
  late CatalogFixture f;

  setUp(() => f = CatalogFixture());
  tearDown(() => f.dispose());

  test(
    'GET /api/orders/mine phân trang + bộ lọc đầy đủ, đọc đủ trường tóm tắt',
    () async {
      await f.initialize((r) {
        expect(r.method, 'GET');
        expect(r.url.path, '/root/api/orders/mine');
        expect(r.headers['Authorization'], 'Bearer $fixtureToken');
        expect(r.url.queryParameters, {
          'page': '2',
          'limit': '10',
          'marketId': marketOne,
          'status': 'pending',
          'paymentStatus': 'pending',
        });
        return orderPageResponse(
          [
            orderSummaryJson(
              customerId: f.userId,
              subtotal: '30000.00',
              deliveryFee: '0.00',
              totalAmount: '30000.00',
              itemCount: 3,
            ),
          ],
          page: 2,
          limit: 10,
          total: 11,
          totalPages: 2,
        );
      });

      final service = OrderReadService(f.client!);
      final page = await service.getMyOrders(
        page: 2,
        limit: 10,
        marketId: marketOne,
        status: 'pending',
        paymentStatus: 'pending',
      );

      expect(page.page, 2);
      expect(page.limit, 10);
      expect(page.total, 11);
      expect(page.totalPages, 2);
      expect(page.items, hasLength(1));

      final order = page.items.single;
      expect(order.id, orderOne);
      expect(order.marketId, marketOne);
      expect(order.customerId, f.userId);
      expect(order.marketName, 'Chợ Bến Thành');
      expect(order.deliveryAddress, '123 Nguyễn Trãi, Quận 1');
      expect(order.deliveryNote, 'Gọi trước khi giao');
      expect(_asUtc(order.createdAt), DateTime.utc(2026, 12, 20, 8, 0));
      expect(_asUtc(order.updatedAt), DateTime.utc(2026, 12, 20, 8, 5));
      expect(_asUtc(order.deliverySlot), DateTime.utc(2026, 12, 20, 9, 30));
      expect(order.subtotalMinor, 3000000);
      expect(order.deliveryFeeMinor, 0);
      expect(order.totalMinor, 3000000);
      expect(order.status, 'pending');
      expect(order.paymentStatus, 'pending');
      expect(order.itemCount, 3);
      expect(f.requests, hasLength(1));
    },
  );

  test(
    'GET /api/orders/mine hỗ trợ danh sách rỗng và trang vượt totalPages',
    () async {
      var call = 0;
      await f.initialize((r) {
        expect(r.method, 'GET');
        expect(r.url.path, '/root/api/orders/mine');
        call++;
        if (call == 1) {
          return orderPageResponse(
            const [],
            page: 1,
            limit: 20,
            total: 0,
            totalPages: 0,
          );
        }
        expect(r.url.queryParameters['page'], '3');
        return orderPageResponse(
          const [],
          page: 3,
          limit: 20,
          total: 2,
          totalPages: 1,
        );
      });

      final service = OrderReadService(f.client!);
      final emptyPage = await service.getMyOrders();
      expect(emptyPage.items, isEmpty);
      expect(emptyPage.page, 1);
      expect(emptyPage.limit, 20);
      expect(emptyPage.total, 0);
      expect(emptyPage.totalPages, 0);

      final beyondPage = await service.getMyOrders(page: 3, limit: 20);
      expect(beyondPage.items, isEmpty);
      expect(beyondPage.page, 3);
      expect(beyondPage.total, 2);
      expect(beyondPage.totalPages, 1);
    },
  );

  test(
    'DECIMAL có phần lẻ và enum shopping/delivered/unpaid được giữ nguyên chính xác',
    () async {
      await f.initialize((r) {
        expect(r.method, 'GET');
        if (r.url.path == '/root/api/orders/mine') {
          return orderPageResponse([
            orderSummaryJson(
              id: orderOne,
              customerId: f.userId,
              subtotal: '25001.50',
              deliveryFee: '15000.25',
              totalAmount: '40001.75',
              status: 'shopping',
              paymentStatus: 'unpaid',
              itemCount: 1,
            ),
            orderSummaryJson(
              id: orderTwo,
              customerId: f.userId,
              subtotal: '330001.00',
              deliveryFee: '0.00',
              totalAmount: '330001.00',
              status: 'delivered',
              paymentStatus: 'paid',
              itemCount: 2,
            ),
          ]);
        }
        expect(r.url.path, '/root/api/orders/mine/$orderOne');
        return catalogResponse({
          ...orderSummaryJson(
            id: orderOne,
            customerId: f.userId,
            subtotal: '25001.50',
            deliveryFee: '15000.25',
            totalAmount: '40001.75',
            status: 'shopping',
            paymentStatus: 'unpaid',
            includeItemCount: false,
          ),
          'market_address': 'Đường Lê Lợi, Quận 1',
          'items': [
            orderItemJson(
              id: itemOne,
              orderId: orderOne,
              marketId: marketOne,
              productName: 'Thịt ba rọi',
              unitPrice: '12500.75',
              quantity: 2,
              lineTotal: '25001.50',
            ),
          ],
          'status_history': [
            orderHistoryJson(
              id: historyOne,
              orderId: orderOne,
              oldStatus: 'ready',
              newStatus: 'shopping',
              changedBy: f.userId,
            ),
            orderHistoryJson(
              id: historyTwo,
              orderId: orderOne,
              oldStatus: 'shopping',
              newStatus: 'delivered',
              changedBy: f.userId,
            ),
          ],
        });
      });

      final service = OrderReadService(f.client!);
      final page = await service.getMyOrders();
      expect(page.items, hasLength(2));
      expect(page.items[0].subtotalMinor, 2500150);
      expect(page.items[0].deliveryFeeMinor, 1500025);
      expect(page.items[0].totalMinor, 4000175);
      expect(page.items[0].status, 'shopping');
      expect(page.items[0].paymentStatus, 'unpaid');
      expect(page.items[1].status, 'delivered');
      expect(page.items[1].paymentStatus, 'paid');

      final detail = await service.getMyOrder(orderOne);
      expect(detail.order.subtotalMinor, 2500150);
      expect(detail.order.deliveryFeeMinor, 1500025);
      expect(detail.order.totalMinor, 4000175);
      expect(detail.order.status, 'shopping');
      expect(detail.order.paymentStatus, 'unpaid');
      expect(detail.items.single.unitPriceMinor, 1250075);
      expect(detail.items.single.lineTotalMinor, 2500150);
      expect(detail.statusHistory[0].newStatus, 'shopping');
      expect(detail.statusHistory[1].oldStatus, 'shopping');
      expect(detail.statusHistory[1].newStatus, 'delivered');
    },
  );

  test(
    'GET /api/orders/mine/:id đọc đủ items + status_history và xử lý trường nullable',
    () async {
      await f.initialize((r) {
        expect(r.method, 'GET');
        expect(r.url.path, '/root/api/orders/mine/$orderOne');
        expect(r.headers['Authorization'], 'Bearer $fixtureToken');
        return catalogResponse({
          ...orderSummaryJson(
            id: orderOne,
            customerId: f.userId,
            deliveryNote: null,
            deliverySlot: null,
            includeItemCount: false,
          ),
          'market_address': 'Đường Lê Lợi, Quận 1',
          'items': [
            orderItemJson(
              id: itemOne,
              orderId: orderOne,
              marketId: marketOne,
              productName: 'Thịt heo',
              unitPrice: '150000.50',
              quantity: 2,
              note: 'Cắt mỏng',
              lineTotal: '300001.00',
            ),
            orderItemJson(
              id: itemTwo,
              orderId: orderOne,
              marketId: marketOne,
              productId: productTwo,
              stallId: stallTwo,
              productName: 'Rau muống',
              unit: 'bó',
              unitPrice: '15000.00',
              quantity: 2,
              note: null,
              lineTotal: '30000.00',
            ),
          ],
          'status_history': [
            orderHistoryJson(
              id: historyOne,
              orderId: orderOne,
              oldStatus: null,
              newStatus: 'pending',
              changedBy: f.userId,
            ),
            orderHistoryJson(
              id: historyTwo,
              orderId: orderOne,
              oldStatus: 'pending',
              newStatus: 'confirmed',
              changedBy: f.userId,
              note: null,
            ),
          ],
        });
      });

      final service = OrderReadService(f.client!);
      final detail = await service.getMyOrder(orderOne);

      expect(detail.order.id, orderOne);
      expect(detail.order.customerId, f.userId);
      expect(detail.order.deliveryNote, anyOf(isNull, isEmpty));
      expect(detail.order.deliverySlot, isNull);
      expect(detail.order.itemCount, isNull);
      expect(detail.items, hasLength(2));
      expect(detail.items[0].orderId, orderOne);
      expect(detail.items[0].marketId, marketOne);
      expect(detail.items[0].productName, 'Thịt heo');
      expect(detail.items[0].quantity, 2);
      expect(detail.items[0].note, 'Cắt mỏng');
      expect(detail.items[0].unitPriceMinor, 15000050);
      expect(detail.items[0].lineTotalMinor, 30000100);
      expect(detail.items[1].productName, 'Rau muống');
      expect(detail.items[1].note, anyOf(isNull, isEmpty));
      expect(detail.items[1].unitPriceMinor, 1500000);
      expect(detail.items[1].lineTotalMinor, 3000000);

      expect(detail.statusHistory, hasLength(2));
      expect(detail.statusHistory[0].orderId, orderOne);
      expect(detail.statusHistory[0].oldStatus, isNull);
      expect(detail.statusHistory[0].newStatus, 'pending');
      expect(detail.statusHistory[1].orderId, orderOne);
      expect(detail.statusHistory[1].oldStatus, 'pending');
      expect(detail.statusHistory[1].newStatus, 'confirmed');
    },
  );

  test('403 và 404 giữ nguyên phiên và token, không tự logout', () async {
    var statusToReturn = 403;
    await f.initialize((r) {
      expect(r.method, 'GET');
      return jsonResponse({
        'error': statusToReturn == 403
            ? 'You do not have permission to access this order'
            : 'Order not found',
      }, statusToReturn);
    });

    final service = OrderReadService(f.client!);

    await expectLater(
      service.getMyOrder(orderOne),
      throwsA(
        isA<CatalogFailure>()
            .having((e) => e.kind, 'kind', CatalogFailureKind.forbidden)
            .having((e) => e.statusCode, 'statusCode', 403),
      ),
    );
    expect(f.session.status, SessionStatus.signedIn);
    expect(f.tokens.token, fixtureToken);
    expect(f.tokens.clears, 0);

    statusToReturn = 404;
    await expectLater(
      service.getMyOrder(orderTwo),
      throwsA(
        isA<CatalogFailure>()
            .having((e) => e.kind, 'kind', CatalogFailureKind.notFound)
            .having((e) => e.statusCode, 'statusCode', 404),
      ),
    );
    expect(f.session.status, SessionStatus.signedIn);
    expect(f.tokens.token, fixtureToken);
    expect(f.tokens.clears, 0);
    expect(f.requests, hasLength(2));
  });

  for (final action in ['getMyOrders', 'getMyOrder']) {
    test(
      '$action nhận 401 sẽ hết phiên, xóa token và chặn lần gọi kế tiếp',
      () async {
        await f.initialize((r) {
          expect(r.method, 'GET');
          expect(r.headers['Authorization'], 'Bearer $fixtureToken');
          return jsonResponse({'error': 'Invalid authentication token'}, 401);
        });

        final service = OrderReadService(f.client!);
        Future<Object?> run() => action == 'getMyOrders'
            ? service.getMyOrders()
            : service.getMyOrder(orderOne);

        await expectLater(
          run(),
          throwsA(
            isA<CatalogFailure>()
                .having((e) => e.kind, 'kind', CatalogFailureKind.unauthorized)
                .having((e) => e.statusCode, 'statusCode', 401),
          ),
        );
        expect(f.session.status, SessionStatus.signedOut);
        expect(f.tokens.token, isNull);
        expect(f.tokens.clears, 1);

        await expectLater(
          run(),
          throwsA(
            isA<CatalogFailure>().having(
              (e) => e.kind,
              'kind',
              CatalogFailureKind.staleSession,
            ),
          ),
        );
        expect(f.requests, hasLength(1));
      },
    );
  }

  test(
    'Chặn UUID sai trước khi gọi mạng và chặn sai chủ/lệch ID/dòng hoặc lịch sử lạc đơn',
    () async {
      final guardFailure = isA<CatalogFailure>().having(
        (e) => e.kind,
        'kind',
        CatalogFailureKind.scopeMismatch,
      );

      late http.Response Function(http.Request) nextResponse;
      await f.initialize((r) => nextResponse(r));
      final service = OrderReadService(f.client!);

      // Sai định dạng UUID ở bộ lọc chợ và ID đơn: từ chối trước khi gửi HTTP.
      await expectLater(
        service.getMyOrders(marketId: 'not-a-uuid'),
        throwsA(same(CatalogFailure.invalid)),
      );
      await expectLater(
        service.getMyOrder('not-a-uuid'),
        throwsA(same(CatalogFailure.invalid)),
      );
      expect(f.requests, isEmpty);

      // List chứa đơn của khách khác (customer_id != f.userId).
      nextResponse = (_) =>
          orderPageResponse([orderSummaryJson(customerId: 'user-other')]);
      await expectLater(service.getMyOrders(), throwsA(guardFailure));

      // List lọc theo marketOne nhưng server trả đơn thuộc marketTwo.
      nextResponse = (_) => orderPageResponse([
        orderSummaryJson(customerId: f.userId, marketId: marketTwo),
      ]);
      await expectLater(
        service.getMyOrders(marketId: marketOne),
        throwsA(guardFailure),
      );

      // Detail thuộc khách khác (customer_id != f.userId).
      nextResponse = (_) => catalogResponse({
        ...orderSummaryJson(
          id: orderOne,
          customerId: 'user-other',
          includeItemCount: false,
        ),
        'items': [orderItemJson(orderId: orderOne, marketId: marketOne)],
        'status_history': [orderHistoryJson(orderId: orderOne)],
      });
      await expectLater(service.getMyOrder(orderOne), throwsA(guardFailure));

      // Detail lệch orderId so với tham số yêu cầu.
      nextResponse = (_) => catalogResponse({
        ...orderSummaryJson(
          id: orderTwo,
          customerId: f.userId,
          includeItemCount: false,
        ),
        'items': [orderItemJson(orderId: orderTwo)],
        'status_history': [orderHistoryJson(orderId: orderTwo)],
      });
      await expectLater(service.getMyOrder(orderOne), throwsA(guardFailure));

      // Detail có dòng hàng lạc đơn (item.order_id != orderOne).
      nextResponse = (_) => catalogResponse({
        ...orderSummaryJson(
          id: orderOne,
          customerId: f.userId,
          includeItemCount: false,
        ),
        'items': [orderItemJson(orderId: orderTwo, marketId: marketOne)],
        'status_history': [orderHistoryJson(orderId: orderOne)],
      });
      await expectLater(service.getMyOrder(orderOne), throwsA(guardFailure));

      // Detail có dòng hàng lạc chợ (item.market_id != order.market_id).
      nextResponse = (_) => catalogResponse({
        ...orderSummaryJson(
          id: orderOne,
          customerId: f.userId,
          marketId: marketOne,
          includeItemCount: false,
        ),
        'items': [orderItemJson(orderId: orderOne, marketId: marketTwo)],
        'status_history': [orderHistoryJson(orderId: orderOne)],
      });
      await expectLater(service.getMyOrder(orderOne), throwsA(guardFailure));

      // Detail có lịch sử lạc đơn (history.order_id != orderOne).
      nextResponse = (_) => catalogResponse({
        ...orderSummaryJson(
          id: orderOne,
          customerId: f.userId,
          includeItemCount: false,
        ),
        'items': [orderItemJson(orderId: orderOne, marketId: marketOne)],
        'status_history': [orderHistoryJson(orderId: orderTwo)],
      });
      await expectLater(service.getMyOrder(orderOne), throwsA(guardFailure));
    },
  );

  test(
    'Phản hồi đến muộn sau khi logout bị vô hiệu bằng staleSession',
    () async {
      final gate = Completer<http.Response>();
      await f.initialize((r) {
        expect(r.method, 'GET');
        return gate.future;
      });

      final service = OrderReadService(f.client!);
      final pending = service.getMyOrders();
      await f.session.logout();
      gate.complete(
        orderPageResponse([orderSummaryJson(customerId: f.userId)]),
      );

      await expectLater(
        pending,
        throwsA(
          isA<CatalogFailure>().having(
            (e) => e.kind,
            'kind',
            CatalogFailureKind.staleSession,
          ),
        ),
      );
      expect(f.session.status, SessionStatus.signedOut);
    },
  );
}
