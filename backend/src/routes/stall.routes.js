// stall.routes.js
// Express router for stall endpoints

const express = require('express');
const { getStalls, getStallById } = require('../controllers/stall.controller');
const { validateIdParam, validateUuidQueryParams } = require('../validators/query.validator');

const router = express.Router();

// GET /api/stalls - Lấy danh sách sạp (hỗ trợ filter: marketId, areaId, status)
router.get(
  '/',
  validateUuidQueryParams(['marketId', 'areaId']),
  getStalls
);

// GET /api/stalls/:id - Lấy chi tiết sạp
router.get('/:id', validateIdParam, getStallById);

module.exports = router;
