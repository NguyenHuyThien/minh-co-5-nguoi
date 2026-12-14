// admin-products.test.js
// Admin duyệt/từ chối sản phẩm: điều kiện sạp approved + chợ active, quyền, đồng thời

const { before, beforeEach, after, describe, it } = require('node:test');
const assert = require('node:assert/strict');
const t = require('./helpers/test-env');

const dbUrl = t.setupEnv();
const skip = dbUrl ? false : 'Cần TEST_DATABASE_URL (PostgreSQL cục bộ đã nạp schema.sql)';

describe('Admin duyệt/từ chối sản phẩm', { skip }, () => {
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

  const approve = (id, token = admin.token, body) => app.call('PATCH', `/api/products/${id}/approve`, { token, body });
  const reject = (id, token = admin.token, body) => app.call('PATCH', `/api/products/${id}/reject`, { token, body });
  const statusOf = async (id) => (await fx.pool.query('SELECT status FROM products WHERE id = $1', [id])).rows[0].status;

  it('duyệt sản phẩm pending của sạp approved + chợ active -> 200 approved', async () => {
    const c = await fx.fullChain({ productStatus: 'pending' });
    const res = await approve(c.product.id);
    assert.equal(res.status, 200);
    assert.equal(res.json.data.status, 'approved');
    assert.equal(await statusOf(c.product.id), 'approved');
    // sản phẩm vừa duyệt xuất hiện ở API công khai
    assert.equal((await app.call('GET', `/api/products/${c.product.id}`)).status, 200);
  });

  for (const stallStatus of ['locked', 'pending', 'rejected']) {
    it(`KHÔNG duyệt được khi sạp ${stallStatus} -> 409, không đổi trạng thái`, async () => {
      const c = await fx.fullChain({ productStatus: 'pending', stallStatus });
      const res = await approve(c.product.id);
      assert.equal(res.status, 409);
      assert.equal(await statusOf(c.product.id), 'pending');
    });
  }

  it('KHÔNG duyệt được khi chợ inactive -> 409, không đổi trạng thái', async () => {
    const c = await fx.fullChain({ productStatus: 'pending', marketStatus: 'inactive' });
    const res = await approve(c.product.id);
    assert.equal(res.status, 409);
    assert.equal(await statusOf(c.product.id), 'pending');
  });

  for (const productStatus of ['approved', 'rejected', 'hidden']) {
    it(`không duyệt hoặc từ chối lại sản phẩm đã ${productStatus} -> 409`, async () => {
      const c = await fx.fullChain({ productStatus });
      assert.equal((await approve(c.product.id)).status, 409);
      assert.equal((await reject(c.product.id)).status, 409);
      assert.equal(await statusOf(c.product.id), productStatus);
    });
  }

  it('từ chối sản phẩm pending -> 200 rejected (kể cả khi sạp bị khóa)', async () => {
    const c = await fx.fullChain({ productStatus: 'pending', stallStatus: 'locked' });
    const res = await reject(c.product.id);
    assert.equal(res.status, 200);
    assert.equal(await statusOf(c.product.id), 'rejected');
  });

  it('gửi reason/trường khác -> 400 và không đổi trạng thái', async () => {
    const c = await fx.fullChain({ productStatus: 'pending' });
    assert.equal((await reject(c.product.id, admin.token, { reason: 'x' })).status, 400);
    assert.equal((await approve(c.product.id, admin.token, { status: 'approved' })).status, 400);
    assert.equal(await statusOf(c.product.id), 'pending');
  });

  it('merchant (kể cả chủ sạp), customer, không token -> 403/401 và không đổi trạng thái', async () => {
    const c = await fx.fullChain({ productStatus: 'pending' });
    const customer = await fx.user({ role: 'customer' });
    assert.equal((await approve(c.product.id, c.owner.token)).status, 403);
    assert.equal((await reject(c.product.id, c.owner.token)).status, 403);
    assert.equal((await approve(c.product.id, customer.token)).status, 403);
    assert.equal((await approve(c.product.id, null)).status, 401);
    assert.equal(await statusOf(c.product.id), 'pending');
  });

  it('tài khoản admin bị khóa -> 403', async () => {
    const c = await fx.fullChain({ productStatus: 'pending' });
    await fx.pool.query("UPDATE users SET status = 'locked' WHERE id = $1", [admin.id]);
    assert.equal((await approve(c.product.id)).status, 403);
    assert.equal(await statusOf(c.product.id), 'pending');
  });

  it('id không tồn tại -> 404, id sai định dạng -> 400', async () => {
    assert.equal((await approve('00000000-0000-4000-8000-0000000000ff')).status, 404);
    assert.equal((await approve('abc')).status, 400);
  });

  it('hai request duyệt đồng thời: đúng một thành công, một trả 409', async () => {
    const c = await fx.fullChain({ productStatus: 'pending' });
    const results = await Promise.all([approve(c.product.id), approve(c.product.id)]);
    assert.deepEqual(results.map((r) => r.status).sort(), [200, 409]);
    assert.equal(await statusOf(c.product.id), 'approved');
  });

  it('danh sách admin: lọc status/search/marketId, phân trang và tổng số nhất quán', async () => {
    const a = await fx.fullChain({ productStatus: 'pending', productName: 'Cà chua' });
    await fx.fullChain({ productStatus: 'approved', productName: 'Cà rốt' });
    await fx.fullChain({ productStatus: 'pending', stallStatus: 'locked', productName: 'Cà tím' });
    const all = await app.call('GET', '/api/products/admin?limit=100', { token: admin.token });
    assert.equal(all.json.pagination.total, 3);
    const pending = await app.call('GET', '/api/products/admin?status=pending&limit=1&page=2', { token: admin.token });
    assert.equal(pending.json.pagination.total, 2);
    assert.equal(pending.json.pagination.totalPages, 2);
    assert.equal(pending.json.data.length, 1);
    const search = await app.call('GET', '/api/products/admin?search=Cà chua', { token: admin.token });
    assert.deepEqual(search.json.data.map((p) => p.id), [a.product.id]);
    const byMarket = await app.call('GET', `/api/products/admin?marketId=${a.market.id}`, { token: admin.token });
    assert.deepEqual(byMarket.json.data.map((p) => p.id), [a.product.id]);
    assert.equal((await app.call('GET', '/api/products/admin?status=bogus', { token: admin.token })).status, 400);
    assert.equal((await app.call('GET', '/api/products/admin', { token: a.owner.token })).status, 403);
  });

  it('API quản lý sản phẩm của tiểu thương không bị ảnh hưởng', async () => {
    const c = await fx.fullChain({ productStatus: 'approved' });
    const price = await app.call('PATCH', `/api/products/${c.product.id}/price`, { token: c.owner.token, body: { price: 25000 } });
    assert.equal(price.status, 200);
    const hide = await app.call('PATCH', `/api/products/${c.product.id}/status`, { token: c.owner.token, body: { status: 'hidden' } });
    assert.equal(hide.status, 200);
    assert.equal(await statusOf(c.product.id), 'hidden');
    const selfApprove = await app.call('PATCH', `/api/products/${c.product.id}/status`, { token: c.owner.token, body: { status: 'approved' } });
    assert.equal(selfApprove.status, 409);
    const create = await app.call('POST', '/api/products', {
      token: c.owner.token,
      body: { stallId: c.stall.id, name: 'Mới', price: 1000, unit: 'kg' },
    });
    assert.equal(create.status, 201);
    assert.equal(create.json.data.status, 'pending');
  });

  it('merchant không thao tác được sản phẩm của người khác', async () => {
    const c = await fx.fullChain();
    const stranger = await fx.user({ role: 'merchant' });
    assert.equal((await app.call('PATCH', `/api/products/${c.product.id}/price`, { token: stranger.token, body: { price: 1 } })).status, 403);
    assert.equal((await app.call('GET', `/api/products/mine/${c.product.id}`, { token: stranger.token })).status, 403);
  });
});
