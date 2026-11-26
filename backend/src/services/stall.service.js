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

module.exports = { getAllStalls, getStallById };
