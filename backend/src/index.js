// index.js
// Điểm khởi chạy của server Backend

const app = require('./app');
const { testConnection } = require('./config/database');
const { config } = require('./config/env');

// Khởi động server Backend và kiểm tra kết nối database
async function startServer() {
  try {
    // Kiểm tra kết nối database trước khi khởi động
    await testConnection();
    console.log('✅ PostgreSQL connection successful');
  } catch (err) {
    console.error('❌ Failed to connect to PostgreSQL:', err.message);
    process.exit(1);
  }

  const port = config.PORT || 3000;
  app.listen(port, () => {
    console.log(`🚀 Server running on http://localhost:${port}`);
  });
}

startServer();
