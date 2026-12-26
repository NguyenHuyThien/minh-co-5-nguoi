// admin-statistics.routes.js
// Khai báo các endpoint thống kê quản trị dành riêng cho admin

const express = require('express');
const adminStatisticsController = require('../controllers/admin-statistics.controller');
const authMiddleware = require('../middleware/auth.middleware');
const roleMiddleware = require('../middleware/role.middleware');
const {
  validateTimeStatisticsQuery,
  validateRevenueStatisticsQuery,
  validateActiveStallsQuery,
} = require('../validators/admin-statistics.validator');
const { USER_ROLES } = require('../constants/roles');

const router = express.Router();

// Áp dụng xác thực JWT và phân quyền admin cho toàn bộ API thống kê
router.use(authMiddleware, roleMiddleware([USER_ROLES.ADMIN]));

// GET /api/admin/statistics/overview - Thống kê tổng quan
router.get('/overview', validateTimeStatisticsQuery, adminStatisticsController.getOverview);

// GET /api/admin/statistics/revenue - Thống kê doanh thu theo ngày, tháng, năm và khoảng thời gian
router.get('/revenue', validateRevenueStatisticsQuery, adminStatisticsController.getRevenue);

// GET /api/admin/statistics/active-stalls - Thống kê số lượng sạp hoạt động theo từng chợ
router.get('/active-stalls', validateActiveStallsQuery, adminStatisticsController.getActiveStalls);

// GET /api/admin/statistics/orders/status - Thống kê tình trạng đơn hàng theo từng trạng thái
router.get('/orders/status', validateTimeStatisticsQuery, adminStatisticsController.getOrderStatus);

module.exports = router;
