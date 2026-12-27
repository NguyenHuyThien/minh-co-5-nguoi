// error-handling.test.js
// Production: lỗi hệ thống không lộ chi tiết; route không tồn tại trả JSON 404

const { before, beforeEach, after, describe, it } = require('node:test');
const assert = require('node:assert/strict');
const t = require('./helpers/test-env');

const dbUrl = t.setupEnv({ nodeEnv: 'production', extra: { LOGIN_RATE_LIMIT_MAX: '1000' } });
const skip = dbUrl ? false : 'Cần TEST_DATABASE_URL (PostgreSQL cục bộ đã nạp schema.sql)';

describe('Xử lý lỗi (production)', { skip }, () => {
  let app;

  before(async () => {
    app = await t.startApp();
  });
  beforeEach(() => t.resetDb());
  after(() => app && app.close());

  it('route không tồn tại -> 404 JSON thống nhất', async () => {
    const get = await app.call('GET', '/khong-ton-tai');
    assert.equal(get.status, 404);
    assert.deepEqual(get.json, { error: 'Route not found' });
    const post = await app.call('POST', '/api/khong-ton-tai', { body: {} });
    assert.equal(post.status, 404);
  });

  it('lỗi database không mong đợi -> 500 thông báo chung, không lộ stack hoặc chi tiết SQL', async () => {
    const original = console.error;
    console.error = () => {};
    try {
      // số điện thoại dài hơn varchar(20) làm database báo lỗi 22001 (không được service xử lý riêng)
      const res = await app.call('POST', '/api/auth/register', {
        body: { email: 'a@x.com', password: 'Password123', full_name: 'A', role: 'customer', phone: '0'.repeat(40) },
      });
      assert.equal(res.status, 500);
      assert.deepEqual(res.json, { error: 'Internal Server Error' });
    } finally {
      console.error = original;
    }
  });

  it('lỗi nghiệp vụ 4xx vẫn trả message rõ ràng, không có stack', async () => {
    const res = await app.call('POST', '/api/auth/login', { body: { email: 'khong@co.com', password: 'Password123' } });
    assert.equal(res.status, 401);
    assert.deepEqual(res.json, { error: 'Invalid credentials' });
  });

  it('body JSON sai cú pháp -> 400', async () => {
    const res = await fetch(`${app.base}/api/auth/login`, { method: 'POST', headers: { 'content-type': 'application/json' }, body: '{bad json' });
    assert.equal(res.status, 400);
  });
});
