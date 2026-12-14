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

// Kiểm tra body cập nhật trạng thái sạp: chỉ nhận duy nhất trường status
function validateUpdateStallStatus(req, res, next) {
  const body = req.body;

  if (!body || typeof body !== 'object' || Array.isArray(body)) {
    return next(createValidationError(['Request body must be a JSON object']));
  }

  const extraFields = Object.keys(body).filter((key) => key !== 'status');
  if (extraFields.length > 0) {
    return next(createValidationError([`Only status can be updated (unexpected: ${extraFields.join(', ')})`]));
  }

  if (typeof body.status !== 'string' || !ALLOWED_STALL_STATUS_TARGETS.includes(body.status)) {
    return next(createValidationError(['status must be either "locked" or "approved"']));
  }

  return next();
}

module.exports = { validateUpdateStallStatus };
