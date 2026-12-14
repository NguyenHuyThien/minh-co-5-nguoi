// auth.routes.js
// Router xử lý các endpoint xác thực

const express = require('express');
const { register, login, me } = require('../controllers/auth.controller');
const { validateRegister, validateLogin } = require('../validators/auth.validator');
const authMiddleware = require('../middleware/auth.middleware');
const { loginRateLimiter } = require('../middleware/rate-limit.middleware');

const router = express.Router();

// Đăng ký tài khoản mới
router.post('/register', validateRegister, register);

// Đăng nhập người dùng (giới hạn số lần thất bại theo IP)
router.post('/login', loginRateLimiter, validateLogin, login);

// Lấy thông tin người dùng đã xác thực
router.get('/me', authMiddleware, me);

module.exports = router;
