// stalls-status.test.js
// Admin khóa/mở khóa sạp: PATCH /api/stalls/:id/status

const { before, beforeEach, after, describe, it } = require('node:test');
const assert = require('node:assert/strict');
const t = require('./helpers/test-env');

const dbUrl = t.setupEnv();
const skip = dbUrl ? false : 'Cần TEST_DATABASE_URL (PostgreSQL cục bộ đã nạp schema.sql)';

describe('Admin khóa/mở khóa sạp', { skip }, () => {
  let app;
  let fx;
  let admin;

  before(async () => {
    app = await t.startApp();
    fx = t.createFixtures();
  });
  beforeEach(async () => {
    await t.resetDb();
    admin = await fx.user({ role: 'admin' });
  });
  after(() => app && app.close());

  const setStatus = (id, status, token = admin.token, extra = {}) => {
    const defaultBody = status === 'locked' && extra.reason === undefined ? { reason: 'Sạp vi phạm quy định kinh doanh.' } : {};
    return app.call('PATCH', `/api/stalls/${id}/status`, { token, body: { status, ...defaultBody, ...extra } });
  };
  const stallRow = async (id) => (await fx.pool.query('SELECT status, rejection_reason, updated_at, name FROM stalls WHERE id = $1', [id])).rows[0];

  it('khóa rồi mở khóa, cập nhật updated_at, lưu và xóa rejection_reason, giữ merchant_violations', async () => {
    const c = await fx.fullChain();
    const before = await stallRow(c.stall.id);
    const lock = await setStatus(c.stall.id, 'locked', admin.token, { reason: 'Kinh doanh hàng không rõ nguồn gốc' });
    assert.equal(lock.status, 200);
    assert.equal(lock.json.data.status, 'locked');
    assert.equal(lock.json.data.rejection_reason, 'Kinh doanh hàng không rõ nguồn gốc');
    const afterLock = await stallRow(c.stall.id);
    assert.equal(afterLock.status, 'locked');
    assert.equal(afterLock.rejection_reason, 'Kinh doanh hàng không rõ nguồn gốc');
    assert.ok(afterLock.updated_at > before.updated_at);
    const violationsAfterLock = await fx.pool.query('SELECT * FROM merchant_violations WHERE stall_id = $1', [c.stall.id]);
    assert.equal(violationsAfterLock.rowCount, 1);
    assert.equal(violationsAfterLock.rows[0].reason, 'Kinh doanh hàng không rõ nguồn gốc');
    const unlock = await setStatus(c.stall.id, 'approved');
    assert.equal(unlock.status, 200);
    const afterUnlock = await stallRow(c.stall.id);
    assert.equal(afterUnlock.status, 'approved');
    assert.equal(afterUnlock.rejection_reason, null);
    const violationsAfterUnlock = await fx.pool.query('SELECT * FROM merchant_violations WHERE stall_id = $1', [c.stall.id]);
    assert.equal(violationsAfterUnlock.rowCount, 1);
  });

  it('trạng thái đã ở đích, sạp pending/rejected -> 409', async () => {
    const approved = await fx.fullChain();
    assert.equal((await setStatus(approved.stall.id, 'approved')).status, 409);
    const locked = await fx.fullChain({ stallStatus: 'locked' });
    assert.equal((await setStatus(locked.stall.id, 'locked')).status, 409);
    const pending = await fx.fullChain({ stallStatus: 'pending' });
    assert.equal((await setStatus(pending.stall.id, 'locked')).status, 409);
    assert.equal((await setStatus(pending.stall.id, 'approved')).status, 409);
    const rejected = await fx.fullChain({ stallStatus: 'rejected' });
    assert.equal((await setStatus(rejected.stall.id, 'approved')).status, 409);
    assert.equal((await stallRow(pending.stall.id)).status, 'pending');
    assert.equal((await stallRow(rejected.stall.id)).status, 'rejected');
  });

  it('dữ liệu không hợp lệ -> 400; không cho cập nhật trường khác', async () => {
    const c = await fx.fullChain();
    assert.equal((await setStatus(c.stall.id, 'pending')).status, 400);
    assert.equal((await setStatus(c.stall.id, 'rejected')).status, 400);
    assert.equal((await setStatus(c.stall.id, 'locked', admin.token, { reason: '   ' })).status, 400);
    assert.equal((await setStatus(c.stall.id, 'locked', admin.token, { reason: '' })).status, 400);
    assert.equal((await setStatus(c.stall.id, 'locked', admin.token, { name: 'Hack', owner_id: admin.id })).status, 400);
    assert.equal((await app.call('PATCH', `/api/stalls/${c.stall.id}/status`, { token: admin.token })).status, 400);
    assert.equal((await setStatus('abc', 'locked')).status, 400);
    const row = await stallRow(c.stall.id);
    assert.equal(row.status, 'approved');
    assert.equal(row.name, c.stall.name);
  });

  it('không tồn tại -> 404', async () => {
    assert.equal((await setStatus('00000000-0000-4000-8000-0000000000ff', 'locked')).status, 404);
  });

  it('merchant (kể cả chủ sạp), customer -> 403; không token -> 401', async () => {
    const c = await fx.fullChain();
    const customer = await fx.user({ role: 'customer' });
    assert.equal((await setStatus(c.stall.id, 'locked', c.owner.token)).status, 403);
    assert.equal((await setStatus(c.stall.id, 'locked', customer.token)).status, 403);
    assert.equal((await setStatus(c.stall.id, 'locked', null)).status, 401);
    assert.equal((await stallRow(c.stall.id)).status, 'approved');
  });

  it('hai request khóa đồng thời: đúng một thành công, một trả 409', async () => {
    const c = await fx.fullChain();
    const results = await Promise.all([setStatus(c.stall.id, 'locked'), setStatus(c.stall.id, 'locked')]);
    assert.deepEqual(results.map((r) => r.status).sort(), [200, 409]);
  });

  it('API GET sạp cũ vẫn hoạt động', async () => {
    const c = await fx.fullChain();
    const list = await app.call('GET', `/api/stalls?marketId=${c.market.id}`);
    assert.equal(list.status, 200);
    assert.equal(list.json.data.length, 1);
    const detail = await app.call('GET', `/api/stalls/${c.stall.id}`);
    assert.equal(detail.status, 200);
    assert.equal(detail.json.data.id, c.stall.id);
  });
});
