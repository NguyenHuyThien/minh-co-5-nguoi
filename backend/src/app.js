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

// Root endpoint - API information
app.get('/', (req, res) => {
  res.status(200).json({
    status: 200,
    data: {
      name: 'Di Cho Ho API',
      version: '1.0.0'
    }
  });
});

// Health check endpoint
app.get('/health', (req, res) => {
  res.status(200).json({
    thanhCong: true,
    duLieu: {
      trangThai: 'OK',
      thoiGian: new Date().toISOString()
    }
  });
});

// Centralized error handling
app.use(errorMiddleware);

module.exports = app;
