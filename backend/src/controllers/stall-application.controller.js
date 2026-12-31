// stall-application.controller.js
// Controller nhận request đăng ký/xét duyệt mở sạp, gọi service và trả response

const applicationService = require('../services/stall-application.service');
// Merchant gửi đơn đăng ký mở sạp
async function submitApplication(req, res, next) {
  try {
    const application = await applicationService.submitApplication(req.user.id, req.body);
    res.status(201).json({ data: application });
  } catch (error) {
    next(error);
  }
}
// Xử lý request merchant lấy danh sách đơn của mình
async function listMine(req, res, next) {
  try {
    const result = await applicationService.listMyApplications(req.user.id, req.query);
    res.json({ data: result.items, pagination: result.pagination });
  } catch (error) {
    next(error);
  }
}
// Xử lý request merchant xem chi tiết đơn của mình
async function getMineById(req, res, next) {
  try {
    const application = await applicationService.getMyApplicationById(req.user.id, req.params.id);
    res.json({ data: application });
  } catch (error) {
    next(error);
  }
}
// Admin lấy danh sách đơn đăng ký
async function listApplications(req, res, next) {
  try {
    const result = await applicationService.listApplications(req.user.id, req.query);
    res.json({ data: result.items, pagination: result.pagination });
  } catch (error) {
    next(error);
  }
}
// Xử lý request admin xem chi tiết một đơn
async function getById(req, res, next) {
  try {
    const application = await applicationService.getApplicationById(req.user.id, req.params.id);
    res.json({ data: application });
  } catch (error) {
    next(error);
  }
}
// Admin duyệt đơn và gán vị trí sạp trống tương ứng
async function approveApplication(req, res, next) {
  try {
    const stallId =
      req.validatedApproveStallId !== undefined
        ? req.validatedApproveStallId
        : req.body && (req.body.stallId || req.body.stall_id);
    const application = await applicationService.approveApplication(req.user.id, req.params.id, {
      stallId,
    });
    res.json({ data: application });
  } catch (error) {
    next(error);
  }
}
// Admin từ chối đơn kèm lý do
async function rejectApplication(req, res, next) {
  try {
    const application = await applicationService.rejectApplication(req.user.id, req.params.id, req.body.reason);
    res.json({ data: application });
  } catch (error) {
    next(error);
  }
}

module.exports = {
  submitApplication,
  listMine,
  getMineById,
  listApplications,
  getById,
  approveApplication,
  rejectApplication,
};
