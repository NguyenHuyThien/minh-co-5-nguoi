// complaint.validator.js
// Validator kiểm tra dữ liệu đầu vào cho các API khiếu nại (khách hàng và Admin/BQL)

const { COMPLAINT_STATUSES } = require('../constants/complaint-statuses');

const UUID_REGEX = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

const MAX_TITLE_LENGTH = 200;
const MAX_CONTENT_LENGTH = 5000;
const MAX_CATEGORY_LENGTH = 100;
const MAX_RESOLUTION_METHOD_LENGTH = 2000;
const MAX_ADMIN_RESPONSE_LENGTH = 5000;
const MAX_SEARCH_LENGTH = 200;

const ALLOWED_FILTER_STATUSES = [...COMPLAINT_STATUSES, 'all'];

const FORBIDDEN_IDENTITY_FIELDS = ['customer_id', 'customerId', 'user_id', 'userId'];
const FORBIDDEN_ADMIN_FIELDS = [
  'id',
  'status',
  'category',
  'admin_response',
  'adminResponse',
  'handled_by',
  'handledBy',
  'resolution_method',
  'resolutionMethod',
  'processed_at',
  'processedAt',
  'resolved_at',
  'resolvedAt',
  'created_at',
  'createdAt',
  'image_url',
  'imageUrl',
  'images',
];
const FORBIDDEN_ADMIN_UPDATE_SYSTEM_FIELDS = [
  'id',
  'order_id',
  'orderId',
  'customer_id',
  'customerId',
  'user_id',
  'userId',
  'title',
  'content',
  'handled_by',
  'handledBy',
  'processed_at',
  'processedAt',
  'resolved_at',
  'resolvedAt',
  'created_at',
  'createdAt',
  'image_url',
  'imageUrl',
  'images',
];

// Tạo đối tượng lỗi validation HTTP 400 từ danh sách thông báo lỗi
function createValidationError(errors) {
  const error = new Error(errors.join('; '));
  error.status = 400;
  error.code = 'VALIDATION_ERROR';
  return error;
}

// Kiểm tra cặp trường camelCase và snake_case không được có giá trị xung đột
function checkConflictingPair(body, camelKey, snakeKey, errors) {
  if (
    body[camelKey] !== undefined &&
    body[snakeKey] !== undefined &&
    body[camelKey] !== body[snakeKey]
  ) {
    errors.push(`Conflicting ${camelKey} and ${snakeKey} values`);
  }
}

// Lấy và kiểm tra một tham số UUID tùy chọn từ cặp query camelCase/snake_case
function parseOptionalUuidQuery(query, camelKey, snakeKey, errors) {
  const camelVal = query[camelKey];
  const snakeVal = query[snakeKey];

  if (Array.isArray(camelVal) || Array.isArray(snakeVal)) {
    errors.push(`${snakeKey} must be a single value`);
    return null;
  }

  const normalizedCamel = camelVal !== undefined && camelVal !== '' ? String(camelVal).trim() : undefined;
  const normalizedSnake = snakeVal !== undefined && snakeVal !== '' ? String(snakeVal).trim() : undefined;

  if (
    normalizedCamel !== undefined &&
    normalizedSnake !== undefined &&
    normalizedCamel.toLowerCase() !== normalizedSnake.toLowerCase()
  ) {
    errors.push(`Conflicting ${camelKey} and ${snakeKey} values`);
    return null;
  }

  const value = normalizedCamel !== undefined ? normalizedCamel : normalizedSnake;
  if (value === undefined) {
    return null;
  }

  if (!UUID_REGEX.test(value)) {
    errors.push(`Invalid ${camelKey} format`);
    return null;
  }

  return value;
}

// Kiểm tra chuỗi văn bản tùy chọn cho thao tác xử lý của Admin (không cho phép rỗng)
function validateOptionalTextField(rawValue, fieldName, maxLength, allowNull, errors) {
  if (rawValue === undefined) {
    return;
  }
  if (rawValue === null) {
    if (!allowNull) {
      errors.push(`${fieldName} cannot be null`);
    }
    return;
  }
  if (typeof rawValue !== 'string') {
    errors.push(`${fieldName} must be a string`);
    return;
  }
  const trimmed = rawValue.trim();
  if (trimmed === '') {
    errors.push(`${fieldName} cannot be empty`);
  } else if (trimmed.length > maxLength) {
    errors.push(`${fieldName} must be at most ${maxLength} characters`);
  }
}

// Kiểm tra các trường xử lý chung (category, resolution_method, admin_response) trong body của Admin
function validateAdminHandlingFields(body, errors) {
  checkConflictingPair(body, 'resolutionMethod', 'resolution_method', errors);
  checkConflictingPair(body, 'adminResponse', 'admin_response', errors);

  validateOptionalTextField(body.category, 'category', MAX_CATEGORY_LENGTH, true, errors);

  const rawResolutionMethod =
    body.resolutionMethod !== undefined ? body.resolutionMethod : body.resolution_method;
  validateOptionalTextField(
    rawResolutionMethod,
    'resolution_method',
    MAX_RESOLUTION_METHOD_LENGTH,
    false,
    errors
  );

  const rawAdminResponse =
    body.adminResponse !== undefined ? body.adminResponse : body.admin_response;
  validateOptionalTextField(
    rawAdminResponse,
    'admin_response',
    MAX_ADMIN_RESPONSE_LENGTH,
    false,
    errors
  );
}

// Kiểm tra tham số complaintId trên URL có đúng định dạng UUID hay không
function validateComplaintIdParam(req, res, next) {
  const { complaintId } = req.params;
  if (!complaintId || !UUID_REGEX.test(complaintId)) {
    return next(createValidationError(['Invalid complaintId format']));
  }
  return next();
}

// Kiểm tra dữ liệu đầu vào khi khách hàng gửi yêu cầu tạo khiếu nại mới
function validateCreateComplaint(req, res, next) {
  const body = req.body;
  if (!body || typeof body !== 'object' || Array.isArray(body)) {
    return next(createValidationError(['Request body must be a JSON object']));
  }

  const errors = [];
  const allowedKeys = new Set(['orderId', 'order_id', 'title', 'content']);

  for (const field of FORBIDDEN_IDENTITY_FIELDS) {
    if (body[field] !== undefined) {
      errors.push('Customer identity is taken from the authenticated user');
      break;
    }
  }

  for (const field of FORBIDDEN_ADMIN_FIELDS) {
    if (body[field] !== undefined) {
      errors.push(`Field ${field} cannot be set by client`);
    }
  }

  for (const key of Object.keys(body)) {
    if (
      !allowedKeys.has(key) &&
      !FORBIDDEN_IDENTITY_FIELDS.includes(key) &&
      !FORBIDDEN_ADMIN_FIELDS.includes(key)
    ) {
      errors.push(`Unknown field: ${key}`);
    }
  }

  checkConflictingPair(body, 'orderId', 'order_id', errors);

  const rawOrderId = body.orderId !== undefined ? body.orderId : body.order_id;
  if (!UUID_REGEX.test(String(rawOrderId || '').trim())) {
    errors.push('Invalid orderId format');
  }

  if (typeof body.title !== 'string' || body.title.trim() === '') {
    errors.push('title is required');
  } else if (body.title.trim().length > MAX_TITLE_LENGTH) {
    errors.push(`title must be at most ${MAX_TITLE_LENGTH} characters`);
  }

  if (typeof body.content !== 'string' || body.content.trim() === '') {
    errors.push('content is required');
  } else if (body.content.trim().length > MAX_CONTENT_LENGTH) {
    errors.push(`content must be at most ${MAX_CONTENT_LENGTH} characters`);
  }

  if (errors.length > 0) {
    return next(createValidationError(errors));
  }

  return next();
}

// Kiểm tra bộ lọc và phân trang cho API Admin xem danh sách khiếu nại
function validateListComplaintsQuery(req, res, next) {
  const query = req.query || {};
  const errors = [];

  parseOptionalUuidQuery(query, 'marketId', 'market_id', errors);
  parseOptionalUuidQuery(query, 'orderId', 'order_id', errors);
  parseOptionalUuidQuery(query, 'customerId', 'customer_id', errors);

  if (Array.isArray(query.status)) {
    errors.push('status must be a single value');
  } else if (query.status !== undefined && query.status !== '') {
    const status = String(query.status).trim();
    if (!ALLOWED_FILTER_STATUSES.includes(status)) {
      errors.push(`status must be one of: ${ALLOWED_FILTER_STATUSES.join(', ')}`);
    }
  }

  if (Array.isArray(query.category)) {
    errors.push('category must be a single value');
  } else if (query.category !== undefined && query.category !== '') {
    const category = String(query.category).trim();
    if (category.length > MAX_CATEGORY_LENGTH) {
      errors.push(`category must be at most ${MAX_CATEGORY_LENGTH} characters`);
    }
  }

  const searchKeys = ['search', 'q', 'orderCode', 'order_code'];
  const searchValues = [];
  for (const key of searchKeys) {
    if (Array.isArray(query[key])) {
      errors.push(`${key} must be a single value`);
    } else if (query[key] !== undefined && String(query[key]).trim() !== '') {
      const value = String(query[key]).trim();
      if (value.length > MAX_SEARCH_LENGTH) {
        errors.push(`${key} must be at most ${MAX_SEARCH_LENGTH} characters`);
      } else {
        searchValues.push(value);
      }
    }
  }
  if (new Set(searchValues).size > 1) {
    errors.push('Conflicting search/q/orderCode filter values');
  }

  if (query.page !== undefined && query.page !== '') {
    const p = Number(query.page);
    if (Array.isArray(query.page) || !Number.isInteger(p) || p < 1) {
      errors.push('page must be a positive integer');
    }
  }

  if (query.limit !== undefined && query.limit !== '') {
    const l = Number(query.limit);
    if (Array.isArray(query.limit) || !Number.isInteger(l) || l < 1 || l > 100) {
      errors.push('limit must be an integer between 1 and 100');
    }
  }

  if (errors.length > 0) {
    return next(createValidationError(errors));
  }

  return next();
}

// Kiểm tra request khi Admin tiếp nhận khiếu nại (không cho phép gửi trường hệ thống hay nội dung tùy ý)
function validateAcceptComplaint(req, res, next) {
  if (req.body === undefined || req.body === null) {
    return next();
  }
  if (typeof req.body !== 'object' || Array.isArray(req.body)) {
    return next(createValidationError(['Request body must be a JSON object']));
  }
  const keys = Object.keys(req.body);
  if (keys.length > 0) {
    return next(createValidationError([`Unexpected fields for accept action: ${keys.join(', ')}`]));
  }
  return next();
}

// Kiểm tra dữ liệu đầu vào khi Admin phân loại, ghi hướng xử lý hoặc phản hồi khiếu nại
function validateUpdateComplaintHandling(req, res, next) {
  const body = req.body;
  if (!body || typeof body !== 'object' || Array.isArray(body)) {
    return next(createValidationError(['Request body must be a JSON object']));
  }

  const errors = [];
  const allowedKeys = new Set([
    'category',
    'resolutionMethod',
    'resolution_method',
    'adminResponse',
    'admin_response',
  ]);
  const forbiddenKeys = [...FORBIDDEN_ADMIN_UPDATE_SYSTEM_FIELDS, 'status'];

  for (const field of forbiddenKeys) {
    if (body[field] !== undefined) {
      errors.push(`Field ${field} cannot be updated via this endpoint`);
    }
  }

  for (const key of Object.keys(body)) {
    if (!allowedKeys.has(key) && !forbiddenKeys.includes(key)) {
      errors.push(`Unknown field: ${key}`);
    }
  }

  const hasAtLeastOneField = [...allowedKeys].some((key) => body[key] !== undefined);
  if (!hasAtLeastOneField && errors.length === 0) {
    errors.push('At least one of category, resolution_method, or admin_response is required');
  }

  validateAdminHandlingFields(body, errors);

  if (errors.length > 0) {
    return next(createValidationError(errors));
  }

  return next();
}

// Kiểm tra dữ liệu đầu vào khi Admin cập nhật kết quả hoặc đóng khiếu nại theo trạng thái
function validateUpdateComplaintStatus(req, res, next) {
  const body = req.body;
  if (!body || typeof body !== 'object' || Array.isArray(body)) {
    return next(createValidationError(['Request body must be a JSON object']));
  }

  const errors = [];
  const allowedKeys = new Set([
    'status',
    'category',
    'resolutionMethod',
    'resolution_method',
    'adminResponse',
    'admin_response',
  ]);

  for (const field of FORBIDDEN_ADMIN_UPDATE_SYSTEM_FIELDS) {
    if (body[field] !== undefined) {
      errors.push(`Field ${field} cannot be set by client`);
    }
  }

  for (const key of Object.keys(body)) {
    if (!allowedKeys.has(key) && !FORBIDDEN_ADMIN_UPDATE_SYSTEM_FIELDS.includes(key)) {
      errors.push(`Unknown field: ${key}`);
    }
  }

  if (typeof body.status !== 'string' || !COMPLAINT_STATUSES.includes(body.status.trim())) {
    errors.push(`status must be one of: ${COMPLAINT_STATUSES.join(', ')}`);
  }

  validateAdminHandlingFields(body, errors);

  if (errors.length > 0) {
    return next(createValidationError(errors));
  }

  return next();
}

module.exports = {
  MAX_TITLE_LENGTH,
  MAX_CONTENT_LENGTH,
  MAX_CATEGORY_LENGTH,
  MAX_RESOLUTION_METHOD_LENGTH,
  MAX_ADMIN_RESPONSE_LENGTH,
  MAX_SEARCH_LENGTH,
  ALLOWED_FILTER_STATUSES,
  validateComplaintIdParam,
  validateCreateComplaint,
  validateListComplaintsQuery,
  validateAcceptComplaint,
  validateUpdateComplaintHandling,
  validateUpdateComplaintStatus,
};
