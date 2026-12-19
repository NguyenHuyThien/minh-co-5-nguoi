import 'checkout.dart';

enum DemoOrderStatus {
  waiting('CHO_NGUOI_DI_CHO', 'Chờ người đi chợ'),
  shopping('DANG_DI_CHO', 'Đang đi chợ'),
  delivering('DANG_GIAO', 'Đang giao'),
  delivered('DA_GIAO', 'Đã giao'),
  cancelled('DA_HUY', 'Đã hủy');

  const DemoOrderStatus(this.code, this.label);
  final String code;
  final String label;
  DemoOrderStatus? get next => switch (this) {
    waiting => shopping,
    shopping => delivering,
    delivering => delivered,
    delivered || cancelled => null,
  };
}

class DemoOrderLine {
  const DemoOrderLine({
    required this.productId,
    required this.stallId,
    required this.stallName,
    required this.name,
    required this.unit,
    required this.priceVnd,
    required this.quantity,
    required this.note,
  });
  final String productId;
  final String stallId;
  final String stallName;
  final String name;
  final String unit;
  final int priceVnd;
  final int quantity;
  final String note;
  int get subtotalVnd => priceVnd * quantity;
}

class DemoOrderEvent {
  const DemoOrderEvent({required this.status, required this.at});
  final DemoOrderStatus status;
  final DateTime at;
}

class DemoOrder {
  DemoOrder({
    required this.id,
    required this.marketId,
    required this.marketName,
    required List<DemoOrderLine> lines,
    required this.recipient,
    required this.slot,
    required this.subtotalVnd,
    required this.feeVnd,
    required this.createdAt,
    required List<DemoOrderEvent> history,
  }) : lines = List.unmodifiable(lines),
       history = List.unmodifiable(history);
  final String id;
  final String marketId;
  final String marketName;
  final List<DemoOrderLine> lines;
  final DeliveryRecipient recipient;
  final DeliverySlot slot;
  final int subtotalVnd;
  final int feeVnd;
  final DateTime createdAt;
  final List<DemoOrderEvent> history;
  int get totalVnd => subtotalVnd + feeVnd;
  DemoOrderStatus get status => history.last.status;

  DemoOrder advance(DateTime at) {
    final next = status.next;
    if (next == null) return this;
    // Giữ lịch sử không đi lùi nếu đồng hồ thiết bị được chỉnh lại.
    final time = at.isBefore(history.last.at) ? history.last.at : at;
    return DemoOrder(
      id: id,
      marketId: marketId,
      marketName: marketName,
      lines: lines,
      recipient: recipient,
      slot: slot,
      subtotalVnd: subtotalVnd,
      feeVnd: feeVnd,
      createdAt: createdAt,
      history: [
        ...history,
        DemoOrderEvent(status: next, at: time),
      ],
    );
  }
}

String formatDemoTime(DateTime at) {
  final local = at.toUtc().add(const Duration(hours: 7));
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(local.day)}/${two(local.month)}/${local.year} ${two(local.hour)}:${two(local.minute)}:${two(local.second)} (UTC+7)';
}
