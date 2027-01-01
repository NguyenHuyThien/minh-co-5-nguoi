// notification.routes.js
// Router khai báo endpoint đọc và đánh dấu đã đọc thông báo nội bộ (in-app)

const express = require('express');
const notificationController = require('../controllers/notification.controller');
const authMiddleware = require('../middleware/auth.middleware');
const { validateIdParam, validatePagination } = require('../validators/query.validator');

const router = express.Router();

// Áp dụng xác thực JWT cho toàn bộ endpoint thông báo
router.use(authMiddleware);

// GET /api/notifications - Người dùng xem danh sách thông báo nội bộ của chính mình
router.get('/', validatePagination, notificationController.getMyNotifications);

// PATCH /api/notifications/:id/read - Người dùng đánh dấu đã đọc một thông báo của chính mình
router.patch('/:id/read', validateIdParam, notificationController.markNotificationRead);

module.exports = router;
