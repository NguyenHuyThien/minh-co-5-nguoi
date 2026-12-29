// complaint.controller.js
// Tầng controller cho khiếu nại – Nhận request, gọi service và trả HTTP response

const complaintService = require('../services/complaint.service');

// Xử lý request khách hàng tạo khiếu nại mới
async function createComplaint(req, res, next) {
  try {
    const complaint = await complaintService.createComplaint(req.user.id, req.body);
    return res.status(201).json({
      complaintId: complaint.id,
      data: complaint,
    });
  } catch (err) {
    return next(err);
  }
}

// Xử lý request khách hàng tải lên hoặc thay thế ảnh của khiếu nại
async function uploadComplaintImage(req, res, next) {
  try {
    const result = await complaintService.uploadComplaintImage(
      req.user.id,
      req.params.complaintId,
      req.uploadedImage
    );
    return res.status(200).json({
      message: 'Tải ảnh khiếu nại thành công',
      complaintId: result.complaintId,
      image_url: result.image_url,
    });
  } catch (err) {
    return next(err);
  }
}

// Xử lý request xem chi tiết khiếu nại cho Admin hoặc chủ sở hữu khiếu nại
async function getComplaintById(req, res, next) {
  try {
    const complaint = await complaintService.getComplaintById(req.user.id, req.params.id);
    return res.status(200).json({ data: complaint });
  } catch (err) {
    return next(err);
  }
}

module.exports = {
  createComplaint,
  uploadComplaintImage,
  getComplaintById,
};
