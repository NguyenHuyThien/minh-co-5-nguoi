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

int? _nullableMinorUnits(Map<String, dynamic> json, String key) {
  if (json[key] == null) return null;
  return _minorUnits(json, key);
}

bool _optionalBool(Map<String, dynamic> json, String key) {
  final raw = json[key];
  if (raw == null) return false;
  if (raw is bool) return raw;
  throw CatalogFailure.invalid;
}

bool? _nullableBool(Map<String, dynamic> json, String key) {
  final raw = json[key];
  if (raw == null) return null;
  if (raw is bool) return raw;
  throw CatalogFailure.invalid;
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

String _itemStatus(Map<String, dynamic> json) {
  final raw = _nullableText(json, 'item_status')?.toLowerCase();
  if (raw == null || raw.isEmpty) return 'active';
  return raw;
}

String? _coalesceNullableText(
  Map<String, dynamic> json,
  String primaryKey,
  String legacyKey,
) {
  final primary = _nullableText(json, primaryKey);
  final legacy = _nullableText(json, legacyKey);
  if (primary != null && primary.isNotEmpty) return primary;
  if (legacy != null && legacy.isNotEmpty) return legacy;
  return primary ?? legacy;
}

DateTime? _coalesceNullableTimestamp(
  Map<String, dynamic> json,
  String primaryKey,
  String legacyKey,
) {
  final primary = json[primaryKey] == null
      ? null
      : _timestamp(json, primaryKey);
  final legacy = json[legacyKey] == null ? null : _timestamp(json, legacyKey);
  return primary ?? legacy;
}

class ApiOrderRefund {
  ApiOrderRefund.fromJson(Map<String, dynamic> json)
    : id = CatalogJson.text(json, 'id'),
      orderId = CatalogJson.text(json, 'order_id'),
      marketId = _nullableText(json, 'market_id'),
      refundType = CatalogJson.text(json, 'refund_type').toLowerCase(),
      triggerSource = (_nullableText(json, 'trigger_source') ?? '')
          .toLowerCase(),
      triggerStallId = _nullableText(json, 'trigger_stall_id'),
      amountMinor = _minorUnits(json, 'amount'),
      status = CatalogJson.text(json, 'status').toLowerCase(),
      reason = _nullableText(json, 'reason'),
      createdAt = _timestamp(json, 'created_at'),
      createdByName = _nullableText(json, 'created_by_name'),
      completedAt = json['completed_at'] == null
          ? null
          : _timestamp(json, 'completed_at'),
      completedByName = _nullableText(json, 'completed_by_name'),
      externalReference = _nullableText(json, 'external_reference'),
      completionNote = _nullableText(json, 'completion_note');

  final String id, orderId, refundType, triggerSource, status;
  final String? marketId,
      triggerStallId,
      reason,
      createdByName,
      completedByName,
      externalReference,
      completionNote;
  final int amountMinor;
  final DateTime createdAt;
  final DateTime? completedAt;

  bool get isPendingManual => status == 'pending_manual';
  bool get isCompleted => status == 'completed';
  bool get isCancelled => status == 'cancelled';
  bool get isFull => refundType == 'full';
  bool get isPartial => refundType == 'partial';
}

class ApiOrderRefundSummary {
  ApiOrderRefundSummary.fromJson(Map<String, dynamic> json)
    : pendingCount = CatalogJson.quantity(json, 'pending_count'),
      completedCount = CatalogJson.quantity(json, 'completed_count'),
      pendingAmountMinor = _minorUnits(json, 'pending_amount'),
      completedAmountMinor = _minorUnits(json, 'completed_amount');

  final int pendingCount, completedCount;
  final int pendingAmountMinor, completedAmountMinor;

  bool get hasAny => pendingCount > 0 || completedCount > 0;
  bool get hasPending => pendingCount > 0;
}

ApiOrderRefundSummary? _nullableRefundSummary(Map<String, dynamic> json) {
  final raw = json['refund_summary'];
  if (raw == null) return null;
  if (raw is! Map<String, dynamic>) throw CatalogFailure.invalid;
  return ApiOrderRefundSummary.fromJson(raw);
}

class BankTransferInfo {
  BankTransferInfo.fromJson(Map<String, dynamic> json)
    : bankBin = CatalogJson.text(json, 'bank_bin'),
      bankCode = CatalogJson.text(json, 'bank_code'),
      bankName = CatalogJson.text(json, 'bank_name'),
      accountNo = CatalogJson.text(json, 'account_no'),
      accountName = CatalogJson.text(json, 'account_name'),
      amountMinor = _minorUnits(json, 'amount'),
      transferContent = CatalogJson.text(json, 'transfer_content'),
      qrPayload = CatalogJson.optionalText(json, 'qr_payload');

  final String bankBin;
  final String bankCode;
  final String bankName;
  final String accountNo;
  final String accountName;
  final int amountMinor;
  final String transferContent;
  final String qrPayload;

  bool get hasQrPayload => qrPayload.isNotEmpty;
}

BankTransferInfo? _nullableBankTransferInfo(Map<String, dynamic> json) {
  final raw = json['bank_transfer_info'];
  if (raw == null) return null;
  if (raw is! Map<String, dynamic>) throw CatalogFailure.invalid;
  return BankTransferInfo.fromJson(raw);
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
      originalSubtotalMinor = _nullableMinorUnits(json, 'original_subtotal'),
      originalTotalMinor = _nullableMinorUnits(json, 'original_total_amount'),
      paidAmountMinor = _nullableMinorUnits(json, 'paid_amount'),
      manualReviewRequired = _optionalBool(json, 'manual_review_required'),
      manualReviewReason = _nullableText(json, 'manual_review_reason'),
      manualReviewAt = json['manual_review_at'] == null
          ? null
          : _timestamp(json, 'manual_review_at'),
      status = CatalogJson.text(json, 'status'),
      paymentStatus = CatalogJson.text(json, 'payment_status'),
      paymentMethod = (_nullableText(json, 'payment_method') ?? 'cash')
          .toLowerCase(),
      paymentReference = _nullableText(json, 'payment_reference'),
      paymentConfirmedBy = _nullableText(json, 'payment_confirmed_by'),
      paymentConfirmedByName = _nullableText(json, 'payment_confirmed_by_name'),
      paymentConfirmedAt = json['payment_confirmed_at'] == null
          ? null
          : _timestamp(json, 'payment_confirmed_at'),
      paymentConfirmationNote = _nullableText(
        json,
        'payment_confirmation_note',
      ),
      bankTransferInfo = _nullableBankTransferInfo(json),
      refundSummary = _nullableRefundSummary(json),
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
      manualReviewReason,
      paymentReference,
      paymentConfirmedBy,
      paymentConfirmedByName,
      paymentConfirmationNote,
      cancellationReason;
  final DateTime? deliverySlot, paymentConfirmedAt, manualReviewAt;
  final DateTime createdAt, updatedAt;
  final int subtotalMinor, deliveryFeeMinor, totalMinor;
  final int? originalSubtotalMinor, originalTotalMinor, paidAmountMinor;
  final bool manualReviewRequired;
  final String status, paymentStatus, paymentMethod;
  final BankTransferInfo? bankTransferInfo;
  final ApiOrderRefundSummary? refundSummary;
  final int? itemCount;

  bool get isBankTransfer => paymentMethod == 'bank_transfer';
  bool get isPaid => paymentStatus.trim().toLowerCase() == 'paid';
  bool get isCancelled => status.trim().toLowerCase() == 'cancelled';
  bool get isAwaitingBankTransferConfirmation =>
      isBankTransfer && !isPaid && !isCancelled;
  bool get hasAdjustedTotal =>
      originalTotalMinor != null && originalTotalMinor != totalMinor;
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
      stallStatus = _nullableText(json, 'stall_status')?.toLowerCase(),
      stallLockReason = _nullableText(json, 'stall_lock_reason'),
      areaName = _nullableText(json, 'area_name'),
      unit = CatalogJson.text(json, 'unit'),
      unitPriceMinor = _minorUnits(json, 'unit_price'),
      quantity = CatalogJson.quantity(json, 'quantity'),
      lineTotalMinor = _minorUnits(json, 'line_total'),
      note = _nullableText(json, 'note'),
      itemStatus = _itemStatus(json),
      removalReason = _coalesceNullableText(
        json,
        'removal_reason',
        'excluded_reason',
      ),
      removedAt = _coalesceNullableTimestamp(json, 'removed_at', 'excluded_at'),
      isDeliverable = _nullableBool(json, 'is_deliverable') {
    if (quantity == 0) throw CatalogFailure.invalid;
  }

  final String id, orderId, marketId, productId, stallId;
  final String productName, stallName, unit, itemStatus;
  final String? stallCode, stallStatus, stallLockReason, areaName;
  final String? removalReason;
  final int unitPriceMinor, quantity, lineTotalMinor;
  final String? note;
  final DateTime? removedAt;
  final bool? isDeliverable;

  /// Món đã bị loại khỏi đơn do sạp bị khóa (tương thích cả Backend `4d6a953`
  /// dùng `removed_stall_locked` và payload lịch sử `excluded_stall_locked`).
  bool get isRemovedStallLocked =>
      itemStatus == 'removed_stall_locked' ||
      itemStatus == 'excluded_stall_locked';

  /// Alias tương thích ngược cho `isRemovedStallLocked`.
  bool get isExcludedStallLocked => isRemovedStallLocked;

  /// Alias tương thích ngược cho `removalReason`.
  String? get excludedReason => removalReason;

  /// Alias tương thích ngược cho `removedAt`.
  DateTime? get excludedAt => removedAt;

  /// Món vẫn đang ở trạng thái `active` (chưa bị loại) nhưng thuộc sạp bị khóa
  /// hoặc được máy chủ đánh dấu `is_deliverable == false`, đang chờ BQL xử lý.
  bool get isActivePendingManualReview =>
      !isRemovedStallLocked &&
      (stallStatus == 'locked' || isDeliverable == false);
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
    List<ApiOrderRefund> refunds = const <ApiOrderRefund>[],
  }) : items = List.unmodifiable(items),
       statusHistory = List.unmodifiable(statusHistory),
       refunds = List.unmodifiable(refunds);

  final ApiOrder order;
  final List<ApiOrderItem> items;
  final List<ApiOrderStatusChange> statusHistory;
  final List<ApiOrderRefund> refunds;
}
