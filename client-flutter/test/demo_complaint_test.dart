import 'dart:io';
import 'package:dichoho/models/demo_complaint.dart';
import 'package:dichoho/models/checkout.dart';
import 'package:dichoho/screens/demo_complaint_detail_page.dart';
import 'package:dichoho/screens/demo_complaint_form_page.dart';
import 'package:dichoho/screens/demo_order_detail_page.dart';
import 'package:dichoho/services/complaint_image_service.dart';
import 'package:dichoho/services/mock_complaint_service.dart';
import 'package:dichoho/services/mock_checkout_service.dart';
import 'package:dichoho/services/mock_market_service.dart';
import 'package:dichoho/services/mock_product_service.dart';
import 'package:dichoho/services/mock_order_service.dart';
import 'package:dichoho/state/cart_controller.dart';
import 'package:dichoho/state/demo_order_controller.dart';
import 'package:dichoho/state/demo_order_scope.dart';
import 'package:dichoho/state/demo_complaint_controller.dart';
import 'package:dichoho/state/demo_complaint_scope.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';

class FakeImages extends ComplaintImageService {
  FakeImages(this.responses);
  final List<Object?> responses;
  int calls = 0;
  @override
  Future<ComplaintPhoto?> pick() async {
    calls++;
    final result = responses.isEmpty ? null : responses.removeAt(0);
    if (result is Exception) throw result;
    return result as ComplaintPhoto?;
  }
}

class FakePicker extends ImagePicker {
  bool cancel = false;
  bool fail = false;
  bool lost = false;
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
    if (fail) throw PlatformException(code: 'photo_access_denied');
    return cancel ? null : XFile('test/fixtures/complaint_sample.png');
  }

  @override
  Future<LostDataResponse> retrieveLostData() async => LostDataResponse(
    files: lost ? [XFile('test/fixtures/complaint_sample.png')] : null,
  );
}

Future<void> tap(WidgetTester tester, String key) async {
  final finder = find.byKey(ValueKey(key));
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      finder,
      200,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Uint8List bytes;
  late ComplaintPhoto photo;
  late CartController cart;
  late DemoOrderController orders;
  late DemoComplaintController complaints;
  final now = DateTime.utc(2026, 11, 22);
  const content = 'Rau nhận được không đúng mô tả.';
  setUpAll(() async {
    bytes = await File('test/fixtures/complaint_sample.png').readAsBytes();
    photo = await ComplaintPhoto.fromBytes('anh-mau.png', bytes);
  });
  setUp(() {
    cart = CartController();
    orders = DemoOrderController();
    complaints = DemoComplaintController(orders: orders, now: () => now);
  });
  tearDown(() {
    complaints.dispose();
    orders.dispose();
    cart.dispose();
  });

  Future<String> seed({bool delivered = true}) async {
    final market = MockMarketService.sampleMarkets.first;
    cart.add(market: market, product: MockProductService.sampleProducts.first);
    final checkout = MockCheckoutService(now: () => now, delay: Duration.zero);
    final quote = await checkout.quote(
      marketId: market.id,
      items: cart.items,
      recipient: const DeliveryRecipient(
        name: 'Toàn Demo',
        phone: '0901234567',
        address: '12 Đường Mẫu',
      ),
      slot: (await checkout.getSlots(market.id)).first,
    );
    final order = await orders.create(
      cart: cart,
      quote: quote,
      checkoutService: checkout,
      service: MockOrderService(now: () => now, delay: Duration.zero),
    );
    if (delivered) {
      for (var i = 0; i < 3; i++) {
        orders.simulateNext(order.id, now);
      }
    }
    return order.id;
  }

  Future<DemoComplaint> save(
    String orderId, {
    Object? token,
    List<ComplaintPhoto>? photos,
    String text = content,
    MockComplaintService service = const MockComplaintService(
      delay: Duration.zero,
    ),
  }) => complaints.submit(
    requestToken: token ?? Object(),
    orderId: orderId,
    content: text,
    photos: photos ?? [photo],
    service: service,
  );
  Widget app(Widget page) => DemoOrderScope(
    controller: orders,
    child: DemoComplaintScope(
      controller: complaints,
      child: MaterialApp(home: page),
    ),
  );
  Future<String> open(
    WidgetTester tester,
    FakeImages images, {
    bool delivered = true,
    MockComplaintService? service,
  }) async {
    final id = (await tester.runAsync(() => seed(delivered: delivered)))!;
    await tester.pumpWidget(
      app(
        DemoComplaintFormPage(
          orderId: id,
          imageService: images,
          saveService: service,
        ),
      ),
    );
    return id;
  }

  Future<void> fill(WidgetTester tester) async {
    final field = find.byKey(const ValueKey('complaint_content'));
    await tester.ensureVisible(field);
    await tester.enterText(field, content);
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
  }

  Future<void> submit(WidgetTester tester) async {
    await tap(tester, 'save_complaint');
    await tester.tap(find.byKey(const ValueKey('confirm_save_complaint')));
    await tester.pumpAndSettle();
  }

  test(
    'Chấp nhận PNG/JPEG theo dữ liệu thật, không phụ thuộc đuôi tên',
    () async {
      expect(photo.format, 'PNG');
      final jpg = await File(
        'test/fixtures/complaint_sample.jpg',
      ).readAsBytes();
      expect(
        (await ComplaintPhoto.fromBytes('khong-phai-duoi-anh.txt', jpg)).format,
        'JPEG',
      );
      final result = await ComplaintImageService().read(
        XFile.fromData(bytes, name: 'sample.txt'),
      );
      expect(result.format, 'PNG');
    },
  );
  test(
    'Từ chối rỗng, vượt 5 MiB, sai loại và ảnh hỏng có chữ ký PNG',
    () async {
      for (final invalid in [
        Uint8List(0),
        Uint8List(ComplaintPhoto.maxBytes + 1),
        Uint8List.fromList([1, 2, 3]),
        Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10, 0]),
      ]) {
        await expectLater(
          ComplaintPhoto.fromBytes('anh.png', invalid),
          throwsA(isA<ComplaintException>()),
        );
      }
    },
  );
  test('Ảnh là bản sao bất biến của dữ liệu nguồn', () async {
    final source = Uint8List.fromList(bytes);
    final snapshot = await ComplaintPhoto.fromBytes('anh.png', source);
    source[0] = 0;
    expect(snapshot.bytes[0], 137);
    expect(() => snapshot.bytes[0] = 0, throwsUnsupportedError);
  });
  test('Bộ chọn thật xử lý hủy, từ chối quyền và ảnh hợp lệ', () async {
    final picker = FakePicker()..cancel = true;
    final images = ComplaintImageService(picker: picker);
    expect(await images.pick(), isNull);
    picker.cancel = false;
    picker.fail = true;
    await expectLater(images.pick(), throwsA(isA<ComplaintException>()));
    picker.fail = false;
    expect((await images.pick())!.format, 'PNG');
  });
  test(
    'Ảnh thất lạc được phát hiện, không tự tạo hoặc gắn khiếu nại',
    () async {
      final picker = FakePicker()..lost = true;
      expect(
        await ComplaintImageService(picker: picker).discardLostData(),
        isTrue,
      );
      expect(complaints.forOrder('DEMO-0001'), isNull);
    },
  );
  test('Nội dung kiểm tra đúng biên 10 và 1.000 ký tự sau trim', () {
    expect(DemoComplaintController.validateContent('          '), isNotNull);
    expect(DemoComplaintController.validateContent('a' * 9), isNotNull);
    expect(DemoComplaintController.validateContent('  ${"a" * 10}  '), isNull);
    expect(DemoComplaintController.validateContent('a' * 1000), isNull);
    expect(DemoComplaintController.validateContent('a' * 1001), isNotNull);
  });
  test('Chỉ đơn đã giao đang tồn tại mới được tạo khiếu nại', () async {
    await expectLater(
      save('khong-ton-tai'),
      throwsA(isA<ComplaintException>()),
    );
    final id = await seed(delivered: false);
    await expectLater(save(id), throwsA(isA<ComplaintException>()));
    expect(complaints.forOrder(id), isNull);
  });
  test('Bắt buộc nội dung và từ 1 đến 3 ảnh', () async {
    final id = await seed();
    for (final photos in [
      <ComplaintPhoto>[],
      [photo, photo, photo, photo],
    ]) {
      await expectLater(
        save(id, photos: photos),
        throwsA(isA<ComplaintException>()),
      );
    }
    await expectLater(
      save(id, text: 'ngắn'),
      throwsA(isA<ComplaintException>()),
    );
    expect((await save(id, photos: [photo, photo, photo])).photos.length, 3);
  });
  test('Snapshot đúng đơn, MOI và không sửa đơn/giỏ/thanh toán', () async {
    final id = await seed();
    final order = orders.byId(id);
    final market = cart.market;
    final photos = [photo];
    final saved = await save(id, text: '  $content  ', photos: photos);
    photos.clear();
    expect(saved.id, 'DEMO-KN-0001');
    expect(saved.orderId, id);
    expect(saved.content, content);
    expect(saved.status.code, 'MOI');
    expect(saved.photos.single, isNot(same(photo)));
    expect(saved.photos.single.bytes, bytes);
    expect(() => saved.photos.clear(), throwsUnsupportedError);
    expect(saved.createdAt, now);
    expect(orders.byId(id), same(order));
    expect(cart.items, isEmpty);
    expect(cart.market, same(market));
  });
  test('Cùng token gửi đồng thời và gửi lại không tạo trùng', () async {
    final id = await seed();
    final token = Object();
    final result = await Future.wait([
      save(id, token: token),
      save(id, token: token),
    ]);
    expect(result.first.id, result.last.id);
    expect((await save(id, token: token)).id, result.first.id);
    await expectLater(save(id), throwsA(isA<ComplaintException>()));
  });
  test('Lỗi lưu giữ dữ liệu; cùng lượt xác nhận thử lại thành công', () async {
    final id = await seed();
    final token = Object();
    await expectLater(
      save(
        id,
        token: token,
        service: const MockComplaintService(
          delay: Duration.zero,
          failSave: true,
        ),
      ),
      throwsA(isA<ComplaintException>()),
    );
    expect(complaints.forOrder(id), isNull);
    expect((await save(id, token: token)).id, 'DEMO-KN-0001');
  });
  test('Phiên mới không có khiếu nại cũ, ID khác không đọc chéo', () async {
    final id = await seed();
    await save(id);
    expect(complaints.byId('khac'), isNull);
    final fresh = DemoComplaintController(orders: orders);
    expect(fresh.forOrder(id), isNull);
    fresh.dispose();
  });

  testWidgets('Ẩn form khi đơn chưa giao hoặc không tồn tại', (tester) async {
    await open(tester, FakeImages([]), delivered: false);
    expect(find.byKey(const ValueKey('save_complaint')), findsNothing);
    expect(
      find.text('Chỉ tạo khiếu nại cho đơn đã giao trong phiên demo hiện tại.'),
      findsOneWidget,
    );
  });
  testWidgets('Form thiếu nội dung/ảnh hiển thị lỗi', (tester) async {
    await open(tester, FakeImages([]));
    await tap(tester, 'save_complaint');
    expect(find.textContaining('Nội dung cần từ 10'), findsOneWidget);
    await fill(tester);
    await tap(tester, 'save_complaint');
    expect(
      find.text('Vui lòng chọn từ 1 đến 3 ảnh minh chứng.'),
      findsOneWidget,
    );
  });
  testWidgets('Chọn, hủy chọn, lỗi, bỏ ảnh và không vượt 3 ảnh', (
    tester,
  ) async {
    final images = FakeImages([
      photo,
      null,
      const ComplaintException('Quyền ảnh bị từ chối'),
      photo,
      photo,
      photo,
    ]);
    await open(tester, images);
    await fill(tester);
    await tap(tester, 'pick_complaint_photo');
    await tap(tester, 'pick_complaint_photo');
    expect(find.text('Đã chọn 1/3 ảnh'), findsOneWidget);
    await tap(tester, 'pick_complaint_photo');
    expect(find.text('Quyền ảnh bị từ chối'), findsOneWidget);
    expect(find.text('Đã chọn 1/3 ảnh'), findsOneWidget);
    await tap(tester, 'pick_complaint_photo');
    await tap(tester, 'pick_complaint_photo');
    expect(
      tester
          .widget<OutlinedButton>(
            find.byKey(const ValueKey('pick_complaint_photo')),
          )
          .onPressed,
      isNull,
    );
    expect(images.calls, 5);
    await tap(tester, 'remove_complaint_photo_1');
    expect(find.text('Đã chọn 2/3 ảnh'), findsOneWidget);
    expect(
      tester
          .widget<TextFormField>(
            find.byKey(const ValueKey('complaint_content')),
          )
          .controller!
          .text,
      content,
    );
  });
  testWidgets('Ảnh xem lớn, Back trở lại vẫn giữ bản nháp', (tester) async {
    await open(tester, FakeImages([photo]));
    await fill(tester);
    await tap(tester, 'pick_complaint_photo');
    await tap(tester, 'view_complaint_photo_0');
    expect(find.text('Ảnh minh chứng · Demo'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Đã chọn 1/3 ảnh'), findsOneWidget);
  });
  testWidgets('Hủy xác nhận lưu giữ nội dung và ảnh', (tester) async {
    final id = await open(tester, FakeImages([photo]));
    await fill(tester);
    await tap(tester, 'pick_complaint_photo');
    await tap(tester, 'save_complaint');
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();
    expect(complaints.forOrder(id), isNull);
    expect(find.text('Đã chọn 1/3 ảnh'), findsOneWidget);
  });
  testWidgets(
    'Lưu thành công mở chi tiết với đúng đơn và ảnh, không báo gửi BQL',
    (tester) async {
      final id = await open(
        tester,
        FakeImages([photo]),
        service: const MockComplaintService(delay: Duration.zero),
      );
      await fill(tester);
      await tap(tester, 'pick_complaint_photo');
      await submit(tester);
      expect(find.byType(DemoComplaintDetailPage), findsOneWidget);
      expect(find.text('DEMO-KN-0001'), findsOneWidget);
      expect(complaints.forOrder(id)!.content, content);
      expect(
        find.textContaining('Chưa gửi đến Backend hoặc Ban quản lý.'),
        findsOneWidget,
      );
    },
  );
  testWidgets('Lỗi lưu giữ form/ảnh; tắt kịch bản lỗi rồi thử lại được', (
    tester,
  ) async {
    final id = await open(tester, FakeImages([photo]));
    await fill(tester);
    await tap(tester, 'pick_complaint_photo');
    await tap(tester, 'fail_save_complaint');
    await submit(tester);
    expect(complaints.forOrder(id), isNull);
    expect(
      find.textContaining('Kịch bản mẫu: lưu khiếu nại thất bại.'),
      findsOneWidget,
    );
    expect(find.text('Đã chọn 1/3 ảnh'), findsOneWidget);
    await tap(tester, 'fail_save_complaint');
    await submit(tester);
    expect(complaints.forOrder(id), isNotNull);
  });
  testWidgets('Đang lưu khóa nút, chặn Back và giữ đúng một khiếu nại', (
    tester,
  ) async {
    final id = await open(
      tester,
      FakeImages([photo]),
      service: const MockComplaintService(delay: Duration(seconds: 2)),
    );
    await fill(tester);
    await tap(tester, 'pick_complaint_photo');
    await tap(tester, 'save_complaint');
    await tester.tap(find.byKey(const ValueKey('confirm_save_complaint')));
    await tester.pump();
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('save_complaint')))
          .onPressed,
      isNull,
    );
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byType(DemoComplaintFormPage), findsOneWidget);
    expect(complaints.forOrder(id), isNull);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(complaints.forOrder(id), isNotNull);
  });
  testWidgets('Back bản nháp hỏi bỏ; ở lại giữ dữ liệu, bỏ thì quay về', (
    tester,
  ) async {
    final id = (await tester.runAsync(() => seed()))!;
    await tester.pumpWidget(
      app(
        Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => DemoComplaintFormPage(
                    orderId: id,
                    imageService: FakeImages([]),
                  ),
                ),
              ),
              child: const Text('Mở form'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Mở form'));
    await tester.pumpAndSettle();
    await fill(tester);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ở lại'));
    await tester.pumpAndSettle();
    expect(find.byType(DemoComplaintFormPage), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bỏ và quay lại'));
    await tester.pumpAndSettle();
    expect(find.text('Mở form'), findsOneWidget);
    expect(complaints.forOrder(id), isNull);
  });
  testWidgets('Đơn đã giao mở form; có khiếu nại thì chỉ mở xem lại', (
    tester,
  ) async {
    final id = (await tester.runAsync(() => seed()))!;
    await tester.pumpWidget(app(DemoOrderDetailPage(orderId: id)));
    await tap(tester, 'create_order_complaint');
    expect(find.byType(DemoComplaintFormPage), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.runAsync(() => save(id));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('create_order_complaint')), findsNothing);
    await tap(tester, 'view_order_complaint');
    expect(find.text('DEMO-KN-0001'), findsOneWidget);
  });
  testWidgets('Màn hình nhỏ có bàn phím, chọn ảnh và cuộn không tràn', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await open(tester, FakeImages([photo]));
    await fill(tester);
    tester.view.viewInsets = const FakeViewPadding(bottom: 240);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    await tap(tester, 'pick_complaint_photo');
    await tap(tester, 'save_complaint');
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();
  });

  test('Ảnh XFile vượt 5 MiB bị từ chối trước khi giữ trong bộ nhớ', () async {
    final file = XFile.fromData(
      Uint8List(ComplaintPhoto.maxBytes + 1),
      name: 'oversized.png',
    );
    await expectLater(
      ComplaintImageService().read(file),
      throwsA(isA<ComplaintException>()),
    );
  });
  test('Không dùng cùng token đang lưu cho đơn khác', () async {
    final id = await seed();
    final token = Object();
    final first = save(
      id,
      token: token,
      service: const MockComplaintService(delay: Duration(milliseconds: 20)),
    );
    await expectLater(
      save('don-khac', token: token),
      throwsA(isA<ComplaintException>()),
    );
    expect((await first).orderId, id);
    expect(complaints.forOrder('don-khac'), isNull);
  });
}
