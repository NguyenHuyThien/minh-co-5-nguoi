// stall.controller.js
// Tầng controller cho sạp, khóa/mở khóa sạp và yêu cầu mở khóa sạp

const stallService = require('../services/stall.service');

// Xử lý request lấy danh sách sạp công khai
async function getStalls(req, res, next) {
  try {
    const { marketId, areaId, status } = req.query;
    const stalls = await stallService.getAllStalls({ marketId, areaId, status });
    return res.json({ data: stalls });
  } catch (err) {
    return next(err);
  }
}

// Xử lý request lấy chi tiết sạp theo ID
async function getStallById(req, res, next) {
  try {
    const stall = await stallService.getStallById(req.params.id);
    return res.json({ data: stall });
  } catch (err) {
    return next(err);
  }
}

// Xử lý request tiểu thương xem danh sách sạp của chính mình
async function getMyStalls(req, res, next) {
  try {
    const stalls = await stallService.getMyStalls(req.user.id);
    return res.json({ data: stalls });
  } catch (err) {
    return next(err);
  }
}

// Xử lý request Admin khóa hoặc mở khóa sạp (có truyền lý do khi khóa)
async function updateStallStatus(req, res, next) {
  try {
    const payload = req.validatedStallStatus || req.body;
    const stall = await stallService.updateStallStatus(req.user, req.params.id, payload);
    return res.json({ message: 'Stall status updated successfully', data: stall });
  } catch (err) {
    return next(err);
  }
}

// Xử lý request tiểu thương gửi yêu cầu mở khóa sạp kèm ảnh minh chứng không bắt buộc
async function createUnlockRequest(req, res, next) {
  try {
    const payload = req.validatedUnlockRequest || req.body;
    const request = await stallService.createUnlockRequest(
      req.user.id,
      req.params.id,
      payload,
      req.uploadedImage || null
    );
    return res.status(201).json({
      message: 'Unlock request submitted successfully',
      data: request,
    });
  } catch (err) {
    return next(err);
  }
}

// Xử lý request tiểu thương xem lịch sử yêu cầu mở khóa sạp của chính mình
async function getMyUnlockRequests(req, res, next) {
  try {
    const { stallId, stall_id: stallIdSnake, status, page, limit } = req.query;
    const result = await stallService.getMyUnlockRequests(req.user.id, {
      stallId: stallId !== undefined ? stallId : stallIdSnake,
      status,
      page,
      limit,
    });
    return res.json(result);
  } catch (err) {
    return next(err);
  }
}

// Xử lý request tiểu thương xem chi tiết một yêu cầu mở khóa sạp của chính mình
async function getMyUnlockRequestById(req, res, next) {
  try {
    const request = await stallService.getMyUnlockRequestById(req.user.id, req.params.id);
    return res.json({ data: request });
  } catch (err) {
    return next(err);
  }
}

// Xử lý request Admin xem danh sách yêu cầu mở khóa sạp
async function listUnlockRequests(req, res, next) {
  try {
    const {
      stallId,
      stall_id: stallIdSnake,
      marketId,
      market_id: marketIdSnake,
      status,
      page,
      limit,
    } = req.query;
    const result = await stallService.listUnlockRequests(req.user, {
      stallId: stallId !== undefined ? stallId : stallIdSnake,
      marketId: marketId !== undefined ? marketId : marketIdSnake,
      status,
      page,
      limit,
    });
    return res.json(result);
  } catch (err) {
    return next(err);
  }
}

// Xử lý request Admin xem chi tiết một yêu cầu mở khóa sạp
async function getUnlockRequestById(req, res, next) {
  try {
    const request = await stallService.getUnlockRequestById(req.user, req.params.id);
    return res.json({ data: request });
  } catch (err) {
    return next(err);
  }
}

// Xử lý request Admin chấp thuận yêu cầu mở khóa sạp
async function approveUnlockRequest(req, res, next) {
  try {
    const payload = req.validatedUnlockDecision || {};
    const request = await stallService.approveUnlockRequest(req.user, req.params.id, payload);
    return res.json({
      message: 'Unlock request approved and stall unlocked successfully',
      data: request,
    });
  } catch (err) {
    return next(err);
  }
}

// Xử lý request Admin từ chối yêu cầu mở khóa sạp kèm lý do bắt buộc
async function rejectUnlockRequest(req, res, next) {
  try {
    const payload = req.validatedUnlockDecision || {};
    const request = await stallService.rejectUnlockRequest(req.user, req.params.id, payload);
    return res.json({
      message: 'Unlock request rejected successfully',
      data: request,
    });
  } catch (err) {
    return next(err);
  }
}

module.exports = {
  getStalls,
  getStallById,
  getMyStalls,
  updateStallStatus,
  createUnlockRequest,
  getMyUnlockRequests,
  getMyUnlockRequestById,
  listUnlockRequests,
  getUnlockRequestById,
  approveUnlockRequest,
  rejectUnlockRequest,
};
