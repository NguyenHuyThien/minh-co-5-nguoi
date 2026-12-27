// shopper.routes.js
// Khai báo endpoint lấy danh sách shopper theo chợ dành riêng cho admin

const express = require('express');
const shopperController = require('../controllers/shopper.controller');
const authMiddleware = require('../middleware/auth.middleware');
const roleMiddleware = require('../middleware/role.middleware');
const { validateGetShoppersQuery } = require('../validators/shopper.validator');
const { USER_ROLES } = require('../constants/roles');

const router = express.Router();

// GET /api/shoppers?market_id={marketId} - Admin lấy danh sách shopper đang hoạt động của một chợ
router.get(
  '/',
  authMiddleware,
  roleMiddleware([USER_ROLES.ADMIN]),
  validateGetShoppersQuery,
  shopperController.getShoppersByMarket
);

module.exports = router;
