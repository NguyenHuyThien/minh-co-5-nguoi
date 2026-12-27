// auth-email.test.js
// Kiểm thử đăng ký/đăng nhập: email phân biệt chữ hoa/thường và trạng thái tài khoản

const { before, beforeEach, after, describe, it } = require('node:test');
const assert = require('node:assert/strict');
const t = require('./helpers/test-env');

const dbUrl = t.setupEnv({ extra: { LOGIN_RATE_LIMIT_MAX: '1000' } });
const skip = dbUrl ? false : 'Cần TEST_DATABASE_URL (PostgreSQL cục bộ đã nạp schema.sql)';

describe('Auth: email phân biệt hoa/thường', { skip }, () => {
  let app;
  let fx;

  before(async () => {
    app = await t.startApp();
    fx = t.createFixtures();
  });
  beforeEach(() => t.resetDb());
  after(() => app && app.close());

  const register = (email, extra = {}) =>
    app.call('POST', '/api/auth/register', {
      body: { email, password: 'Password123', full_name: 'Nguyễn Văn A', role: 'customer', ...extra },
    });
  const login = (email, password = 'Password123') => app.call('POST', '/api/auth/login', { body: { email, password } });

  it('đăng ký lưu đúng nguyên văn chữ hoa/thường', async () => {
    const res = await register('User@gmail.com');
    assert.equal(res.status, 201);
    const { rows } = await fx.pool.query('SELECT email FROM users');
    assert.equal(rows[0].email, 'User@gmail.com');
  });

  it('đăng nhập đúng chữ hoa/thường -> 200', async () => {
    await register('User@gmail.com');
    const res = await login('User@gmail.com');
    assert.equal(res.status, 200);
    assert.ok(res.json.token);
    assert.equal(res.json.user.email, 'User@gmail.com');
    assert.equal('password_hash' in res.json.user, false);
  });

  it('đăng nhập sai chữ hoa/thường -> 401', async () => {
    await register('User@gmail.com');
    for (const wrong of ['user@gmail.com', 'USER@GMAIL.COM', 'user@Gmail.com']) {
      const res = await login(wrong);
      assert.equal(res.status, 401, wrong);
      assert.equal(res.json.error, 'Invalid credentials');
    }
  });

  it('email không tồn tại -> 401', async () => {
    const res = await login('nobody@gmail.com');
    assert.equal(res.status, 401);
  });

  it('cắt khoảng trắng đầu/cuối nhưng không đổi hoa/thường', async () => {
    const res = await register('  Mixed@Case.com  ');
    assert.equal(res.status, 201);
    const { rows } = await fx.pool.query('SELECT email FROM users');
    assert.equal(rows[0].email, 'Mixed@Case.com');
    assert.equal((await login('  Mixed@Case.com ')).status, 200);
    assert.equal((await login('mixed@case.com')).status, 401);
  });

  it('đăng ký trùng email (kể cả khác hoa/thường, do unique index chuẩn hóa) -> 409', async () => {
    await register('User@gmail.com');
    assert.equal((await register('User@gmail.com')).status, 409);
    assert.equal((await register('user@gmail.com')).status, 409);
  });

  it('đăng ký trùng số điện thoại -> 409', async () => {
    await register('a@x.com', { phone: '0900000001' });
    const res = await register('b@x.com', { phone: '0900000001' });
    assert.equal(res.status, 409);
    assert.match(res.json.error, /Phone/);
  });

  it('không cho đăng ký role admin công khai -> 400', async () => {
    const res = await register('adm@x.com', { role: 'admin' });
    assert.equal(res.status, 400);
    assert.equal((await fx.pool.query('SELECT 1 FROM users')).rowCount, 0);
  });

  it('sai mật khẩu -> 401, tài khoản bị khóa -> 403', async () => {
    const u = await fx.user({ email: 'Lock@x.com' });
    assert.equal((await login('Lock@x.com', 'WrongPass123')).status, 401);
    await fx.pool.query("UPDATE users SET status = 'locked' WHERE id = $1", [u.id]);
    assert.equal((await login('Lock@x.com')).status, 403);
  });

  it('token còn hạn của tài khoản bị khóa -> 403, tài khoản bị xóa -> 401', async () => {
    const u = await fx.user();
    assert.equal((await app.call('GET', '/api/auth/me', { token: u.token })).status, 200);
    await fx.pool.query("UPDATE users SET status = 'locked' WHERE id = $1", [u.id]);
    assert.equal((await app.call('GET', '/api/auth/me', { token: u.token })).status, 403);
    await fx.pool.query('DELETE FROM users WHERE id = $1', [u.id]);
    assert.equal((await app.call('GET', '/api/auth/me', { token: u.token })).status, 401);
  });

  it('role lấy từ database, không tin role trong token', async () => {
    const customer = await fx.user({ role: 'customer' });
    const { generateToken } = require('../src/utils/jwt');
    const forged = generateToken({ id: customer.id, role: 'admin' });
    const res = await app.call('PATCH', '/api/stalls/00000000-0000-4000-8000-000000000001/status', {
      token: forged,
      body: { status: 'locked' },
    });
    assert.equal(res.status, 403);
  });

  it('thiếu hoặc sai token -> 401', async () => {
    assert.equal((await app.call('GET', '/api/auth/me')).status, 401);
    assert.equal((await app.call('GET', '/api/auth/me', { token: 'abc.def.ghi' })).status, 401);
  });
});
