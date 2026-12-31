// complaint.routes.js
// Router xử lý đầy đủ các endpoint khiếu nại cho khách hàng và Admin/BQL

const express = require('express');
const complaintController = require('../controllers/complaint.controller');
const authMiddleware = require('../middleware/auth.middleware');
const roleMiddleware = require('../middleware/role.middleware');
const { USER_ROLES } = require('../constants/roles');
const { validateIdParam } = require('../validators/query.validator');
const {
  validateComplaintIdParam,
  validateCreateComplaint,
  validateListComplaintsQuery,
  validateAcceptComplaint,
  validateUpdateComplaintHandling,
  validateUpdateComplaintStatus,
} = require('../validators/complaint.validator');
const { parseSingleImageUpload } = require('../utils/multipart');

const router = express.Router();

// GET /api/complaints - Admin/BQL xem danh sách toàn bộ khiếu nại có lọc và phân trang
router.get(
  '/',
  authMiddleware,
  roleMiddleware([USER_ROLES.ADMIN]),
  validateListComplaintsQuery,
  complaintController.listComplaints
);

// POST /api/complaints - Khách hàng tạo khiếu nại mới cho đơn hàng của mình
router.post(
  '/',
  authMiddleware,
  roleMiddleware([USER_ROLES.CUSTOMER]),
  validateCreateComplaint,
  complaintController.createComplaint
);

// PUT /api/complaints/:complaintId/image - Chủ sở hữu khiếu nại tải hoặc thay thế ảnh
router.put(
  '/:complaintId/image',
  authMiddleware,
  roleMiddleware([USER_ROLES.CUSTOMER]),
  validateComplaintIdParam,
  parseSingleImageUpload,
  complaintController.uploadComplaintImage
);

// PATCH /api/complaints/:id/accept - Admin/BQL tiếp nhận khiếu nại đang chờ (pending -> processing)
router.patch(
  '/:id/accept',
  authMiddleware,
  roleMiddleware([USER_ROLES.ADMIN]),
  validateIdParam,
  validateAcceptComplaint,
  complaintController.acceptComplaint
);

// PATCH /api/complaints/:id/status - Admin/BQL cập nhật kết quả xử lý hoặc đóng khiếu nại
router.patch(
  '/:id/status',
  authMiddleware,
  roleMiddleware([USER_ROLES.ADMIN]),
  validateIdParam,
  validateUpdateComplaintStatus,
  complaintController.updateComplaintStatus
);

// PATCH /api/complaints/:id - Admin/BQL phân loại, ghi hướng xử lý hoặc gửi phản hồi khiếu nại
router.patch(
  '/:id',
  authMiddleware,
  roleMiddleware([USER_ROLES.ADMIN]),
  validateIdParam,
  validateUpdateComplaintHandling,
  complaintController.updateComplaintHandling
);

// GET /api/complaints/:id - Admin hoặc chủ sở hữu khiếu nại xem chi tiết khiếu nại
router.get(
  '/:id',
  authMiddleware,
  roleMiddleware([USER_ROLES.CUSTOMER, USER_ROLES.ADMIN]),
  validateIdParam,
  complaintController.getComplaintById
);

module.exports = router;
