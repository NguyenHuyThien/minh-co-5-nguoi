// complaint.controller.js
// Tầng controller cho khiếu nại – Nhận request, gọi service và trả HTTP response

const complaintService = require('../services/complaint.service');

// Xử lý request Admin/BQL lấy danh sách toàn bộ khiếu nại có lọc và phân trang
async function listComplaints(req, res, next) {
  try {
    const result = await complaintService.listComplaints(req.user.id, req.query);
    return res.status(200).json(result);
  } catch (err) {
    return next(err);
  }
}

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

// Xử lý request Admin/BQL tiếp nhận khiếu nại đang chờ
async function acceptComplaint(req, res, next) {
  try {
    const complaint = await complaintService.acceptComplaint(req.user.id, req.params.id);
    return res.status(200).json({
      message: 'Tiếp nhận khiếu nại thành công',
      data: complaint,
    });
  } catch (err) {
    return next(err);
  }
}

// Xử lý request Admin/BQL phân loại, ghi hướng xử lý hoặc gửi phản hồi khiếu nại
async function updateComplaintHandling(req, res, next) {
  try {
    const complaint = await complaintService.updateComplaintHandling(
      req.user.id,
      req.params.id,
      req.body
    );
    return res.status(200).json({
      message: 'Cập nhật xử lý khiếu nại thành công',
      data: complaint,
    });
  } catch (err) {
    return next(err);
  }
}

// Xử lý request Admin/BQL cập nhật kết quả xử lý hoặc đóng khiếu nại
async function updateComplaintStatus(req, res, next) {
  try {
    const complaint = await complaintService.updateComplaintStatus(
      req.user.id,
      req.params.id,
      req.body
    );
    return res.status(200).json({
      message: 'Cập nhật trạng thái khiếu nại thành công',
      data: complaint,
    });
  } catch (err) {
    return next(err);
  }
}

module.exports = {
  listComplaints,
  createComplaint,
  uploadComplaintImage,
  getComplaintById,
  acceptComplaint,
  updateComplaintHandling,
  updateComplaintStatus,
};
