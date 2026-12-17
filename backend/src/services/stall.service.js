// stall.service.js
// Service layer for stall business logic

const stallRepository = require('../repositories/stall.repository');

// Lấy danh sách sạp, hỗ trợ lọc theo chợ, khu vực và trạng thái
async function getAllStalls({ marketId, areaId, status } = {}) {
  return await stallRepository.findAll({ marketId, areaId, status });
}

// Lấy chi tiết sạp theo ID, trả lỗi 404 nếu không tìm thấy
async function getStallById(id) {
  const stall = await stallRepository.findById(id);
  if (!stall) {
    const err = new Error('Stall not found');
    err.status = 404;
    throw err;
  }
  return stall;
}

async function updateStatus(id, body = {}) {
  const { status } = body || {};
  const allowed = ["pending","approved","locked","rejected"];
  if (!allowed.includes(status)) {
    const err = new Error('Invalid status'); err.status = 400; throw err;
  }
  const reason = body.rejection_reason ?? body.rejectionReason ?? body.reason ?? body.lock_reason ?? body.lockReason ?? null;
  if (reason !== null && typeof reason !== 'string') {
    const err = new Error('Invalid reason'); err.status = 400; throw err;
  }
  if (['locked', 'rejected'].includes(status) && (!reason || !reason.trim())) {
    const err = new Error('Reason is required'); err.status = 400; throw err;
  }
  const result = await stallRepository.updateStatus(id, status, ['locked','rejected','hidden'].includes(status) ? reason.trim() : null);
  if (!result) { const err = new Error('Stall not found'); err.status = 404; throw err; }
  return result;
}

module.exports = { getAllStalls, getStallById, updateStatus };
