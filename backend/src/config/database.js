const { Pool } = require('pg');
const { config } = require('./env');

// Kiểm tra DATABASE_URL đã có tham số sslmode hay chưa
function hasSslMode(connectionString) {
  return /[?&]sslmode=/i.test(connectionString);
}

// Xây dựng cấu hình connection pool cho Supabase
function buildPoolOptions() {
  const options = {
    connectionString: config.DATABASE_URL,
    max: 10,
    idleTimeoutMillis: 30000,
    connectionTimeoutMillis: 10000,
    application_name: 'cho-truyen-thong-backend',
  };

  // Supabase khuyến nghị dùng SSL cho shared pooler `rejectUnauthorized: false`
  // is equivalent to `sslmode=require` (encrypted, no CA verification), which is the
  // recommended default unless the project supplies the Supabase root certificate:
  // https://supabase.com/docs/guides/database/connecting-to-postgres#ssl
  // Nếu DATABASE_URL đã có sslmode thì để pg xử lý theo chuỗi kết nối
  if (!hasSslMode(config.DATABASE_URL)) {
    options.ssl = { rejectUnauthorized: false };
  }

  return options;
}

const pool = new Pool(buildPoolOptions());

pool.on('error', (error) => {
  console.error(`[database] Unexpected idle client error: ${error.message}`);
});

// Kiểm tra kết nối PostgreSQL bằng truy vấn SELECT 1
async function testConnection() {
  try {
    await pool.query('SELECT 1');
  } catch (error) {
    const wrappedError = new Error(`PostgreSQL connection failed: ${error.message}`);
    wrappedError.code = error.code;
    throw wrappedError;
  }
}

let isPoolClosed = false;

// Đóng connection pool an toàn khi ứng dụng kết thúc
async function closePool() {
  if (isPoolClosed) {
    return;
  }

  isPoolClosed = true;

  try {
    await pool.end();
  } catch (error) {
    console.error(`[database] Error while closing pool: ${error.message}`);
  }
}

// Đóng pool khi nhận tín hiệu kết thúc tiến trình
function handleShutdown(signal) {
  console.log(`[database] Received ${signal}. Closing PostgreSQL pool...`);
  closePool().finally(() => process.exit(0));
}

process.once('SIGINT', handleShutdown);
process.once('SIGTERM', handleShutdown);

module.exports = {
  pool,
  testConnection,
  closePool,
};
