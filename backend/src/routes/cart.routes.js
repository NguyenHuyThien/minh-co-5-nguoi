// cart.routes.js
// Router khai báo endpoint kiểm tra khả dụng giỏ hàng (stateless, đối chiếu trực tiếp database)

const express = require('express');
const cartController = require('../controllers/cart.controller');
const { validateCartCheckRequest } = require('../validators/cart.validator');

const router = express.Router();

// POST /api/cart/validate - Kiểm tra sản phẩm trong giỏ (phát hiện sạp khóa, chợ ngừng, hết hàng)
router.post('/validate', validateCartCheckRequest, cartController.validateCart);

module.exports = router;
