// test-env.js
// Hỗ trợ kiểm thử: cấu hình môi trường, khởi động app, dữ liệu mẫu trên PostgreSQL CỤC BỘ.
// Biến TEST_DATABASE_URL phải trỏ tới database cục bộ có tên chứa "test" (đã nạp database/schema.sql).
// Ví dụ: postgresql://user:pass@127.0.0.1:5432/choapp_test?sslmode=disable
// Không bao giờ dùng DATABASE_URL thật (Supabase) cho kiểm thử.

const http = require('http');
const assert = require('node:assert/strict');

const LOCAL_HOSTS = ['localhost', '127.0.0.1', '::1', '[::1]'];

// Trả về TEST_DATABASE_URL hợp lệ, hoặc null nếu chưa cấu hình; ném lỗi nếu trỏ tới database không an toàn
function getTestDatabaseUrl() {
  const raw = process.env.TEST_DATABASE_URL;
  if (!raw) {
    return null;
  }

  const parsed = new URL(raw);
  const dbName = decodeURIComponent(parsed.pathname.replace(/^\//, ''));

  if (!LOCAL_HOSTS.includes(parsed.hostname) || !/test/i.test(dbName)) {
    throw new Error(
      `TEST_DATABASE_URL bị từ chối: chỉ chấp nhận host cục bộ và tên database chứa "test" (nhận: ${parsed.hostname}/${dbName})`
    );
  }

  return raw;
}

// Thiết lập biến môi trường TRƯỚC khi nạp app (mỗi file test chạy trong một tiến trình riêng)
function setupEnv({ nodeEnv = 'development', extra = {} } = {}) {
  const testUrl = getTestDatabaseUrl();
  process.env.DATABASE_URL = testUrl || 'postgresql://nobody:nobody@127.0.0.1:1/none_test?sslmode=disable';
  process.env.JWT_SECRET = 'test-secret';
  process.env.JWT_EXPIRES_IN = '1h';
  process.env.NODE_ENV = nodeEnv;
  delete process.env.CORS_ORIGIN;
  delete process.env.TRUST_PROXY;
  delete process.env.LOGIN_RATE_LIMIT_MAX;
  delete process.env.LOGIN_RATE_LIMIT_WINDOW_MINUTES;
  Object.assign(process.env, extra);
  return testUrl;
}

// Khởi động app Express trên cổng ngẫu nhiên và trả về công cụ gọi API
async function startApp() {
  const app = require('../../src/app');
  const server = http.createServer(app);
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  const base = `http://127.0.0.1:${server.address().port}`;

  async function call(method, path, { token, body, headers = {} } = {}) {
    const response = await fetch(base + path, {
      method,
      headers: {
        'content-type': 'application/json',
        ...(token ? { authorization: `Bearer ${token}` } : {}),
        ...headers,
      },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    let json = null;
    try {
      json = await response.json();
    } catch (error) {
      json = null;
    }
    return { status: response.status, json, headers: response.headers };
  }

  async function close() {
    await new Promise((resolve) => server.close(resolve));
    const { closePool } = require('../../src/config/database');
    await closePool();
  }

  return { base, call, close };
}

// Xóa toàn bộ dữ liệu trong database kiểm thử (chỉ chạy được khi getTestDatabaseUrl đã xác nhận an toàn)
async function resetDb() {
  assert.ok(getTestDatabaseUrl(), 'resetDb chỉ được chạy với TEST_DATABASE_URL hợp lệ');
  const { pool } = require('../../src/config/database');
  await pool.query('TRUNCATE users, markets RESTART IDENTITY CASCADE');
}

let counter = 0;
function nextId() {
  counter += 1;
  return `${Date.now().toString(36)}${counter}`;
}

// Các hàm tạo dữ liệu mẫu bằng SQL trực tiếp
function createFixtures() {
  const { pool } = require('../../src/config/database');
  const bcrypt = require('bcryptjs');
  const { generateToken } = require('../../src/utils/jwt');
  const passwordHash = bcrypt.hashSync('Password123', 4);

  async function user({ role = 'customer', status = 'active', email, phone } = {}) {
    const { rows } = await pool.query(
      `INSERT INTO users (full_name, email, password_hash, role, status, phone)
       VALUES ($1, $2, $3, $4, $5, $6) RETURNING *`,
      [`User ${nextId()}`, email || `u${nextId()}@example.com`, passwordHash, role, status, phone || null]
    );
    return { ...rows[0], token: generateToken({ id: rows[0].id, role: rows[0].role }) };
  }

  async function market({ status = 'active', name } = {}) {
    const { rows } = await pool.query(
      `INSERT INTO markets (name, address, status) VALUES ($1, 'Địa chỉ', $2) RETURNING *`,
      [name || `Chợ ${nextId()}`, status]
    );
    return rows[0];
  }

  async function area(marketId, name) {
    const { rows } = await pool.query(
      `INSERT INTO market_areas (market_id, name) VALUES ($1, $2) RETURNING *`,
      [marketId, name || `Khu ${nextId()}`]
    );
    return rows[0];
  }

  async function stall({ marketId, areaId, ownerId = null, status = 'approved', name } = {}) {
    const { rows } = await pool.query(
      `INSERT INTO stalls (market_id, area_id, stall_code, name, owner_id, status)
       VALUES ($1, $2, $3, $4, $5, $6) RETURNING *`,
      [marketId, areaId, `S-${nextId()}`, name || `Sạp ${nextId()}`, ownerId, status]
    );
    return rows[0];
  }

  async function product({ stallId, status = 'approved', name, price = 10000 } = {}) {
    const { rows } = await pool.query(
      `INSERT INTO products (stall_id, name, price, unit, stock_quantity, status)
       VALUES ($1, $2, $3, 'kg', 10, $4) RETURNING *`,
      [stallId, name || `Sản phẩm ${nextId()}`, price, status]
    );
    return rows[0];
  }

  // Dựng nhanh một chuỗi chợ -> khu -> sạp (chủ sạp là merchant) -> sản phẩm
  async function fullChain({ marketStatus = 'active', stallStatus = 'approved', productStatus = 'approved', productName } = {}) {
    const owner = await user({ role: 'merchant' });
    const m = await market({ status: marketStatus });
    const a = await area(m.id);
    const s = await stall({ marketId: m.id, areaId: a.id, ownerId: owner.id, status: stallStatus });
    const p = await product({ stallId: s.id, status: productStatus, name: productName });
    return { owner, market: m, area: a, stall: s, product: p };
  }

  return { user, market, area, stall, product, fullChain, pool };
}

module.exports = { getTestDatabaseUrl, setupEnv, startApp, resetDb, createFixtures };
