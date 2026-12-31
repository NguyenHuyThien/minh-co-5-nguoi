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

// Admin khóa hoặc mở khóa sạp (có thể kèm lý do khóa và trả tóm tắt đơn bị ảnh hưởng)
async function updateStallStatus(req, res, next) {
  try {
    const payload = req.validatedStallStatusPayload || {
      status: req.body && req.body.status,
      reason: req.body && req.body.reason,
    };
    const result = await stallService.updateStallStatus(
      req.user,
      req.params.id,
      payload.status,
      { reason: payload.reason }
    );
    const { affected_orders_summary: affectedOrdersSummary, ...stall } = result;
    res.json({
      message: 'Stall status updated successfully',
      data: stall,
      affected_orders_summary: affectedOrdersSummary,
    });
  } catch (err) {
    next(err);
  }
}

module.exports = { getStalls, getStallById, updateStallStatus };
