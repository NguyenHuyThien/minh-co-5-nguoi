import 'dart:async';

import 'package:dichoho/main_render_ui.dart';
import 'package:dichoho/services/render_ui_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_test_support.dart';
import 'order_read_test_support.dart';

const _mine = '/api/orders/mine';
const _entry = ValueKey('render_tab_orders');

Future<void> _start(
  WidgetTester tester,
  FutureOr<http.Response> Function(http.Request) orders,
) async {
  Future<http.Response> respond(http.Request r) async {
    switch (r.url.path) {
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
        expect(r.method, 'GET');
        expect(r.url.origin, renderUiOrigin.origin);
        expect(r.headers['Authorization'], 'Bearer $fixtureToken');
        expect(r.followRedirects, isFalse);
        return orders(r);
    }
  }

  await tester.pumpWidget(
    buildRenderUi(clientFactory: () => MockClient(respond)),
  );
  await tester.pumpAndSettle();
  await tester.enterText(
    find.byKey(const ValueKey('login_email')),
    userJson()['email'] as String,
  );
  await tester.enterText(
    find.byKey(const ValueKey('login_password')),
    'test-only-value',
  );
  await tester.pumpAndSettle();
  await _tap(tester, find.byKey(const ValueKey('login_submit')));
  await _tap(tester, find.byKey(_entry));
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

http.Response _page(
  http.Request r,
  List<Map<String, dynamic>> rows, {
  int? total,
}) {
  expect(r.url.path, _mine);
  final query = r.url.queryParameters;
  return orderPageResponse(
    rows,
    page: int.parse(query['page']!),
    limit: int.parse(query['limit']!),
    total: total,
  );
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('Chỉ mở GET mine phân trang và chi tiết UUID với Bearer đúng', () async {
    final store = RenderRamTokenStore();
    await store.write(fixtureToken);
    var sent = 0;
    final client = RenderUiHttpClient(
      inner: MockClient((r) async {
        sent++;
        return jsonResponse({});
      }),
      tokens: store,
    );
    addTearDown(client.close);
    final headers = {'Authorization': 'Bearer $fixtureToken'};
    final list = renderUiOrigin.resolve('$_mine?page=1&limit=20');
    final detail = renderUiOrigin.resolve('$_mine/$orderOne');
    await client.get(list, headers: headers);
    await client.get(detail, headers: headers);
    await expectLater(client.get(list), throwsStateError);
    await expectLater(client.post(list, headers: headers), throwsStateError);
    await expectLater(client.patch(detail, headers: headers), throwsStateError);
    for (final path in [
      '$_mine?page=1&limit=20&customerId=other',
      '$_mine?page=1&page=2&limit=20',
      '$_mine?page=0&limit=20',
      '$_mine?page=1&limit=101',
      '$_mine/bad',
      '$_mine/$orderOne?x=1',
      '$_mine/$orderOne/cancel',
      '/api/orders',
    ]) {
      await expectLater(
        client.get(renderUiOrigin.resolve(path), headers: headers),
        throwsStateError,
      );
    }
    expect(sent, 2);
  });

  testWidgets(
    'Đi từ tài khoản vào đơn, kiểm tra dòng mua, lịch sử và quay lại',
    (tester) async {
      final calls = <String>[];
      await _start(tester, (r) {
        calls.add(r.url.path);
        if (r.url.path == _mine) return _page(r, [orderSummaryJson()]);
        expect(r.url.path, '$_mine/$orderOne');
        return jsonResponse({
          'data': {
            ...orderSummaryJson(includeItemCount: false),
            'items': [
              orderItemJson(unitPrice: '150000.50', lineTotal: '300001.00'),
            ],
            'status_history': [orderHistoryJson(note: 'Đã tiếp nhận đơn thử')],
          },
        });
      });
      expect(calls, [_mine]);
      await _tap(tester, find.textContaining('Chợ Bến Thành').first);
      expect(calls, [_mine, '$_mine/$orderOne']);
      final detailScroll = find
          .descendant(
            of: find.byKey(const ValueKey('customer_order_detail_list')),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.textContaining('Thịt heo').first,
        210,
        scrollable: detailScroll,
      );
      expect(find.textContaining('Thịt heo'), findsWidgets);
      expect(find.textContaining('Cắt mỏng'), findsWidgets);
      await tester.scrollUntilVisible(
        find.textContaining('Đã tiếp nhận đơn thử'),
        210,
        scrollable: detailScroll,
      );
      expect(find.textContaining('Đã tiếp nhận đơn thử'), findsWidgets);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.textContaining('Chợ Bến Thành'), findsWidgets);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('api_selected_market')), findsOneWidget);
      await _tap(tester, find.byKey(const ValueKey('render_tab_profile')));
      await _tap(tester, find.byKey(const ValueKey('session_logout')));
      await _tap(tester, find.byKey(const ValueKey('confirm_session_logout')));
      expect(find.byKey(const ValueKey('login_email')), findsOneWidget);
      expect(find.textContaining('Chợ Bến Thành'), findsNothing);
    },
  );

  testWidgets('Phiên hết hạn lúc đọc đơn trả người dùng về đăng nhập', (
    tester,
  ) async {
    await _start(tester, (r) => jsonResponse({}, 401));
    expect(find.byKey(const ValueKey('login_email')), findsOneWidget);
    expect(find.byKey(_entry), findsNothing);
  });

  testWidgets('Lỗi danh sách, thử lại, trống rồi làm mới', (tester) async {
    var count = 0;
    await _start(tester, (r) {
      count++;
      if (count == 1) return jsonResponse({}, 500);
      if (count == 2) return _page(r, []);
      return _page(r, [orderSummaryJson()]);
    });
    await _tap(tester, find.byKey(const ValueKey('customer_orders_retry')));
    expect(find.textContaining('Chưa có đơn hàng'), findsOneWidget);
    await _tap(
      tester,
      find.byKey(const ValueKey('customer_orders_empty_refresh')),
    );
    expect(find.textContaining('Chợ Bến Thành'), findsWidgets);
    expect(count, 3);
  });

  testWidgets('Giữ trang đầu khi lỗi tải thêm và thử lại đúng trang', (
    tester,
  ) async {
    final pages = <String>[];
    await _start(tester, (r) {
      final q = r.url.queryParameters;
      final limit = int.parse(q['limit']!);
      pages.add(q['page']!);
      if (q['page'] == '1') {
        return _page(r, [
          for (var i = 1; i <= limit; i++)
            orderSummaryJson(
              id: '60000000-0000-4000-8000-${i.toString().padLeft(12, "0")}',
              marketName: 'Chợ số $i',
            ),
        ], total: limit + 1);
      }
      if (pages.length == 2) return jsonResponse({}, 503);
      return _page(r, [
        orderSummaryJson(
          id: '60000000-0000-4000-8000-000000000123',
          marketName: 'Chợ trang sau',
        ),
      ], total: limit + 1);
    });
    final scrollable = find
        .descendant(
          of: find.byKey(const ValueKey('customer_order_list')),
          matching: find.byType(Scrollable),
        )
        .first;
    final more = find.byKey(const ValueKey('customer_orders_load_more'));
    await tester.scrollUntilVisible(
      more,
      420,
      scrollable: scrollable,
      maxScrolls: 55,
    );
    await _tap(tester, more);
    await _tap(tester, more);
    expect(pages, ['1', '2', '2']);
    expect(find.textContaining('Chợ trang sau'), findsWidgets);
    expect(more, findsNothing);
    await tester.scrollUntilVisible(
      find.text('Chợ số 1'),
      -420,
      scrollable: scrollable,
      maxScrolls: 55,
    );
    expect(find.text('Chợ số 1'), findsOneWidget);
  });

  testWidgets(
    'Từ chối chi tiết sai chủ rồi thử lại đúng đơn trên màn hình hẹp',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var reads = 0;
      await _start(tester, (r) {
        if (r.url.path == _mine) return _page(r, [orderSummaryJson()]);
        reads++;
        return jsonResponse({
          'data': {
            ...orderSummaryJson(
              customerId: reads == 1 ? 'other' : 'user-1',
              deliveryAddress: reads == 1 ? 'Địa chỉ sai chủ' : 'Nhà thử',
              includeItemCount: false,
            ),
            'items': [orderItemJson()],
            'status_history': [],
          },
        });
      });
      await _tap(tester, find.textContaining('Chợ Bến Thành').first);
      expect(find.textContaining('Địa chỉ sai chủ'), findsNothing);
      await _tap(
        tester,
        find.byKey(const ValueKey('customer_order_detail_retry')),
      );
      expect(find.textContaining('Nhà thử'), findsWidgets);
      expect(reads, 2);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Bỏ phản hồi tải thêm cũ khi làm mới danh sách', (tester) async {
    final pending = Completer<http.Response>();
    var calls = 0;
    await _start(tester, (r) {
      calls++;
      if (calls == 1) {
        return _page(r, [
          orderSummaryJson(),
        ], total: int.parse(r.url.queryParameters['limit']!) + 1);
      }
      if (calls == 2) return pending.future;
      return _page(r, [orderSummaryJson(marketName: 'Chợ vừa cập nhật')]);
    });
    final more = find.byKey(const ValueKey('customer_orders_load_more'));
    await tester.ensureVisible(more);
    await tester.pumpAndSettle();
    await tester.tap(more);
    await tester.pump();
    expect(calls, 2);
    await tester
        .widget<RefreshIndicator>(find.byType(RefreshIndicator))
        .onRefresh();
    await tester.pumpAndSettle();
    expect(find.textContaining('Chợ vừa cập nhật'), findsWidgets);
    pending.complete(
      orderPageResponse(
        [orderSummaryJson(id: orderTwo, marketName: 'Chợ trang cũ')],
        page: 2,
        total: 21,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Chợ trang cũ'), findsNothing);
    expect(calls, 3);
  });

  testWidgets('Đóng chi tiết đang tải và đăng xuất trước lúc phản hồi về', (
    tester,
  ) async {
    final lateResponse = Completer<http.Response>();
    await _start(tester, (r) {
      if (r.url.path == _mine) return _page(r, [orderSummaryJson()]);
      return lateResponse.future;
    });
    final card = find.byKey(const ValueKey('customer_order_$orderOne'));
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    await tester.tap(card);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    expect(find.byKey(const ValueKey('order_detail_skeleton')), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await _tap(tester, find.byKey(const ValueKey('render_tab_profile')));
    await _tap(tester, find.byKey(const ValueKey('session_logout')));
    await _tap(tester, find.byKey(const ValueKey('confirm_session_logout')));
    lateResponse.complete(
      jsonResponse({
        'data': {
          ...orderSummaryJson(deliveryAddress: 'Địa chỉ phiên cũ'),
          'items': [orderItemJson()],
          'status_history': [],
        },
      }),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('login_email')), findsOneWidget);
    expect(find.textContaining('Địa chỉ phiên cũ'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Màn hình hẹp với chữ lớn, đơn dài, tiền lẻ và cập nhật lịch sử',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.45;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final row = orderSummaryJson(
        marketName: 'Chợ nông sản và thực phẩm khu vực phía Tây thành phố',
        subtotal: '300001.50',
        deliveryFee: '10000.25',
        totalAmount: '310001.75',
        status: 'delivering',
        paymentStatus: 'paid',
      );
      var detailReads = 0;
      await _start(tester, (r) {
        if (r.url.path == _mine) return _page(r, [row]);
        detailReads++;
        return jsonResponse({
          'data': {
            ...row,
            'items': [
              orderItemJson(
                productName: 'Cà chua bi hữu cơ đóng gói loại lớn',
                quantity: 1,
                unitPrice: '300001.50',
                lineTotal: '300001.50',
              ),
            ],
            'status_history': [
              orderHistoryJson(
                note: 'Đang chuyển lần $detailReads',
                newStatus: 'delivering',
              ),
            ],
          },
        });
      });
      final order = find.byKey(const ValueKey('customer_order_$orderOne'));
      await _tap(tester, order);
      final scrolling = find
          .descendant(
            of: find.byKey(const ValueKey('customer_order_detail_list')),
            matching: find.byType(Scrollable),
          )
          .first;
      for (final needle in [
        'Cà chua bi',
        '310.001,75 ₫',
        'Đang chuyển lần 1',
      ]) {
        await tester.scrollUntilVisible(
          find.textContaining(needle),
          155,
          scrollable: scrolling,
        );
        expect(find.textContaining(needle), findsWidgets);
        expect(tester.takeException(), isNull);
      }
      await tester
          .widget<RefreshIndicator>(find.byType(RefreshIndicator))
          .onRefresh();
      await tester.pumpAndSettle();
      expect(find.textContaining('Đang chuyển lần 2'), findsWidgets);
      expect(find.textContaining('Đang chuyển lần 1'), findsNothing);
    },
  );

  testWidgets('Chi tiết trả 404, quay lại đúng danh sách', (tester) async {
    await _start(
      tester,
      (r) => r.url.path == _mine
          ? _page(r, [orderSummaryJson()])
          : jsonResponse({}, 404),
    );
    await _tap(tester, find.byKey(const ValueKey('customer_order_$orderOne')));
    expect(find.textContaining('Không tìm thấy'), findsWidgets);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('customer_order_list')), findsOneWidget);
  });

  testWidgets('Làm mới gặp 403 ẩn đơn đã xem khi mất quyền', (tester) async {
    var detailRequests = 0;
    await _start(tester, (r) {
      if (r.url.path == _mine) return _page(r, [orderSummaryJson()]);
      if (++detailRequests == 2) return jsonResponse({}, 403);
      return jsonResponse({
        'data': {
          ...orderSummaryJson(deliveryAddress: 'Địa chỉ của đơn thử'),
          'items': [orderItemJson()],
          'status_history': [],
        },
      });
    });
    await _tap(tester, find.byKey(const ValueKey('customer_order_$orderOne')));
    expect(find.textContaining('Địa chỉ của đơn thử'), findsWidgets);
    await tester
        .widget<RefreshIndicator>(find.byType(RefreshIndicator))
        .onRefresh();
    await tester.pumpAndSettle();
    expect(find.textContaining('Địa chỉ của đơn thử'), findsNothing);
    expect(find.textContaining('không có quyền'), findsWidgets);
  });
}
