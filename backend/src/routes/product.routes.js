// product.routes.js
// Express router for product endpoints

const express = require('express');
const { getProducts, getProductById, updateStatus } = require('../controllers/product.controller');
const {
  validateIdParam,
  validateUuidQueryParams,
  validatePagination,
} = require('../validators/query.validator');

const authMiddleware = require('../middleware/auth.middleware');
const { pool } = require('../config/database');
const router = express.Router();

async function requireAdmin(req, res, next) {
  try {
    const { rows } = await pool.query('SELECT role, status FROM users WHERE id = $1', [req.user.id]);
    if (rows[0]?.role !== 'admin' || rows[0]?.status !== 'active') {
      return res.status(403).json({ error: 'Admin access required' });
    }
    req.user.role = rows[0].role;
    next();
  } catch (err) { next(err); }
}


// GET /api/products - Lấy danh sách sản phẩm (hỗ trợ filter, search, pagination)
const optionalUser = [
  (req, res, next) => req.headers.authorization ? authMiddleware(req, res, next) : next(),
  async (req, res, next) => {
    if (!req.user) return next();
    try {
      const { rows } = await pool.query('SELECT role, status FROM users WHERE id = $1', [req.user.id]);
      req.user.role = rows[0]?.status === 'active' ? rows[0].role : null;
      next();
    } catch (err) { next(err); }
  },
];
router.get(
  '/', ...optionalUser,
  validateUuidQueryParams(['stallId', 'marketId', 'market_id', 'areaId']),
  validatePagination,
  getProducts
);

// GET /api/products/:id - Lấy chi tiết sản phẩm
router.get('/:id', ...optionalUser, validateIdParam, getProductById);

router.patch('/:id/status', authMiddleware, requireAdmin, validateIdParam, updateStatus);

module.exports = router;

