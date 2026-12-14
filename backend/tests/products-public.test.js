// products-public.test.js
// API sản phẩm công khai chỉ hiển thị sản phẩm approved + sạp approved + chợ active

const { before, beforeEach, after, describe, it } = require('node:test');
const assert = require('node:assert/strict');
const t = require('./helpers/test-env');

const dbUrl = t.setupEnv();
const skip = dbUrl ? false : 'Cần TEST_DATABASE_URL (PostgreSQL cục bộ đã nạp schema.sql)';

describe('Sản phẩm công khai: điều kiện hiển thị', { skip }, () => {
  let app;
  let fx;

  before(async () => {
    app = await t.startApp();
    fx = t.createFixtures();
  });
  beforeEach(() => t.resetDb());
  after(() => app && app.close());

  const listIds = async (query = '') => {
    const res = await app.call('GET', `/api/products?limit=100${query}`);
    assert.equal(res.status, 200);
    return { ids: res.json.data.map((p) => p.id), total: res.json.pagination.total, res };
  };

  it('hiển thị sản phẩm approved của sạp approved thuộc chợ active', async () => {
    const c = await fx.fullChain();
    const { ids, total } = await listIds();
    assert.deepEqual(ids, [c.product.id]);
    assert.equal(total, 1);
    assert.equal((await app.call('GET', `/api/products/${c.product.id}`)).status, 200);
  });

  const hiddenCases = [
    ['sạp locked', { stallStatus: 'locked' }],
    ['sạp pending', { stallStatus: 'pending' }],
    ['sạp rejected', { stallStatus: 'rejected' }],
    ['chợ inactive', { marketStatus: 'inactive' }],
    ['sản phẩm pending', { productStatus: 'pending' }],
    ['sản phẩm hidden', { productStatus: 'hidden' }],
    ['sản phẩm rejected', { productStatus: 'rejected' }],
  ];

  for (const [label, options] of hiddenCases) {
    it(`KHÔNG hiển thị khi ${label} (danh sách, tổng số và chi tiết)`, async () => {
      const bad = await fx.fullChain(options);
      const good = await fx.fullChain();
      const { ids, total } = await listIds();
      assert.deepEqual(ids, [good.product.id]);
      assert.equal(total, 1, 'tổng số phải khớp danh sách');
      const detail = await app.call('GET', `/api/products/${bad.product.id}`);
      assert.equal(detail.status, 404);
      assert.equal(detail.json.error, 'Product not found');
    });
  }

  it('khóa sạp qua API admin thì sản phẩm biến mất, mở khóa thì hiện lại', async () => {
    const admin = await fx.user({ role: 'admin' });
    const c = await fx.fullChain();
    const lock = await app.call('PATCH', `/api/stalls/${c.stall.id}/status`, { token: admin.token, body: { status: 'locked' } });
    assert.equal(lock.status, 200);
    assert.deepEqual((await listIds()).ids, []);
    assert.equal((await app.call('GET', `/api/products/${c.product.id}`)).status, 404);
    const unlock = await app.call('PATCH', `/api/stalls/${c.stall.id}/status`, { token: admin.token, body: { status: 'approved' } });
    assert.equal(unlock.status, 200);
    assert.deepEqual((await listIds()).ids, [c.product.id]);
    assert.equal((await app.call('GET', `/api/products/${c.product.id}`)).status, 200);
  });

  it('chợ chuyển inactive thì sản phẩm biến mất khỏi danh sách và chi tiết', async () => {
    const c = await fx.fullChain();
    await fx.pool.query("UPDATE markets SET status = 'inactive' WHERE id = $1", [c.market.id]);
    assert.deepEqual((await listIds()).ids, []);
    assert.equal((await app.call('GET', `/api/products/${c.product.id}`)).status, 404);
  });

  it('bộ lọc stallId/marketId/areaId của sạp bị ẩn trả danh sách rỗng và total = 0', async () => {
    const c = await fx.fullChain({ stallStatus: 'locked' });
    for (const q of [`&stallId=${c.stall.id}`, `&marketId=${c.market.id}`, `&areaId=${c.area.id}`]) {
      const { ids, total } = await listIds(q);
      assert.deepEqual(ids, [], q);
      assert.equal(total, 0, q);
    }
  });

  it('tìm kiếm áp dụng cùng điều kiện và tổng số nhất quán', async () => {
    await fx.fullChain({ productName: 'Táo xanh' });
    await fx.fullChain({ productName: 'Táo đỏ', stallStatus: 'locked' });
    await fx.fullChain({ productName: 'Táo vàng', marketStatus: 'inactive' });
    await fx.fullChain({ productName: 'Táo nâu', productStatus: 'pending' });
    await fx.fullChain({ productName: 'Cam' });
    const res = await app.call('GET', '/api/products?search=Táo');
    assert.equal(res.status, 200);
    assert.deepEqual(res.json.data.map((p) => p.name), ['Táo xanh']);
    assert.equal(res.json.pagination.total, 1);
  });

  it('phân trang nhất quán: không lọt sản phẩm bị ẩn, tổng số và số trang đúng', async () => {
    const owner = await fx.user({ role: 'merchant' });
    const other = await fx.user({ role: 'merchant' });
    const m = await fx.market();
    const a = await fx.area(m.id);
    const good = await fx.stall({ marketId: m.id, areaId: a.id, ownerId: owner.id, status: 'approved' });
    const locked = await fx.stall({ marketId: m.id, areaId: a.id, ownerId: other.id, status: 'locked' });
    const expected = [];
    for (let i = 0; i < 5; i += 1) {
      expected.push((await fx.product({ stallId: good.id, name: `Hiện ${i}` })).id);
      await fx.product({ stallId: locked.id, name: `Ẩn ${i}` });
    }

    const seen = [];
    for (const page of [1, 2, 3, 4]) {
      const res = await app.call('GET', `/api/products?marketId=${m.id}&limit=2&page=${page}`);
      assert.equal(res.status, 200);
      assert.equal(res.json.pagination.total, 5);
      assert.equal(res.json.pagination.totalPages, 3);
      assert.equal(res.json.data.length, page <= 2 ? 2 : page === 3 ? 1 : 0, `trang ${page}`);
      seen.push(...res.json.data.map((p) => p.id));
    }
    assert.deepEqual([...seen].sort(), [...expected].sort());
    assert.equal(new Set(seen).size, seen.length, 'không trùng sản phẩm giữa các trang');
  });

  it('API của tiểu thương và admin vẫn thấy sản phẩm bị ẩn khỏi công khai', async () => {
    const admin = await fx.user({ role: 'admin' });
    const c = await fx.fullChain({ stallStatus: 'locked' });
    const mine = await app.call('GET', '/api/products/mine', { token: c.owner.token });
    assert.equal(mine.status, 200);
    assert.deepEqual(mine.json.data.map((p) => p.id), [c.product.id]);
    const adminDetail = await app.call('GET', `/api/products/admin/${c.product.id}`, { token: admin.token });
    assert.equal(adminDetail.status, 200);
    assert.equal(adminDetail.json.data.stall_status, 'locked');
    const adminList = await app.call('GET', '/api/products/admin', { token: admin.token });
    assert.deepEqual(adminList.json.data.map((p) => p.id), [c.product.id]);
  });
});
