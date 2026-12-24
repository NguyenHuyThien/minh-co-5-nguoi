// order.validator.js
// Validator kiểm tra dữ liệu đầu vào cho API đặt hàng và xem đơn hàng của khách hàng

const UUID_REGEX = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const ISO_TIMESTAMP_REGEX = /^\d{4}-\d{2}-\d{2}(?:[T ]\d{2}:\d{2}(?::\d{2}(?:\.\d+)?)?(?:Z|[+-]\d{2}:?\d{2})?)?$/i;

const ALLOWED_ORDER_STATUSES = [
  'pending',
  'confirmed',
  'preparing',
  'ready',
  'delivering',
  'completed',
  'cancelled',
];

const ALLOWED_PAYMENT_STATUSES = ['pending', 'paid', 'failed', 'refunded'];

const MAX_ITEMS_PER_ORDER = 200;
const MAX_QUANTITY = 2147483647;

const FORBIDDEN_CUSTOMER_IDENTITY_FIELDS = ['customer_id', 'customerId', 'user_id', 'userId'];
const FORBIDDEN_ORDER_SYSTEM_FIELDS = [
  'id',
  'status',
  'payment_status',
  'paymentStatus',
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

// Kiểm tra bộ lọc trạng thái trong query danh sách đơn hàng của khách hàng
function validateMyOrdersQuery(req, res, next) {
  const { status, paymentStatus, payment_status: snakePaymentStatus } = req.query;

  if (status !== undefined && status !== '' && !ALLOWED_ORDER_STATUSES.includes(status)) {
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

module.exports = {
  validateAssignShopper,
  ALLOWED_ORDER_STATUSES,
  ALLOWED_PAYMENT_STATUSES,
  parsePositiveQuantity,
  isValidDeliverySlot,
  validateCreateOrder,
  validateMyOrdersQuery,
};
