// rate-limit.middleware.js
// Giới hạn số lần gọi API đăng nhập để hạn chế dò mật khẩu (brute-force)

const { rateLimit } = require('express-rate-limit');
const { config } = require('../config/env');

// Giới hạn theo IP; chỉ đếm các lần đăng nhập thất bại (status >= 400)
const loginRateLimiter = rateLimit({
  windowMs: config.LOGIN_RATE_LIMIT_WINDOW_MINUTES * 60 * 1000,
  limit: config.LOGIN_RATE_LIMIT_MAX,
  standardHeaders: 'draft-7',
  legacyHeaders: false,
  skipSuccessfulRequests: true,
  // Trả lỗi qua error middleware để response thống nhất dạng { error }
  handler: (req, res, next) => {
    const err = new Error('Too many failed login attempts, please try again later');
    err.status = 429;
    err.code = 'TOO_MANY_REQUESTS';
    next(err);
  },
});

module.exports = { loginRateLimiter };
