import 'cart_item.dart';
import '../state/cart_controller.dart';

class DeliverySlot {
  const DeliverySlot({
    required this.id,
    required this.marketId,
    required this.start,
    required this.end,
  });
  final String id;
  final String marketId;
  // Luôn lưu thời điểm UTC; giao diện hiển thị giờ Việt Nam.
  final DateTime start;
  final DateTime end;

  bool canSelect(DateTime now) =>
      !start.isBefore(now.toUtc().add(const Duration(minutes: 30)));
  String get label {
    final local = start.add(const Duration(hours: 7));
    final finish = end.add(const Duration(hours: 7));
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(local.day)}/${two(local.month)}/${local.year} · ${two(local.hour)}:00–${two(finish.hour)}:00';
  }
}

class DeliveryRecipient {
  const DeliveryRecipient({
    required this.name,
    required this.phone,
    required this.address,
  });
  final String name;
  final String phone;
  final String address;
}

class CheckoutQuote {
  CheckoutQuote({
    required this.marketId,
    required List<CartItem> items,
    required this.recipient,
    required this.slot,
    required this.subtotalVnd,
    required this.feeVnd,
  }) : items = List.unmodifiable(items);
  final String marketId;
  final List<CartItem> items;
  final DeliveryRecipient recipient;
  final DeliverySlot slot;
  final int subtotalVnd;
  final int feeVnd;
  int get totalVnd => subtotalVnd + feeVnd;

  bool matches(CartController cart) {
    final current = cart.items;
    return marketId == cart.market?.id &&
        current.length == items.length &&
        List.generate(
          items.length,
          (i) => identical(current[i], items[i]),
        ).every((same) => same);
  }
}
