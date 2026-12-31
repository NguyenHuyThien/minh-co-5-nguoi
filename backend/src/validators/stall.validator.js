// stall.validator.js
// Validator kiểm tra dữ liệu đầu vào cho API Admin khóa và mở khóa sạp

// Trạng thái Admin được phép đặt: locked (khóa), approved (mở khóa)
const ALLOWED_STALL_STATUS_TARGETS = ['locked', 'approved'];

// Tạo lỗi validation 400 kèm danh sách lỗi
function createValidationError(errors) {
  const error = new Error(errors.join('; '));
  error.status = 400;
  error.code = 'VALIDATION_ERROR';
  return error;
}

// Kiểm tra body cập nhật trạng thái sạp: cho phép status và lý do khóa tùy chọn (reason)
function validateUpdateStallStatus(req, res, next) {
  const body = req.body;

  if (!body || typeof body !== 'object' || Array.isArray(body)) {
    return next(createValidationError(['Request body must be a JSON object']));
  }

  const allowedFields = new Set(['status', 'reason']);
  const extraFields = Object.keys(body).filter((key) => !allowedFields.has(key));
  if (extraFields.length > 0) {
    return next(createValidationError([`Only status and optional reason can be updated (unexpected: ${extraFields.join(', ')})`]));
  }

  if (typeof body.status !== 'string' || !ALLOWED_STALL_STATUS_TARGETS.includes(body.status)) {
    return next(createValidationError(['status must be either "locked" or "approved"']));
  }

  let reason = null;
  if (body.reason !== undefined && body.reason !== null) {
    if (typeof body.reason !== 'string') {
      return next(createValidationError(['reason must be a string or null']));
    }
    const trimmed = body.reason.trim();
    if (trimmed.length > 500) {
      return next(createValidationError(['reason must be at most 500 characters']));
    }
    if (trimmed !== '') {
      reason = trimmed;
    }
  }

  req.validatedStallStatusPayload = { status: body.status, reason };
  return next();
}

module.exports = { validateUpdateStallStatus };
