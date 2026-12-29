// complaint.routes.js
// Router xử lý các endpoint tạo khiếu nại, tải ảnh khiếu nại và xem chi tiết khiếu nại

const express = require('express');
const complaintController = require('../controllers/complaint.controller');
const authMiddleware = require('../middleware/auth.middleware');
const roleMiddleware = require('../middleware/role.middleware');
const { USER_ROLES } = require('../constants/roles');
const { validateIdParam } = require('../validators/query.validator');
const {
  validateComplaintIdParam,
  validateCreateComplaint,
} = require('../validators/complaint.validator');
const { parseSingleImageUpload } = require('../utils/multipart');

const router = express.Router();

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

// GET /api/complaints/:id - Admin hoặc chủ sở hữu khiếu nại xem chi tiết khiếu nại
router.get(
  '/:id',
  authMiddleware,
  roleMiddleware([USER_ROLES.CUSTOMER, USER_ROLES.ADMIN]),
  validateIdParam,
  complaintController.getComplaintById
);

module.exports = router;
