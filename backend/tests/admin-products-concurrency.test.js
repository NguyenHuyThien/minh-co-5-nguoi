// admin-products-concurrency.test.js
// Duyệt sản phẩm đồng thời với khóa sạp/đổi trạng thái chợ, kiểm thử trên PostgreSQL thật.
// Cách dựng xung đột: một kết nối riêng giữ khóa dòng (UPDATE chưa COMMIT) để ép request duyệt phải chờ,
// sau đó mới COMMIT, nên thứ tự xảy ra là xác định, không dựa vào việc đoán thời gian.

const { before, beforeEach, after, describe, it } = require('node:test');
const assert = require('node:assert/strict');
const t = require('./helpers/test-env');

const dbUrl = t.setupEnv();
const skip = dbUrl ? false : 'Cần TEST_DATABASE_URL (PostgreSQL cục bộ đã nạp schema.sql)';

describe('Admin duyệt sản phẩm: xử lý đồng thời', { skip }, () => {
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

  const approve = (id) => app.call('PATCH', `/api/products/${id}/approve`, { token: admin.token });
  const reject = (id) => app.call('PATCH', `/api/products/${id}/reject`, { token: admin.token });
  const lockStall = (id) => app.call('PATCH', `/api/stalls/${id}/status`, { token: admin.token, body: { status: 'locked' } });
  const productStatus = async (id) => (await fx.pool.query('SELECT status FROM products WHERE id = $1', [id])).rows[0].status;
  const stallStatus = async (id) => (await fx.pool.query('SELECT status FROM stalls WHERE id = $1', [id])).rows[0].status;

  // Chờ cho đến khi có ít nhất `count` truy vấn đang bị chặn vì chờ khóa dòng
  async function waitForLockWaiters(count, timeoutMs = 5000) {
    const deadline = Date.now() + timeoutMs;
    while (Date.now() < deadline) {
      const { rows } = await fx.pool.query(
        `SELECT count(*)::int AS n FROM pg_stat_activity
         WHERE datname = current_database() AND wait_event_type = 'Lock' AND pid <> pg_backend_pid()`
      );
      if (rows[0].n >= count) {
        return rows[0].n;
      }
      await new Promise((resolve) => setTimeout(resolve, 20));
    }
    throw new Error(`Không thấy ${count} truy vấn chờ khóa trong ${timeoutMs}ms`);
  }

  // Trả true nếu promise chưa hoàn tất sau `ms` mili giây
  async function stillPending(promise, ms = 200) {
    const marker = Symbol('pending');
    const winner = await Promise.race([promise, new Promise((resolve) => setTimeout(() => resolve(marker), ms))]);
    return winner === marker;
  }

  // Kết nối riêng để giữ khóa dòng trong một transaction chưa kết thúc
  async function withHolder(fn) {
    const holder = await fx.pool.connect();
    try {
      await holder.query('BEGIN');
      return await fn(holder);
    } finally {
      await holder.query('ROLLBACK').catch(() => {});
      holder.release();
    }
  }

  it('Admin khác đang khóa sạp (chưa commit): duyệt phải CHỜ, sau đó bị từ chối 409 và rollback', async () => {
    const c = await fx.fullChain({ productStatus: 'pending' });
    await withHolder(async (holder) => {
      await holder.query("UPDATE stalls SET status = 'locked' WHERE id = $1", [c.stall.id]);
      const request = approve(c.product.id);
      await waitForLockWaiters(1);
      assert.equal(await stillPending(request), true, 'request duyệt phải đang chờ khóa sạp');
      assert.equal(await productStatus(c.product.id), 'pending', 'chưa được cập nhật khi còn chờ');
      await holder.query('COMMIT');

      const res = await request;
      assert.equal(res.status, 409);
      assert.match(res.json.error, /stall/i);
    });
    assert.equal(await productStatus(c.product.id), 'pending', 'rollback: sản phẩm vẫn pending');
    assert.equal(await stallStatus(c.stall.id), 'locked');
  });

  it('Admin khác đổi chợ sang inactive (chưa commit): duyệt phải CHỜ, sau đó 409 và rollback', async () => {
    const c = await fx.fullChain({ productStatus: 'pending' });
    await withHolder(async (holder) => {
      await holder.query("UPDATE markets SET status = 'inactive' WHERE id = $1", [c.market.id]);
      const request = approve(c.product.id);
      await waitForLockWaiters(1);
      assert.equal(await stillPending(request), true, 'request duyệt phải đang chờ khóa chợ');
      await holder.query('COMMIT');

      const res = await request;
      assert.equal(res.status, 409);
      assert.match(res.json.error, /market/i);
    });
    assert.equal(await productStatus(c.product.id), 'pending');
  });

  it('Admin khác giữ khóa sạp nhưng ROLLBACK: duyệt chờ xong thì thành công', async () => {
    const c = await fx.fullChain({ productStatus: 'pending' });
    await withHolder(async (holder) => {
      await holder.query("UPDATE stalls SET status = 'locked' WHERE id = $1", [c.stall.id]);
      const request = approve(c.product.id);
      await waitForLockWaiters(1);
      await holder.query('ROLLBACK');

      const res = await request;
      assert.equal(res.status, 200);
      assert.equal(res.json.data.status, 'approved');
    });
    assert.equal(await productStatus(c.product.id), 'approved');
    assert.equal(await stallStatus(c.stall.id), 'approved');
  });

  it('transaction duyệt giữ khóa sạp đến khi kết thúc: yêu cầu khóa sạp phải chờ duyệt xong', async () => {
    const c = await fx.fullChain({ productStatus: 'pending' });
    await withHolder(async (holder) => {
      // Giữ khóa dòng sản phẩm để request duyệt dừng ở bước cuối, sau khi đã khóa chợ và sạp
      await holder.query('SELECT id FROM products WHERE id = $1 FOR UPDATE', [c.product.id]);
      const approveRequest = approve(c.product.id);
      await waitForLockWaiters(1);

      // Request khóa sạp bị chặn vì transaction duyệt đang giữ khóa sạp
      const lockRequest = lockStall(c.stall.id);
      await waitForLockWaiters(2);
      assert.equal(await stillPending(lockRequest), true, 'khóa sạp phải chờ transaction duyệt');
      assert.equal(await stallStatus(c.stall.id), 'approved');

      await holder.query('COMMIT');
      const [approveRes, lockRes] = await Promise.all([approveRequest, lockRequest]);
      assert.equal(approveRes.status, 200, 'duyệt xong khi sạp vẫn approved');
      assert.equal(lockRes.status, 200, 'sau đó sạp mới bị khóa');
    });
    assert.equal(await productStatus(c.product.id), 'approved');
    assert.equal(await stallStatus(c.stall.id), 'locked');
  });

  it('từ chối sản phẩm không phải chờ khóa sạp (chỉ khóa dòng sản phẩm)', async () => {
    const c = await fx.fullChain({ productStatus: 'pending' });
    await withHolder(async (holder) => {
      await holder.query("UPDATE stalls SET status = 'locked' WHERE id = $1", [c.stall.id]);
      const res = await reject(c.product.id);
      assert.equal(res.status, 200);
      assert.equal(res.json.data.status, 'rejected');
    });
  });

  it('nhiều lượt duyệt + khóa sạp + duyệt lặp chạy song song: không deadlock (không có 500), kết quả nhất quán', async () => {
    for (let i = 0; i < 20; i += 1) {
      const c = await fx.fullChain({ productStatus: 'pending' });
      const second = await fx.product({ stallId: c.stall.id, status: 'pending' });
      const results = await Promise.all([
        approve(c.product.id),
        lockStall(c.stall.id),
        approve(c.product.id),
        approve(second.id),
        app.call('PATCH', `/api/products/${c.product.id}/price`, { token: c.owner.token, body: { price: 1000 + i } }),
      ]);
      const [a1, lock, a2, b, price] = results;

      for (const r of results) {
        assert.notEqual(r.status, 500, `lượt ${i}: không được có lỗi 500/deadlock: ${JSON.stringify(r.json)}`);
      }
      assert.equal(lock.status, 200, `lượt ${i}: khóa sạp luôn thành công`);
      assert.ok([200, 409].includes(a1.status) && [200, 409].includes(a2.status) && [200, 409].includes(b.status));
      assert.ok([a1.status, a2.status].filter((s) => s === 200).length <= 1, `lượt ${i}: một sản phẩm chỉ duyệt thành công một lần`);
      assert.ok([200, 409].includes(price.status), `lượt ${i}: cập nhật giá của tiểu thương: ${price.status}`);

      // Sản phẩm vẫn pending thì chắc chắn do sạp bị khóa trước khi duyệt
      const p1 = await productStatus(c.product.id);
      const p2 = await productStatus(second.id);
      assert.equal(await stallStatus(c.stall.id), 'locked');
      assert.equal(p1 === 'approved', [a1.status, a2.status].includes(200), `lượt ${i}: trạng thái khớp phản hồi`);
      assert.equal(p2 === 'approved', b.status === 200, `lượt ${i}: trạng thái khớp phản hồi`);
    }
  });
});
