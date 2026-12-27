// stall.routes.js
// Router xử lý các endpoint sạp

const express = require('express');
const { getStalls, getStallById, updateStallStatus } = require('../controllers/stall.controller');
const { validateIdParam, validateUuidQueryParams } = require('../validators/query.validator');
const { validateUpdateStallStatus } = require('../validators/stall.validator');
const authMiddleware = require('../middleware/auth.middleware');
const roleMiddleware = require('../middleware/role.middleware');
const { USER_ROLES } = require('../constants/roles');

const router = express.Router();

// GET /api/stalls - Lấy danh sách sạp (hỗ trợ filter: marketId, areaId, status)
router.get(
  '/',
  validateUuidQueryParams(['marketId', 'areaId']),
  getStalls
);

// GET /api/stalls/:id - Lấy chi tiết sạp
router.get('/:id', validateIdParam, getStallById);

// PATCH /api/stalls/:id/status - Admin khóa (locked) hoặc mở khóa (approved) sạp
router.patch(
  '/:id/status',
  authMiddleware,
  roleMiddleware([USER_ROLES.ADMIN]),
  validateIdParam,
  validateUpdateStallStatus,
  updateStallStatus
);

module.exports = router;
