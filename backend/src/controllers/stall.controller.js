// stall.controller.js
// Tầng controller cho sạp – Nhận request, gọi service và trả response

const stallService = require('../services/stall.service');
// Xử lý request lấy danh sách sạp
async function getStalls(req, res, next) {
  try {
    const { marketId, areaId, status } = req.query;
    const stalls = await stallService.getAllStalls({ marketId, areaId, status });
    res.json({ data: stalls });
  } catch (err) {
    next(err);
  }
}
// Lấy chi tiết sạp theo ID
async function getStallById(req, res, next) {
  try {
    const stall = await stallService.getStallById(req.params.id);
    res.json({ data: stall });
  } catch (err) {
    next(err);
  }
}

// Admin khóa hoặc mở khóa sạp
async function updateStallStatus(req, res, next) {
  try {
    const stall = await stallService.updateStallStatus(req.user, req.params.id, req.body.status);
    res.json({ message: 'Stall status updated successfully', data: stall });
  } catch (err) {
    next(err);
  }
}

module.exports = { getStalls, getStallById, updateStallStatus };
