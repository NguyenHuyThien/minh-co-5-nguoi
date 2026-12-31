// stall-application.validator.js
// Validator kiểm tra dữ liệu đầu vào cho các API đăng ký và xét duyệt mở sạp

const UUID_REGEX = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
// Tạo lỗi validation 400 kèm danh sách lỗi
function createValidationError(errors) {
  const error = new Error(errors.join('; '));
  error.status = 400;
  error.code = 'VALIDATION_ERROR';
  return error;
}
// Kiểm tra dữ liệu gửi đơn đăng ký mở sạp
function validateCreateApplication(req, res, next) {
  const body = req.body || {};
  const errors = [];

  if (!UUID_REGEX.test(String(body.marketId || ''))) {
    errors.push('Invalid marketId format');
  }
  if (!UUID_REGEX.test(String(body.areaId || ''))) {
    errors.push('Invalid areaId format');
  }

  if (body.stallId !== undefined && body.stall_id !== undefined && body.stallId !== body.stall_id) {
    errors.push('Conflicting stallId and stall_id values');
  }
  const rawStallId = body.stallId !== undefined ? body.stallId : body.stall_id;
  if (rawStallId !== undefined && rawStallId !== null && rawStallId !== '') {
    if (!UUID_REGEX.test(String(rawStallId))) {
      errors.push('Invalid stallId format');
    }
  }

  const name = String(body.requestedStallName || '').trim();
  if (!name) {
    errors.push('requestedStallName is required');
  } else if (name.length > 150) {
    errors.push('requestedStallName must be at most 150 characters');
  }

  if (body.businessDescription !== undefined && body.businessDescription !== null &&
      typeof body.businessDescription !== 'string') {
    errors.push('businessDescription must be a string');
  }

  if (body.contactPhone !== undefined && body.contactPhone !== null) {
    if (typeof body.contactPhone !== 'string' || body.contactPhone.trim().length > 20) {
      errors.push('contactPhone must be a string of at most 20 characters');
    }
  }

  if (body.applicantId !== undefined || body.merchantId !== undefined) {
    errors.push('Applicant identity is taken from the authenticated user');
  }

  if (errors.length > 0) {
    return next(createValidationError(errors));
  }
  next();
}
// Kiểm tra trạng thái dùng để lọc đơn đăng ký
function validateApplicationStatus(req, res, next) {
  const { status } = req.query;
  if (status !== undefined && status !== '' && !['pending', 'approved', 'rejected'].includes(status)) {
    return next(createValidationError(['Invalid status filter']));
  }
  next();
}
// Kiểm tra dữ liệu duyệt đơn đăng ký mở sạp (nhận stallId/stall_id tùy chọn để gán ô sạp trống)
function validateApproveBody(req, res, next) {
  const rawBody = req.body;
  if (rawBody === undefined || rawBody === null) {
    req.validatedApproveStallId = null;
    return next();
  }
  if (typeof rawBody !== 'object' || Array.isArray(rawBody)) {
    return next(createValidationError(['Request body must be a JSON object']));
  }

  const errors = [];
  const allowedKeys = new Set(['stallId', 'stall_id']);
  for (const key of Object.keys(rawBody)) {
    if (!allowedKeys.has(key)) {
      errors.push(`Unknown field: ${key}`);
    }
  }

  if (
    rawBody.stallId !== undefined &&
    rawBody.stall_id !== undefined &&
    rawBody.stallId !== rawBody.stall_id
  ) {
    errors.push('Conflicting stallId and stall_id values');
  }

  const rawStallId = rawBody.stallId !== undefined ? rawBody.stallId : rawBody.stall_id;
  let validatedStallId = null;
  if (rawStallId !== undefined && rawStallId !== null && String(rawStallId).trim() !== '') {
    const trimmed = String(rawStallId).trim();
    if (!UUID_REGEX.test(trimmed)) {
      errors.push('Invalid stallId format');
    } else {
      validatedStallId = trimmed;
    }
  }

  if (errors.length > 0) {
    return next(createValidationError(errors));
  }

  req.validatedApproveStallId = validatedStallId;
  return next();
}
// Kiểm tra lý do từ chối do admin gửi lên
function validateRejectBody(req, res, next) {
  const reason = String((req.body && req.body.reason) || '').trim();
  if (!reason) {
    return next(createValidationError(['reason is required']));
  }
  if (reason.length > 2000) {
    return next(createValidationError(['reason must be at most 2000 characters']));
  }
  next();
}

module.exports = {
  validateCreateApplication,
  validateApplicationStatus,
  validateApproveBody,
  validateRejectBody,
};
