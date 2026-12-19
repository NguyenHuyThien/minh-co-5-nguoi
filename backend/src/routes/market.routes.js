// market.routes.js
// Express router for market endpoints

const express = require('express');
const { getMarkets, getMarketById } = require('../controllers/market.controller');
const { getAreasByMarket } = require('../controllers/area.controller');
const { validateIdParam, validateMarketIdParam } = require('../validators/query.validator');

const router = express.Router();

// GET /api/markets - Lấy danh sách chợ
router.get('/', getMarkets);

// GET /api/markets/:id - Lấy chi tiết chợ
router.get('/:id', validateIdParam, getMarketById);

// GET /api/markets/:marketId/areas - Lấy danh sách khu vực thuộc chợ
router.get('/:marketId/areas', validateMarketIdParam, getAreasByMarket);

module.exports = router;
