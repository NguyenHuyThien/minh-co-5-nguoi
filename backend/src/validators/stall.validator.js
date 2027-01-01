// stall.validator.js
// Validator kiểm tra dữ liệu đầu vào cho khóa/mở khóa sạp và yêu cầu mở khóa sạp

const { STALL_UNLOCK_REQUEST_STATUSES } = require('../constants/stall-statuses');

const ALLOWED_STALL_STATUS_TARGETS = ['locked', 'approved'];
const MAX_REASON_LENGTH = 1000;
const MAX_EXPLANATION_LENGTH = 2000;

// Tạo lỗi validation HTTP 400 kèm danh sách thông báo lỗi
function createValidationError(errors) {
  const error = new Error(errors.join('; '));
  error.status = 400;
  error.code = 'VALIDATION_ERROR';
  return error;
}

// Kiểm tra xung đột giá trị giữa các khóa alias (camelCase/snake_case)
function resolveAliasField(body, keys, fieldLabel, errors) {
  const provided = [];
  for (const key of keys) {
    if (body[key] !== undefined) {
      provided.push({ key, value: body[key] });
    }
  }
  if (provided.length === 0) {
    return undefined;
  }
  for (let i = 1; i < provided.length; i += 1) {
    if (provided[i].value !== provided[0].value) {
      errors.push(`Conflicting ${fieldLabel} fields (${provided[0].key} and ${provided[i].key})`);
    }
  }
  return provided[0].value;
}

// Kiểm tra body cập nhật trạng thái sạp: khóa bắt buộc lý do, mở khóa không cần lý do
function validateUpdateStallStatus(req, res, next) {
  const body = req.body;

  if (!body || typeof body !== 'object' || Array.isArray(body)) {
    return next(createValidationError(['Request body must be a JSON object']));
  }

  const errors = [];
  const allowedKeys = new Set(['status', 'reason', 'rejection_reason', 'rejectionReason', 'note']);
  const extraFields = Object.keys(body).filter((key) => !allowedKeys.has(key));
  if (extraFields.length > 0) {
    errors.push(`Unexpected field(s): ${extraFields.join(', ')}`);
  }

  if (typeof body.status !== 'string' || !ALLOWED_STALL_STATUS_TARGETS.includes(body.status)) {
    errors.push('status must be either "locked" or "approved"');
    return next(createValidationError(errors));
  }

  const resolvedReason = resolveAliasField(
    body,
    ['reason', 'rejection_reason', 'rejectionReason'],
    'reason',
    errors
  );

  let reason = null;
  let note = null;

  if (body.status === 'locked') {
    if (typeof resolvedReason !== 'string' || resolvedReason.trim() === '') {
      errors.push('reason is required when locking a stall');
    } else if (resolvedReason.trim().length > MAX_REASON_LENGTH) {
      errors.push(`reason must be at most ${MAX_REASON_LENGTH} characters`);
    } else {
      reason = resolvedReason.trim();
    }
  } else if (resolvedReason !== undefined && resolvedReason !== null && resolvedReason !== '') {
    if (typeof resolvedReason !== 'string') {
      errors.push('reason must be a string');
    } else if (resolvedReason.trim().length > MAX_REASON_LENGTH) {
      errors.push(`reason must be at most ${MAX_REASON_LENGTH} characters`);
    } else if (resolvedReason.trim() !== '') {
      errors.push('reason is only allowed when locking a stall (use optional note when unlocking)');
    }
  }

  if (body.note !== undefined && body.note !== null) {
    if (typeof body.note !== 'string') {
      errors.push('note must be a string or null');
    } else if (body.note.trim().length > MAX_REASON_LENGTH) {
      errors.push(`note must be at most ${MAX_REASON_LENGTH} characters`);
    } else if (body.note.trim() !== '') {
      note = body.note.trim();
    }
  }

  if (errors.length > 0) {
    return next(createValidationError(errors));
  }

  req.validatedStallStatus = {
    status: body.status,
    reason,
    note,
  };
  return next();
}

// Kiểm tra dữ liệu tiểu thương gửi yêu cầu mở khóa sạp
function validateCreateUnlockRequest(req, res, next) {
  const body = req.body;
  if (!body || typeof body !== 'object' || Array.isArray(body)) {
    return next(createValidationError(['Request body must be a JSON object or multipart/form-data']));
  }

  const errors = [];
  const allowedKeys = new Set(['explanation']);
  const extraFields = Object.keys(body).filter((key) => !allowedKeys.has(key));
  if (extraFields.length > 0) {
    errors.push(`Unexpected field(s): ${extraFields.join(', ')}`);
  }

  const explanation = body.explanation;
  if (typeof explanation !== 'string' || explanation.trim() === '') {
    errors.push('explanation is required');
  } else if (explanation.trim().length > MAX_EXPLANATION_LENGTH) {
    errors.push(`explanation must be at most ${MAX_EXPLANATION_LENGTH} characters`);
  }

  if (errors.length > 0) {
    return next(createValidationError(errors));
  }

  req.validatedUnlockRequest = {
    explanation: explanation.trim(),
  };
  return next();
}

// Kiểm tra query lọc danh sách yêu cầu mở khóa sạp
function validateUnlockRequestsQuery(req, res, next) {
  const { status } = req.query;
  if (
    status !== undefined &&
    status !== '' &&
    status !== 'all' &&
    !STALL_UNLOCK_REQUEST_STATUSES.includes(status)
  ) {
    return next(
      createValidationError([
        `status must be one of: ${STALL_UNLOCK_REQUEST_STATUSES.join(', ')}, all`,
      ])
    );
  }
  return next();
}

// Kiểm tra body Admin chấp thuận yêu cầu mở khóa sạp (cho phép rỗng hoặc có note tùy chọn)
function validateApproveUnlockRequest(req, res, next) {
  const body = req.body === undefined ? {} : req.body;
  if (!body || typeof body !== 'object' || Array.isArray(body)) {
    return next(createValidationError(['Request body must be a JSON object']));
  }

  const errors = [];
  const allowedKeys = new Set(['note', 'adminNote', 'admin_note']);
  const extraFields = Object.keys(body).filter((key) => !allowedKeys.has(key));
  if (extraFields.length > 0) {
    errors.push(`Unexpected field(s): ${extraFields.join(', ')}`);
  }

  const resolvedNote = resolveAliasField(
    body,
    ['note', 'adminNote', 'admin_note'],
    'adminNote',
    errors
  );

  let note = null;
  if (resolvedNote !== undefined && resolvedNote !== null) {
    if (typeof resolvedNote !== 'string') {
      errors.push('note must be a string or null');
    } else if (resolvedNote.trim().length > MAX_REASON_LENGTH) {
      errors.push(`note must be at most ${MAX_REASON_LENGTH} characters`);
    } else if (resolvedNote.trim() !== '') {
      note = resolvedNote.trim();
    }
  }

  if (errors.length > 0) {
    return next(createValidationError(errors));
  }

  req.validatedUnlockDecision = { note };
  return next();
}

// Kiểm tra body Admin từ chối yêu cầu mở khóa sạp (bắt buộc nhập lý do)
function validateRejectUnlockRequest(req, res, next) {
  const body = req.body;
  if (!body || typeof body !== 'object' || Array.isArray(body)) {
    return next(createValidationError(['Request body must be a JSON object']));
  }

  const errors = [];
  const allowedKeys = new Set(['reason', 'adminNote', 'admin_note']);
  const extraFields = Object.keys(body).filter((key) => !allowedKeys.has(key));
  if (extraFields.length > 0) {
    errors.push(`Unexpected field(s): ${extraFields.join(', ')}`);
  }

  const resolvedReason = resolveAliasField(
    body,
    ['reason', 'adminNote', 'admin_note'],
    'reason',
    errors
  );

  let reason = null;
  if (typeof resolvedReason !== 'string' || resolvedReason.trim() === '') {
    errors.push('reason is required when rejecting an unlock request');
  } else if (resolvedReason.trim().length > MAX_REASON_LENGTH) {
    errors.push(`reason must be at most ${MAX_REASON_LENGTH} characters`);
  } else {
    reason = resolvedReason.trim();
  }

  if (errors.length > 0) {
    return next(createValidationError(errors));
  }

  req.validatedUnlockDecision = { reason };
  return next();
}

module.exports = {
  validateUpdateStallStatus,
  validateCreateUnlockRequest,
  validateUnlockRequestsQuery,
  validateApproveUnlockRequest,
  validateRejectUnlockRequest,
};
