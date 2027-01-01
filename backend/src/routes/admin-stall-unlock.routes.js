// admin-stall-unlock.routes.js
// Router xử lý các endpoint Admin xét duyệt yêu cầu mở khóa sạp

const express = require('express');
const {
  listUnlockRequests,
  getUnlockRequestById,
  approveUnlockRequest,
  rejectUnlockRequest,
} = require('../controllers/stall.controller');
const authMiddleware = require('../middleware/auth.middleware');
const roleMiddleware = require('../middleware/role.middleware');
const { USER_ROLES } = require('../constants/roles');
const {
  validateIdParam,
  validateUuidQueryParams,
  validatePagination,
} = require('../validators/query.validator');
const {
  validateUnlockRequestsQuery,
  validateApproveUnlockRequest,
  validateRejectUnlockRequest,
} = require('../validators/stall.validator');

const router = express.Router();

// Áp dụng xác thực JWT và phân quyền admin cho toàn bộ endpoint xét duyệt mở khóa sạp
router.use(authMiddleware, roleMiddleware([USER_ROLES.ADMIN]));

// GET /api/admin/stall-unlock-requests - Admin xem danh sách yêu cầu mở khóa có lọc và phân trang
router.get(
  '/',
  validateUuidQueryParams(['stallId', 'stall_id', 'marketId', 'market_id']),
  validateUnlockRequestsQuery,
  validatePagination,
  listUnlockRequests
);

// GET /api/admin/stall-unlock-requests/:id - Admin xem chi tiết yêu cầu mở khóa
router.get('/:id', validateIdParam, getUnlockRequestById);

// PATCH /api/admin/stall-unlock-requests/:id/approve - Admin chấp thuận và mở khóa sạp
router.patch(
  '/:id/approve',
  validateIdParam,
  validateApproveUnlockRequest,
  approveUnlockRequest
);

// PATCH /api/admin/stall-unlock-requests/:id/reject - Admin từ chối yêu cầu mở khóa kèm lý do bắt buộc
router.patch(
  '/:id/reject',
  validateIdParam,
  validateRejectUnlockRequest,
  rejectUnlockRequest
);

module.exports = router;
