import 'dart:io';

import 'package:dichoho/main_render_ui.dart';
import 'package:dichoho/models/api_order.dart';
import 'package:dichoho/models/auth_user.dart';
import 'package:dichoho/models/demo_complaint.dart';
import 'package:dichoho/screens/customer_order_detail_page.dart';
import 'package:dichoho/screens/render_complaint_form_page.dart';
import 'package:dichoho/services/complaint_image_service.dart';
import 'package:dichoho/services/order_read_service.dart';
import 'package:dichoho/services/render_ui_client.dart';
import 'package:dichoho/utils/render_complaint_rules.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_test_support.dart';
import 'catalog_test_support.dart';
import 'order_read_test_support.dart';
import 'session_catalog_test_support.dart';

const _orderDelivered = '60000000-0000-4000-8000-000000000021';
const _orderCompleted = '60000000-0000-4000-8000-000000000022';
const _orderPending = '60000000-0000-4000-8000-000000000023';
const _orderCancelled = '60000000-0000-4000-8000-000000000024';

class _QueueImagePicker extends ImagePicker {
  _QueueImagePicker(this.queue);

  final List<Object?> queue;

  @override
  Future<XFile?> pickImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    bool requestFullMetadata = true,
  }) async {
    expect(source, ImageSource.gallery);
    expect(requestFullMetadata, isFalse);
    if (queue.isEmpty) return null;
    final next = queue.removeAt(0);
    if (next is Exception) throw next;
    return next as XFile?;
  }

  @override
  Future<LostDataResponse> retrieveLostData() async => LostDataResponse.empty();
}

class _FixtureComplaintImageService extends ComplaintImageService {
  _FixtureComplaintImageService(this.responses);

  final List<Object?> responses;

  @override
  Future<ComplaintPhoto?> pick() async {
    if (responses.isEmpty) return null;
    final next = responses.removeAt(0);
    if (next is Exception) throw next;
    return next as ComplaintPhoto?;
  }

  @override
  Future<bool> discardLostData() async => false;
}

ApiOrder _apiOrder({
  String id = _orderDelivered,
  String customerId = 'user-1',
  String status = 'delivered',
  String? deliverySlot = '2026-12-26T01:00:00.000Z',
}) => ApiOrder.fromJson(
  orderSummaryJson(
    id: id,
    customerId: customerId,
    status: status,
    deliverySlot: deliverySlot,
    includeItemCount: false,
  ),
);

Map<String, dynamic> _detailJson({
  required String id,
  required String status,
  String customerId = 'user-1',
}) => {
  'data': {
    ...orderSummaryJson(
      id: id,
      marketId: marketOne,
      customerId: customerId,
      marketName: 'Chợ Bến Thành',
      deliverySlot: '2026-12-26T01:00:00.000Z',
      status: status,
      paymentStatus: status == 'delivered' || status == 'completed'
          ? 'paid'
          : 'unpaid',
      includeItemCount: false,
    ),
    'items': [orderItemJson(orderId: id, marketId: marketOne)],
    'status_history': [orderHistoryJson(orderId: id, newStatus: status)],
  },
};

Future<void> _scrollAndTap(WidgetTester tester, String key) async {
  final finder = find.byKey(ValueKey(key));
  final scrollables = find.byType(Scrollable);
  if (scrollables.evaluate().isNotEmpty) {
    await tester.scrollUntilVisible(finder, 220, scrollable: scrollables.first);
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  late ComplaintPhoto pngPhoto;
  late ComplaintPhoto jpgPhoto;

  setUpAll(() async {
    final pngBytes = await File(
      'test/fixtures/complaint_sample.png',
    ).readAsBytes();
    final jpgBytes = await File(
      'test/fixtures/complaint_sample.jpg',
    ).readAsBytes();
    pngPhoto = await ComplaintPhoto.fromBytes('mau.png', pngBytes);
    jpgPhoto = await ComplaintPhoto.fromBytes('mau.jpg', jpgBytes);
  });

  group('RenderComplaintRules (quyền, sở hữu, trạng thái và validator)', () {
    const customer = AuthUser(
      id: 'user-1',
      email: 'khach@example.test',
      fullName: 'Khách hàng thử',
      role: 'customer',
      status: 'active',
    );

    test(
      'Chỉ cho phép đúng customer active sở hữu đơn ở trạng thái delivered/completed',
      () {
        for (final status in ['delivered', 'completed', 'DELIVERED']) {
          final result = RenderComplaintRules.evaluateEligibility(
            order: _apiOrder(status: status),
            currentUser: customer,
          );
          expect(result.eligible, isTrue, reason: 'status=$status');
          expect(result.reason, isNull);
        }

        for (final status in [
          'pending',
          'confirmed',
          'preparing',
          'ready',
          'shopping',
          'delivering',
          'cancelled',
          'unknown_status',
        ]) {
          final result = RenderComplaintRules.evaluateEligibility(
            order: _apiOrder(status: status),
            currentUser: customer,
          );
          expect(result.eligible, isFalse, reason: 'status=$status');
          expect(result.reason, isNotNull);
        }

        // Sai chủ đơn.
        expect(
          RenderComplaintRules.evaluateEligibility(
            order: _apiOrder(customerId: 'user-other', status: 'delivered'),
            currentUser: customer,
          ).eligible,
          isFalse,
        );

        // Sai vai trò hoặc bị khóa hoặc mất phiên.
        for (final badUser in const [
          null,
          AuthUser(
            id: 'user-1',
            email: 'a@example.test',
            fullName: 'Quản trị thử',
            role: 'admin',
            status: 'active',
          ),
          AuthUser(
            id: 'user-1',
            email: 'm@example.test',
            fullName: 'Tiểu thương thử',
            role: 'merchant',
            status: 'active',
          ),
          AuthUser(
            id: 'user-1',
            email: 'c@example.test',
            fullName: 'Khách bị khóa',
            role: 'customer',
            status: 'locked',
          ),
        ]) {
          expect(
            RenderComplaintRules.evaluateEligibility(
              order: _apiOrder(status: 'delivered'),
              currentUser: badUser,
            ).eligible,
            isFalse,
          );
        }
      },
    );

    test(
      'Validator tiêu đề (1–200), nội dung (10–1.000) và số ảnh (1–3) đúng ràng buộc schema/demo',
      () {
        expect(RenderComplaintRules.validateTitle(null), isNotNull);
        expect(RenderComplaintRules.validateTitle('   '), isNotNull);
        expect(RenderComplaintRules.validateTitle('Thiếu hàng'), isNull);
        expect(RenderComplaintRules.validateTitle('a' * 200), isNull);
        expect(RenderComplaintRules.validateTitle('a' * 201), isNotNull);

        expect(
          RenderComplaintRules.validateContent('   123456789   '),
          isNotNull,
        );
        expect(RenderComplaintRules.validateContent('  1234567890  '), isNull);
        expect(RenderComplaintRules.validateContent('b' * 1000), isNull);
        expect(RenderComplaintRules.validateContent('b' * 1001), isNotNull);

        expect(RenderComplaintRules.validatePhotoCount(0), isNotNull);
        expect(RenderComplaintRules.validatePhotoCount(1), isNull);
        expect(RenderComplaintRules.validatePhotoCount(3), isNull);
        expect(RenderComplaintRules.validatePhotoCount(4), isNotNull);
      },
    );

    test(
      'RenderUiHttpClient vẫn chặn tuyệt đối mọi route /api/complaints hoặc upload ảnh',
      () async {
        final tokens = RenderRamTokenStore();
        await tokens.write(fixtureToken);
        final client = RenderUiHttpClient(
          inner: MockClient((_) async => jsonResponse({})),
          tokens: tokens,
          allowOrderCreation: true,
        );
        addTearDown(client.close);
        final headers = {'Authorization': 'Bearer $fixtureToken'};

        for (final path in [
          '/api/complaints',
          '/api/complaints/mine',
          '/api/orders/$_orderDelivered/complaints',
          '/api/products/$productOne/image',
        ]) {
          await expectLater(
            client.get(renderUiOrigin.resolve(path), headers: headers),
            throwsStateError,
          );
          await expectLater(
            client.post(renderUiOrigin.resolve(path), headers: headers),
            throwsStateError,
          );
        }
      },
    );

    test(
      'ComplaintImageService tái dùng kiểm định ảnh thật PNG/JPEG và chặn hủy/hỏng/quá 5 MiB/lỗi quyền',
      () async {
        final service = ComplaintImageService(
          picker: _QueueImagePicker([
            XFile('test/fixtures/complaint_sample.png'),
            XFile('test/fixtures/complaint_sample.jpg'),
            null,
            XFile.fromData(
              Uint8List.fromList([0, 1, 2, 3, 4, 5]),
              name: 'hong.png',
            ),
            XFile.fromData(
              Uint8List(ComplaintPhoto.maxBytes + 1),
              name: 'qua-lon.png',
            ),
            PlatformException(code: 'photo_access_denied'),
          ]),
        );

        expect((await service.pick())!.format, 'PNG');
        expect((await service.pick())!.format, 'JPEG');
        expect(await service.pick(), isNull);
        await expectLater(service.pick(), throwsA(isA<ComplaintException>()));
        await expectLater(
          service.pick(),
          throwsA(
            isA<ComplaintException>().having(
              (e) => e.message,
              'message',
              contains('5 MiB'),
            ),
          ),
        );
        await expectLater(
          service.pick(),
          throwsA(
            isA<ComplaintException>().having(
              (e) => e.message,
              'message',
              contains('quyền truy cập'),
            ),
          ),
        );
      },
    );
  });

  testWidgets(
    'Luồng Render UI (MockClient): chỉ đơn delivered/completed mở màn soạn khiếu nại, khóa nút gửi và 0 HTTP khiếu nại',
    (tester) async {
      final requestedPaths = <String>[];
      final statuses = <String, String>{
        _orderPending: 'pending',
        _orderCancelled: 'cancelled',
        _orderDelivered: 'delivered',
        _orderCompleted: 'completed',
      };

      await tester.pumpWidget(
        buildRenderUi(
          clientFactory: () => MockClient((r) async {
            requestedPaths.add('${r.method} ${r.url.path}');
            switch (r.url.path) {
              case '/health':
                return jsonResponse({
                  'thanhCong': true,
                  'duLieu': {'trangThai': 'OK'},
                });
              case '/api/auth/login':
                return jsonResponse({
                  'token': fixtureToken,
                  'user': userJson(),
                });
              case '/api/auth/me':
                return jsonResponse({'user': userJson()});
              case '/api/orders/mine':
                return orderPageResponse([
                  for (final e in statuses.entries)
                    orderSummaryJson(
                      id: e.key,
                      marketId: marketOne,
                      status: e.value,
                      itemCount: 1,
                    ),
                ]);
              default:
                for (final e in statuses.entries) {
                  if (r.url.path == '/api/orders/mine/${e.key}') {
                    return jsonResponse(
                      _detailJson(id: e.key, status: e.value),
                    );
                  }
                }
                return jsonResponse({'error': 'Unexpected ${r.url.path}'}, 404);
            }
          }),
        ),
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
      await tapKey(tester, 'login_submit');
      await tapKey(tester, 'render_tab_orders');

      final listScroll = find
          .descendant(
            of: find.byKey(const ValueKey('customer_order_list')),
            matching: find.byType(Scrollable),
          )
          .first;

      for (final id in [_orderPending, _orderCancelled]) {
        await tester.scrollUntilVisible(
          find.byKey(ValueKey('customer_order_$id')),
          200,
          scrollable: listScroll,
        );
        await tapKey(tester, 'customer_order_$id');
        expect(find.byType(CustomerOrderDetailPage), findsOneWidget);
        final detailScroll = find
            .descendant(
              of: find.byKey(const ValueKey('customer_order_detail_list')),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('customer_order_complaint_card')),
          220,
          scrollable: detailScroll,
        );
        expect(
          find.byKey(const ValueKey('render_complaint_ineligible_reason')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('open_render_complaint_form')),
          findsNothing,
        );
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }

      for (final id in [_orderDelivered, _orderCompleted]) {
        await tester.scrollUntilVisible(
          find.byKey(ValueKey('customer_order_$id')),
          200,
          scrollable: listScroll,
        );
        await tapKey(tester, 'customer_order_$id');
        expect(find.byType(CustomerOrderDetailPage), findsOneWidget);
        final detailScroll = find
            .descendant(
              of: find.byKey(const ValueKey('customer_order_detail_list')),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('open_render_complaint_form')),
          220,
          scrollable: detailScroll,
        );
        await tapKey(tester, 'open_render_complaint_form');
        expect(find.byType(RenderComplaintFormPage), findsOneWidget);
        expect(
          find.byKey(const ValueKey('render_complaint_api_pending_banner')),
          findsOneWidget,
        );
        final formScroll = find
            .descendant(
              of: find.byKey(const ValueKey('render_complaint_form_list')),
              matching: find.byType(Scrollable),
            )
            .first;
        final submitBtn = find.byKey(const ValueKey('render_complaint_submit'));
        await tester.scrollUntilVisible(submitBtn, 220, scrollable: formScroll);
        expect(tester.widget<FilledButton>(submitBtn).onPressed, isNull);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }

      // Không hề gửi bất kỳ yêu cầu HTTP khiếu nại hay upload ảnh nào.
      expect(
        requestedPaths.where(
          (p) => p.contains('complaint') || p.contains('image'),
        ),
        isEmpty,
      );
    },
  );

  testWidgets(
    'Chọn ảnh thật (PNG/JPEG fixture), lỗi ảnh hỏng/quá 5 MiB/quyền, xem lớn, bỏ ảnh, xác nhận Back và mất phiên',
    (tester) async {
      final fixture = CatalogFixture();
      addTearDown(fixture.dispose);
      await fixture.initialize((r) {
        expect(r.method, 'GET');
        expect(r.url.path, '/root/api/orders/mine/$_orderDelivered');
        return jsonResponse(
          _detailJson(
            id: _orderDelivered,
            status: 'delivered',
            customerId: fixture.userId,
          ),
        );
      });

      final imageService = _FixtureComplaintImageService([
        pngPhoto,
        null, // Người dùng hủy chọn -> giữ nguyên ảnh cũ, không báo lỗi.
        const ComplaintException('Chỉ nhận ảnh JPEG, PNG hoặc WebP hợp lệ.'),
        const ComplaintException(
          'Ảnh vượt quá 5 MiB. Vui lòng chọn ảnh nhỏ hơn.',
        ),
        const ComplaintException(
          'Không mở được thư viện ảnh hoặc quyền truy cập bị từ chối. Vui lòng thử lại.',
        ),
        jpgPhoto,
        pngPhoto,
      ]);
      final orderService = OrderReadService(fixture.client!);

      await tester.pumpWidget(
        MaterialApp(
          home: CustomerOrderDetailPage(
            orderId: _orderDelivered,
            service: orderService,
            transport: fixture.client!,
            complaintImageService: imageService,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _scrollAndTap(tester, 'open_render_complaint_form');
      expect(find.byType(RenderComplaintFormPage), findsOneWidget);

      // Bấm kiểm tra khi còn trống -> báo lỗi validator + thiếu ảnh.
      await _scrollAndTap(tester, 'render_complaint_validate');
      expect(find.textContaining('tiêu đề khiếu nại'), findsOneWidget);
      expect(find.textContaining('10 đến 1.000'), findsOneWidget);
      expect(find.textContaining('1 đến 3 ảnh'), findsOneWidget);

      // Nhập tiêu đề & nội dung hợp lệ.
      final titleField = find.byKey(const ValueKey('render_complaint_title'));
      await tester.scrollUntilVisible(
        titleField,
        -220,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.enterText(titleField, 'Thiếu 1 bó rau cải khi giao');
      await tester.enterText(
        find.byKey(const ValueKey('render_complaint_content')),
        'Đơn nhận lúc 08:30 thiếu 1 bó rau cải ngọt so với chi tiết đơn hàng.',
      );
      await tester.pumpAndSettle();

      // 1) Chọn PNG hợp lệ.
      await _scrollAndTap(tester, 'render_pick_complaint_photo');
      expect(find.text('Ảnh 1 · PNG'), findsOneWidget);
      expect(find.text('Ảnh minh chứng (1/3)'), findsOneWidget);

      // 2) Hủy chọn -> giữ nguyên 1 ảnh, không báo lỗi.
      await _scrollAndTap(tester, 'render_pick_complaint_photo');
      expect(find.text('Ảnh minh chứng (1/3)'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('render_complaint_error')),
        findsNothing,
      );

      // 3) Ảnh hỏng -> báo lỗi, giữ nguyên ảnh 1 và chữ đã nhập.
      await _scrollAndTap(tester, 'render_pick_complaint_photo');
      expect(
        find.byKey(const ValueKey('render_complaint_error')),
        findsOneWidget,
      );
      expect(find.text('Ảnh minh chứng (1/3)'), findsOneWidget);

      // 4) Quá 5 MiB -> báo lỗi, giữ nguyên ảnh 1.
      await _scrollAndTap(tester, 'render_pick_complaint_photo');
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('render_complaint_error')),
          matching: find.textContaining('5 MiB'),
        ),
        findsOneWidget,
      );
      expect(find.text('Ảnh minh chứng (1/3)'), findsOneWidget);

      // 5) Từ chối quyền -> báo lỗi, giữ nguyên ảnh 1.
      await _scrollAndTap(tester, 'render_pick_complaint_photo');
      expect(find.textContaining('quyền truy cập'), findsOneWidget);
      expect(find.text('Ảnh minh chứng (1/3)'), findsOneWidget);

      // 6–7) Chọn thêm JPEG và PNG thứ 3 -> đủ 3/3, nút thêm ảnh bị khóa.
      await _scrollAndTap(tester, 'render_pick_complaint_photo');
      expect(find.text('Ảnh 2 · JPEG'), findsOneWidget);
      await _scrollAndTap(tester, 'render_pick_complaint_photo');
      expect(find.text('Ảnh 3 · PNG'), findsOneWidget);
      expect(find.text('Ảnh minh chứng (3/3)'), findsOneWidget);
      final pickBtn = find.byKey(const ValueKey('render_pick_complaint_photo'));
      expect(tester.widget<OutlinedButton>(pickBtn).onPressed, isNull);

      // Xem lớn ảnh dùng tiêu đề Render (không gắn nhãn Demo).
      await _scrollAndTap(tester, 'view_complaint_photo_0');
      expect(find.text('Ảnh minh chứng khiếu nại'), findsOneWidget);
      expect(find.text('Ảnh minh chứng · Demo'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // Bỏ ảnh thứ 2 -> còn 2/3, nút thêm ảnh mở lại.
      await _scrollAndTap(tester, 'remove_complaint_photo_1');
      expect(find.text('Ảnh minh chứng (2/3)'), findsOneWidget);
      expect(tester.widget<OutlinedButton>(pickBtn).onPressed, isNotNull);

      // Kiểm tra biểu mẫu & ảnh -> báo hợp lệ nhưng nút gửi thật vẫn khóa, 0 HTTP mới.
      await _scrollAndTap(tester, 'render_complaint_validate');
      expect(
        find.byKey(const ValueKey('render_complaint_ready_notice')),
        findsOneWidget,
      );
      final submitBtn = find.byKey(const ValueKey('render_complaint_submit'));
      await tester.scrollUntilVisible(
        submitBtn,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(submitBtn).onPressed, isNull);
      expect(fixture.requests, hasLength(1));

      // Back khi có bản nháp -> hỏi xác nhận, chọn Ở lại giữ nguyên dữ liệu.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Bỏ bản nháp khiếu nại?'), findsOneWidget);
      await tester.tap(find.text('Ở lại'));
      await tester.pumpAndSettle();
      expect(find.byType(RenderComplaintFormPage), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Ảnh minh chứng (2/3)'),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Ảnh minh chứng (2/3)'), findsOneWidget);

      // Mất phiên (logout) -> che ngay dữ liệu khiếu nại qua CustomerOrderAccessBoundary.
      await fixture.session.logout();
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('customer_order_session_blocked')),
        findsOneWidget,
      );
      expect(find.text('Ảnh minh chứng (2/3)'), findsNothing);
    },
  );

  testWidgets(
    'Màn soạn khiếu nại ổn định trên màn hẹp 320x568 chữ 145% kèm bàn phím và xác nhận bỏ bản nháp',
    (tester) async {
      setSmallScreen(tester);
      tester.platformDispatcher.textScaleFactorTestValue = 1.45;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      final fixture = CatalogFixture();
      addTearDown(fixture.dispose);
      await fixture.initialize((r) {
        return jsonResponse(
          _detailJson(
            id: _orderDelivered,
            status: 'delivered',
            customerId: fixture.userId,
          ),
        );
      });

      final imageService = _FixtureComplaintImageService([pngPhoto]);
      final orderService = OrderReadService(fixture.client!);

      await tester.pumpWidget(
        MaterialApp(
          home: CustomerOrderDetailPage(
            orderId: _orderDelivered,
            service: orderService,
            transport: fixture.client!,
            complaintImageService: imageService,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _scrollAndTap(tester, 'open_render_complaint_form');
      expect(find.byType(RenderComplaintFormPage), findsOneWidget);

      // Mô phỏng bàn phím mở chiếm 220 dp.
      tester.view.viewInsets = const FakeViewPadding(bottom: 220);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();

      final titleField = find.byKey(const ValueKey('render_complaint_title'));
      await tester.scrollUntilVisible(
        titleField,
        160,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(titleField);
      await tester.enterText(titleField, 'Hàng bị dập');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Đóng bàn phím, chọn ảnh, xác nhận bỏ và quay lại Chi tiết đơn.
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      await _scrollAndTap(tester, 'render_pick_complaint_photo');
      expect(find.text('Ảnh minh chứng (1/3)'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Bỏ bản nháp khiếu nại?'), findsOneWidget);
      await tester.tap(find.text('Bỏ và quay lại'));
      await tester.pumpAndSettle();
      expect(find.byType(CustomerOrderDetailPage), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Nhóm 5A: thẻ ảnh Render hiện định dạng/dung lượng, chạm 48dp, bộ đếm, ảnh thứ 4 bị chặn, 320x568 chữ 145%, 0 HTTP khiếu nại',
    (tester) async {
      setSmallScreen(tester);
      tester.platformDispatcher.textScaleFactorTestValue = 1.45;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      final fixture = CatalogFixture();
      addTearDown(fixture.dispose);
      await fixture.initialize((r) {
        expect(r.url.path, '/root/api/orders/mine/$_orderDelivered');
        return jsonResponse(
          _detailJson(
            id: _orderDelivered,
            status: 'delivered',
            customerId: fixture.userId,
          ),
        );
      });

      final imageService = _FixtureComplaintImageService([
        pngPhoto,
        null,
        jpgPhoto,
        pngPhoto,
        jpgPhoto, // Ảnh thứ 4: không bao giờ được chọn.
      ]);
      await tester.pumpWidget(
        MaterialApp(
          home: CustomerOrderDetailPage(
            orderId: _orderDelivered,
            service: OrderReadService(fixture.client!),
            transport: fixture.client!,
            complaintImageService: imageService,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final openBtn = find.byKey(const ValueKey('open_render_complaint_form'));
      await tester.scrollUntilVisible(
        openBtn,
        220,
        scrollable: find.byType(Scrollable).first,
      );
      await _scrollAndTap(tester, 'open_render_complaint_form');

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('render_complaint_photo_empty')),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.byKey(const ValueKey('render_complaint_photo_empty')),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('render_complaint_content_counter')),
        -220,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.byKey(const ValueKey('render_complaint_content_counter')),
        findsOneWidget,
      );
      expect(find.text('0/1000'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('render_complaint_content')),
        '  Đơn thiếu rau cải  ',
      );
      await tester.pumpAndSettle();
      expect(find.text('17/1000'), findsOneWidget);

      final pickBtn = find.byKey(const ValueKey('render_pick_complaint_photo'));
      await _scrollAndTap(tester, 'render_pick_complaint_photo');
      expect(tester.getSize(pickBtn).height, greaterThanOrEqualTo(48));
      await _scrollAndTap(tester, 'render_pick_complaint_photo'); // hủy picker
      expect(find.text('Ảnh minh chứng (1/3)'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('render_complaint_error')),
        findsNothing,
      );
      await _scrollAndTap(tester, 'render_pick_complaint_photo');
      await _scrollAndTap(tester, 'render_pick_complaint_photo');
      expect(find.text('Ảnh minh chứng (3/3)'), findsOneWidget);
      expect(tester.widget<OutlinedButton>(pickBtn).onPressed, isNull);
      expect(
        imageService.responses,
        hasLength(1),
        reason: 'ảnh thứ 4 chưa chọn',
      );
      expect(
        find.byKey(const ValueKey('render_complaint_photo_empty')),
        findsNothing,
      );

      for (var i = 0; i < 3; i++) {
        final size = find.byKey(ValueKey('complaint_photo_size_$i'));
        await tester.ensureVisible(size);
        expect(
          tester.widget<Text>(size).data,
          matches(RegExp(r'(KB|MiB| B)$')),
        );
        for (final key in [
          'zoom_complaint_photo_$i',
          'remove_complaint_photo_$i',
        ]) {
          final finder = find.byKey(ValueKey(key));
          await tester.ensureVisible(finder);
          final box = tester.getSize(finder);
          expect(box.width, greaterThanOrEqualTo(48), reason: key);
          expect(box.height, greaterThanOrEqualTo(48), reason: key);
        }
      }

      // Phóng to bằng nút 48dp rồi quay lại giữ nguyên ảnh.
      await _scrollAndTap(tester, 'zoom_complaint_photo_1');
      expect(find.text('Ảnh minh chứng khiếu nại'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Ảnh minh chứng (3/3)'), findsOneWidget);

      final submitBtn = find.byKey(const ValueKey('render_complaint_submit'));
      await tester.scrollUntilVisible(
        submitBtn,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.widget<FilledButton>(submitBtn).onPressed, isNull);
      expect(fixture.requests, hasLength(1), reason: '0 HTTP khiếu nại/upload');
      expect(tester.takeException(), isNull);
    },
  );
}
