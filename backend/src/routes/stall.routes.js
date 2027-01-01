// stall.routes.js
// Router xử lý các endpoint sạp, khóa/mở khóa sạp và yêu cầu mở khóa của tiểu thương

const express = require('express');
const {
  getStalls,
  getStallById,
  getMyStalls,
  updateStallStatus,
  createUnlockRequest,
  getMyUnlockRequests,
  getMyUnlockRequestById,
} = require('../controllers/stall.controller');
const {
  validateIdParam,
  validateUuidQueryParams,
  validatePagination,
} = require('../validators/query.validator');
const {
  validateUpdateStallStatus,
  validateCreateUnlockRequest,
  validateUnlockRequestsQuery,
} = require('../validators/stall.validator');
const { parseOptionalImageMultipart } = require('../utils/multipart');
const authMiddleware = require('../middleware/auth.middleware');
const roleMiddleware = require('../middleware/role.middleware');
const { USER_ROLES } = require('../constants/roles');

const router = express.Router();

// GET /api/stalls - Lấy danh sách sạp công khai (hỗ trợ filter: marketId, areaId, status)
router.get(
  '/',
  validateUuidQueryParams(['marketId', 'areaId']),
  getStalls
);

// GET /api/stalls/mine - Tiểu thương xem danh sách sạp của chính mình kèm lý do khóa
router.get(
  '/mine',
  authMiddleware,
  roleMiddleware([USER_ROLES.MERCHANT]),
  getMyStalls
);

// GET /api/stalls/my-unlock-requests - Tiểu thương xem lịch sử yêu cầu mở khóa của mình
router.get(
  '/my-unlock-requests',
  authMiddleware,
  roleMiddleware([USER_ROLES.MERCHANT]),
  validateUuidQueryParams(['stallId', 'stall_id']),
  validateUnlockRequestsQuery,
  validatePagination,
  getMyUnlockRequests
);

// GET /api/stalls/my-unlock-requests/:id - Tiểu thương xem chi tiết một yêu cầu mở khóa của mình
router.get(
  '/my-unlock-requests/:id',
  authMiddleware,
  roleMiddleware([USER_ROLES.MERCHANT]),
  validateIdParam,
  getMyUnlockRequestById
);

// POST /api/stalls/:id/unlock-requests - Tiểu thương gửi yêu cầu mở khóa sạp (JSON hoặc multipart kèm ảnh tùy chọn)
router.post(
  '/:id/unlock-requests',
  authMiddleware,
  roleMiddleware([USER_ROLES.MERCHANT]),
  validateIdParam,
  parseOptionalImageMultipart,
  validateCreateUnlockRequest,
  createUnlockRequest
);

// GET /api/stalls/:id - Lấy chi tiết sạp
router.get('/:id', validateIdParam, getStallById);

// PATCH /api/stalls/:id/status - Admin khóa (bắt buộc reason) hoặc mở khóa (approved) sạp
router.patch(
  '/:id/status',
  authMiddleware,
  roleMiddleware([USER_ROLES.ADMIN]),
  validateIdParam,
  validateUpdateStallStatus,
  updateStallStatus
);

module.exports = router;
