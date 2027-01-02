// order.validator.js
// Validator kiểm tra dữ liệu đầu vào cho API đặt hàng và xem đơn hàng của khách hàng

const { ORDER_STATUSES } = require('../constants/order-statuses');
const { ALLOWED_PAYMENT_METHODS } = require('../utils/vietqr');

const UUID_REGEX = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const ISO_TIMESTAMP_REGEX = /^\d{4}-\d{2}-\d{2}(?:[T ]\d{2}:\d{2}(?::\d{2}(?:\.\d+)?)?(?:Z|[+-]\d{2}:?\d{2})?)?$/i;
const DATE_ONLY_REGEX = /^[1-9]\d{3}-\d{2}-\d{2}$/;

const ALLOWED_ORDER_STATUSES = ORDER_STATUSES;

const ALLOWED_PAYMENT_STATUSES = ['pending', 'unpaid', 'paid', 'failed', 'refunded'];

const MAX_ITEMS_PER_ORDER = 200;
const MAX_QUANTITY = 2147483647;
const MAX_REASON_LENGTH = 2000;
const MAX_KEYWORD_LENGTH = 200;

const FORBIDDEN_CUSTOMER_IDENTITY_FIELDS = ['customer_id', 'customerId', 'user_id', 'userId'];
const FORBIDDEN_ORDER_SYSTEM_FIELDS = [
  'id',
  'status',
  'payment_status',
  'paymentStatus',
  'payment_reference',
  'paymentReference',
  'payment_confirmed_by',
  'paymentConfirmedBy',
  'payment_confirmed_at',
  'paymentConfirmedAt',
  'payment_confirmation_note',
  'paymentConfirmationNote',
  'bank_transfer_info',
  'bankTransferInfo',
  'original_subtotal',
  'originalSubtotal',
  'original_total_amount',
  'originalTotalAmount',
  'paid_amount',
  'paidAmount',
  'manual_review_required',
  'manualReviewRequired',
  'manual_review_reason',
  'manualReviewReason',
  'manual_review_at',
  'manualReviewAt',
  'subtotal',
  'delivery_fee',
  'deliveryFee',
  'total_amount',
  'totalAmount',
  'shopper_id',
  'shopperId',
  'assigned_by',
  'assignedBy',
  'created_at',
  'createdAt',
  'updated_at',
  'updatedAt',
];

const FORBIDDEN_ITEM_FIELDS = [
  'id',
  'order_id',
  'orderId',
  'market_id',
  'marketId',
  'stall_id',
  'stallId',
  'product_name',
  'productName',
  'unit',
  'unit_price',
  'unitPrice',
  'price',
  'line_total',
  'lineTotal',
];

// Tạo đối tượng lỗi validation HTTP 400 kèm danh sách thông báo lỗi
function createValidationError(errors) {
  const error = new Error(errors.join('; '));
  error.status = 400;
  error.code = 'VALIDATION_ERROR';
  return error;
}

// Kiểm tra và chuyển đổi số lượng đặt hàng sang số nguyên dương hợp lệ
function parsePositiveQuantity(rawQuantity) {
  if (
    rawQuantity === undefined ||
    rawQuantity === null ||
    rawQuantity === '' ||
    typeof rawQuantity === 'boolean' ||
    typeof rawQuantity === 'object'
  ) {
    return null;
  }

  const numericQuantity = Number(rawQuantity);
  if (
    !Number.isInteger(numericQuantity) ||
    numericQuantity <= 0 ||
    numericQuantity > MAX_QUANTITY
  ) {
    return null;
  }

  return numericQuantity;
}

// Kiểm tra giá trị thời gian giao hàng dạng chuỗi ISO hợp lệ hoặc null
function isValidDeliverySlot(rawSlot) {
  if (rawSlot === undefined || rawSlot === null) {
    return true;
  }
  if (typeof rawSlot !== 'string') {
    return false;
  }
  const trimmed = rawSlot.trim();
  if (trimmed === '') {
    return true;
  }
  if (!ISO_TIMESTAMP_REGEX.test(trimmed)) {
    return false;
  }
  const timestamp = Date.parse(trimmed);
  return Number.isFinite(timestamp);
}

// Kiểm tra cặp khóa camelCase và snake_case không được mang giá trị xung đột
function checkConflictingPair(obj, camelKey, snakeKey, errors) {
  if (
    obj[camelKey] !== undefined &&
    obj[snakeKey] !== undefined &&
    obj[camelKey] !== obj[snakeKey]
  ) {
    errors.push(`Conflicting ${camelKey} and ${snakeKey} values`);
  }
}

// Kiểm tra dữ liệu đầu vào cho từng dòng sản phẩm trong đơn hàng
function validateOrderItem(item, index, errors) {
  if (!item || typeof item !== 'object' || Array.isArray(item)) {
    errors.push(`items[${index}] must be a JSON object`);
    return;
  }

  const allowedItemKeys = new Set(['productId', 'product_id', 'quantity', 'note']);

  for (const field of FORBIDDEN_ITEM_FIELDS) {
    if (item[field] !== undefined) {
      errors.push(`items[${index}].${field} cannot be set by client`);
    }
  }

  for (const key of Object.keys(item)) {
    if (!allowedItemKeys.has(key) && !FORBIDDEN_ITEM_FIELDS.includes(key)) {
      errors.push(`Unknown field in items[${index}]: ${key}`);
    }
  }

  checkConflictingPair(item, 'productId', 'product_id', errors);

  const productId = item.productId !== undefined ? item.productId : item.product_id;
  if (!UUID_REGEX.test(String(productId || ''))) {
    errors.push(`Invalid items[${index}].productId format`);
  }

  if (parsePositiveQuantity(item.quantity) === null) {
    errors.push(`items[${index}].quantity must be a positive integer`);
  }

  if (item.note !== undefined && item.note !== null) {
    if (typeof item.note !== 'string') {
      errors.push(`items[${index}].note must be a string or null`);
    } else if (item.note.trim().length > 1000) {
      errors.push(`items[${index}].note must be at most 1000 characters`);
    }
  }
}

// Kiểm tra dữ liệu đầu vào khi khách hàng tạo đơn hàng mới
function validateCreateOrder(req, res, next) {
  const body = req.body;
  if (!body || typeof body !== 'object' || Array.isArray(body)) {
    return next(createValidationError(['Request body must be a JSON object']));
  }

  const errors = [];
  const allowedKeys = new Set([
    'marketId',
    'market_id',
    'deliveryAddress',
    'delivery_address',
    'deliveryNote',
    'delivery_note',
    'deliverySlot',
    'delivery_slot',
    'paymentMethod',
    'payment_method',
    'items',
  ]);

  for (const field of FORBIDDEN_CUSTOMER_IDENTITY_FIELDS) {
    if (body[field] !== undefined) {
      errors.push('Customer identity is taken from the authenticated user');
      break;
    }
  }

  for (const field of FORBIDDEN_ORDER_SYSTEM_FIELDS) {
    if (body[field] !== undefined) {
      errors.push(`System-managed or server-computed field ${field} is not allowed`);
    }
  }

  for (const key of Object.keys(body)) {
    if (
      !allowedKeys.has(key) &&
      !FORBIDDEN_CUSTOMER_IDENTITY_FIELDS.includes(key) &&
      !FORBIDDEN_ORDER_SYSTEM_FIELDS.includes(key)
    ) {
      errors.push(`Unknown field: ${key}`);
    }
  }

  checkConflictingPair(body, 'marketId', 'market_id', errors);
  checkConflictingPair(body, 'deliveryAddress', 'delivery_address', errors);
  checkConflictingPair(body, 'deliveryNote', 'delivery_note', errors);
  checkConflictingPair(body, 'deliverySlot', 'delivery_slot', errors);
  checkConflictingPair(body, 'paymentMethod', 'payment_method', errors);

  const rawMarketId = body.marketId !== undefined ? body.marketId : body.market_id;
  if (rawMarketId !== undefined && rawMarketId !== null && rawMarketId !== '') {
    if (!UUID_REGEX.test(String(rawMarketId))) {
      errors.push('Invalid marketId format');
    }
  }

  const rawAddress =
    body.deliveryAddress !== undefined ? body.deliveryAddress : body.delivery_address;
  if (typeof rawAddress !== 'string' || rawAddress.trim() === '') {
    errors.push('deliveryAddress is required');
  } else if (rawAddress.trim().length > 1000) {
    errors.push('deliveryAddress must be at most 1000 characters');
  }

  const rawNote = body.deliveryNote !== undefined ? body.deliveryNote : body.delivery_note;
  if (rawNote !== undefined && rawNote !== null) {
    if (typeof rawNote !== 'string') {
      errors.push('deliveryNote must be a string or null');
    } else if (rawNote.trim().length > 1000) {
      errors.push('deliveryNote must be at most 1000 characters');
    }
  }

  const rawSlot = body.deliverySlot !== undefined ? body.deliverySlot : body.delivery_slot;
  if (!isValidDeliverySlot(rawSlot)) {
    errors.push('deliverySlot must be a valid ISO timestamp or null');
  }

  const rawPaymentMethod =
    body.paymentMethod !== undefined ? body.paymentMethod : body.payment_method;
  if (rawPaymentMethod !== undefined && rawPaymentMethod !== null && rawPaymentMethod !== '') {
    if (typeof rawPaymentMethod !== 'string') {
      errors.push('paymentMethod must be a valid string');
    } else {
      const normalizedMethod = rawPaymentMethod.trim().toLowerCase();
      if (normalizedMethod !== '' && !ALLOWED_PAYMENT_METHODS.includes(normalizedMethod)) {
        errors.push(`paymentMethod must be one of: ${ALLOWED_PAYMENT_METHODS.join(', ')}`);
      }
    }
  }

  if (!Array.isArray(body.items) || body.items.length === 0) {
    errors.push('items must be a non-empty array');
  } else if (body.items.length > MAX_ITEMS_PER_ORDER) {
    errors.push(`items must contain at most ${MAX_ITEMS_PER_ORDER} entries`);
  } else {
    body.items.forEach((item, index) => validateOrderItem(item, index, errors));
  }

  if (errors.length > 0) {
    return next(createValidationError(errors));
  }

  return next();
}

// Kiểm tra chuỗi ngày YYYY-MM-DD có tồn tại thực tế trên lịch dương
function isValidDateString(rawDate) {
  if (typeof rawDate !== 'string' || !DATE_ONLY_REGEX.test(rawDate)) {
    return false;
  }
  const timestamp = Date.parse(`${rawDate}T00:00:00.000Z`);
  if (!Number.isFinite(timestamp)) {
    return false;
  }
  return new Date(timestamp).toISOString().startsWith(rawDate);
}

// Chuẩn hóa và kiểm tra lý do hủy đơn từ các khóa alias (cancelReason, cancel_reason, reason)
function resolveCancelReason(body, errors) {
  checkConflictingPair(body, 'cancelReason', 'cancel_reason', errors);

  const primary = body.cancelReason !== undefined ? body.cancelReason : body.cancel_reason;
  if (primary !== undefined && body.reason !== undefined && primary !== body.reason) {
    errors.push('Conflicting cancelReason and reason values');
  }

  const rawReason = primary !== undefined ? primary : body.reason;
  if (typeof rawReason !== 'string' || rawReason.trim() === '') {
    errors.push('cancelReason is required');
    return null;
  }

  const trimmed = rawReason.trim();
  if (trimmed.length > MAX_REASON_LENGTH) {
    errors.push(`cancelReason must be at most ${MAX_REASON_LENGTH} characters`);
    return null;
  }

  return trimmed;
}

// Kiểm tra bộ lọc trạng thái trong query danh sách đơn hàng của khách hàng
function validateMyOrdersQuery(req, res, next) {
  const { status, paymentStatus, payment_status: snakePaymentStatus } = req.query;

  if (
    status !== undefined &&
    status !== '' &&
    status !== 'all' &&
    !ALLOWED_ORDER_STATUSES.includes(status)
  ) {
    return next(createValidationError(['Invalid status filter']));
  }

  if (
    paymentStatus !== undefined &&
    snakePaymentStatus !== undefined &&
    paymentStatus !== snakePaymentStatus
  ) {
    return next(createValidationError(['Conflicting paymentStatus and payment_status values']));
  }

  const resolvedPaymentStatus = paymentStatus !== undefined ? paymentStatus : snakePaymentStatus;
  if (
    resolvedPaymentStatus !== undefined &&
    resolvedPaymentStatus !== '' &&
    !ALLOWED_PAYMENT_STATUSES.includes(resolvedPaymentStatus)
  ) {
    return next(createValidationError(['Invalid paymentStatus filter']));
  }

  return next();
}

// Kiểm tra query lọc danh sách đơn hàng được phân công cho shopper (market_id, date, status, keyword)
function validateAssignedOrdersQuery(req, res, next) {
  const errors = [];
  const q = req.query || {};

  checkConflictingPair(q, 'marketId', 'market_id', errors);
  const marketId = q.marketId !== undefined ? q.marketId : q.market_id;
  if (marketId !== undefined && marketId !== '' && !UUID_REGEX.test(String(marketId))) {
    errors.push('Invalid marketId format');
  }

  if (
    q.status !== undefined &&
    q.status !== '' &&
    q.status !== 'all' &&
    !ALLOWED_ORDER_STATUSES.includes(q.status)
  ) {
    errors.push('Invalid status filter');
  }

  if (q.date !== undefined && q.date !== '' && !isValidDateString(q.date)) {
    errors.push('Invalid date format (expected YYYY-MM-DD)');
  }

  checkConflictingPair(q, 'keyword', 'q', errors);
  const keyword = q.keyword !== undefined ? q.keyword : q.q;
  if (keyword !== undefined && keyword !== '') {
    if (typeof keyword !== 'string') {
      errors.push('keyword must be a string');
    } else if (keyword.trim().length > MAX_KEYWORD_LENGTH) {
      errors.push(`keyword must be at most ${MAX_KEYWORD_LENGTH} characters`);
    }
  }

  if (errors.length > 0) {
    return next(createValidationError(errors));
  }

  return next();
}

// Kiểm tra dữ liệu đầu vào khi cập nhật trạng thái đơn hàng
function validateUpdateOrderStatus(req, res, next) {
  const body = req.body;
  if (!body || typeof body !== 'object' || Array.isArray(body)) {
    return next(createValidationError(['Request body must be a JSON object']));
  }

  const errors = [];
  const allowedKeys = new Set([
    'status',
    'cancelReason',
    'cancel_reason',
    'reason',
    'note',
    'clearManualReview',
    'clear_manual_review',
  ]);
  for (const key of Object.keys(body)) {
    if (!allowedKeys.has(key)) {
      errors.push(`Unknown field: ${key}`);
    }
  }
  checkConflictingPair(body, 'clearManualReview', 'clear_manual_review', errors);

  const status = typeof body.status === 'string' ? body.status.trim() : '';
  if (!ALLOWED_ORDER_STATUSES.includes(status)) {
    errors.push('Invalid order status');
  }

  let reason = null;
  if (status === 'cancelled') {
    reason = resolveCancelReason(body, errors);
  } else if (
    body.cancelReason !== undefined ||
    body.cancel_reason !== undefined ||
    body.reason !== undefined
  ) {
    errors.push('cancelReason is only allowed when status is cancelled');
  }

  let note = null;
  if (body.note !== undefined && body.note !== null) {
    if (typeof body.note !== 'string') {
      errors.push('note must be a string or null');
    } else if (body.note.trim().length > 1000) {
      errors.push('note must be at most 1000 characters');
    } else if (body.note.trim() !== '') {
      note = body.note.trim();
    }
  }

  const rawClear =
    body.clearManualReview !== undefined ? body.clearManualReview : body.clear_manual_review;
  let clearManualReview = false;
  if (rawClear !== undefined && rawClear !== null) {
    if (typeof rawClear !== 'boolean') {
      errors.push('clearManualReview must be a boolean');
    } else {
      clearManualReview = rawClear;
    }
  }

  if (errors.length > 0) {
    return next(createValidationError(errors));
  }

  req.validatedStatusPayload = { status, reason, note, clearManualReview };
  return next();
}

// Kiểm tra dữ liệu đầu vào khi hủy đơn hàng
function validateCancelOrder(req, res, next) {
  const body = req.body;
  if (!body || typeof body !== 'object' || Array.isArray(body)) {
    return next(createValidationError(['Request body must be a JSON object']));
  }

  const errors = [];
  const allowedKeys = new Set(['cancelReason', 'cancel_reason', 'reason']);
  for (const key of Object.keys(body)) {
    if (!allowedKeys.has(key)) {
      errors.push(`Unknown field: ${key}`);
    }
  }

  const reason = resolveCancelReason(body, errors);
  if (errors.length > 0) {
    return next(createValidationError(errors));
  }

  req.validatedCancelReason = reason;
  return next();
}

// Kiểm tra dữ liệu phân công shopper cho đơn hàng (chỉ admin, shopperId hợp lệ)
function validateAssignShopper(req, res, next) {
  const body = req.body;
  if (!body || typeof body !== 'object' || Array.isArray(body)) {
    return next(createValidationError(['Request body must be a JSON object']));
  }

  const errors = [];
  const allowedKeys = new Set(['shopperId', 'shopper_id']);
  for (const key of Object.keys(body)) {
    if (!allowedKeys.has(key)) {
      errors.push(`Unknown field: ${key}`);
    }
  }

  checkConflictingPair(body, 'shopperId', 'shopper_id', errors);
  const rawShopperId = body.shopperId !== undefined ? body.shopperId : body.shopper_id;
  if (!UUID_REGEX.test(String(rawShopperId || ''))) {
    errors.push('Invalid shopperId format');
  }

  if (errors.length > 0) {
    return next(createValidationError(errors));
  }

  req.validatedShopperId = String(rawShopperId).trim();
  return next();
}

const ALLOWED_REFUND_TYPES = ['full', 'partial'];
const MAX_REFUND_AMOUNT_VND = 9999999999n;

// Chuyển đổi số tiền VND nguyên dương (số hoặc chuỗi thập phân .00) sang đơn vị xu nguyên (BigInt)
function parsePositiveWholeVndToCents(rawValue) {
  if (typeof rawValue === 'number') {
    if (!Number.isSafeInteger(rawValue) || rawValue <= 0) return null;
    const vnd = BigInt(rawValue);
    if (vnd > MAX_REFUND_AMOUNT_VND) return null;
    return vnd * 100n;
  }
  if (typeof rawValue === 'string') {
    const trimmed = rawValue.trim();
    const match = /^(\d+)(?:\.(\d{1,2}))?$/.exec(trimmed);
    if (!match) return null;
    const frac = (match[2] || '').padEnd(2, '0');
    if (frac !== '00') return null;
    const vnd = BigInt(match[1]);
    if (vnd <= 0n || vnd > MAX_REFUND_AMOUNT_VND) return null;
    return vnd * 100n;
  }
  return null;
}

// Kiểm tra dữ liệu đầu vào khi BQL xác nhận đã nhận tiền chuyển khoản QR thủ công
function validateConfirmOrderPayment(req, res, next) {
  const body = req.body === undefined ? {} : req.body;
  if (!body || typeof body !== 'object' || Array.isArray(body)) {
    return next(createValidationError(['Request body must be a JSON object']));
  }

  const errors = [];
  const allowedKeys = new Set(['note', 'receivedAmount', 'received_amount']);
  for (const key of Object.keys(body)) {
    if (!allowedKeys.has(key)) {
      errors.push(`Unknown field: ${key}`);
    }
  }
  checkConflictingPair(body, 'receivedAmount', 'received_amount', errors);

  let note = null;
  if (body.note !== undefined && body.note !== null) {
    if (typeof body.note !== 'string') {
      errors.push('note must be a string or null');
    } else if (body.note.trim().length > 1000) {
      errors.push('note must be at most 1000 characters');
    } else if (body.note.trim() !== '') {
      note = body.note.trim();
    }
  }

  const rawReceived =
    body.receivedAmount !== undefined ? body.receivedAmount : body.received_amount;
  let receivedAmountCents = null;
  if (rawReceived !== undefined && rawReceived !== null && rawReceived !== '') {
    receivedAmountCents = parsePositiveWholeVndToCents(rawReceived);
    if (receivedAmountCents === null) {
      errors.push('receivedAmount must be a positive whole VND amount');
    }
  }

  if (errors.length > 0) {
    return next(createValidationError(errors));
  }

  req.validatedPaymentConfirmPayload = { note, receivedAmountCents };
  return next();
}

// Kiểm tra định dạng UUID của tham số đường dẫn :refundId
function validateRefundIdParam(req, res, next) {
  const raw = req.params && req.params.refundId;
  if (typeof raw !== 'string' || !UUID_REGEX.test(raw.trim())) {
    return next(createValidationError(['Invalid refundId UUID format']));
  }
  return next();
}

// Kiểm tra dữ liệu đầu vào khi BQL ghi nhận yêu cầu hoàn tiền thủ công cho đơn QR
function validateCreateOrderRefund(req, res, next) {
  const body = req.body;
  if (!body || typeof body !== 'object' || Array.isArray(body)) {
    return next(createValidationError(['Request body must be a JSON object']));
  }

  const errors = [];
  const allowedKeys = new Set([
    'amount',
    'reason',
    'refundType',
    'refund_type',
    'idempotencyKey',
    'idempotency_key',
    'clearManualReview',
    'clear_manual_review',
  ]);
  for (const key of Object.keys(body)) {
    if (!allowedKeys.has(key)) {
      errors.push(`Unknown field: ${key}`);
    }
  }
  checkConflictingPair(body, 'refundType', 'refund_type', errors);
  checkConflictingPair(body, 'idempotencyKey', 'idempotency_key', errors);
  checkConflictingPair(body, 'clearManualReview', 'clear_manual_review', errors);

  const amountCents = parsePositiveWholeVndToCents(body.amount);
  if (amountCents === null) {
    errors.push('amount must be a positive whole VND amount');
  }

  let reason = null;
  if (typeof body.reason !== 'string' || body.reason.trim() === '') {
    errors.push('reason is required and must be a non-empty string');
  } else if (body.reason.trim().length > 1000) {
    errors.push('reason must be at most 1000 characters');
  } else {
    reason = body.reason.trim();
  }

  const rawType = body.refundType !== undefined ? body.refundType : body.refund_type;
  let refundType = null;
  if (rawType !== undefined && rawType !== null && rawType !== '') {
    if (typeof rawType !== 'string' || !ALLOWED_REFUND_TYPES.includes(rawType.trim().toLowerCase())) {
      errors.push(`refundType must be one of: ${ALLOWED_REFUND_TYPES.join(', ')}`);
    } else {
      refundType = rawType.trim().toLowerCase();
    }
  }

  const rawKey =
    body.idempotencyKey !== undefined ? body.idempotencyKey : body.idempotency_key;
  let idempotencyKey = null;
  if (rawKey !== undefined && rawKey !== null && rawKey !== '') {
    if (typeof rawKey !== 'string' || rawKey.trim().length > 120) {
      errors.push('idempotencyKey must be a string at most 120 characters');
    } else {
      idempotencyKey = rawKey.trim();
    }
  }

  const rawClear =
    body.clearManualReview !== undefined ? body.clearManualReview : body.clear_manual_review;
  let clearManualReview = false;
  if (rawClear !== undefined && rawClear !== null) {
    if (typeof rawClear !== 'boolean') {
      errors.push('clearManualReview must be a boolean');
    } else {
      clearManualReview = rawClear;
    }
  }

  if (errors.length > 0) {
    return next(createValidationError(errors));
  }

  req.validatedCreateRefundPayload = {
    amountCents,
    reason,
    refundType,
    idempotencyKey,
    clearManualReview,
  };
  return next();
}

// Kiểm tra dữ liệu đầu vào khi BQL xác nhận đã hoàn tiền thủ công bên ngoài hệ thống
function validateCompleteOrderRefund(req, res, next) {
  const body = req.body === undefined ? {} : req.body;
  if (!body || typeof body !== 'object' || Array.isArray(body)) {
    return next(createValidationError(['Request body must be a JSON object']));
  }

  const errors = [];
  const allowedKeys = new Set(['externalReference', 'external_reference', 'note']);
  for (const key of Object.keys(body)) {
    if (!allowedKeys.has(key)) {
      errors.push(`Unknown field: ${key}`);
    }
  }
  checkConflictingPair(body, 'externalReference', 'external_reference', errors);

  const rawRef =
    body.externalReference !== undefined ? body.externalReference : body.external_reference;
  let externalReference = null;
  if (rawRef !== undefined && rawRef !== null) {
    if (typeof rawRef !== 'string') {
      errors.push('externalReference must be a string or null');
    } else if (rawRef.trim().length > 120) {
      errors.push('externalReference must be at most 120 characters');
    } else if (rawRef.trim() !== '') {
      externalReference = rawRef.trim();
    }
  }

  let note = null;
  if (body.note !== undefined && body.note !== null) {
    if (typeof body.note !== 'string') {
      errors.push('note must be a string or null');
    } else if (body.note.trim().length > 1000) {
      errors.push('note must be at most 1000 characters');
    } else if (body.note.trim() !== '') {
      note = body.note.trim();
    }
  }

  if (errors.length > 0) {
    return next(createValidationError(errors));
  }

  req.validatedCompleteRefundPayload = { externalReference, note };
  return next();
}

// Kiểm tra định dạng UUID của tham số đường dẫn :itemId
function validateItemIdParam(req, res, next) {
  const raw = req.params && req.params.itemId;
  if (typeof raw !== 'string' || !UUID_REGEX.test(raw.trim())) {
    return next(createValidationError(['Invalid itemId UUID format']));
  }
  return next();
}

// Kiểm tra dữ liệu đầu vào khi Admin loại dòng sản phẩm thuộc sạp bị khóa khỏi đơn shopping/delivering
function validateRemoveLockedOrderItem(req, res, next) {
  const body = req.body;
  if (!body || typeof body !== 'object' || Array.isArray(body)) {
    return next(createValidationError(['Request body must be a JSON object']));
  }

  const errors = [];
  const allowedKeys = new Set(['reason']);
  for (const key of Object.keys(body)) {
    if (!allowedKeys.has(key)) {
      errors.push(`Unknown field: ${key}`);
    }
  }

  let reason = null;
  if (typeof body.reason !== 'string' || body.reason.trim() === '') {
    errors.push('reason is required and must be a non-empty string');
  } else if (body.reason.trim().length > 1000) {
    errors.push('reason must be at most 1000 characters');
  } else {
    reason = body.reason.trim();
  }

  if (errors.length > 0) {
    return next(createValidationError(errors));
  }

  req.validatedRemoveLockedItemPayload = { reason };
  return next();
}

module.exports = {
  validateAssignShopper,
  validateAssignedOrdersQuery,
  validateUpdateOrderStatus,
  validateCancelOrder,
  validateConfirmOrderPayment,
  validateRefundIdParam,
  validateItemIdParam,
  validateCreateOrderRefund,
  validateCompleteOrderRefund,
  validateRemoveLockedOrderItem,
  ALLOWED_ORDER_STATUSES,
  ALLOWED_PAYMENT_METHODS,
  ALLOWED_PAYMENT_STATUSES,
  ALLOWED_REFUND_TYPES,
  parsePositiveQuantity,
  parsePositiveWholeVndToCents,
  isValidDeliverySlot,
  isValidDateString,
  validateCreateOrder,
  validateMyOrdersQuery,
};
