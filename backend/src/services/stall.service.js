// stall.service.js
// Tầng service chứa nghiệp vụ sạp

const stallRepository = require('../repositories/stall.repository');
const orderRepository = require('../repositories/order.repository');
const orderService = require('./order.service');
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

// Admin khóa (approved -> locked) hoặc mở khóa (locked -> approved) sạp trong một transaction nhất quán.
// Khi khóa sạp: khóa theo chiều stalls -> orders -> products để tránh deadlock với đặt đơn/hủy/giao,
// đồng thời xử lý Ca 2 (hủy), Ca 3 (loại món giữ phí) và gắn cờ rà thủ công cho đơn shopping/delivering.
// Khi mở khóa sạp: chỉ mở sạp, tuyệt đối không hồi sinh món đã loại hay đơn đã hủy.
async function updateStallStatus(actor, stallId, targetStatus, options = {}) {
  // actor lấy từ JWT và đã được middleware đối chiếu với database
  if (!actor || actor.role !== USER_ROLES.ADMIN) {
    throw createError('Forbidden: insufficient role', 403, 'FORBIDDEN');
  }

  const reason =
    options && typeof options.reason === 'string' && options.reason.trim() !== ''
      ? options.reason.trim()
      : null;

  return orderRepository.withTransaction(async (client) => {
    const stall = await stallRepository.lockStallForUpdate(stallId, client);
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
    const updated = await stallRepository.updateStatusIfCurrent(
      stallId,
      stall.status,
      targetStatus,
      { reason },
      client
    );
    if (!updated) {
      throw createError('Stall status was changed by another request', 409, 'STATUS_CONFLICT');
    }

    let affectedOrdersSummary = {
      auto_cancelled_count: 0,
      auto_adjusted_count: 0,
      manual_review_count: 0,
      refunds_created_count: 0,
      affected_orders: [],
    };

    if (targetStatus === 'locked') {
      affectedOrdersSummary = await orderService.applyStallLockToOpenOrders(client, {
        stall: updated,
        adminId: actor.id,
        reason,
      });
    }

    return {
      ...updated,
      affected_orders_summary: affectedOrdersSummary,
    };
  });
}

module.exports = { getAllStalls, getStallById, updateStallStatus };
