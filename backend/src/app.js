// app.js
// Main Express application setup

const express = require('express');
const cors = require('cors');
const helmet = require('helmet');
const morgan = require('morgan');

const { config } = require('./config/env');
const authRoutes = require('./routes/auth.routes');
const productImageRoutes = require('./routes/product-image.routes');
const marketRoutes = require('./routes/market.routes');
const areaRoutes = require('./routes/area.routes');
const stallRoutes = require('./routes/stall.routes');
const productRoutes = require('./routes/product.routes');
const adminList = require('./routes/admin-list.routes');
const errorMiddleware = require('./middleware/error.middleware');

const app = express();

// Global middlewares
app.use(express.json());
app.use(cors({ origin: config.CORS_ORIGIN }));
app.use(helmet());
app.use(morgan('dev'));

// Register routes
app.use('/api/auth', authRoutes);
app.use('/api/markets', marketRoutes);
app.use('/api/areas', areaRoutes);
app.use('/api/stalls', stallRoutes);
app.use('/api/products', productRoutes);
app.use('/api/products', productImageRoutes);

app.use('/api/orders', adminList('orders', [['marketId', 'market_id'], ['customerId', 'customer_id']]));
app.use('/api/merchants', adminList('merchantList', [['marketId', 'market_id']]));
app.use('/api/shoppers', adminList('shopperList', [['marketId', 'market_id']]));
app.use('/api/stall-applications', adminList('applications', [['marketId', 'market_id']]));
app.use('/api/complaints', adminList('complaints', [['marketId', 'market_id'], ['orderId', 'order_id'], ['customerId', 'customer_id']]));

// Centralized error handling
app.use(errorMiddleware);

module.exports = app;

