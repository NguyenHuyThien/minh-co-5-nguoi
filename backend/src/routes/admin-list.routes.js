const express = require('express');
const auth = require('../middleware/auth.middleware');
const { pool } = require('../config/database');
const { validateUuidQueryParams, validatePagination } = require('../validators/query.validator');

module.exports = function adminList(table, fields) {
  const router = express.Router();
  router.get('/', auth, async (req, res, next) => {
    try {
      const { rows } = await pool.query('SELECT role, status FROM users WHERE id = $1', [req.user.id]);
      if (rows[0]?.role !== 'admin' || rows[0]?.status !== 'active') return res.status(403).json({ error: 'Admin access required' });
      next();
    } catch (err) { next(err); }
  }, validateUuidQueryParams(fields.flatMap(([camel, snake]) => [camel, snake])), validatePagination, async (req, res, next) => {
    try {
      const params = [];
      const conditions = [];
      for (const [camel, snake] of fields) {
        const value = req.query[camel] || req.query[snake];
        if (value) { params.push(value); conditions.push(snake + ' = $' + params.length); }
      }
      if (req.query.status && req.query.status !== 'all') {
        params.push(req.query.status); conditions.push('status = $' + params.length);
      }
      const where = conditions.length ? ' WHERE ' + conditions.join(' AND ') : '';
      const page = Number(req.query.page || 1);
      const limit = Number(req.query.limit || 100);
      const count = await pool.query('SELECT COUNT(*) AS total FROM ' + table + where, params);
      const total = Number(count.rows[0].total);
      params.push(limit, (page - 1) * limit);
      const { rows } = await pool.query('SELECT * FROM ' + table + where + ' ORDER BY created_at DESC, id LIMIT $' + (params.length - 1) + ' OFFSET $' + params.length, params);
      res.json({ data: rows, pagination: { page, limit, total, totalPages: Math.ceil(total / limit) } });
    } catch (err) { next(err); }
  });
  return router;
};
