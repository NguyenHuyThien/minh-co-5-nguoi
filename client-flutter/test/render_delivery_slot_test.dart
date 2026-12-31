import 'dart:async';
import 'dart:convert';

import 'package:dichoho/main_render_ui.dart';
import 'package:dichoho/screens/customer_order_detail_page.dart';
import 'package:dichoho/screens/customer_order_list_page.dart';
import 'package:dichoho/screens/render_delivery_slot_page.dart';
import 'package:dichoho/screens/render_order_confirm_page.dart';
import 'package:dichoho/utils/render_delivery_slot.dart';
import 'package:dichoho/widgets/customer_order_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_test_support.dart';
import 'catalog_test_support.dart';
import 'order_read_test_support.dart';
import 'session_catalog_test_support.dart';

const _oldOrderNullSlot = '60000000-0000-4000-8000-000000000010';
const _oldOrderCustomSlot = '60000000-0000-4000-8000-000000000011';
const _orderOffsetMatch = '60000000-0000-4000-8000-000000000012';
const _orderHistoryMatch = '60000000-0000-4000-8000-000000000013';
const _orderMicroFallback = '60000000-0000-4000-8000-000000000014';
const _orderMilliFallback = '60000000-0000-4000-8000-000000000017';
const _orderSecondFallback = '60000000-0000-4000-8000-000000000015';
const _orderMinuteFallback = '60000000-0000-4000-8000-000000000018';
const _orderOffHourFallback = '60000000-0000-4000-8000-000000000016';

Map<String, dynamic> _detailResponse({
  String id = orderTwo,
  String? deliverySlot,
  String subtotal = '28000.00',
  String deliveryFee = '0.00',
  String totalAmount = '28000.00',
}) => {
  'data': {
    ...orderSummaryJson(
      id: id,
      marketId: marketOne,
      marketName: 'Chợ Bến Thành',
      deliveryAddress: '42 Lê Lợi, Quận 1',
      deliverySlot: deliverySlot,
      subtotal: subtotal,
      deliveryFee: deliveryFee,
      totalAmount: totalAmount,
      status: 'pending',
      paymentStatus: 'pending',
      includeItemCount: false,
    ),
    'items': [
      {
        ...orderItemJson(
          orderId: id,
          marketId: marketOne,
          productName: 'Cà rốt Đà Lạt',
          unitPrice: subtotal,
          quantity: 1,
          lineTotal: subtotal,
          note: null,
        ),
        'stall_name': 'Rau sạch Lan A01',
      },
    ],
    'status_history': [
      orderHistoryJson(
        orderId: id,
        oldStatus: null,
        newStatus: 'pending',
        note: 'Đơn hàng được tạo',
      ),
    ],
  },
};

http.Response _catalog(http.Request request) {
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
        ...stallJson(id: stallOne, marketId: marketOne),
        'name': 'Rau sạch Lan A01',
      },
    ]);
  }
  if (path == '/api/products/$productOne') {
    return catalogResponse({
      ...productJson(
        id: productOne,
        marketId: marketOne,
        stallId: stallOne,
        name: 'Cà rốt Đà Lạt',
        price: '28000.00',
        stock: 15,
      ),
      'stall_name': 'Rau sạch Lan A01',
    });
  }
  if (path == '/api/products') {
    return productPageResponse([
      {
        ...productJson(
          id: productOne,
          marketId: marketOne,
          stallId: stallOne,
          name: 'Cà rốt Đà Lạt',
          price: '28000.00',
          stock: 15,
        ),
        'stall_name': 'Rau sạch Lan A01',
      },
    ]);
  }
  return jsonResponse({'error': 'Unexpected path $path'}, 404);
}

Future<void> _openConfirm(
  WidgetTester tester, {
  required DateTime Function() now,
  required FutureOr<http.Response> Function(http.Request) handler,
  bool allowOrderCreation = true,
}) async {
  await tester.pumpWidget(
    buildRenderUi(
      allowOrderCreation: allowOrderCreation,
      now: now,
      clientFactory: () => MockClient((r) async => handler(r)),
    ),
  );
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.byKey(const ValueKey('login_email')));
  await tester.enterText(
    find.byKey(const ValueKey('login_email')),
    userJson()['email'] as String,
  );
  await tester.ensureVisible(find.byKey(const ValueKey('login_password')));
  await tester.enterText(
    find.byKey(const ValueKey('login_password')),
    'test-only-value',
  );
  await tester.pumpAndSettle();
  await tapKey(tester, 'login_submit');

  await tapKey(tester, 'api_choose_market');
  final marketCard = find.byKey(const ValueKey('market_$marketOne'));
  if (marketCard.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      marketCard,
      200,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await tapKey(tester, 'market_$marketOne');
  await tapKey(tester, 'render_tab_categories');
  final areaCard = find.byKey(const ValueKey('area_$areaOne'));
  if (areaCard.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      areaCard,
      200,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await tapKey(tester, 'area_$areaOne');
  final stallCard = find.byKey(const ValueKey('stall_$stallOne'));
  if (stallCard.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      stallCard,
      200,
      scrollable: find.byType(Scrollable).first,
    );
  }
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
  final addBtn = find.byKey(const ValueKey('add_to_cart'));
  await tester.scrollUntilVisible(
    addBtn,
    180,
    scrollable: find.byType(Scrollable).first,
  );
  await tapKey(tester, 'add_to_cart');
  await tapKey(tester, 'open_cart');
  await tapKey(tester, 'open_api_order_confirm');
  expect(find.byType(RenderOrderConfirmPage), findsOneWidget);
}

Future<void> _enterAddressAndSubmit(WidgetTester tester) async {
  final addr = find.byKey(const ValueKey('order_delivery_address'));
  await tester.ensureVisible(addr);
  await tester.pumpAndSettle();
  await tester.enterText(addr, '42 Lê Lợi, Quận 1');
  await tester.pumpAndSettle();
  final submit = find.byKey(const ValueKey('submit_api_order'));
  await tester.ensureVisible(submit);
  await tester.pumpAndSettle();
  await tester.tap(submit);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('RenderDeliverySlot biên thời gian UTC+7', () {
    test(
      'Đúng biên 30 phút 07:30:00.000 chọn được, quá 1 ms 07:30:00.001 bị loại',
      () {
        final atCutoff = DateTime.utc(2026, 12, 26, 0, 30, 0, 0);
        final slotsAt = RenderDeliverySlot.availableSlots(atCutoff);
        expect(slotsAt, hasLength(6));
        expect(slotsAt.first.id, '2026-12-26T08:00+07:00');
        expect(slotsAt.first.isoStartUtc, '2026-12-26T01:00:00.000Z');
        expect(
          slotsAt.first.serverStartLabel,
          '26/12/2026 08:00 (giờ Việt Nam)',
        );
        expect(
          slotsAt.first.labelFor(atCutoff),
          'Hôm nay (26/12/2026) · 08:00–10:00 (giờ Việt Nam)',
        );

        final pastCutoff = DateTime.utc(2026, 12, 26, 0, 30, 0, 1);
        final slotsPast = RenderDeliverySlot.availableSlots(pastCutoff);
        expect(slotsPast, hasLength(5));
        expect(slotsPast.first.id, '2026-12-26T10:00+07:00');
        expect(slotsAt.first.isSelectableAt(pastCutoff), isFalse);
      },
    );

    test(
      'Biên 13:30:00 và 13:30:01 UTC+7 chuyển sang chỉ còn khung ngày mai',
      () {
        final at1330 = DateTime.utc(2026, 12, 26, 6, 30, 0);
        final slotsAt = RenderDeliverySlot.availableSlots(at1330);
        expect(slotsAt, hasLength(4));
        expect(slotsAt.first.id, '2026-12-26T14:00+07:00');

        final after1330 = DateTime.utc(2026, 12, 26, 6, 30, 1);
        final slotsAfter = RenderDeliverySlot.availableSlots(after1330);
        expect(slotsAfter, hasLength(3));
        expect(slotsAfter.first.id, '2026-12-27T08:00+07:00');
        expect(
          slotsAfter.first.labelFor(after1330),
          'Ngày mai (27/12/2026) · 08:00–10:00 (giờ Việt Nam)',
        );
      },
    );

    test(
      'Chuyển ngày qua 00:15 UTC+7 (UTC vẫn hôm trước) và giao thừa 31/12 -> 01/01',
      () {
        final earlyVn = DateTime.utc(2026, 12, 25, 17, 15);
        final earlySlots = RenderDeliverySlot.availableSlots(earlyVn);
        expect(earlySlots, hasLength(6));
        expect(earlySlots.first.id, '2026-12-26T08:00+07:00');
        expect(earlySlots.last.id, '2026-12-27T14:00+07:00');

        final newYearEve = DateTime.utc(2026, 12, 31, 16, 45);
        final nySlots = RenderDeliverySlot.availableSlots(newYearEve);
        expect(nySlots, hasLength(3));
        expect(nySlots.map((s) => s.isoStartUtc).toList(), [
          '2027-01-01T01:00:00.000Z',
          '2027-01-01T03:00:00.000Z',
          '2027-01-01T07:00:00.000Z',
        ]);
        expect(
          nySlots.first.labelFor(newYearEve),
          'Ngày mai (01/01/2027) · 08:00–10:00 (giờ Việt Nam)',
        );
      },
    );

    test(
      'Năm nhuận 28/02/2028 -> 29/02/2028 và năm thường 28/02/2026 -> 01/03/2026',
      () {
        final leap = DateTime.utc(2028, 2, 28, 8, 0);
        final leapSlots = RenderDeliverySlot.availableSlots(leap);
        expect(leapSlots.first.id, '2028-02-29T08:00+07:00');

        final normal = DateTime.utc(2026, 2, 28, 8, 0);
        final normalSlots = RenderDeliverySlot.availableSlots(normal);
        expect(normalSlots.first.id, '2026-03-01T08:00+07:00');
      },
    );
  });

  group('Khớp lịch Render trên Chi tiết đơn hàng (UTC, offset, phần lẻ, fallback)', () {
    test(
      'Khớp đúng 08, 10, 14 UTC+7 từ UTC và kể cả đơn lịch sử / tương lai',
      () {
        final cases = <(String, String)>[
          (
            '2026-12-26T01:00:00.000Z',
            '26/12/2026 · 08:00–10:00 (giờ Việt Nam)',
          ),
          (
            '2026-12-26T03:00:00.000Z',
            '26/12/2026 · 10:00–12:00 (giờ Việt Nam)',
          ),
          (
            '2026-12-26T07:00:00.000Z',
            '26/12/2026 · 14:00–16:00 (giờ Việt Nam)',
          ),
          (
            '2026-12-26T01:00:00.000000Z',
            '26/12/2026 · 08:00–10:00 (giờ Việt Nam)',
          ),
          // Đơn lịch sử (kể cả năm nhuận) và đơn ngoài cửa sổ 2 ngày.
          (
            '2024-02-29T01:00:00.000Z',
            '29/02/2024 · 08:00–10:00 (giờ Việt Nam)',
          ),
          (
            '2025-12-31T07:00:00.000Z',
            '31/12/2025 · 14:00–16:00 (giờ Việt Nam)',
          ),
          (
            '2026-01-01T03:00:00.000Z',
            '01/01/2026 · 10:00–12:00 (giờ Việt Nam)',
          ),
          (
            '2027-03-10T03:00:00.000Z',
            '10/03/2027 · 10:00–12:00 (giờ Việt Nam)',
          ),
        ];
        for (final (iso, expected) in cases) {
          final parsed = DateTime.parse(iso);
          final matched = RenderDeliverySlot.tryFromServerTimestamp(parsed);
          expect(matched, isNotNull, reason: iso);
          expect(matched!.windowLabelWithTimezone, expected, reason: iso);
          expect(formatOrderDeliverySlot(parsed), expected, reason: iso);
        }

        // Khớp hai chiều với chính danh sách RenderDeliverySlot.availableSlots.
        final available = RenderDeliverySlot.availableSlots(
          DateTime.utc(2026, 12, 26, 0, 0),
        );
        for (final slot in available) {
          final roundTrip = RenderDeliverySlot.tryFromServerTimestamp(
            DateTime.parse(slot.isoStartUtc),
          );
          expect(roundTrip, slot);
          expect(
            formatOrderDeliverySlot(DateTime.parse(slot.isoStartUtc)),
            slot.windowLabelWithTimezone,
          );
        }
      },
    );

    test(
      'Khớp đúng khi máy chủ trả chuỗi có offset (+07:00, -05:00, +05:30, +09:00, -07:00) hoặc DateTime local',
      () {
        final offsetCases = <(String, String)>[
          (
            '2026-12-26T08:00:00+07:00',
            '26/12/2026 · 08:00–10:00 (giờ Việt Nam)',
          ),
          (
            '2026-12-26T10:00:00+07:00',
            '26/12/2026 · 10:00–12:00 (giờ Việt Nam)',
          ),
          (
            '2026-12-26T14:00:00.000000+07:00',
            '26/12/2026 · 14:00–16:00 (giờ Việt Nam)',
          ),
          // Đổi ngày khi quy từ offset âm sang UTC+7 (gồm giao thừa).
          (
            '2026-12-25T20:00:00-05:00',
            '26/12/2026 · 08:00–10:00 (giờ Việt Nam)',
          ),
          (
            '2026-12-31T20:00:00-05:00',
            '01/01/2027 · 08:00–10:00 (giờ Việt Nam)',
          ),
          // Offset lẻ 30 phút và offset dương lớn hơn +07:00.
          (
            '2026-12-26T06:30:00+05:30',
            '26/12/2026 · 08:00–10:00 (giờ Việt Nam)',
          ),
          (
            '2026-12-26T12:00:00+09:00',
            '26/12/2026 · 10:00–12:00 (giờ Việt Nam)',
          ),
          (
            '2026-12-26T00:00:00-07:00',
            '26/12/2026 · 14:00–16:00 (giờ Việt Nam)',
          ),
        ];
        for (final (iso, expected) in offsetCases) {
          final parsed = DateTime.parse(iso);
          final matched = RenderDeliverySlot.tryFromServerTimestamp(parsed);
          expect(matched, isNotNull, reason: iso);
          expect(formatOrderDeliverySlot(parsed), expected, reason: iso);
        }

        // DateTime local (không phải UTC) vẫn đổi sang UTC+7 chính xác.
        final localSlot = DateTime.utc(2026, 12, 26, 1, 0).toLocal();
        expect(
          formatOrderDeliverySlot(localSlot),
          '26/12/2026 · 08:00–10:00 (giờ Việt Nam)',
        );
      },
    );

    test(
      'Bất kỳ phần lẻ phút, giây, mili giây hoặc micro giây khác 0 đều fallback giờ server cũ',
      () {
        final fractionalCases = <(DateTime, String, String)>[
          (
            DateTime.parse('2026-12-26T01:01:00Z'),
            '26/12/2026 08:01 (giờ Việt Nam)',
            'minute != 0 (08:01 UTC+7)',
          ),
          (
            DateTime.parse('2026-12-26T10:30:00+07:00'),
            '26/12/2026 10:30 (giờ Việt Nam)',
            'minute != 0 (10:30 +07:00)',
          ),
          (
            DateTime.parse('2026-12-26T07:59:00Z'),
            '26/12/2026 14:59 (giờ Việt Nam)',
            'minute != 0 (14:59 UTC+7)',
          ),
          (
            DateTime.parse('2026-12-26T01:00:01Z'),
            '26/12/2026 08:00 (giờ Việt Nam)',
            'second != 0 (08:00:01 UTC+7)',
          ),
          (
            DateTime.parse('2026-12-26T10:00:59+07:00'),
            '26/12/2026 10:00 (giờ Việt Nam)',
            'second != 0 (10:00:59 +07:00)',
          ),
          (
            DateTime.parse('2026-12-26T07:00:01Z'),
            '26/12/2026 14:00 (giờ Việt Nam)',
            'second != 0 (14:00:01 UTC+7)',
          ),
          (
            DateTime.parse('2026-12-26T01:00:00.001Z'),
            '26/12/2026 08:00 (giờ Việt Nam)',
            'millisecond != 0 (08:00:00.001 UTC+7)',
          ),
          (
            DateTime.parse('2026-12-26T03:00:00.500Z'),
            '26/12/2026 10:00 (giờ Việt Nam)',
            'millisecond != 0 (10:00:00.500 UTC+7)',
          ),
          (
            DateTime.parse('2026-12-26T14:00:00.001+07:00'),
            '26/12/2026 14:00 (giờ Việt Nam)',
            'millisecond != 0 (14:00:00.001 +07:00)',
          ),
          (
            DateTime.parse('2026-12-26T01:00:00.000001Z'),
            '26/12/2026 08:00 (giờ Việt Nam)',
            'microsecond != 0 (08:00:00.000001 UTC)',
          ),
          (
            DateTime.parse('2026-12-26T10:00:00.000001+07:00'),
            '26/12/2026 10:00 (giờ Việt Nam)',
            'microsecond != 0 (10:00:00.000001 +07:00)',
          ),
          (
            DateTime.utc(2026, 12, 26, 7, 0, 0, 0, 1),
            '26/12/2026 14:00 (giờ Việt Nam)',
            'microsecond != 0 (14:00:00.000001 DateTime.utc)',
          ),
          (
            DateTime.parse('2026-12-25T20:00:00.000001-05:00'),
            '26/12/2026 08:00 (giờ Việt Nam)',
            'microsecond != 0 với offset âm',
          ),
        ];
        for (final (at, expectedFallback, reason) in fractionalCases) {
          expect(
            RenderDeliverySlot.tryFromServerTimestamp(at),
            isNull,
            reason: reason,
          );
          expect(formatOrderDeliverySlot(at), expectedFallback, reason: reason);
        }
      },
    );

    test(
      'Ngoài giờ 08/10/14 UTC+7 (kể cả 08Z/10Z/14Z và giờ kết thúc 12/16) fallback cũ; null giữ Chưa chọn khung giờ',
      () {
        for (var hourVn = 0; hourVn < 24; hourVn++) {
          final atUtc = DateTime.utc(
            2026,
            12,
            26,
            hourVn,
          ).subtract(RenderDeliverySlot.vietnamOffset);
          final matched = RenderDeliverySlot.tryFromServerTimestamp(atUtc);
          if (RenderDeliverySlot.defaultStartHoursVn.contains(hourVn)) {
            expect(matched, isNotNull, reason: 'hourVn=$hourVn');
            final endHour = (hourVn + 2).toString().padLeft(2, '0');
            final startHour = hourVn.toString().padLeft(2, '0');
            expect(
              formatOrderDeliverySlot(atUtc),
              '26/12/2026 · $startHour:00–$endHour:00 (giờ Việt Nam)',
            );
          } else {
            expect(matched, isNull, reason: 'hourVn=$hourVn');
            expect(
              formatOrderDeliverySlot(atUtc),
              formatOrderDateTime(atUtc, showTimezone: true),
              reason: 'hourVn=$hourVn',
            );
          }
        }

        // Giờ 08/10/14 theo UTC (tức 15/17/21 theo UTC+7) không được khớp nhầm.
        expect(
          formatOrderDeliverySlot(DateTime.parse('2026-12-26T08:00:00Z')),
          '26/12/2026 15:00 (giờ Việt Nam)',
        );
        expect(
          formatOrderDeliverySlot(DateTime.parse('2026-12-26T10:00:00Z')),
          '26/12/2026 17:00 (giờ Việt Nam)',
        );
        expect(
          formatOrderDeliverySlot(DateTime.parse('2026-12-26T14:00:00Z')),
          '26/12/2026 21:00 (giờ Việt Nam)',
        );

        expect(formatOrderDeliverySlot(null), 'Chưa chọn khung giờ');
      },
    );
  });

  testWidgets(
    'Bắt buộc chọn khung giờ: chưa chọn chặn gửi 0 POST, đúng biên 30 phút 07:30:00 được gửi đúng giờ bắt đầu',
    (tester) async {
      // Đúng biên 30 phút cho khung 08:00–10:00 hôm nay (07:30:00.000 UTC+7).
      final exact30Min = DateTime.utc(2026, 12, 26, 0, 30, 0, 0);
      var postCalls = 0;
      Map<String, dynamic>? sentBody;

      await _openConfirm(
        tester,
        now: () => exact30Min,
        handler: (r) {
          if (r.method == 'POST' && r.url.path == '/api/orders') {
            postCalls++;
            sentBody =
                jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
            return jsonResponse(
              _detailResponse(deliverySlot: '2026-12-26T01:00:00.000Z'),
              201,
            );
          }
          if (r.method == 'GET' && r.url.path == '/api/orders/mine') {
            return orderPageResponse([
              orderSummaryJson(
                id: orderTwo,
                marketId: marketOne,
                marketName: 'Chợ Bến Thành',
                deliveryAddress: '42 Lê Lợi, Quận 1',
                deliverySlot: '2026-12-26T01:00:00.000Z',
                subtotal: '28000.00',
                deliveryFee: '0.00',
                totalAmount: '28000.00',
                itemCount: 1,
              ),
            ]);
          }
          if (r.method == 'GET' && r.url.path == '/api/orders/mine/$orderTwo') {
            return jsonResponse(
              _detailResponse(deliverySlot: '2026-12-26T01:00:00.000Z'),
            );
          }
          return _catalog(r);
        },
      );

      expect(find.text('Chưa chọn khung giờ giao (bắt buộc)'), findsOneWidget);
      expect(find.byKey(const ValueKey('clear_delivery_slot')), findsNothing);

      // Bấm gửi khi chưa chọn khung giờ -> chặn cục bộ, 0 POST, không khóa guard.
      await _enterAddressAndSubmit(tester);
      expect(postCalls, 0);
      expect(
        find.byKey(const ValueKey('order_submit_local_error')),
        findsOneWidget,
      );
      expect(find.textContaining('Vui lòng chọn khung giờ'), findsOneWidget);

      // Mở bộ chọn -> không có tùy chọn bỏ trống / Giao sớm nhất; Back giữ nguyên chưa chọn.
      await tapKey(tester, 'open_delivery_slot_picker');
      expect(find.byType(RenderDeliverySlotPage), findsOneWidget);
      expect(find.byKey(const ValueKey('slot_option_asap')), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Chưa chọn khung giờ giao (bắt buộc)'), findsOneWidget);

      // Chọn khung 08:00–10:00 tại đúng biên 07:30:00 -> được phép gửi!
      await tapKey(tester, 'open_delivery_slot_picker');
      await tapKey(tester, 'slot_option_2026-12-26T08:00+07:00');
      expect(
        find.text('Hôm nay (26/12/2026) · 08:00–10:00 (giờ Việt Nam)'),
        findsOneWidget,
      );
      expect(
        find.text('Bắt đầu giao: 26/12/2026 08:00 (giờ Việt Nam)'),
        findsOneWidget,
      );

      await _enterAddressAndSubmit(tester);
      expect(postCalls, 1);
      expect(sentBody!['deliverySlot'], '2026-12-26T01:00:00.000Z');

      expect(find.byType(CustomerOrderListPage), findsOneWidget);
      expect(
        tester
            .widget<Text>(
              find.byKey(const ValueKey('highlighted_order_delivery_slot')),
            )
            .data,
        'Khung giờ giao máy chủ ghi nhận: 26/12/2026 · 08:00–10:00 (giờ Việt Nam)',
      );
      expect(
        find.textContaining('26/12/2026 08:00 (giờ Việt Nam)'),
        findsNothing,
      );
      await tapKey(tester, 'open_highlighted_order_detail');
      expect(find.byType(CustomerOrderDetailPage), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('customer_order_delivery_slot')),
          matching: find.text('26/12/2026 · 08:00–10:00 (giờ Việt Nam)'),
        ),
        findsOneWidget,
      );
      expect(find.text('26/12/2026 08:00 (giờ Việt Nam)'), findsNothing);
    },
  );

  testWidgets(
    'Chi tiết đơn cũ (null và giờ lẻ) và đơn mới (khung chuẩn / server đổi mốc) hiển thị đúng UTC+7',
    (tester) async {
      final currentNow = DateTime.utc(2026, 12, 26, 0, 20);
      await _openConfirm(
        tester,
        now: () => currentNow,
        handler: (r) {
          if (r.method == 'POST' && r.url.path == '/api/orders') {
            return jsonResponse(
              _detailResponse(
                id: orderTwo,
                deliverySlot: '2026-12-26T07:00:00.000Z',
              ),
              201,
            );
          }
          if (r.method == 'GET' && r.url.path == '/api/orders/mine') {
            return orderPageResponse([
              orderSummaryJson(
                id: orderTwo,
                marketId: marketOne,
                deliverySlot: '2026-12-26T07:00:00.000Z',
                subtotal: '28000.00',
                deliveryFee: '0.00',
                totalAmount: '28000.00',
                itemCount: 1,
              ),
              orderSummaryJson(
                id: _oldOrderNullSlot,
                marketId: marketOne,
                deliverySlot: null,
                subtotal: '18000.00',
                deliveryFee: '0.00',
                totalAmount: '18000.00',
                itemCount: 1,
              ),
              orderSummaryJson(
                id: _oldOrderCustomSlot,
                marketId: marketOne,
                deliverySlot: '2026-12-20T09:30:00.000Z',
                subtotal: '50000.00',
                deliveryFee: '0.00',
                totalAmount: '50000.00',
                itemCount: 1,
              ),
            ]);
          }
          if (r.method == 'GET' && r.url.path == '/api/orders/mine/$orderTwo') {
            return jsonResponse(
              _detailResponse(
                id: orderTwo,
                deliverySlot: '2026-12-26T07:00:00.000Z',
              ),
            );
          }
          if (r.method == 'GET' &&
              r.url.path == '/api/orders/mine/$_oldOrderNullSlot') {
            return jsonResponse(
              _detailResponse(id: _oldOrderNullSlot, deliverySlot: null),
            );
          }
          if (r.method == 'GET' &&
              r.url.path == '/api/orders/mine/$_oldOrderCustomSlot') {
            return jsonResponse(
              _detailResponse(
                id: _oldOrderCustomSlot,
                deliverySlot: '2026-12-20T09:30:00.000Z',
              ),
            );
          }
          return _catalog(r);
        },
      );

      // Chọn 10:00 nhưng server trả 14:00 -> ưu tiên mốc server trả.
      await tapKey(tester, 'open_delivery_slot_picker');
      await tapKey(tester, 'slot_option_2026-12-26T10:00+07:00');
      await _enterAddressAndSubmit(tester);
      expect(
        tester
            .widget<Text>(
              find.byKey(const ValueKey('highlighted_order_delivery_slot')),
            )
            .data,
        'Khung giờ giao máy chủ ghi nhận: 26/12/2026 · 14:00–16:00 (giờ Việt Nam)',
      );
      expect(find.textContaining('10:00–12:00'), findsNothing);
      expect(
        find.textContaining('26/12/2026 14:00 (giờ Việt Nam)'),
        findsNothing,
      );
      await tapKey(tester, 'open_highlighted_order_detail');
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('customer_order_delivery_slot')),
          matching: find.text('26/12/2026 · 14:00–16:00 (giờ Việt Nam)'),
        ),
        findsOneWidget,
      );
      expect(find.text('26/12/2026 14:00 (giờ Việt Nam)'), findsNothing);

      // Quay về danh sách, mở đơn cũ có delivery_slot = null.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      final listScroll = find
          .descendant(
            of: find.byKey(const ValueKey('customer_order_list')),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('customer_order_$_oldOrderNullSlot')),
        220,
        scrollable: listScroll,
      );
      await tapKey(tester, 'customer_order_$_oldOrderNullSlot');
      expect(find.text('Chưa chọn khung giờ'), findsOneWidget);

      // Quay về danh sách, mở đơn cũ có delivery_slot giờ lẻ 09:30Z -> 16:30 (giờ Việt Nam).
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('customer_order_$_oldOrderCustomSlot')),
        220,
        scrollable: listScroll,
      );
      await tapKey(tester, 'customer_order_$_oldOrderCustomSlot');
      expect(find.text('20/12/2026 16:30 (giờ Việt Nam)'), findsOneWidget);
    },
  );

  testWidgets(
    'Khung giờ quá ngưỡng 30 phút trong lúc mở bộ chọn bị chặn và làm mới danh sách',
    (tester) async {
      var currentNow = DateTime.utc(2026, 12, 26, 0, 29, 0);
      await _openConfirm(tester, now: () => currentNow, handler: _catalog);

      await tapKey(tester, 'open_delivery_slot_picker');
      expect(
        find.byKey(const ValueKey('slot_option_2026-12-26T08:00+07:00')),
        findsOneWidget,
      );

      currentNow = DateTime.utc(2026, 12, 26, 0, 30, 0, 1);
      await tapKey(tester, 'slot_option_2026-12-26T08:00+07:00');
      expect(find.byType(RenderDeliverySlotPage), findsOneWidget);
      expect(find.textContaining('vừa hết hạn chọn'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('slot_option_2026-12-26T08:00+07:00')),
        findsNothing,
      );
    },
  );

  testWidgets('Bộ chọn giải thích khi khung cuối hôm nay hết hạn', (
    tester,
  ) async {
    var currentNow = DateTime.utc(2026, 12, 26, 6, 30);
    final lastSlotToday = find.byKey(
      const ValueKey('slot_option_2026-12-26T14:00+07:00'),
    );
    final notice = find.textContaining('Hôm nay đã hết khung giờ có thể đặt');
    await _openConfirm(tester, now: () => currentNow, handler: _catalog);

    await tapKey(tester, 'open_delivery_slot_picker');
    expect(lastSlotToday, findsOneWidget);
    expect(notice, findsNothing);

    currentNow = DateTime.utc(2026, 12, 26, 6, 31);
    await tapKey(tester, 'slot_option_2026-12-26T14:00+07:00');
    expect(find.byType(RenderDeliverySlotPage), findsOneWidget);
    expect(find.textContaining('vừa hết hạn chọn'), findsOneWidget);
    expect(lastSlotToday, findsNothing);
    expect(notice, findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tapKey(tester, 'open_delivery_slot_picker');
    expect(notice, findsOneWidget);
    expect(
      find.byKey(const ValueKey('slot_option_2026-12-27T08:00+07:00')),
      findsOneWidget,
    );
  });

  testWidgets(
    'Lúc xác nhận còn ít hơn 30 phút (07:30:00.001): chặn gửi 0 POST, bắt chọn lại rồi gửi được khung mới',
    (tester) async {
      var currentNow = DateTime.utc(2026, 12, 26, 0, 30, 0, 0); // 07:30:00.000
      var postCalls = 0;
      Map<String, dynamic>? sentBody;

      await _openConfirm(
        tester,
        now: () => currentNow,
        handler: (r) {
          if (r.method == 'POST' && r.url.path == '/api/orders') {
            postCalls++;
            sentBody =
                jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
            return jsonResponse(
              _detailResponse(deliverySlot: '2026-12-26T03:00:00.000Z'),
              201,
            );
          }
          if (r.method == 'GET' && r.url.path == '/api/orders/mine') {
            return orderPageResponse([
              orderSummaryJson(
                id: orderTwo,
                marketId: marketOne,
                deliverySlot: '2026-12-26T03:00:00.000Z',
                subtotal: '28000.00',
                deliveryFee: '0.00',
                totalAmount: '28000.00',
                itemCount: 1,
              ),
            ]);
          }
          return _catalog(r);
        },
      );

      await tapKey(tester, 'open_delivery_slot_picker');
      await tapKey(tester, 'slot_option_2026-12-26T08:00+07:00');

      // Quá 1 ms -> còn ít hơn 30 phút -> phải chặn 0 POST và yêu cầu chọn lại.
      currentNow = DateTime.utc(2026, 12, 26, 0, 30, 0, 1);
      await _enterAddressAndSubmit(tester);
      expect(postCalls, 0);
      expect(find.byType(RenderOrderConfirmPage), findsOneWidget);
      expect(
        find.byKey(const ValueKey('order_submit_local_error')),
        findsOneWidget,
      );
      expect(find.textContaining('ít hơn 30 phút'), findsOneWidget);
      expect(find.text('Chưa chọn khung giờ giao (bắt buộc)'), findsOneWidget);

      // Chọn lại khung 10:00–12:00 hợp lệ rồi gửi thành công.
      await tapKey(tester, 'open_delivery_slot_picker');
      await tapKey(tester, 'slot_option_2026-12-26T10:00+07:00');
      await _enterAddressAndSubmit(tester);
      expect(postCalls, 1);
      expect(sentBody!['deliverySlot'], '2026-12-26T03:00:00.000Z');
      expect(find.byType(CustomerOrderListPage), findsOneWidget);
    },
  );

  testWidgets(
    'Chọn khung giờ và xác nhận ổn định trên màn hẹp 320x568 chữ 145%',
    (tester) async {
      setSmallScreen(tester);
      tester.platformDispatcher.textScaleFactorTestValue = 1.45;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final currentNow = DateTime.utc(2026, 12, 26, 0, 20);

      await _openConfirm(
        tester,
        now: () => currentNow,
        handler: (r) {
          if (r.method == 'POST' && r.url.path == '/api/orders') {
            return jsonResponse(
              _detailResponse(deliverySlot: '2026-12-26T03:00:00.000Z'),
              201,
            );
          }
          if (r.method == 'GET' && r.url.path == '/api/orders/mine') {
            return orderPageResponse([
              orderSummaryJson(
                id: orderTwo,
                marketId: marketOne,
                deliverySlot: '2026-12-26T03:00:00.000Z',
                subtotal: '28000.00',
                deliveryFee: '0.00',
                totalAmount: '28000.00',
                itemCount: 1,
              ),
            ]);
          }
          if (r.method == 'GET' && r.url.path == '/api/orders/mine/$orderTwo') {
            return jsonResponse(
              _detailResponse(deliverySlot: '2026-12-26T03:00:00.000Z'),
            );
          }
          return _catalog(r);
        },
      );

      final pickBtn = find.byKey(const ValueKey('open_delivery_slot_picker'));
      await tester.ensureVisible(pickBtn);
      await tester.pumpAndSettle();
      await tapKey(tester, 'open_delivery_slot_picker');
      final slotTile = find.byKey(
        const ValueKey('slot_option_2026-12-26T10:00+07:00'),
      );
      await tester.scrollUntilVisible(
        slotTile,
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await tapKey(tester, 'slot_option_2026-12-26T10:00+07:00');
      await _enterAddressAndSubmit(tester);
      expect(find.byType(CustomerOrderListPage), findsOneWidget);
      expect(
        tester
            .widget<Text>(
              find.byKey(const ValueKey('highlighted_order_delivery_slot')),
            )
            .data,
        'Khung giờ giao máy chủ ghi nhận: 26/12/2026 · 10:00–12:00 (giờ Việt Nam)',
      );
      expect(
        find.textContaining('26/12/2026 10:00 (giờ Việt Nam)'),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
      await tapKey(tester, 'open_highlighted_order_detail');
      expect(find.byType(CustomerOrderDetailPage), findsOneWidget);
      final detailScroll = find
          .descendant(
            of: find.byKey(const ValueKey('customer_order_detail_list')),
            matching: find.byType(Scrollable),
          )
          .first;
      final slotRow = find.byKey(
        const ValueKey('customer_order_delivery_slot'),
      );
      await tester.scrollUntilVisible(slotRow, 160, scrollable: detailScroll);
      expect(
        find.descendant(
          of: slotRow,
          matching: find.text('26/12/2026 · 10:00–12:00 (giờ Việt Nam)'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Chi tiết đơn hàng Render hiển thị đúng khung 2 giờ (offset, đơn lịch sử) và fallback (phần lẻ, ngoài lịch, null)',
    (tester) async {
      final ordersById = <String, String?>{
        _orderOffsetMatch:
            '2026-12-25T22:00:00-05:00', // 26/12/2026 10:00 UTC+7
        _orderHistoryMatch:
            '2024-02-29T07:00:00.000Z', // 29/02/2024 14:00 UTC+7
        _orderMicroFallback:
            '2026-12-26T01:00:00.000001Z', // 08:00:00.000001 UTC+7
        _orderMilliFallback: '2026-12-26T07:00:00.001Z', // 14:00:00.001 UTC+7
        _orderSecondFallback: '2026-12-26T10:00:01+07:00', // 10:00:01 UTC+7
        _orderMinuteFallback: '2026-12-26T01:01:00.000Z', // 08:01 UTC+7
        _orderOffHourFallback:
            '2026-12-20T05:00:00.000Z', // 12:00 UTC+7 (ngoài lịch)
        _oldOrderNullSlot: null,
      };
      final expectedLabels = <String, String>{
        _orderOffsetMatch: '26/12/2026 · 10:00–12:00 (giờ Việt Nam)',
        _orderHistoryMatch: '29/02/2024 · 14:00–16:00 (giờ Việt Nam)',
        _orderMicroFallback: '26/12/2026 08:00 (giờ Việt Nam)',
        _orderMilliFallback: '26/12/2026 14:00 (giờ Việt Nam)',
        _orderSecondFallback: '26/12/2026 10:00 (giờ Việt Nam)',
        _orderMinuteFallback: '26/12/2026 08:01 (giờ Việt Nam)',
        _orderOffHourFallback: '20/12/2026 12:00 (giờ Việt Nam)',
        _oldOrderNullSlot: 'Chưa chọn khung giờ',
      };

      await tester.pumpWidget(
        buildRenderUi(
          now: () => DateTime.utc(2026, 12, 26, 0, 20),
          clientFactory: () => MockClient((r) async {
            if (r.method == 'GET' && r.url.path == '/api/orders/mine') {
              return orderPageResponse([
                for (final entry in ordersById.entries)
                  orderSummaryJson(
                    id: entry.key,
                    marketId: marketOne,
                    deliverySlot: entry.value,
                    subtotal: '28000.00',
                    deliveryFee: '0.00',
                    totalAmount: '28000.00',
                    itemCount: 1,
                  ),
              ]);
            }
            for (final entry in ordersById.entries) {
              if (r.method == 'GET' &&
                  r.url.path == '/api/orders/mine/${entry.key}') {
                return jsonResponse(
                  _detailResponse(id: entry.key, deliverySlot: entry.value),
                );
              }
            }
            return _catalog(r);
          }),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('login_email')));
      await tester.enterText(
        find.byKey(const ValueKey('login_email')),
        userJson()['email'] as String,
      );
      await tester.ensureVisible(find.byKey(const ValueKey('login_password')));
      await tester.enterText(
        find.byKey(const ValueKey('login_password')),
        'test-only-value',
      );
      await tester.pumpAndSettle();
      await tapKey(tester, 'login_submit');
      await tapKey(tester, 'render_tab_orders');
      expect(find.byType(CustomerOrderListPage), findsOneWidget);

      final listScroll = find
          .descendant(
            of: find.byKey(const ValueKey('customer_order_list')),
            matching: find.byType(Scrollable),
          )
          .first;

      for (final entry in expectedLabels.entries) {
        final cardFinder = find.byKey(ValueKey('customer_order_${entry.key}'));
        await tester.scrollUntilVisible(
          cardFinder,
          200,
          scrollable: listScroll,
        );
        await tapKey(tester, 'customer_order_${entry.key}');
        expect(find.byType(CustomerOrderDetailPage), findsOneWidget);
        final slotRow = find.byKey(
          const ValueKey('customer_order_delivery_slot'),
        );
        expect(slotRow, findsOneWidget);
        expect(
          find.descendant(of: slotRow, matching: find.text(entry.value)),
          findsOneWidget,
          reason: 'Order ${entry.key} kỳ vọng "${entry.value}"',
        );
        if (entry.key == _orderMicroFallback ||
            entry.key == _orderMinuteFallback) {
          expect(
            find.descendant(
              of: slotRow,
              matching: find.textContaining('08:00–10:00'),
            ),
            findsNothing,
          );
        }
        if (entry.key == _orderMilliFallback) {
          expect(
            find.descendant(
              of: slotRow,
              matching: find.textContaining('14:00–16:00'),
            ),
            findsNothing,
          );
        }
        if (entry.key == _orderSecondFallback) {
          expect(
            find.descendant(
              of: slotRow,
              matching: find.textContaining('10:00–12:00'),
            ),
            findsNothing,
          );
        }
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
    },
  );

  group('Banner đặt thành công Đơn hàng của tôi (formatOrderDeliverySlot)', () {
    for (final slotCase in const [
      (
        'slot_option_2026-12-26T08:00+07:00',
        '2026-12-26T01:00:00.000Z',
        '26/12/2026 · 08:00–10:00 (giờ Việt Nam)',
      ),
      (
        'slot_option_2026-12-26T10:00+07:00',
        '2026-12-26T03:00:00.000Z',
        '26/12/2026 · 10:00–12:00 (giờ Việt Nam)',
      ),
      (
        'slot_option_2026-12-26T14:00+07:00',
        '2026-12-26T07:00:00.000Z',
        '26/12/2026 · 14:00–16:00 (giờ Việt Nam)',
      ),
    ]) {
      final (slotKey, serverIso, expectedWindow) = slotCase;
      testWidgets(
        'Banner hiển thị đủ khung 2 giờ $expectedWindow khớp Chi tiết đơn',
        (tester) async {
          final currentNow = DateTime.utc(2026, 12, 26, 0, 20);
          await _openConfirm(
            tester,
            now: () => currentNow,
            handler: (r) {
              if (r.method == 'POST' && r.url.path == '/api/orders') {
                return jsonResponse(
                  _detailResponse(id: orderTwo, deliverySlot: serverIso),
                  201,
                );
              }
              if (r.method == 'GET' && r.url.path == '/api/orders/mine') {
                return orderPageResponse([
                  orderSummaryJson(
                    id: orderTwo,
                    marketId: marketOne,
                    deliverySlot: serverIso,
                    subtotal: '28000.00',
                    deliveryFee: '0.00',
                    totalAmount: '28000.00',
                    itemCount: 1,
                  ),
                ]);
              }
              if (r.method == 'GET' &&
                  r.url.path == '/api/orders/mine/$orderTwo') {
                return jsonResponse(
                  _detailResponse(id: orderTwo, deliverySlot: serverIso),
                );
              }
              return _catalog(r);
            },
          );

          await tapKey(tester, 'open_delivery_slot_picker');
          await tapKey(tester, slotKey);
          await _enterAddressAndSubmit(tester);

          expect(find.byType(CustomerOrderListPage), findsOneWidget);
          expect(
            find.byKey(const ValueKey('highlighted_order_found_banner')),
            findsOneWidget,
          );
          expect(
            tester
                .widget<Text>(
                  find.byKey(const ValueKey('highlighted_order_delivery_slot')),
                )
                .data,
            'Khung giờ giao máy chủ ghi nhận: $expectedWindow',
          );

          await tapKey(tester, 'open_highlighted_order_detail');
          expect(find.byType(CustomerOrderDetailPage), findsOneWidget);
          expect(
            find.descendant(
              of: find.byKey(const ValueKey('customer_order_delivery_slot')),
              matching: find.text(expectedWindow),
            ),
            findsOneWidget,
          );
        },
      );
    }

    for (final fallbackCase in const [
      (
        'giờ ngoài lịch 16:30',
        '2026-12-26T09:30:00.000Z',
        '26/12/2026 16:30 (giờ Việt Nam)',
        true,
      ),
      (
        'phần lẻ micro giây tại 08:00',
        '2026-12-26T01:00:00.000001Z',
        '26/12/2026 08:00 (giờ Việt Nam)',
        true,
      ),
      (
        'delivery_slot null ở banner chưa thấy trang đầu',
        null,
        'Chưa chọn khung giờ',
        false,
      ),
    ]) {
      final (label, serverIso, expectedText, presentInMine) = fallbackCase;
      testWidgets('Banner fallback đúng cho $label', (tester) async {
        final currentNow = DateTime.utc(2026, 12, 26, 0, 20);
        await _openConfirm(
          tester,
          now: () => currentNow,
          handler: (r) {
            if (r.method == 'POST' && r.url.path == '/api/orders') {
              return jsonResponse(
                _detailResponse(id: orderTwo, deliverySlot: serverIso),
                201,
              );
            }
            if (r.method == 'GET' && r.url.path == '/api/orders/mine') {
              return orderPageResponse(
                presentInMine
                    ? [
                        orderSummaryJson(
                          id: orderTwo,
                          marketId: marketOne,
                          deliverySlot: serverIso,
                          subtotal: '28000.00',
                          deliveryFee: '0.00',
                          totalAmount: '28000.00',
                          itemCount: 1,
                        ),
                      ]
                    : const [],
              );
            }
            if (r.method == 'GET' &&
                r.url.path == '/api/orders/mine/$orderTwo') {
              return jsonResponse(
                _detailResponse(id: orderTwo, deliverySlot: serverIso),
              );
            }
            return _catalog(r);
          },
        );

        await tapKey(tester, 'open_delivery_slot_picker');
        await tapKey(tester, 'slot_option_2026-12-26T08:00+07:00');
        await _enterAddressAndSubmit(tester);

        expect(find.byType(CustomerOrderListPage), findsOneWidget);
        expect(
          find.byKey(
            ValueKey(
              presentInMine
                  ? 'highlighted_order_found_banner'
                  : 'highlighted_order_missing_banner',
            ),
          ),
          findsOneWidget,
        );
        final bannerSlotText = tester
            .widget<Text>(
              find.byKey(const ValueKey('highlighted_order_delivery_slot')),
            )
            .data;
        expect(
          bannerSlotText,
          'Khung giờ giao máy chủ ghi nhận: $expectedText',
        );
        expect(bannerSlotText, isNot(contains('08:00–10:00')));

        await tapKey(tester, 'open_highlighted_order_detail');
        expect(find.byType(CustomerOrderDetailPage), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('customer_order_delivery_slot')),
            matching: find.text(expectedText),
          ),
          findsOneWidget,
        );
      });
    }

    testWidgets(
      'Banner giữ đúng tiền và khung giờ máy chủ đổi khác lựa chọn trên màn hẹp 320x568 chữ 145% không tràn',
      (tester) async {
        setSmallScreen(tester);
        tester.platformDispatcher.textScaleFactorTestValue = 1.45;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final currentNow = DateTime.utc(2026, 12, 26, 0, 20);

        // Giỏ tạm tính 28.000 ₫ + phí dự kiến 0 ₫, khách chọn 08:00–10:00;
        // máy chủ trả 31.500,50 ₫ + phí 15.000 ₫ = 46.500,50 ₫ và mốc 14:00–16:00.
        await _openConfirm(
          tester,
          now: () => currentNow,
          handler: (r) {
            if (r.method == 'POST' && r.url.path == '/api/orders') {
              return jsonResponse(
                _detailResponse(
                  id: orderTwo,
                  deliverySlot: '2026-12-26T07:00:00.000Z',
                  subtotal: '31500.50',
                  deliveryFee: '15000.00',
                  totalAmount: '46500.50',
                ),
                201,
              );
            }
            if (r.method == 'GET' && r.url.path == '/api/orders/mine') {
              return orderPageResponse([
                orderSummaryJson(
                  id: orderTwo,
                  marketId: marketOne,
                  deliverySlot: '2026-12-26T07:00:00.000Z',
                  subtotal: '31500.50',
                  deliveryFee: '15000.00',
                  totalAmount: '46500.50',
                  itemCount: 1,
                ),
              ]);
            }
            if (r.method == 'GET' &&
                r.url.path == '/api/orders/mine/$orderTwo') {
              return jsonResponse(
                _detailResponse(
                  id: orderTwo,
                  deliverySlot: '2026-12-26T07:00:00.000Z',
                  subtotal: '31500.50',
                  deliveryFee: '15000.00',
                  totalAmount: '46500.50',
                ),
              );
            }
            return _catalog(r);
          },
        );

        final pickBtn = find.byKey(const ValueKey('open_delivery_slot_picker'));
        await tester.ensureVisible(pickBtn);
        await tester.pumpAndSettle();
        await tapKey(tester, 'open_delivery_slot_picker');
        final slot08 = find.byKey(
          const ValueKey('slot_option_2026-12-26T08:00+07:00'),
        );
        await tester.scrollUntilVisible(
          slot08,
          180,
          scrollable: find.byType(Scrollable).first,
        );
        await tapKey(tester, 'slot_option_2026-12-26T08:00+07:00');
        await _enterAddressAndSubmit(tester);

        expect(find.byType(CustomerOrderListPage), findsOneWidget);
        expect(
          find.byKey(const ValueKey('highlighted_order_found_banner')),
          findsOneWidget,
        );
        final amountsText = tester
            .widget<Text>(
              find.byKey(const ValueKey('highlighted_order_server_amounts')),
            )
            .data;
        expect(amountsText, contains('31.500,50 ₫'));
        expect(amountsText, contains('15.000 ₫'));
        expect(amountsText, contains('46.500,50 ₫'));
        expect(amountsText, isNot(contains('28.000 ₫')));

        final slotText = tester
            .widget<Text>(
              find.byKey(const ValueKey('highlighted_order_delivery_slot')),
            )
            .data;
        expect(
          slotText,
          'Khung giờ giao máy chủ ghi nhận: 26/12/2026 · 14:00–16:00 (giờ Việt Nam)',
        );
        expect(slotText, isNot(contains('08:00–10:00')));
        expect(tester.takeException(), isNull);

        await tapKey(tester, 'open_highlighted_order_detail');
        expect(find.byType(CustomerOrderDetailPage), findsOneWidget);
        final detailScroll = find
            .descendant(
              of: find.byKey(const ValueKey('customer_order_detail_list')),
              matching: find.byType(Scrollable),
            )
            .first;
        final slotRow = find.byKey(
          const ValueKey('customer_order_delivery_slot'),
        );
        await tester.scrollUntilVisible(slotRow, 160, scrollable: detailScroll);
        expect(
          find.descendant(
            of: slotRow,
            matching: find.text('26/12/2026 · 14:00–16:00 (giờ Việt Nam)'),
          ),
          findsOneWidget,
        );
        await tester.scrollUntilVisible(
          find.textContaining('46.500,50 ₫'),
          160,
          scrollable: detailScroll,
        );
        expect(find.textContaining('46.500,50 ₫'), findsWidgets);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
