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
    if (req.user.role !== 'admin' || rows[0]?.role !== 'admin' || rows[0]?.status !== 'active') {
      return res.status(403).json({ error: 'Admin access required' });
    }
    next();
  } catch (err) { next(err); }
}


// GET /api/products - Lấy danh sách sản phẩm (hỗ trợ filter, search, pagination)
router.get(
  '/',
  (req, res, next) => req.headers.authorization ? authMiddleware(req, res, next) : next(),
  (req, res, next) => req.user?.role === 'admin' ? requireAdmin(req, res, next) : next(),
  validateUuidQueryParams(['stallId', 'marketId', 'areaId']),
  validatePagination,
  getProducts
);

// GET /api/products/:id - Lấy chi tiết sản phẩm
router.get('/:id', validateIdParam, getProductById);

router.patch('/:id/status', authMiddleware, requireAdmin, validateIdParam, updateStatus);

module.exports = router;
