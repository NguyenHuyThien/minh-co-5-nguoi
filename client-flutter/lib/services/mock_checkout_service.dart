import '../models/cart_item.dart';
import '../models/checkout.dart';
import '../state/cart_controller.dart';

enum MockCheckoutScenario {
  data,
  empty,
  error,
  outOfStock,
  lockedStall,
  priceChanged,
}

class CheckoutException implements Exception {
  const CheckoutException(this.message);
  final String message;
}

// Chỉ mô phỏng dữ liệu trong bộ nhớ, không gọi API hoặc tạo đơn.
class MockCheckoutService {
  MockCheckoutService({
    DateTime Function()? now,
    this.delay = const Duration(milliseconds: 400),
    this.scenario = MockCheckoutScenario.data,
  }) : now = now ?? DateTime.now;
  final DateTime Function() now;
  final Duration delay;
  final MockCheckoutScenario scenario;
  static const feeVnd = 15000;

  Future<List<DeliverySlot>> getSlots(String marketId) async {
    await Future<void>.delayed(delay);
    if (scenario == MockCheckoutScenario.error) {
      throw const CheckoutException('Lỗi tải khung giờ mẫu. Vui lòng thử lại.');
    }
    if (scenario == MockCheckoutScenario.empty) return [];
    final current = now().toUtc();
    final vietnam = current.add(const Duration(hours: 7));
    return [
      for (var day = 0; day < 2; day++)
        for (final hour in [8, 10, 14])
          DeliverySlot(
            id: '$marketId-${vietnam.year}-${vietnam.month}-${vietnam.day + day}-$hour',
            marketId: marketId,
            start: DateTime.utc(
              vietnam.year,
              vietnam.month,
              vietnam.day + day,
              hour,
            ).subtract(const Duration(hours: 7)),
            end: DateTime.utc(
              vietnam.year,
              vietnam.month,
              vietnam.day + day,
              hour + 2,
            ).subtract(const Duration(hours: 7)),
          ),
    ].where((slot) => slot.canSelect(current)).toList();
  }

  Future<CheckoutQuote> quote({
    required String marketId,
    required List<CartItem> items,
    required DeliveryRecipient recipient,
    required DeliverySlot slot,
  }) async {
    // Snapshot trước await để giỏ thay đổi trong lúc tải không đổi dữ liệu báo phí.
    final snapshot = List<CartItem>.of(items);
    await Future<void>.delayed(delay);
    if (scenario == MockCheckoutScenario.error) {
      throw const CheckoutException(
        'Không tải được báo phí mẫu. Vui lòng thử lại.',
      );
    }
    if (scenario == MockCheckoutScenario.lockedStall) {
      throw const CheckoutException(
        'Kịch bản mẫu: gian hàng bị khóa. Hãy quay lại kiểm tra giỏ.',
      );
    }
    if (scenario == MockCheckoutScenario.priceChanged) {
      throw const CheckoutException(
        'Kịch bản mẫu: giá thay đổi. Hãy quay lại xem giỏ; chưa chấp nhận giá mới.',
      );
    }
    if (scenario == MockCheckoutScenario.outOfStock ||
        snapshot.any((item) => !item.product.inStock)) {
      throw const CheckoutException(
        'Kịch bản mẫu: sản phẩm hết hàng. Hãy quay lại kiểm tra giỏ.',
      );
    }
    if (snapshot.isEmpty ||
        snapshot.any(
          (item) => item.product.marketId != marketId || item.quantity <= 0,
        )) {
      throw const CheckoutException(
        'Giỏ phải có hàng hợp lệ trong cùng một chợ.',
      );
    }
    if (slot.marketId != marketId || !slot.canSelect(now())) {
      throw const CheckoutException(
        'Khung giờ không còn hợp lệ. Vui lòng chọn lại.',
      );
    }
    var subtotal = BigInt.zero;
    for (final item in snapshot) {
      if (item.product.priceVnd < 0) {
        throw const CheckoutException('Giá mẫu không hợp lệ.');
      }
      subtotal +=
          BigInt.from(item.product.priceVnd) * BigInt.from(item.quantity);
    }
    if (subtotal + BigInt.from(feeVnd) >
        BigInt.from(CartController.maxExactInteger)) {
      throw const CheckoutException(
        'Tổng mẫu vượt giới hạn số nguyên chính xác.',
      );
    }
    return CheckoutQuote(
      marketId: marketId,
      items: snapshot,
      recipient: recipient,
      slot: slot,
      subtotalVnd: subtotal.toInt(),
      feeVnd: feeVnd,
    );
  }
}
