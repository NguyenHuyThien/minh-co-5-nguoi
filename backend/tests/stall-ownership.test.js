// stall-ownership.test.js
// Quy tắc: một tiểu thương chỉ có tối đa MỘT sạp trong cùng một chợ, được có sạp ở nhiều chợ khác nhau

const { before, beforeEach, after, describe, it } = require('node:test');
const assert = require('node:assert/strict');
const t = require('./helpers/test-env');

const dbUrl = t.setupEnv();
const skip = dbUrl ? false : 'Cần TEST_DATABASE_URL (PostgreSQL cục bộ đã nạp schema.sql)';

describe('Quy tắc một sạp mỗi chợ', { skip }, () => {
  let app;
  let fx;
  let admin;
  let merchant;

  before(async () => {
    app = await t.startApp();
    fx = t.createFixtures();
  });
  beforeEach(async () => {
    await t.resetDb();
    admin = await fx.user({ role: 'admin' });
    merchant = await fx.user({ role: 'merchant' });
  });
  after(() => app && app.close());

  const apply = (marketId, areaId, token = merchant.token, name = 'Sạp thử') =>
    app.call('POST', '/api/stall-applications', { token, body: { marketId, areaId, requestedStallName: name } });
  const approve = (id) => app.call('PATCH', `/api/stall-applications/${id}/approve`, { token: admin.token });
  const rejectApp = (id) => app.call('PATCH', `/api/stall-applications/${id}/reject`, { token: admin.token, body: { reason: 'Không đạt' } });

  async function twoAreas() {
    const market = await fx.market();
    return { market, a1: await fx.area(market.id), a2: await fx.area(market.id) };
  }

  it('đơn thứ hai ở KHU VỰC KHÁC của cùng chợ -> 409 (không phải 500)', async () => {
    const { market, a1, a2 } = await twoAreas();
    assert.equal((await apply(market.id, a1.id)).status, 201);
    const second = await apply(market.id, a2.id);
    assert.equal(second.status, 409);
  });

  it('được đăng ký ở chợ khác', async () => {
    const { market, a1 } = await twoAreas();
    const other = await fx.market();
    const otherArea = await fx.area(other.id);
    assert.equal((await apply(market.id, a1.id)).status, 201);
    assert.equal((await apply(other.id, otherArea.id)).status, 201);
  });

  it('duyệt đơn tạo sạp; sau đó không đăng ký thêm ở cùng chợ nhưng đăng ký được chợ khác', async () => {
    const { market, a1, a2 } = await twoAreas();
    const app1 = await apply(market.id, a1.id);
    const approved = await approve(app1.json.data.id);
    assert.equal(approved.status, 200);
    assert.equal((await fx.pool.query('SELECT count(*)::int AS n FROM stalls WHERE owner_id = $1', [merchant.id])).rows[0].n, 1);
    assert.equal((await apply(market.id, a2.id)).status, 409);
    const other = await fx.market();
    assert.equal((await apply(other.id, (await fx.area(other.id)).id)).status, 201);
  });

  it('đơn bị từ chối thì được đăng ký lại', async () => {
    const { market, a1, a2 } = await twoAreas();
    const first = await apply(market.id, a1.id);
    assert.equal((await rejectApp(first.json.data.id)).status, 200);
    assert.equal((await apply(market.id, a2.id)).status, 201);
  });

  it('đã có sạp bị khóa trong chợ vẫn không được đăng ký thêm', async () => {
    const { market, a1, a2 } = await twoAreas();
    await fx.stall({ marketId: market.id, areaId: a1.id, ownerId: merchant.id, status: 'locked' });
    assert.equal((await apply(market.id, a2.id)).status, 409);
  });

  it('duyệt đơn khi chủ đơn đã có sạp trong chợ -> 409, đơn vẫn pending', async () => {
    const { market, a1, a2 } = await twoAreas();
    const created = await apply(market.id, a1.id);
    await fx.stall({ marketId: market.id, areaId: a2.id, ownerId: merchant.id, status: 'approved' });
    const res = await approve(created.json.data.id);
    assert.equal(res.status, 409);
    const { rows } = await fx.pool.query('SELECT status FROM stall_applications WHERE id = $1', [created.json.data.id]);
    assert.equal(rows[0].status, 'pending');
  });

  it('hai đơn gửi đồng thời vào hai khu vực của cùng chợ: đúng một đơn được tạo', async () => {
    const { market, a1, a2 } = await twoAreas();
    const results = await Promise.all([apply(market.id, a1.id), apply(market.id, a2.id)]);
    assert.deepEqual(results.map((r) => r.status).sort(), [201, 409]);
    assert.equal((await fx.pool.query('SELECT count(*)::int AS n FROM stall_applications')).rows[0].n, 1);
  });

  it('hai admin duyệt đồng thời cùng một đơn: đúng một sạp được tạo', async () => {
    const { market, a1 } = await twoAreas();
    const created = await apply(market.id, a1.id);
    const results = await Promise.all([approve(created.json.data.id), approve(created.json.data.id)]);
    assert.deepEqual(results.map((r) => r.status).sort(), [200, 409]);
    assert.equal((await fx.pool.query('SELECT count(*)::int AS n FROM stalls')).rows[0].n, 1);
  });

  it('customer không được đăng ký/duyệt; merchant không được duyệt', async () => {
    const { market, a1 } = await twoAreas();
    const customer = await fx.user({ role: 'customer' });
    assert.equal((await apply(market.id, a1.id, customer.token)).status, 403);
    const created = await apply(market.id, a1.id);
    const res = await app.call('PATCH', `/api/stall-applications/${created.json.data.id}/approve`, { token: merchant.token });
    assert.equal(res.status, 403);
  });
});
