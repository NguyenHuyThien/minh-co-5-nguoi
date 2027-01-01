// app.js
// Cấu hình chính của ứng dụng Express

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
const stallApplicationRoutes = require('./routes/stall-application.routes');
const orderRoutes = require('./routes/order.routes');
const shopperRoutes = require('./routes/shopper.routes');
const adminStatisticsRoutes = require('./routes/admin-statistics.routes');
const adminStallUnlockRoutes = require('./routes/admin-stall-unlock.routes');
const cartRoutes = require('./routes/cart.routes');
const notificationRoutes = require('./routes/notification.routes');
const complaintRoutes = require('./routes/complaint.routes');
const adminList = require('./routes/admin-list.routes');
const errorMiddleware = require('./middleware/error.middleware');
const notFoundMiddleware = require('./middleware/not-found.middleware');

const app = express();

// Tin proxy phía trước (Render) để req.ip là IP thật của client, cần cho rate limit
if (config.TRUST_PROXY !== false) {
  app.set('trust proxy', config.TRUST_PROXY);
}

// Middleware dùng chung cho toàn ứng dụng
app.use(express.json());
app.use(cors({ origin: config.CORS_ORIGIN }));
app.use(helmet());
app.use(morgan('dev'));

// Đăng ký các route của API
app.use('/api/auth', authRoutes);
app.use('/api/markets', marketRoutes);
app.use('/api/areas', areaRoutes);
app.use('/api/stalls', stallRoutes);
app.use('/api/products', productRoutes);
app.use('/api/products', productImageRoutes);
app.use('/api/stall-applications', stallApplicationRoutes);
app.use('/api/orders', adminList('orders', [['marketId', 'market_id'], ['customerId', 'customer_id']]));
app.use('/api/orders', orderRoutes);
app.use('/api/merchants', adminList('merchantList', [['marketId', 'market_id']]));
app.use('/api/shoppers', shopperRoutes);
app.use('/api/admin/statistics', adminStatisticsRoutes);
app.use('/api/admin/stall-unlock-requests', adminStallUnlockRoutes);
app.use('/api/cart', cartRoutes);
app.use('/api/notifications', notificationRoutes);
app.use('/api/complaints', complaintRoutes);

// Endpoint gốc - thông tin API
app.get('/', (req, res) => {
  res.status(200).json({
    status: 200,
    data: {
      name: 'Di Cho Ho API',
      version: '1.0.0'
    }
  });
});

// Endpoint kiểm tra trạng thái hoạt động
app.get('/health', (req, res) => {
  res.status(200).json({
    thanhCong: true,
    duLieu: {
      trangThai: 'OK',
      thoiGian: new Date().toISOString()
    }
  });
});

// Route không tồn tại
app.use(notFoundMiddleware);

// Xử lý lỗi tập trung
app.use(errorMiddleware);

module.exports = app;
