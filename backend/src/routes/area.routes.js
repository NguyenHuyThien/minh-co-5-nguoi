// area.routes.js
// Router xử lý các endpoint khu vực

const express = require('express');
const { getAreasByMarket, getAreaById } = require('../controllers/area.controller');
const { validateIdParam, validateMarketIdParam } = require('../validators/query.validator');

const router = express.Router();

// GET /api/areas/:id - Lấy chi tiết khu vực
router.get('/:id', validateIdParam, getAreaById);

module.exports = router;
