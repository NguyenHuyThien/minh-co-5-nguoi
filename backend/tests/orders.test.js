// orders.test.js
// Kiểm thử tích hợp và xử lý đồng thời cho API đặt hàng và xem đơn hàng của khách hàng

const { before, beforeEach, after, describe, it } = require('node:test');
const assert = require('node:assert/strict');
const t = require('./helpers/test-env');

const dbUrl = t.setupEnv();
const skip = dbUrl ? false : 'Cần TEST_DATABASE_URL (PostgreSQL cục bộ đã nạp schema.sql)';

describe('Đơn hàng khách hàng: POST /api/orders, GET /api/orders/mine, GET /api/orders/mine/:id', { skip }, () => {
  let app;
  let fx;
  let customer;
  let otherCustomer;
  let admin;

  before(async () => {
    app = await t.startApp();
    fx = t.createFixtures();
  });

  beforeEach(async () => {
    await t.resetDb();
    customer = await fx.user({ role: 'customer' });
    otherCustomer = await fx.user({ role: 'customer' });
    admin = await fx.user({ role: 'admin' });
  });

  after(() => app && app.close());

  // Tạo sản phẩm tùy chỉnh tồn kho và giá cho kịch bản đặt hàng
  async function createCustomProduct({ stallId, status = 'approved', name, price = 15000, unit = 'kg', stock = 10 } = {}) {
    const { rows } = await fx.pool.query(
      `INSERT INTO products (stall_id, name, price, unit, stock_quantity, status)
       VALUES ($1, $2, $3, $4, $5, $6) RETURNING *`,
      [stallId, name || 'Sản phẩm thử', price, unit, stock, status]
    );
    return rows[0];
  }

  // Chờ có ít nhất `count` truy vấn đang bị chặn do chờ khóa dòng trong PostgreSQL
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

  it('khách hàng chưa đăng nhập -> 401; role khác hoặc tài khoản khóa -> 403', async () => {
    const c = await fx.fullChain();
    const merchant = await fx.user({ role: 'merchant' });
    const shopper = await fx.user({ role: 'shopper' });

    const body = {
      deliveryAddress: '123 Lê Lợi, Q1',
      items: [{ productId: c.product.id, quantity: 1 }],
    };

    assert.equal((await app.call('POST', '/api/orders', { body })).status, 401);
    assert.equal((await app.call('GET', '/api/orders/mine')).status, 401);
    assert.equal((await app.call('POST', '/api/orders', { token: merchant.token, body })).status, 403);
    assert.equal((await app.call('POST', '/api/orders', { token: shopper.token, body })).status, 403);
    assert.equal((await app.call('POST', '/api/orders', { token: admin.token, body })).status, 403);

    await fx.pool.query("UPDATE users SET status = 'locked' WHERE id = $1", [customer.id]);
    assert.equal((await app.call('POST', '/api/orders', { token: customer.token, body })).status, 403);
  });

  it('từ chối customer_id giả hoặc trường giá/tổng tiền/trạng thái client tự gửi', async () => {
    const c = await fx.fullChain();

    const spoofCustomer = await app.call('POST', '/api/orders', {
      token: customer.token,
      body: {
        customer_id: otherCustomer.id,
        deliveryAddress: '123 Lê Lợi, Q1',
        items: [{ productId: c.product.id, quantity: 1 }],
      },
    });
    assert.equal(spoofCustomer.status, 400);

    const spoofPrice = await app.call('POST', '/api/orders', {
      token: customer.token,
      body: {
        deliveryAddress: '123 Lê Lợi, Q1',
        subtotal: 1,
        total_amount: 1,
        items: [{ productId: c.product.id, quantity: 1, unit_price: 1 }],
      },
    });
    assert.equal(spoofPrice.status, 400);

    const countOrders = await fx.pool.query('SELECT COUNT(*)::int AS n FROM orders');
    assert.equal(countOrders.rows[0].n, 0);
  });

  it('từ chối sản phẩm chưa duyệt/ẩn/từ chối, sạp bị khóa/chưa duyệt, chợ ngừng hoạt động -> 409', async () => {
    const cases = [
      { productStatus: 'pending' },
      { productStatus: 'hidden' },
      { productStatus: 'rejected' },
      { stallStatus: 'locked' },
      { stallStatus: 'pending' },
      { stallStatus: 'rejected' },
      { marketStatus: 'inactive' },
    ];

    for (const opts of cases) {
      const c = await fx.fullChain(opts);
      const res = await app.call('POST', '/api/orders', {
        token: customer.token,
        body: {
          deliveryAddress: '123 Lê Lợi, Q1',
          items: [{ productId: c.product.id, quantity: 1 }],
        },
      });
      assert.equal(res.status, 409, `trường hợp ${JSON.stringify(opts)} phải trả 409`);
    }
  });

  it('từ chối đặt sản phẩm từ nhiều chợ khác nhau hoặc sai marketId -> 400', async () => {
    const c1 = await fx.fullChain();
    const c2 = await fx.fullChain();

    const multiMarket = await app.call('POST', '/api/orders', {
      token: customer.token,
      body: {
        deliveryAddress: '123 Lê Lợi, Q1',
        items: [
          { productId: c1.product.id, quantity: 1 },
          { productId: c2.product.id, quantity: 1 },
        ],
      },
    });
    assert.equal(multiMarket.status, 400);

    const wrongMarketId = await app.call('POST', '/api/orders', {
      token: customer.token,
      body: {
        marketId: c2.market.id,
        deliveryAddress: '123 Lê Lợi, Q1',
        items: [{ productId: c1.product.id, quantity: 1 }],
      },
    });
    assert.equal(wrongMarketId.status, 400);
  });

  it('đặt thành công sản phẩm từ nhiều sạp trong cùng chợ, tính tiền từ DB, trừ tồn kho và ghi lịch sử', async () => {
    const owner1 = await fx.user({ role: 'merchant' });
    const owner2 = await fx.user({ role: 'merchant' });
    const market = await fx.market({ status: 'active', name: 'Chợ Bến Thành' });
    const area1 = await fx.area(market.id, 'Khu Thịt');
    const area2 = await fx.area(market.id, 'Khu Rau');
    const stall1 = await fx.stall({ marketId: market.id, areaId: area1.id, ownerId: owner1.id, status: 'approved', name: 'Sạp Thịt' });
    const stall2 = await fx.stall({ marketId: market.id, areaId: area2.id, ownerId: owner2.id, status: 'approved', name: 'Sạp Rau' });

    const p1 = await createCustomProduct({ stallId: stall1.id, name: 'Thịt heo', price: 150000.5, unit: 'kg', stock: 5 });
    const p2 = await createCustomProduct({ stallId: stall2.id, name: 'Rau muống', price: 15000, unit: 'bó', stock: 2 });

    const res = await app.call('POST', '/api/orders', {
      token: customer.token,
      body: {
        marketId: market.id,
        deliveryAddress: '123 Nguyễn Trãi, Quận 1',
        deliveryNote: 'Gọi trước khi giao',
        deliverySlot: '2026-12-20T09:30:00.000Z',
        items: [
          { productId: p1.id, quantity: 2, note: 'Cắt mỏng' },
          { productId: p2.id, quantity: 2, note: 'Lấy non' },
        ],
      },
    });

    assert.equal(res.status, 201);
    const order = res.json.data;
    assert.equal(order.customer_id, customer.id);
    assert.equal(order.market_id, market.id);
    assert.equal(order.status, 'pending');
    assert.equal(order.payment_status, 'pending');
    assert.equal(order.subtotal, '330001.00');
    assert.equal(order.delivery_fee, '15000.00');
    assert.equal(order.total_amount, '345001.00');
    assert.equal(order.items.length, 2);
    assert.equal(order.status_history.length, 1);
    assert.equal(order.status_history[0].old_status, null);
    assert.equal(order.status_history[0].new_status, 'pending');

    // Kiểm tra tồn kho và cờ is_in_stock được trigger cập nhật đúng
    const stockCheck = await fx.pool.query(
      'SELECT id, stock_quantity, is_in_stock FROM products WHERE id = ANY($1::uuid[]) ORDER BY name',
      [[p1.id, p2.id]]
    );
    const byId = new Map(stockCheck.rows.map((r) => [r.id, r]));
    assert.equal(byId.get(p1.id).stock_quantity, 3);
    assert.equal(byId.get(p1.id).is_in_stock, true);
    assert.equal(byId.get(p2.id).stock_quantity, 0);
    assert.equal(byId.get(p2.id).is_in_stock, false);
  });

  it('tồn kho không đủ -> 409; lỗi ở món thứ 2 rollback toàn bộ transaction và không trừ tồn kho món thứ 1', async () => {
    const owner = await fx.user({ role: 'merchant' });
    const market = await fx.market();
    const area = await fx.area(market.id);
    const stall = await fx.stall({ marketId: market.id, areaId: area.id, ownerId: owner.id, status: 'approved' });

    const p1 = await createCustomProduct({ stallId: stall.id, name: 'Món đủ hàng', price: 20000, stock: 5 });
    const p2 = await createCustomProduct({ stallId: stall.id, name: 'Món thiếu hàng', price: 30000, stock: 1 });

    const failStock = await app.call('POST', '/api/orders', {
      token: customer.token,
      body: {
        deliveryAddress: '123 Lê Lợi',
        items: [
          { productId: p1.id, quantity: 3 },
          { productId: p2.id, quantity: 2 },
        ],
      },
    });
    assert.equal(failStock.status, 409);

    // Kiểm tra gộp số lượng cùng 1 sản phẩm vượt tồn kho
    const failDuplicateSum = await app.call('POST', '/api/orders', {
      token: customer.token,
      body: {
        deliveryAddress: '123 Lê Lợi',
        items: [
          { productId: p1.id, quantity: 3, note: 'A' },
          { productId: p1.id, quantity: 3, note: 'B' },
        ],
      },
    });
    assert.equal(failDuplicateSum.status, 409);

    // Tồn kho giữ nguyên và không có bản ghi mồ côi trong orders / order_items / history
    const p1After = await fx.pool.query('SELECT stock_quantity FROM products WHERE id = $1', [p1.id]);
    assert.equal(p1After.rows[0].stock_quantity, 5);
    assert.equal((await fx.pool.query('SELECT COUNT(*)::int AS n FROM orders')).rows[0].n, 0);
    assert.equal((await fx.pool.query('SELECT COUNT(*)::int AS n FROM order_items')).rows[0].n, 0);
    assert.equal((await fx.pool.query('SELECT COUNT(*)::int AS n FROM order_status_history')).rows[0].n, 0);
  });

  it('rollback toàn bộ khi trigger/constraint database báo lỗi trong lúc tạo order_items', async () => {
    const c = await fx.fullChain();
    // Tạo trigger lỗi giả lập ở order_items để kiểm chứng rollback sau khi đã trừ stock_quantity và insert orders
    await fx.pool.query(`
      CREATE OR REPLACE FUNCTION test_fail_order_item() RETURNS TRIGGER AS $$
      BEGIN
        RAISE EXCEPTION 'Simulated failure on order_items';
      END;
      $$ LANGUAGE plpgsql;
      CREATE TRIGGER trg_test_fail_order_item
      BEFORE INSERT ON order_items FOR EACH ROW EXECUTE FUNCTION test_fail_order_item();
    `);

    try {
      const res = await app.call('POST', '/api/orders', {
        token: customer.token,
        body: {
          deliveryAddress: '123 Lê Lợi',
          items: [{ productId: c.product.id, quantity: 4 }],
        },
      });
      assert.equal(res.status, 500);

      const stockAfter = await fx.pool.query('SELECT stock_quantity FROM products WHERE id = $1', [c.product.id]);
      assert.equal(stockAfter.rows[0].stock_quantity, c.product.stock_quantity);
      assert.equal((await fx.pool.query('SELECT COUNT(*)::int AS n FROM orders')).rows[0].n, 0);
    } finally {
      await fx.pool.query('DROP TRIGGER IF EXISTS trg_test_fail_order_item ON order_items');
      await fx.pool.query('DROP FUNCTION IF EXISTS test_fail_order_item()');
    }
  });

  it('hai yêu cầu đặt hàng đồng thời tranh chấp tồn kho: không đặt vượt, không âm, không deadlock', async () => {
    const owner = await fx.user({ role: 'merchant' });
    const market = await fx.market();
    const area = await fx.area(market.id);
    const stall = await fx.stall({ marketId: market.id, areaId: area.id, ownerId: owner.id, status: 'approved' });
    const pA = await createCustomProduct({ stallId: stall.id, name: 'Cá thu', price: 100000, stock: 5 });
    const pB = await createCustomProduct({ stallId: stall.id, name: 'Tôm sú', price: 120000, stock: 5 });

    // 2 khách đặt đồng thời cùng sản phẩm pA (stock = 5, mỗi đơn đặt 3) -> đúng 1 đơn 201, 1 đơn 409
    const [r1, r2] = await Promise.all([
      app.call('POST', '/api/orders', {
        token: customer.token,
        body: { deliveryAddress: 'Địa chỉ 1', items: [{ productId: pA.id, quantity: 3 }] },
      }),
      app.call('POST', '/api/orders', {
        token: otherCustomer.token,
        body: { deliveryAddress: 'Địa chỉ 2', items: [{ productId: pA.id, quantity: 3 }] },
      }),
    ]);

    assert.deepEqual([r1.status, r2.status].sort(), [201, 409]);
    const stockA = (await fx.pool.query('SELECT stock_quantity FROM products WHERE id = $1', [pA.id])).rows[0].stock_quantity;
    assert.equal(stockA, 2);

    // Đặt đồng thời theo thứ tự ngược nhau [pA, pB] và [pB, pA] -> không deadlock
    const [rev1, rev2] = await Promise.all([
      app.call('POST', '/api/orders', {
        token: customer.token,
        body: {
          deliveryAddress: 'Địa chỉ 1',
          items: [
            { productId: pA.id, quantity: 1 },
            { productId: pB.id, quantity: 3 },
          ],
        },
      }),
      app.call('POST', '/api/orders', {
        token: otherCustomer.token,
        body: {
          deliveryAddress: 'Địa chỉ 2',
          items: [
            { productId: pB.id, quantity: 3 },
            { productId: pA.id, quantity: 1 },
          ],
        },
      }),
    ]);
    assert.notEqual(rev1.status, 500);
    assert.notEqual(rev2.status, 500);
    assert.deepEqual([rev1.status, rev2.status].sort(), [201, 409]);
  });

  it('Admin đang khóa sạp (chưa commit): yêu cầu đặt hàng chờ và trả 409 sau khi khóa xong', async () => {
    const c = await fx.fullChain();
    const holder = await fx.pool.connect();
    try {
      await holder.query('BEGIN');
      await holder.query("UPDATE stalls SET status = 'locked' WHERE id = $1", [c.stall.id]);

      const orderReq = app.call('POST', '/api/orders', {
        token: customer.token,
        body: {
          deliveryAddress: '123 Lê Lợi',
          items: [{ productId: c.product.id, quantity: 1 }],
        },
      });
      await waitForLockWaiters(1);
      await holder.query('COMMIT');

      const res = await orderReq;
      assert.equal(res.status, 409);
      assert.equal((await fx.pool.query('SELECT COUNT(*)::int AS n FROM orders')).rows[0].n, 0);
    } finally {
      await holder.query('ROLLBACK').catch(() => {});
      holder.release();
    }
  });

  it('khách hàng xem danh sách và chi tiết đơn của mình; không xem được đơn của người khác; Admin GET /api/orders vẫn hoạt động', async () => {
    const c1 = await fx.fullChain();
    const c2 = await fx.fullChain();

    const create1 = await app.call('POST', '/api/orders', {
      token: customer.token,
      body: {
        deliveryAddress: 'Địa chỉ khách 1',
        items: [{ productId: c1.product.id, quantity: 2 }],
      },
    });
    assert.equal(create1.status, 201);

    const create2 = await app.call('POST', '/api/orders', {
      token: otherCustomer.token,
      body: {
        deliveryAddress: 'Địa chỉ khách 2',
        items: [{ productId: c2.product.id, quantity: 1 }],
      },
    });
    assert.equal(create2.status, 201);

    // Khách 1 chỉ thấy đơn của mình
    const myList = await app.call('GET', '/api/orders/mine?status=pending&page=1&limit=10', {
      token: customer.token,
    });
    assert.equal(myList.status, 200);
    assert.equal(myList.json.pagination.total, 1);
    assert.deepEqual(myList.json.data.map((o) => o.id), [create1.json.data.id]);

    // Khách 1 xem chi tiết đơn của mình -> 200 đầy đủ items + sạp + đơn giá + tổng tiền
    const myDetail = await app.call('GET', `/api/orders/mine/${create1.json.data.id}`, {
      token: customer.token,
    });
    assert.equal(myDetail.status, 200);
    assert.equal(myDetail.json.data.items[0].stall_id, c1.stall.id);
    assert.equal(myDetail.json.data.items[0].stall_name, c1.stall.name);
    assert.equal(myDetail.json.data.items[0].unit_price, '10000.00');
    assert.equal(myDetail.json.data.delivery_fee, '15000.00');
    assert.equal(myDetail.json.data.total_amount, '35000.00');

    // Khách 1 KHÔNG xem được đơn của Khách 2 -> 403
    const forbiddenDetail = await app.call('GET', `/api/orders/mine/${create2.json.data.id}`, {
      token: customer.token,
    });
    assert.equal(forbiddenDetail.status, 403);

    // Admin GET /api/orders vẫn hoạt động bình thường; customer gọi GET /api/orders bị 403
    assert.equal((await app.call('GET', '/api/orders', { token: customer.token })).status, 403);
    const adminOrders = await app.call('GET', '/api/orders', { token: admin.token });
    assert.equal(adminOrders.status, 200);
    assert.equal(adminOrders.json.pagination.total, 2);

    const adminFiltered = await app.call('GET', `/api/orders?customerId=${customer.id}`, {
      token: admin.token,
    });
    assert.equal(adminFiltered.status, 200);
    assert.deepEqual(adminFiltered.json.data.map((o) => o.id), [create1.json.data.id]);
  });
});
