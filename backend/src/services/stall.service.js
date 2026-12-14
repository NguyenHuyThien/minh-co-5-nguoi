// stall.service.js
// Tầng service chứa nghiệp vụ sạp

const stallRepository = require('../repositories/stall.repository');
const { USER_ROLES } = require('../constants/roles');

// Chuyển đổi trạng thái hợp lệ: trạng thái hiện tại -> trạng thái đích duy nhất được phép
const STALL_STATUS_TRANSITIONS = {
  approved: 'locked',
  locked: 'approved',
};

// Tạo lỗi HTTP kèm mã trạng thái và mã nghiệp vụ
function createError(message, status, code) {
  const err = new Error(message);
  err.status = status;
  err.code = code;
  return err;
}
// Lấy danh sách sạp theo bộ lọc
async function getAllStalls({ marketId, areaId, status } = {}) {
  return await stallRepository.findAll({ marketId, areaId, status });
}
// Lấy chi tiết sạp theo ID
async function getStallById(id) {
  const stall = await stallRepository.findById(id);
  if (!stall) {
    const err = new Error('Stall not found');
    err.status = 404;
    throw err;
  }
  return stall;
}

// Admin khóa (approved -> locked) hoặc mở khóa (locked -> approved) sạp
async function updateStallStatus(actor, stallId, targetStatus) {
  // actor lấy từ JWT và đã được middleware đối chiếu với database
  if (!actor || actor.role !== USER_ROLES.ADMIN) {
    throw createError('Forbidden: insufficient role', 403, 'FORBIDDEN');
  }

  const stall = await stallRepository.findById(stallId);
  if (!stall) {
    throw createError('Stall not found', 404, 'STALL_NOT_FOUND');
  }

  // Chỉ approved <-> locked; sạp pending/rejected hoặc đã ở trạng thái đích đều bị từ chối
  if (STALL_STATUS_TRANSITIONS[stall.status] !== targetStatus) {
    throw createError(
      `Cannot change stall status from ${stall.status} to ${targetStatus}`,
      409,
      'INVALID_STATUS_TRANSITION'
    );
  }

  // Cập nhật có điều kiện: nếu trạng thái vừa bị đổi bởi request khác thì không ghi đè
  const updated = await stallRepository.updateStatusIfCurrent(stallId, stall.status, targetStatus);
  if (!updated) {
    throw createError('Stall status was changed by another request', 409, 'STATUS_CONFLICT');
  }

  return updated;
}

module.exports = { getAllStalls, getStallById, updateStallStatus };
