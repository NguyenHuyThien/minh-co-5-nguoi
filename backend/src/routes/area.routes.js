// area.routes.js
// Express router for area endpoints

const express = require('express');
const { getAreasByMarket, getAreaById } = require('../controllers/area.controller');
const { validateIdParam, validateMarketIdParam } = require('../validators/query.validator');

const router = express.Router();

// GET /api/areas/:id - Lấy chi tiết khu vực
router.get('/:id', validateIdParam, getAreaById);

module.exports = router;
