import 'package:http/http.dart' as http;
import 'auth_test_support.dart';
import 'catalog_test_support.dart';

const orderOne = '60000000-0000-4000-8000-000000000001';
const orderTwo = '60000000-0000-4000-8000-000000000002';
const itemOne = '70000000-0000-4000-8000-000000000001';
const itemTwo = '70000000-0000-4000-8000-000000000002';
const historyOne = '80000000-0000-4000-8000-000000000001';
const historyTwo = '80000000-0000-4000-8000-000000000002';

Map<String, dynamic> orderSummaryJson({
  String id = orderOne,
  String marketId = marketOne,
  String customerId = 'user-1',
  String marketName = 'Chợ Bến Thành',
  String deliveryAddress = '123 Nguyễn Trãi, Quận 1',
  String? deliveryNote = 'Gọi trước khi giao',
  String? deliverySlot = '2026-12-20T09:30:00.000Z',
  Object subtotal = '330001.00',
  Object deliveryFee = '0.00',
  Object totalAmount = '330001.00',
  String status = 'pending',
  String paymentStatus = 'pending',
  int? itemCount = 2,
  bool includeItemCount = true,
  String createdAt = '2026-12-20T08:00:00.000Z',
  String updatedAt = '2026-12-20T08:05:00.000Z',
}) => {
  'id': id,
  'market_id': marketId,
  'market_name': marketName,
  'customer_id': customerId,
  'shopper_id': null,
  'assigned_by': null,
  'delivery_address': deliveryAddress,
  'delivery_note': deliveryNote,
  'delivery_slot': deliverySlot,
  'subtotal': subtotal,
  'delivery_fee': deliveryFee,
  'total_amount': totalAmount,
  'payment_status': paymentStatus,
  'status': status,
  if (includeItemCount) 'item_count': itemCount,
  'created_at': createdAt,
  'updated_at': updatedAt,
};

Map<String, dynamic> orderItemJson({
  String id = itemOne,
  String orderId = orderOne,
  String marketId = marketOne,
  String productId = productOne,
  String stallId = stallOne,
  String productName = 'Thịt heo',
  String unit = 'kg',
  Object unitPrice = '150000.50',
  int quantity = 2,
  String? note = 'Cắt mỏng',
  Object lineTotal = '300001.00',
}) => {
  'id': id,
  'order_id': orderId,
  'market_id': marketId,
  'product_id': productId,
  'stall_id': stallId,
  'stall_name': 'Sạp Thịt',
  'stall_code': 'A01',
  'stall_status': 'approved',
  'area_id': areaOne,
  'area_name': 'Khu Thịt',
  'product_name': productName,
  'unit': unit,
  'unit_price': unitPrice,
  'quantity': quantity,
  'note': note,
  'line_total': lineTotal,
  'product_image_url': null,
};

Map<String, dynamic> orderHistoryJson({
  String id = historyOne,
  String orderId = orderOne,
  String? oldStatus,
  String newStatus = 'pending',
  String? changedBy = 'user-1',
  String? note = 'Đơn hàng được tạo',
  String createdAt = '2026-12-20T08:00:00.000Z',
}) => {
  'id': id,
  'order_id': orderId,
  'old_status': oldStatus,
  'new_status': newStatus,
  'changed_by': changedBy,
  'note': note,
  'created_at': createdAt,
};

http.Response orderPageResponse(
  List<Map<String, dynamic>> data, {
  int page = 1,
  int limit = 20,
  int? total,
  int? totalPages,
}) {
  final resolvedTotal = total ?? data.length;
  final resolvedPages =
      totalPages ??
      (resolvedTotal == 0 ? 0 : ((resolvedTotal - 1) ~/ limit) + 1);
  return jsonResponse({
    'data': data,
    'pagination': {
      'page': page,
      'limit': limit,
      'total': resolvedTotal,
      'totalPages': resolvedPages,
    },
  });
}
