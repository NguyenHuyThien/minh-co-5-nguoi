// order.service.js
// Tầng service chứa nghiệp vụ khách hàng đặt hàng và xem đơn hàng của mình

const authRepository = require('../repositories/auth.repository');
const orderRepository = require('../repositories/order.repository');
const shopperRepository = require('../repositories/shopper.repository');
const { USER_ROLES } = require('../constants/roles');
const { NON_ASSIGNABLE_ORDER_STATUSES } = require('../constants/order-statuses');
const { parsePositiveQuantity } = require('../validators/order.validator');

const MAX_MONEY_CENTS = 999999999999n;
// Phí giao hàng cố định cho đơn tạo mới: 15.000 VND = 1.500.000 cents (NUMERIC(12,2) -> '15000.00')
const FIXED_DELIVERY_FEE_VND = 15000n;
const FIXED_DELIVERY_FEE_CENTS = FIXED_DELIVERY_FEE_VND * 100n;
// Trạng thái enum hiện có (schema.sql, 003_orders.sql, 004, Admin & Flutter đều map -> "Đang chuẩn bị")
const ASSIGN_SHOPPER_NEXT_STATUS = 'preparing';

// Tạo đối tượng lỗi HTTP kèm mã trạng thái và mã nghiệp vụ
function createError(message, status, code) {
  const error = new Error(message);
  error.status = status;
  error.code = code;
  return error;
}

// Kiểm tra tài khoản khách hàng tồn tại, đang hoạt động và đúng role customer
async function requireActiveCustomer(userId) {
  const user = await authRepository.findById(userId);
  if (!user || user.status !== 'active' || user.role !== USER_ROLES.CUSTOMER) {
    throw createError('User is not authorized for this action', 403, 'FORBIDDEN');
  }
  return user;
}

// Kiểm tra tài khoản admin tồn tại, đang hoạt động và đúng role admin
async function requireActiveAdmin(adminId) {
  const user = await authRepository.findById(adminId);
  if (!user || user.status !== 'active' || user.role !== USER_ROLES.ADMIN) {
    throw createError('Admin access required', 403, 'FORBIDDEN');
  }
  return user;
}

// Chuyển đổi giá trị tiền tệ từ chuỗi hoặc số sang đơn vị xu nguyên (BigInt) để tránh sai số dấu phẩy động
function parseMoneyToCents(rawValue) {
  const str = String(rawValue ?? '0').trim();
  const match = /^(-)?(\d+)(?:\.(\d+))?$/.exec(str);
  if (!match) {
    throw createError('Invalid monetary amount', 500, 'INVALID_MONETARY_VALUE');
  }
  const sign = match[1] ? -1n : 1n;
  const whole = BigInt(match[2]);
  const fracRaw = (match[3] || '').padEnd(2, '0').slice(0, 2);
  const frac = BigInt(fracRaw || '0');
  return sign * (whole * 100n + frac);
}

// Định dạng số tiền từ đơn vị xu nguyên (BigInt) sang chuỗi thập phân 2 chữ số cho PostgreSQL NUMERIC(12,2)
function formatCentsToDecimal(cents) {
  const negative = cents < 0n;
  const abs = negative ? -cents : cents;
  const whole = abs / 100n;
  const frac = (abs % 100n).toString().padStart(2, '0');
  return `${negative ? '-' : ''}${whole.toString()}.${frac}`;
}

// Chuẩn hóa dữ liệu đầu vào khi khách hàng gửi yêu cầu tạo đơn hàng
function normalizeCreateOrderPayload(payload) {
  const rawMarketId = payload.marketId !== undefined ? payload.marketId : payload.market_id;
  const marketId =
    rawMarketId !== undefined && rawMarketId !== null && String(rawMarketId).trim() !== ''
      ? String(rawMarketId).trim()
      : null;

  const rawAddress =
    payload.deliveryAddress !== undefined ? payload.deliveryAddress : payload.delivery_address;
  const deliveryAddress = rawAddress.trim();

  const rawNote = payload.deliveryNote !== undefined ? payload.deliveryNote : payload.delivery_note;
  const deliveryNote =
    rawNote !== undefined && rawNote !== null && rawNote.trim() !== '' ? rawNote.trim() : null;

  const rawSlot = payload.deliverySlot !== undefined ? payload.deliverySlot : payload.delivery_slot;
  const deliverySlot =
    rawSlot !== undefined && rawSlot !== null && String(rawSlot).trim() !== ''
      ? new Date(String(rawSlot).trim()).toISOString()
      : null;

  const items = payload.items.map((item) => {
    const productId = String(item.productId !== undefined ? item.productId : item.product_id).trim();
    const quantity = parsePositiveQuantity(item.quantity);
    const note =
      item.note !== undefined && item.note !== null && item.note.trim() !== ''
        ? item.note.trim()
        : null;
    return { productId, quantity, note };
  });

  return {
    marketId,
    deliveryAddress,
    deliveryNote,
    deliverySlot,
    items,
  };
}

// Lấy thông tin chi tiết đơn hàng kèm danh sách mặt hàng và lịch sử trạng thái
async function getOrderDetailById(orderId) {
  const header = await orderRepository.findOrderHeaderById(orderId);
  if (!header) {
    return null;
  }

  const [items, statusHistory] = await Promise.all([
    orderRepository.findOrderItemsByOrderId(orderId),
    orderRepository.findOrderStatusHistoryByOrderId(orderId),
  ]);

  return {
    ...header,
    items,
    status_history: statusHistory,
  };
}

// Khách hàng tạo đơn hàng mới (có thể gồm nhiều sạp trong cùng một chợ) trong transaction an toàn đồng thời
async function createOrder(customerId, payload) {
  await requireActiveCustomer(customerId);

  const normalized = normalizeCreateOrderPayload(payload);

  // Gom tổng số lượng yêu cầu theo từng sản phẩm và sắp xếp ID để khóa đồng nhất tránh deadlock
  const totalQtyByProductId = new Map();
  for (const item of normalized.items) {
    totalQtyByProductId.set(
      item.productId,
      (totalQtyByProductId.get(item.productId) || 0) + item.quantity
    );
  }
  const uniqueProductIdsSorted = [...totalQtyByProductId.keys()].sort();

  const createdOrderId = await orderRepository.withTransaction(async (client) => {
    if (normalized.marketId) {
      const exists = await orderRepository.marketExists(normalized.marketId, client);
      if (!exists) {
        throw createError('Market not found', 404, 'MARKET_NOT_FOUND');
      }
    }

    // Bước 1: đọc vị trí sạp/chợ hiện tại của các sản phẩm để xác định tập khóa
    const locations = await orderRepository.findProductLocationsByIds(uniqueProductIdsSorted, client);
    const locationMap = new Map(locations.map((row) => [row.product_id, row]));

    for (const productId of uniqueProductIdsSorted) {
      if (!locationMap.has(productId)) {
        throw createError('Product not found', 404, 'PRODUCT_NOT_FOUND');
      }
    }

    const distinctMarketIds = [...new Set(locations.map((row) => row.market_id))];
    if (distinctMarketIds.length > 1) {
      throw createError(
        'All items in an order must belong to the same market',
        400,
        'MULTIPLE_MARKETS_NOT_ALLOWED'
      );
    }

    const resolvedMarketId = distinctMarketIds[0];
    if (normalized.marketId && normalized.marketId !== resolvedMarketId) {
      throw createError(
        'All items must belong to the specified market',
        400,
        'MARKET_MISMATCH'
      );
    }

    const uniqueStallIdsSorted = [...new Set(locations.map((row) => row.stall_id))].sort();

    // Bước 2: khóa theo thứ tự cố định chợ -> sạp -> sản phẩm (cùng chiều cha -> con để tránh deadlock)
    const lockedMarkets = await orderRepository.lockMarketsForShare([resolvedMarketId], client);
    const market = lockedMarkets[0];
    if (!market) {
      throw createError('Market not found', 404, 'MARKET_NOT_FOUND');
    }

    const lockedStalls = await orderRepository.lockStallsForShare(uniqueStallIdsSorted, client);
    const stallMap = new Map(lockedStalls.map((row) => [row.id, row]));
    if (lockedStalls.length !== uniqueStallIdsSorted.length) {
      throw createError(
        'Order items changed during processing, please retry',
        409,
        'CONCURRENCY_CONFLICT'
      );
    }

    const lockedProducts = await orderRepository.lockProductsForUpdate(uniqueProductIdsSorted, client);
    const productMap = new Map(lockedProducts.map((row) => [row.id, row]));
    if (lockedProducts.length !== uniqueProductIdsSorted.length) {
      throw createError('Product not found', 404, 'PRODUCT_NOT_FOUND');
    }

    // Bước 3: đối chiếu lại liên kết sản phẩm - sạp - chợ sau khi giữ khóa
    for (const productId of uniqueProductIdsSorted) {
      const initialLoc = locationMap.get(productId);
      const lockedProduct = productMap.get(productId);
      const lockedStall = stallMap.get(lockedProduct.stall_id);
      if (
        !lockedStall ||
        lockedProduct.stall_id !== initialLoc.stall_id ||
        lockedStall.market_id !== resolvedMarketId
      ) {
        throw createError(
          'Order items changed during processing, please retry',
          409,
          'CONCURRENCY_CONFLICT'
        );
      }
    }

    // Bước 4: kiểm tra trạng thái chợ, trạng thái sạp, trạng thái sản phẩm và tồn kho trên dữ liệu đã khóa
    if (market.status !== 'active') {
      throw createError('Market is not active', 409, 'MARKET_INACTIVE');
    }

    for (const stallId of uniqueStallIdsSorted) {
      const stall = stallMap.get(stallId);
      if (stall.status !== 'approved') {
        throw createError(
          `Stall "${stall.name}" is not approved for ordering (current status: ${stall.status})`,
          409,
          'STALL_NOT_APPROVED'
        );
      }
    }

    for (const productId of uniqueProductIdsSorted) {
      const product = productMap.get(productId);
      if (product.status !== 'approved') {
        throw createError(
          `Product "${product.name}" is not approved for sale`,
          409,
          'PRODUCT_NOT_APPROVED'
        );
      }
      const requiredQty = totalQtyByProductId.get(productId);
      if (!product.is_in_stock || product.stock_quantity < requiredQty) {
        throw createError(
          `Insufficient stock for product "${product.name}"`,
          409,
          'INSUFFICIENT_STOCK'
        );
      }
    }

    // Bước 5: trừ tồn kho nguyên tử theo thứ tự ID sản phẩm đã sắp xếp
    for (const productId of uniqueProductIdsSorted) {
      const product = productMap.get(productId);
      const requiredQty = totalQtyByProductId.get(productId);
      const deducted = await orderRepository.deductProductStock(productId, requiredQty, client);
      if (!deducted) {
        throw createError(
          `Insufficient stock for product "${product.name}"`,
          409,
          'INSUFFICIENT_STOCK'
        );
      }
    }

    // Bước 6: tính giá trị tiền hàng từ đơn giá hiện tại trong database (tuyệt đối không lấy từ client)
    let subtotalCents = 0n;
    const preparedItems = normalized.items.map((item) => {
      const product = productMap.get(item.productId);
      const unitPriceCents = parseMoneyToCents(product.price);
      const lineTotalCents = unitPriceCents * BigInt(item.quantity);
      subtotalCents += lineTotalCents;

      return {
        productId: product.id,
        stallId: product.stall_id,
        productName: product.name,
        unit: product.unit,
        unitPrice: formatCentsToDecimal(unitPriceCents),
        quantity: item.quantity,
        note: item.note,
        lineTotal: formatCentsToDecimal(lineTotalCents),
      };
    });

    // Phí giao hàng cố định 15.000 VND/đơn cho đơn mới (không ảnh hưởng đơn cũ đã lưu trong DB)
    const deliveryFeeCents = FIXED_DELIVERY_FEE_CENTS;
    const totalAmountCents = subtotalCents + deliveryFeeCents;

    if (totalAmountCents > MAX_MONEY_CENTS) {
      throw createError('Order total exceeds maximum allowed amount', 400, 'VALIDATION_ERROR');
    }

    // Bước 7: tạo đơn hàng, chi tiết đơn hàng và ghi lịch sử trạng thái ban đầu trong cùng transaction
    const order = await orderRepository.createOrder(
      {
        marketId: resolvedMarketId,
        customerId,
        deliveryAddress: normalized.deliveryAddress,
        deliveryNote: normalized.deliveryNote,
        deliverySlot: normalized.deliverySlot,
        subtotal: formatCentsToDecimal(subtotalCents),
        deliveryFee: formatCentsToDecimal(deliveryFeeCents),
        totalAmount: formatCentsToDecimal(totalAmountCents),
        paymentStatus: 'pending',
        status: 'pending',
      },
      client
    );

    await orderRepository.createOrderItems(
      preparedItems.map((item) => ({
        ...item,
        orderId: order.id,
        marketId: resolvedMarketId,
      })),
      client
    );

    await orderRepository.createOrderStatusHistory(
      {
        orderId: order.id,
        oldStatus: null,
        newStatus: 'pending',
        changedBy: customerId,
        note: 'Đơn hàng được tạo',
      },
      client
    );

    return order.id;
  });

  return getOrderDetailById(createdOrderId);
}

// Khách hàng xem danh sách đơn hàng của chính mình (có lọc và phân trang)
async function getMyOrders(customerId, filters = {}) {
  await requireActiveCustomer(customerId);

  const parsedPage = Math.max(parseInt(filters.page, 10) || 1, 1);
  const parsedLimit = Math.min(Math.max(parseInt(filters.limit, 10) || 20, 1), 100);
  const paymentStatus =
    filters.paymentStatus !== undefined ? filters.paymentStatus : filters.payment_status;

  const { rows, total } = await orderRepository.findMine({
    customerId,
    status: filters.status || undefined,
    paymentStatus: paymentStatus || undefined,
    marketId: filters.marketId || undefined,
    page: parsedPage,
    limit: parsedLimit,
  });

  return {
    data: rows,
    pagination: {
      page: parsedPage,
      limit: parsedLimit,
      total,
      totalPages: Math.ceil(total / parsedLimit),
    },
  };
}

// Khách hàng xem chi tiết một đơn hàng thuộc sở hữu của mình
async function getMyOrderById(customerId, orderId) {
  await requireActiveCustomer(customerId);

  const header = await orderRepository.findOrderHeaderById(orderId);
  if (!header) {
    throw createError('Order not found', 404, 'ORDER_NOT_FOUND');
  }

  if (header.customer_id !== customerId) {
    throw createError('You do not have permission to access this order', 403, 'FORBIDDEN');
  }

  const [items, statusHistory] = await Promise.all([
    orderRepository.findOrderItemsByOrderId(orderId),
    orderRepository.findOrderStatusHistoryByOrderId(orderId),
  ]);

  return {
    ...header,
    items,
    status_history: statusHistory,
  };
}

// Admin phân công shopper cho đơn hàng sau khi xác minh role, trạng thái và cùng chợ với đơn
async function assignShopper(adminId, orderId, shopperId) {
  await requireActiveAdmin(adminId);

  await orderRepository.withTransaction(async (client) => {
    const order = await orderRepository.findOrderForUpdate(orderId, client);
    if (!order) {
      throw createError('Order not found', 404, 'ORDER_NOT_FOUND');
    }

    if (NON_ASSIGNABLE_ORDER_STATUSES.includes(order.status)) {
      throw createError('Order has already ended', 409, 'ORDER_ALREADY_ENDED');
    }

    // Chốt chặn phía server: shopper phải active, đúng role shopper và market_id bằng order.market_id
    const shopper = await shopperRepository.findActiveShopperInMarket(
      shopperId,
      order.market_id,
      client
    );
    if (!shopper) {
      throw createError(
        'Shopper must be active and belong to the order market',
        409,
        'SHOPPER_MARKET_MISMATCH'
      );
    }

    const previousStatus = order.status;
    const updatedOrder = await orderRepository.assignShopperToOrder(
      orderId,
      shopperId,
      adminId,
      client
    );
    if (!updatedOrder) {
      throw createError('Order has already ended', 409, 'ORDER_ALREADY_ENDED');
    }

    // Chỉ chuyển pending -> preparing và ghi lịch sử đúng một lần trong cùng transaction (đã khóa FOR UPDATE)
    if (previousStatus === 'pending' && updatedOrder.status === ASSIGN_SHOPPER_NEXT_STATUS) {
      await orderRepository.createOrderStatusHistory(
        {
          orderId,
          oldStatus: 'pending',
          newStatus: ASSIGN_SHOPPER_NEXT_STATUS,
          changedBy: adminId,
          note: 'Admin phân công người đi chợ',
        },
        client
      );
    }
  });

  return getOrderDetailById(orderId);
}

module.exports = {
  FIXED_DELIVERY_FEE_VND,
  FIXED_DELIVERY_FEE_CENTS,
  ASSIGN_SHOPPER_NEXT_STATUS,
  parseMoneyToCents,
  formatCentsToDecimal,
  createOrder,
  getMyOrders,
  getMyOrderById,
  assignShopper,
};
