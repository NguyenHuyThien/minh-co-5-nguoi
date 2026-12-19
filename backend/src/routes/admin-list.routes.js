const express = require('express');
const auth = require('../middleware/auth.middleware');
const { pool } = require('../config/database');
const { validateUuidQueryParams, validatePagination } = require('../validators/query.validator');

module.exports = function adminList(table, fields) {
  // Only server-defined sources. Never project user credentials.
  const people = `SELECT u.id,u.full_name,u.full_name AS name,u.phone,u.status,u.created_at`;
  const sources = {
    orders: 'orders',
    complaints: '(SELECT c.*,o.market_id FROM complaints c JOIN orders o ON o.id=c.order_id) q',
    applications: `(SELECT a.*,s.stall_code,u.full_name AS applicant_name
      FROM stall_applications a LEFT JOIN stalls s ON s.id=a.stall_id
      JOIN users u ON u.id=a.applicant_id) q`,
    shopperList: `(${people},u.market_id FROM users u WHERE role='shopper') q`,
    merchantList: `(${people},m.market_id,
      COALESCE((SELECT json_agg(json_build_object('id',s.id,'stall_code',s.stall_code,
        'name',s.name,'status',s.status,'rejection_reason',s.rejection_reason) ORDER BY s.stall_code)
        FROM stalls s WHERE s.owner_id=u.id AND s.market_id=m.market_id AND s.status<>'rejected'),'[]') AS stalls,
      COALESCE((SELECT json_agg(v ORDER BY v.created_at DESC) FROM merchant_violations v
        WHERE v.merchant_id=u.id AND v.market_id=m.market_id),'[]') AS violations
      FROM users u JOIN (
        SELECT id,market_id FROM users WHERE role='merchant' AND market_id IS NOT NULL
        UNION SELECT owner_id,market_id FROM stalls WHERE owner_id IS NOT NULL
        UNION SELECT applicant_id,market_id FROM stall_applications WHERE status IN ('approved','pending')
      ) m ON m.id=u.id WHERE u.role='merchant') q`
  };
  const source = sources[table];
  if (!source) throw new Error('Unknown admin list');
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
      const count = await pool.query('SELECT COUNT(*) AS total FROM ' + source + where, params);
      const total = Number(count.rows[0].total);
      params.push(limit, (page - 1) * limit);
      const { rows } = await pool.query('SELECT * FROM ' + source + where + ' ORDER BY created_at DESC, id LIMIT $' + (params.length - 1) + ' OFFSET $' + params.length, params);
      res.json({ data: rows, pagination: { page, limit, total, totalPages: Math.ceil(total / limit) } });
    } catch (err) { next(err); }
  });
  return router;
};

