// complaint.validator.js
// Validator kiểm tra dữ liệu đầu vào cho các API khiếu nại

const UUID_REGEX = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

const MAX_TITLE_LENGTH = 200;
const MAX_CONTENT_LENGTH = 5000;

const FORBIDDEN_IDENTITY_FIELDS = ['customer_id', 'customerId', 'user_id', 'userId'];
const FORBIDDEN_ADMIN_FIELDS = [
  'id',
  'status',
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

module.exports = {
  MAX_TITLE_LENGTH,
  MAX_CONTENT_LENGTH,
  validateComplaintIdParam,
  validateCreateComplaint,
};
