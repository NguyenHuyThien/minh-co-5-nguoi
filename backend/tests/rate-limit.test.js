// rate-limit.test.js
// Giới hạn đăng nhập thất bại theo IP (mặc định 10 lần / 15 phút), TRUST_PROXY như môi trường Render

const { before, after, describe, it } = require('node:test');
const assert = require('node:assert/strict');
const t = require('./helpers/test-env');

// production: TRUST_PROXY mặc định = 1 (một proxy của Render)
const dbUrl = t.setupEnv({ nodeEnv: 'production' });
const skip = dbUrl ? false : 'Cần TEST_DATABASE_URL (PostgreSQL cục bộ đã nạp schema.sql)';

describe('Rate limit đăng nhập (production, TRUST_PROXY mặc định)', { skip }, () => {
  let app;
  let fx;
  let user;

  before(async () => {
    app = await t.startApp();
    fx = t.createFixtures();
    await t.resetDb();
    user = await fx.user({ email: 'Rate@x.com' });
  });
  after(() => app && app.close());

  const login = (password, forwardedFor) =>
    app.call('POST', '/api/auth/login', { body: { email: 'Rate@x.com', password }, headers: { 'x-forwarded-for': forwardedFor } });

  it('10 lần sai đầu vẫn 401, lần 11 -> 429 dạng { error } kèm header RateLimit', async () => {
    for (let i = 0; i < 10; i += 1) {
      assert.equal((await login('SaiMatKhau1', `10.0.0.${i}, 7.7.7.7`)).status, 401, `lần ${i + 1}`);
    }
    const blocked = await login('SaiMatKhau1', '1.2.3.4, 7.7.7.7');
    assert.equal(blocked.status, 429);
    assert.equal(typeof blocked.json.error, 'string');
    assert.equal('stack' in blocked.json, false);
    assert.ok(blocked.headers.get('ratelimit') || blocked.headers.get('ratelimit-policy'));
    // IP bị chặn thì đăng nhập đúng cũng bị chặn
    assert.equal((await login('Password123', '7.7.7.7')).status, 429);
  });

  it('IP khác (qua X-Forwarded-For của proxy) không bị ảnh hưởng', async () => {
    assert.equal((await login('Password123', '8.8.8.8')).status, 200);
  });

  it('đăng nhập thành công không bị tính vào giới hạn', async () => {
    for (let i = 0; i < 15; i += 1) {
      assert.equal((await login('Password123', '9.9.9.9')).status, 200, `lần ${i + 1}`);
    }
    assert.equal((await login('SaiMatKhau1', '9.9.9.9')).status, 401);
  });

  it('API không phải đăng nhập không bị giới hạn kể cả từ IP đang bị chặn', async () => {
    const statuses = [];
    for (let i = 0; i < 30; i += 1) {
      const res = await app.call('GET', '/api/products', { headers: { 'x-forwarded-for': '7.7.7.7' } });
      statuses.push(res.status);
    }
    assert.ok(statuses.every((s) => s === 200), statuses.join(','));
    assert.equal((await app.call('GET', '/health', { headers: { 'x-forwarded-for': '7.7.7.7' } })).status, 200);
    assert.equal((await app.call('GET', '/api/markets', { headers: { 'x-forwarded-for': '7.7.7.7' } })).status, 200);
    void user;
  });
});
