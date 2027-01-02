// order-validator.test.js
// Kiểm thử đơn vị cho validator đặt hàng và tính toán tiền tệ chính xác (không cần database)

const { describe, it } = require('node:test');
const assert = require('node:assert/strict');
const t = require('./helpers/test-env');

t.setupEnv();

const {
  validateCreateOrder,
  validateMyOrdersQuery,
  parsePositiveQuantity,
  isValidDeliverySlot,
} = require('../src/validators/order.validator');
const {
  parseMoneyToCents,
  formatCentsToDecimal,
} = require('../src/services/order.service');
const {
  ORDER_STATUSES,
  canTransitionOrderStatus,
} = require('../src/constants/order-statuses');

const VALID_MARKET_ID = '11111111-1111-4111-8111-111111111111';
const VALID_PRODUCT_ID = '22222222-2222-4222-8222-222222222222';
const VALID_USER_ID = '33333333-3333-4333-8333-333333333333';

// Chạy middleware Express và trả về lỗi nếu next(err) được gọi
function runMiddleware(middleware, req) {
  return new Promise((resolve) => {
    middleware(req, {}, (err) => resolve(err || null));
  });
}

describe('Order validator & tính toán tiền tệ (không cần DB)', () => {
  it('chấp nhận payload đặt hàng hợp lệ (camelCase và snake_case)', async () => {
    const err1 = await runMiddleware(validateCreateOrder, {
      body: {
        marketId: VALID_MARKET_ID,
        deliveryAddress: '123 Lê Lợi, Q1',
        deliveryNote: 'Giao buổi sáng',
        deliverySlot: '2026-12-20T09:00:00.000Z',
        items: [{ productId: VALID_PRODUCT_ID, quantity: 2, note: 'Tươi' }],
      },
    });
    assert.equal(err1, null);

    const err2 = await runMiddleware(validateCreateOrder, {
      body: {
        delivery_address: '456 Nguyễn Trãi',
        items: [{ product_id: VALID_PRODUCT_ID, quantity: 1 }],
      },
    });
    assert.equal(err2, null);
  });

  it('từ chối customer_id / customerId giả hoặc các trường giá/trạng thái do client gửi', async () => {
    const forbiddenCases = [
      { customer_id: VALID_USER_ID },
      { customerId: VALID_USER_ID },
      { user_id: VALID_USER_ID },
      { status: 'completed' },
      { payment_status: 'paid' },
      { subtotal: 1000 },
      { delivery_fee: 0 },
      { total_amount: 1000 },
      { shopper_id: VALID_USER_ID },
    ];

    for (const extra of forbiddenCases) {
      const err = await runMiddleware(validateCreateOrder, {
        body: {
          deliveryAddress: '123 Lê Lợi',
          items: [{ productId: VALID_PRODUCT_ID, quantity: 1 }],
          ...extra,
        },
      });
      assert.ok(err, `phải từ chối ${JSON.stringify(extra)}`);
      assert.equal(err.status, 400);
    }

    const forbiddenItemCases = [
      { price: 1 },
      { unit_price: 1 },
      { unitPrice: 1 },
      { line_total: 1 },
      { product_name: 'Fake' },
      { stall_id: VALID_MARKET_ID },
      { market_id: VALID_MARKET_ID },
    ];

    for (const extraItem of forbiddenItemCases) {
      const err = await runMiddleware(validateCreateOrder, {
        body: {
          deliveryAddress: '123 Lê Lợi',
          items: [{ productId: VALID_PRODUCT_ID, quantity: 1, ...extraItem }],
        },
      });
      assert.ok(err, `phải từ chối item ${JSON.stringify(extraItem)}`);
      assert.equal(err.status, 400);
    }
  });

  it('từ chối địa chỉ rỗng, items rỗng, số lượng <= 0 hoặc deliverySlot sai định dạng', async () => {
    const invalidBodies = [
      null,
      [],
      { deliveryAddress: '   ', items: [{ productId: VALID_PRODUCT_ID, quantity: 1 }] },
      { deliveryAddress: '123', items: [] },
      { deliveryAddress: '123', items: [{ productId: 'bad-uuid', quantity: 1 }] },
      { deliveryAddress: '123', items: [{ productId: VALID_PRODUCT_ID, quantity: 0 }] },
      { deliveryAddress: '123', items: [{ productId: VALID_PRODUCT_ID, quantity: -2 }] },
      { deliveryAddress: '123', items: [{ productId: VALID_PRODUCT_ID, quantity: 1.5 }] },
      {
        deliveryAddress: '123',
        deliverySlot: 'not-a-timestamp',
        items: [{ productId: VALID_PRODUCT_ID, quantity: 1 }],
      },
      {
        marketId: VALID_MARKET_ID,
        market_id: VALID_PRODUCT_ID,
        deliveryAddress: '123',
        items: [{ productId: VALID_PRODUCT_ID, quantity: 1 }],
      },
    ];

    for (const body of invalidBodies) {
      const err = await runMiddleware(validateCreateOrder, { body });
      assert.ok(err);
      assert.equal(err.status, 400);
    }

    assert.equal(parsePositiveQuantity(3), 3);
    assert.equal(parsePositiveQuantity(0), null);
    assert.equal(parsePositiveQuantity(true), null);
    assert.equal(isValidDeliverySlot('2026-12-20T09:00:00Z'), true);
    assert.equal(isValidDeliverySlot('2026-13-45'), false);
  });

  it('kiểm tra bộ lọc query GET /api/orders/mine', async () => {
    assert.equal(
      await runMiddleware(validateMyOrdersQuery, {
        query: { status: 'pending', paymentStatus: 'pending' },
      }),
      null
    );

    for (const validStatus of ['delivered', 'completed', 'shopping']) {
      assert.equal(
        await runMiddleware(validateMyOrdersQuery, {
          query: { status: validStatus },
        }),
        null
      );
    }

    const badStatus = await runMiddleware(validateMyOrdersQuery, {
      query: { status: 'CHO_NGUOI_DI_CHO' },
    });
    assert.equal(badStatus.status, 400);

    const unpaidPayment = await runMiddleware(validateMyOrdersQuery, {
      query: { paymentStatus: 'unpaid' },
    });
    assert.equal(unpaidPayment, null);

    const badPayment = await runMiddleware(validateMyOrdersQuery, {
      query: { paymentStatus: 'unknown_payment' },
    });
    assert.equal(badPayment.status, 400);
  });

  it('tính toán tiền tệ theo xu nguyên (BigInt) không sai số dấu phẩy động', () => {
    const unitCents = parseMoneyToCents('19.99');
    assert.equal(unitCents, 1999n);
    assert.equal(formatCentsToDecimal(unitCents * 3n), '59.97');
    assert.equal(formatCentsToDecimal(parseMoneyToCents('15000') * 2n), '30000.00');
  });

  it('giữ delivered và completed riêng biệt và chặn đơn completed/cancelled quay lại xử lý', () => {
    assert.equal(ORDER_STATUSES.includes('delivered'), true);
    assert.equal(ORDER_STATUSES.includes('completed'), true);
    assert.equal(canTransitionOrderStatus('delivering', 'delivered'), true);
    assert.equal(canTransitionOrderStatus('delivered', 'completed'), true);
    assert.equal(canTransitionOrderStatus('delivering', 'completed'), false);
    assert.equal(canTransitionOrderStatus('delivered', 'cancelled'), false);

    for (const status of ['pending', 'confirmed', 'preparing', 'ready', 'shopping', 'delivering', 'delivered']) {
      assert.equal(canTransitionOrderStatus('completed', status), false);
      assert.equal(canTransitionOrderStatus('cancelled', status), false);
    }
  });
});
