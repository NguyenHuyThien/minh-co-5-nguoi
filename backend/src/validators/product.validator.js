// product.validator.js
// Validator kiểm tra dữ liệu đầu vào cho các API quản lý sản phẩm của tiểu thương

const UUID_REGEX = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const ALLOWED_PRODUCT_STATUSES = ['pending', 'approved', 'hidden', 'rejected'];
const MAX_PRICE = 9999999999.99;
const MAX_STOCK_QUANTITY = 2147483647;

const FORBIDDEN_IDENTITY_FIELDS = ['owner_id', 'ownerId', 'user_id', 'userId'];
const FORBIDDEN_SYSTEM_FIELDS = [
  'id',
  'created_at',
  'createdAt',
  'updated_at',
  'updatedAt',
  'is_in_stock',
  'isInStock',
  'image_url',
  'imageUrl',
];

// Tạo lỗi validation HTTP 400 kèm danh sách thông báo lỗi
function createValidationError(errors) {
  const error = new Error(errors.join('; '));
  error.status = 400;
  error.code = 'VALIDATION_ERROR';
  return error;
}

// Kiểm tra và chuyển đổi giá sản phẩm sang số hợp lệ không âm
function parseValidPrice(rawPrice) {
  if (
    rawPrice === undefined ||
    rawPrice === null ||
    rawPrice === '' ||
    typeof rawPrice === 'boolean' ||
    typeof rawPrice === 'object'
  ) {
    return null;
  }

  const numericPrice = Number(rawPrice);
  if (!Number.isFinite(numericPrice) || numericPrice < 0 || numericPrice > MAX_PRICE) {
    return null;
  }

  return numericPrice;
}

// Kiểm tra và chuyển đổi số lượng tồn kho sang số nguyên không âm
function parseValidStockQuantity(rawStock) {
  if (
    rawStock === undefined ||
    rawStock === null ||
    rawStock === '' ||
    typeof rawStock === 'boolean' ||
    typeof rawStock === 'object'
  ) {
    return null;
  }

  const numericStock = Number(rawStock);
  if (
    !Number.isInteger(numericStock) ||
    numericStock < 0 ||
    numericStock > MAX_STOCK_QUANTITY
  ) {
    return null;
  }

  return numericStock;
}

// Kiểm tra dữ liệu đầu vào khi tiểu thương tạo sản phẩm mới
function validateCreateProduct(req, res, next) {
  const body = req.body;
  if (!body || typeof body !== 'object' || Array.isArray(body)) {
    return next(createValidationError(['Request body must be a JSON object']));
  }

  const errors = [];
  const allowedKeys = new Set([
    'stallId',
    'stall_id',
    'name',
    'description',
    'price',
    'unit',
    'stockQuantity',
    'stock_quantity',
  ]);

  for (const field of FORBIDDEN_IDENTITY_FIELDS) {
    if (body[field] !== undefined) {
      errors.push('Owner identity is taken from the authenticated user');
      break;
    }
  }

  if (body.status !== undefined) {
    errors.push('Product status cannot be set by client');
  }

  for (const field of FORBIDDEN_SYSTEM_FIELDS) {
    if (body[field] !== undefined) {
      errors.push(`System-managed field ${field} is not allowed`);
    }
  }

  for (const key of Object.keys(body)) {
    if (
      !allowedKeys.has(key) &&
      !FORBIDDEN_IDENTITY_FIELDS.includes(key) &&
      !FORBIDDEN_SYSTEM_FIELDS.includes(key) &&
      key !== 'status'
    ) {
      errors.push(`Unknown field: ${key}`);
    }
  }

  if (
    body.stallId !== undefined &&
    body.stall_id !== undefined &&
    body.stallId !== body.stall_id
  ) {
    errors.push('Conflicting stallId and stall_id values');
  }

  const stallId = body.stallId !== undefined ? body.stallId : body.stall_id;
  if (!UUID_REGEX.test(String(stallId || ''))) {
    errors.push('Invalid stallId format');
  }

  if (typeof body.name !== 'string' || body.name.trim() === '') {
    errors.push('name is required');
  } else if (body.name.trim().length > 150) {
    errors.push('name must be at most 150 characters');
  }

  if (
    body.description !== undefined &&
    body.description !== null &&
    typeof body.description !== 'string'
  ) {
    errors.push('description must be a string');
  }

  if (parseValidPrice(body.price) === null) {
    errors.push('price must be a valid non-negative number');
  }

  if (typeof body.unit !== 'string' || body.unit.trim() === '') {
    errors.push('unit is required');
  } else if (body.unit.trim().length > 30) {
    errors.push('unit must be at most 30 characters');
  }

  if (
    body.stockQuantity !== undefined &&
    body.stock_quantity !== undefined &&
    body.stockQuantity !== body.stock_quantity
  ) {
    errors.push('Conflicting stockQuantity and stock_quantity values');
  }

  const rawStock =
    body.stockQuantity !== undefined ? body.stockQuantity : body.stock_quantity;
  if (rawStock !== undefined && parseValidStockQuantity(rawStock) === null) {
    errors.push('stockQuantity must be a non-negative integer');
  }

  if (errors.length > 0) {
    return next(createValidationError(errors));
  }

  return next();
}

// Kiểm tra bộ lọc trạng thái trong query danh sách sản phẩm của tiểu thương
function validateMyProductsQuery(req, res, next) {
  const { status } = req.query;
  if (
    status !== undefined &&
    status !== '' &&
    !ALLOWED_PRODUCT_STATUSES.includes(status)
  ) {
    return next(createValidationError(['Invalid status filter']));
  }
  return next();
}

// Kiểm tra dữ liệu đầu vào khi cập nhật thông tin cơ bản sản phẩm
function validateUpdateProduct(req, res, next) {
  const body = req.body;
  if (!body || typeof body !== 'object' || Array.isArray(body)) {
    return next(createValidationError(['Request body must be a JSON object']));
  }

  const keys = Object.keys(body);
  if (keys.length === 0) {
    return next(createValidationError(['At least one updatable field is required']));
  }

  const errors = [];
  const allowedKeys = new Set([
    'name',
    'description',
    'unit',
    'stockQuantity',
    'stock_quantity',
  ]);

  if (body.price !== undefined) {
    errors.push('price must be updated via PATCH /api/products/:id/price');
  }
  if (body.stallId !== undefined || body.stall_id !== undefined) {
    errors.push('stall_id cannot be changed');
  }
  if (body.status !== undefined) {
    errors.push('status must be updated via PATCH /api/products/:id/status');
  }

  for (const field of FORBIDDEN_IDENTITY_FIELDS) {
    if (body[field] !== undefined) {
      errors.push('Owner identity cannot be modified');
      break;
    }
  }

  for (const field of FORBIDDEN_SYSTEM_FIELDS) {
    if (body[field] !== undefined) {
      errors.push(`System-managed field ${field} cannot be modified`);
    }
  }

  for (const key of keys) {
    if (
      !allowedKeys.has(key) &&
      key !== 'price' &&
      key !== 'stallId' &&
      key !== 'stall_id' &&
      key !== 'status' &&
      !FORBIDDEN_IDENTITY_FIELDS.includes(key) &&
      !FORBIDDEN_SYSTEM_FIELDS.includes(key)
    ) {
      errors.push(`Field ${key} is not allowed`);
    }
  }

  if (body.name !== undefined) {
    if (typeof body.name !== 'string' || body.name.trim() === '') {
      errors.push('name must be a non-empty string');
    } else if (body.name.trim().length > 150) {
      errors.push('name must be at most 150 characters');
    }
  }

  if (
    body.description !== undefined &&
    body.description !== null &&
    typeof body.description !== 'string'
  ) {
    errors.push('description must be a string or null');
  }

  if (body.unit !== undefined) {
    if (typeof body.unit !== 'string' || body.unit.trim() === '') {
      errors.push('unit must be a non-empty string');
    } else if (body.unit.trim().length > 30) {
      errors.push('unit must be at most 30 characters');
    }
  }

  if (
    body.stockQuantity !== undefined &&
    body.stock_quantity !== undefined &&
    body.stockQuantity !== body.stock_quantity
  ) {
    errors.push('Conflicting stockQuantity and stock_quantity values');
  }

  const rawStock =
    body.stockQuantity !== undefined ? body.stockQuantity : body.stock_quantity;
  if (rawStock !== undefined && parseValidStockQuantity(rawStock) === null) {
    errors.push('stock_quantity must be a non-negative integer');
  }

  if (errors.length > 0) {
    return next(createValidationError(errors));
  }

  return next();
}

// Kiểm tra dữ liệu đầu vào khi cập nhật giá sản phẩm
function validateUpdateProductPrice(req, res, next) {
  const body = req.body;
  if (!body || typeof body !== 'object' || Array.isArray(body)) {
    return next(createValidationError(['Request body must be a JSON object']));
  }

  const errors = [];
  for (const key of Object.keys(body)) {
    if (key !== 'price') {
      errors.push(`Field ${key} is not allowed in price update`);
    }
  }

  if (parseValidPrice(body.price) === null) {
    errors.push('price must be a valid non-negative number');
  }

  if (errors.length > 0) {
    return next(createValidationError(errors));
  }

  return next();
}

// Kiểm tra dữ liệu đầu vào khi cập nhật trạng thái sản phẩm
function validateUpdateProductStatus(req, res, next) {
  const body = req.body;
  if (!body || typeof body !== 'object' || Array.isArray(body)) {
    return next(createValidationError(['Request body must be a JSON object']));
  }

  const errors = [];
  for (const key of Object.keys(body)) {
    if (key !== 'status') {
      errors.push(`Field ${key} is not allowed in status update`);
    }
  }

  if (typeof body.status !== 'string' || !ALLOWED_PRODUCT_STATUSES.includes(body.status)) {
    errors.push('status must be one of: pending, approved, hidden, rejected');
  }

  if (errors.length > 0) {
    return next(createValidationError(errors));
  }

  return next();
}

// Kiểm tra body duyệt/từ chối sản phẩm: phải rỗng (schema hiện chưa có cột lưu lý do từ chối)
function validateReviewProductBody(req, res, next) {
  const body = req.body;
  if (body === undefined || body === null) {
    return next();
  }
  if (typeof body !== 'object' || Array.isArray(body)) {
    return next(createValidationError(['Request body must be a JSON object']));
  }
  const fields = Object.keys(body);
  if (fields.length > 0) {
    return next(
      createValidationError([
        `Request body must be empty (unexpected: ${fields.join(', ')}); rejection reason is not supported by the current schema`,
      ])
    );
  }
  return next();
}

module.exports = {
  validateReviewProductBody,
  ALLOWED_PRODUCT_STATUSES,
  validateCreateProduct,
  validateMyProductsQuery,
  validateUpdateProduct,
  validateUpdateProductPrice,
  validateUpdateProductStatus,
};
