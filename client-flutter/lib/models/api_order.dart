import '../utils/catalog_json.dart';
import 'catalog_failure.dart';

// PostgreSQL NUMERIC(12,2) is sent as text by the mounted order router.
int _minorUnits(Map<String, dynamic> json, String key) {
  final value = CatalogJson.text(json, key);
  final amount = RegExp(r'^(\d{1,10})(?:\.(\d{1,2}))?$').firstMatch(value);
  if (amount == null) throw CatalogFailure.invalid;
  return int.parse(amount[1]!) * 100 +
      int.parse((amount[2] ?? '').padRight(2, '0'));
}

DateTime _timestamp(Map<String, dynamic> json, String key) {
  final value = DateTime.tryParse(CatalogJson.text(json, key));
  if (value == null) throw CatalogFailure.invalid;
  return value;
}

String? _nullableText(Map<String, dynamic> json, String key) {
  if (json[key] == null) return null;
  return CatalogJson.optionalText(json, key);
}

class ApiOrder {
  ApiOrder.fromJson(Map<String, dynamic> json)
    : id = CatalogJson.text(json, 'id'),
      marketId = CatalogJson.text(json, 'market_id'),
      customerId = CatalogJson.text(json, 'customer_id'),
      shopperId = _nullableText(json, 'shopper_id'),
      marketName = CatalogJson.text(json, 'market_name'),
      marketAddress = _nullableText(json, 'market_address'),
      customerName = _nullableText(json, 'customer_name'),
      customerPhone = _nullableText(json, 'customer_phone'),
      deliveryAddress = CatalogJson.text(json, 'delivery_address'),
      deliveryNote = _nullableText(json, 'delivery_note'),
      deliverySlot = json['delivery_slot'] == null
          ? null
          : _timestamp(json, 'delivery_slot'),
      createdAt = _timestamp(json, 'created_at'),
      updatedAt = _timestamp(json, 'updated_at'),
      subtotalMinor = _minorUnits(json, 'subtotal'),
      deliveryFeeMinor = _minorUnits(json, 'delivery_fee'),
      totalMinor = _minorUnits(json, 'total_amount'),
      status = CatalogJson.text(json, 'status'),
      paymentStatus = CatalogJson.text(json, 'payment_status'),
      cancellationReason = _nullableText(json, 'cancellation_reason'),
      itemCount = json['item_count'] == null
          ? null
          : CatalogJson.quantity(json, 'item_count');

  final String id, marketId, customerId, marketName, deliveryAddress;
  final String? shopperId,
      marketAddress,
      customerName,
      customerPhone,
      deliveryNote,
      cancellationReason;
  final DateTime? deliverySlot;
  final DateTime createdAt, updatedAt;
  final int subtotalMinor, deliveryFeeMinor, totalMinor;
  final String status, paymentStatus;
  final int? itemCount;
}

class ApiOrderItem {
  ApiOrderItem.fromJson(Map<String, dynamic> json)
    : id = CatalogJson.text(json, 'id'),
      orderId = CatalogJson.text(json, 'order_id'),
      marketId = CatalogJson.text(json, 'market_id'),
      productId = CatalogJson.text(json, 'product_id'),
      stallId = CatalogJson.text(json, 'stall_id'),
      productName = CatalogJson.text(json, 'product_name'),
      stallName = CatalogJson.text(json, 'stall_name'),
      stallCode = _nullableText(json, 'stall_code'),
      areaName = _nullableText(json, 'area_name'),
      unit = CatalogJson.text(json, 'unit'),
      unitPriceMinor = _minorUnits(json, 'unit_price'),
      quantity = CatalogJson.quantity(json, 'quantity'),
      lineTotalMinor = _minorUnits(json, 'line_total'),
      note = _nullableText(json, 'note') {
    if (quantity == 0) throw CatalogFailure.invalid;
  }

  final String id, orderId, marketId, productId, stallId;
  final String productName, stallName, unit;
  final String? stallCode, areaName;
  final int unitPriceMinor, quantity, lineTotalMinor;
  final String? note;
}

class ApiOrderStatusChange {
  ApiOrderStatusChange.fromJson(Map<String, dynamic> json)
    : id = CatalogJson.text(json, 'id'),
      orderId = CatalogJson.text(json, 'order_id'),
      oldStatus = _nullableText(json, 'old_status'),
      newStatus = CatalogJson.text(json, 'new_status'),
      note = _nullableText(json, 'note'),
      createdAt = _timestamp(json, 'created_at');

  final String id, orderId, newStatus;
  final String? oldStatus, note;
  final DateTime createdAt;
}

class OrderReadPage {
  OrderReadPage({
    required List<ApiOrder> items,
    required this.page,
    required this.limit,
    required this.total,
    required this.totalPages,
  }) : items = List.unmodifiable(items);

  final List<ApiOrder> items;
  final int page, limit, total, totalPages;
}

class OrderReadDetail {
  OrderReadDetail({
    required this.order,
    required List<ApiOrderItem> items,
    required List<ApiOrderStatusChange> statusHistory,
  }) : items = List.unmodifiable(items),
       statusHistory = List.unmodifiable(statusHistory);

  final ApiOrder order;
  final List<ApiOrderItem> items;
  final List<ApiOrderStatusChange> statusHistory;
}
