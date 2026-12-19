import '../models/demo_order.dart';

class DemoOrderException implements Exception {
  const DemoOrderException(this.message);
  final String message;
}

// Chỉ trì hoãn/mô phỏng lỗi local. Không gọi API hoặc lưu file.
class MockOrderService {
  MockOrderService({
    this.delay = const Duration(milliseconds: 400),
    this.failCreate = false,
    this.failLoad = false,
    DateTime Function()? now,
  }) : now = now ?? DateTime.now;
  final Duration delay;
  final bool failCreate;
  final bool failLoad;
  final DateTime Function() now;

  Future<void> prepareCreate() async {
    await Future<void>.delayed(delay);
    if (failCreate) {
      throw const DemoOrderException(
        'Kịch bản mẫu: tạo đơn thất bại. Giỏ được giữ nguyên, bạn có thể thử lại.',
      );
    }
  }

  Future<List<DemoOrder>> loadOrders(List<DemoOrder> orders) async {
    await Future<void>.delayed(delay);
    if (failLoad) {
      throw const DemoOrderException('Không tải được danh sách đơn mẫu.');
    }
    return List.unmodifiable(orders);
  }
}
