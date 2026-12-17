// stall.routes.js
// Express router for stall endpoints

const express = require('express');
const { getStalls, getStallById, updateStatus } = require('../controllers/stall.controller');
const { validateIdParam, validateUuidQueryParams } = require('../validators/query.validator');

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


// GET /api/stalls - Lấy danh sách sạp (hỗ trợ filter: marketId, areaId, status)
router.get(
  '/',
  validateUuidQueryParams(['marketId', 'areaId']),
  getStalls
);

// GET /api/stalls/:id - Lấy chi tiết sạp
router.get('/:id', validateIdParam, getStallById);

router.patch('/:id/status', authMiddleware, requireAdmin, validateIdParam, updateStatus);

module.exports = router;
