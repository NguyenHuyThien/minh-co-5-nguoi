// stall-application.routes.js
// Khai báo endpoint đăng ký và xét duyệt mở sạp theo role người dùng

const express = require('express');
const controller = require('../controllers/stall-application.controller');
const authMiddleware = require('../middleware/auth.middleware');
const roleMiddleware = require('../middleware/role.middleware');
const {
  validateCreateApplication,
  validateApplicationStatus,
  validateApproveBody,
  validateRejectBody,
} = require('../validators/stall-application.validator');
const {
  validateIdParam,
  validateUuidQueryParams,
  validatePagination,
} = require('../validators/query.validator');
const { USER_ROLES } = require('../constants/roles');

const router = express.Router();

// Endpoint của merchant: gửi đơn và xem đơn của chính mình
router.post(
  '/',
  authMiddleware,
  roleMiddleware([USER_ROLES.MERCHANT]),
  validateCreateApplication,
  controller.submitApplication
);

router.get(
  '/mine',
  authMiddleware,
  roleMiddleware([USER_ROLES.MERCHANT]),
  validateApplicationStatus,
  validateUuidQueryParams(['marketId', 'areaId']),
  validatePagination,
  controller.listMine
);

router.get(
  '/mine/:id',
  authMiddleware,
  roleMiddleware([USER_ROLES.MERCHANT]),
  validateIdParam,
  controller.getMineById
);

// Endpoint của admin: xem, duyệt và từ chối đơn
router.get(
  '/',
  authMiddleware,
  roleMiddleware([USER_ROLES.ADMIN]),
  validateApplicationStatus,
  validateUuidQueryParams(['marketId', 'areaId']),
  validatePagination,
  controller.listApplications
);

router.get(
  '/:id',
  authMiddleware,
  roleMiddleware([USER_ROLES.ADMIN]),
  validateIdParam,
  controller.getById
);

router.patch(
  '/:id/approve',
  authMiddleware,
  roleMiddleware([USER_ROLES.ADMIN]),
  validateIdParam,
  validateApproveBody,
  controller.approveApplication
);

router.patch(
  '/:id/reject',
  authMiddleware,
  roleMiddleware([USER_ROLES.ADMIN]),
  validateIdParam,
  validateRejectBody,
  controller.rejectApplication
);

module.exports = router;
