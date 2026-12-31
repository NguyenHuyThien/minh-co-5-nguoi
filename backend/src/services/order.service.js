// order.service.js
// Tầng service chứa nghiệp vụ khách hàng đặt hàng và xem đơn hàng của mình

const authRepository = require('../repositories/auth.repository');
const orderRepository = require('../repositories/order.repository');
const shopperRepository = require('../repositories/shopper.repository');
const { USER_ROLES } = require('../constants/roles');
const {
  PAYMENT_METHODS,
  getBankTransferConfig,
  generatePaymentReference,
  buildVietQrPayload,
  buildBankTransferInfo,
} = require('../utils/vietqr');
const {
  NON_ASSIGNABLE_ORDER_STATUSES,
  TERMINAL_ORDER_STATUSES,
  canTransitionOrderStatus,
  ALLOWED_SHOPPER_ORDER_STATUS_TRANSITIONS,
} = require('../constants/order-statuses');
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

// Kiểm tra tài khoản tồn tại, đang hoạt động và có role nằm trong danh sách được phép
async function requireActiveUserWithRoles(userId, allowedRoles) {
  const user = await authRepository.findById(userId);
  if (!user || user.status !== 'active' || !allowedRoles.includes(user.role)) {
    throw createError('User is not authorized for this action', 403, 'FORBIDDEN');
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

  const rawPaymentMethod =
    payload.paymentMethod !== undefined ? payload.paymentMethod : payload.payment_method;
  const paymentMethod =
    typeof rawPaymentMethod === 'string' && rawPaymentMethod.trim() !== ''
      ? rawPaymentMethod.trim().toLowerCase()
      : PAYMENT_METHODS.CASH;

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
    paymentMethod,
    items,
  };
}

// Chuẩn hóa trường thanh toán của bản ghi đơn hàng và đính kèm thông tin chuyển khoản QR khi phù hợp
function enrichOrderHeader(header, { includeBankTransferInfo = true } = {}) {
  const paymentMethod = header.payment_method || PAYMENT_METHODS.CASH;
  const enriched = {
    ...header,
    payment_method: paymentMethod,
    payment_reference: header.payment_reference ?? null,
    payment_confirmed_by: header.payment_confirmed_by ?? null,
    payment_confirmed_at: header.payment_confirmed_at ?? null,
    payment_confirmation_note: header.payment_confirmation_note ?? null,
  };

  if (includeBankTransferInfo && paymentMethod === PAYMENT_METHODS.BANK_TRANSFER) {
    enriched.bank_transfer_info = buildBankTransferInfo({
      totalAmount: header.total_amount,
      paymentReference: header.payment_reference,
      bankConfig: getBankTransferConfig(),
    });
  }

  return enriched;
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
    ...enrichOrderHeader(header, { includeBankTransferInfo: true }),
    items,
    status_history: statusHistory,
  };
}

// Khách hàng tạo đơn hàng mới (có thể gồm nhiều sạp trong cùng một chợ) trong transaction an toàn đồng thời
async function createOrder(customerId, payload) {
  await requireActiveCustomer(customerId);

  const normalized = normalizeCreateOrderPayload(payload);
  let bankConfig = null;
  if (normalized.paymentMethod === PAYMENT_METHODS.BANK_TRANSFER) {
    bankConfig = getBankTransferConfig();
    if (!bankConfig) {
      throw createError(
        'Bank transfer QR payment is currently not configured',
        503,
        'BANK_TRANSFER_NOT_CONFIGURED'
      );
    }
  }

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

    let paymentReference = null;
    if (normalized.paymentMethod === PAYMENT_METHODS.BANK_TRANSFER) {
      if (totalAmountCents <= 0n || totalAmountCents % 100n !== 0n) {
        throw createError(
          'Bank transfer QR requires a positive whole VND order total',
          400,
          'INVALID_QR_AMOUNT'
        );
      }
      paymentReference = generatePaymentReference();
      buildVietQrPayload({
        bankBin: bankConfig.bankBin,
        accountNo: bankConfig.accountNo,
        amountVnd: totalAmountCents / 100n,
        reference: paymentReference,
      });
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
        paymentMethod: normalized.paymentMethod,
        paymentReference,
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
    data: rows.map((row) => enrichOrderHeader(row, { includeBankTransferInfo: false })),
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
    ...enrichOrderHeader(header, { includeBankTransferInfo: true }),
    items,
    status_history: statusHistory,
  };
}

// Shopper xem danh sách đơn hàng được phân công cho mình (có lọc theo chợ, ngày UTC+7, trạng thái, từ khóa)
async function getAssignedOrders(shopperId, filters = {}) {
  await requireActiveUserWithRoles(shopperId, [USER_ROLES.SHOPPER]);

  const parsedPage = Math.max(parseInt(filters.page, 10) || 1, 1);
  const parsedLimit = Math.min(Math.max(parseInt(filters.limit, 10) || 20, 1), 100);
  const marketId = filters.marketId || filters.market_id || undefined;
  const keywordRaw = filters.keyword !== undefined ? filters.keyword : filters.q;
  const keyword =
    typeof keywordRaw === 'string' && keywordRaw.trim() !== '' ? keywordRaw.trim() : undefined;

  const { rows, total } = await orderRepository.findAssignedToShopper({
    shopperId,
    marketId,
    status: filters.status || undefined,
    date: filters.date || undefined,
    keyword,
    page: parsedPage,
    limit: parsedLimit,
  });

  return {
    data: rows.map((row) => enrichOrderHeader(row, { includeBankTransferInfo: false })),
    pagination: {
      page: parsedPage,
      limit: parsedLimit,
      total,
      totalPages: Math.ceil(total / parsedLimit),
    },
  };
}

// Admin, khách hàng sở hữu hoặc shopper được giao xem chi tiết một đơn hàng
async function getOrderById(userId, orderId) {
  const user = await requireActiveUserWithRoles(userId, [
    USER_ROLES.ADMIN,
    USER_ROLES.CUSTOMER,
    USER_ROLES.SHOPPER,
  ]);

  const header = await orderRepository.findOrderHeaderById(orderId);
  if (!header) {
    throw createError('Order not found', 404, 'ORDER_NOT_FOUND');
  }

  const canView =
    user.role === USER_ROLES.ADMIN ||
    (user.role === USER_ROLES.CUSTOMER && header.customer_id === user.id) ||
    (user.role === USER_ROLES.SHOPPER && header.shopper_id === user.id);
  if (!canView) {
    throw createError('You do not have permission to access this order', 403, 'FORBIDDEN');
  }

  const [items, statusHistory] = await Promise.all([
    orderRepository.findOrderItemsByOrderId(orderId),
    orderRepository.findOrderStatusHistoryByOrderId(orderId),
  ]);

  return {
    ...enrichOrderHeader(header, { includeBankTransferInfo: true }),
    items,
    status_history: statusHistory,
  };
}

// Thực hiện hủy đơn hàng, hoàn tồn kho và ghi lịch sử trạng thái trong transaction đang mở
async function cancelOrderInTransaction(user, orderId, reason, client) {
  if (user.role === USER_ROLES.SHOPPER) {
    throw createError('Shopper is not allowed to cancel orders', 403, 'FORBIDDEN');
  }

  const order = await orderRepository.findOrderForUpdate(orderId, client);
  if (!order) {
    throw createError('Order not found', 404, 'ORDER_NOT_FOUND');
  }

  if (user.role === USER_ROLES.CUSTOMER && order.customer_id !== user.id) {
    throw createError('You do not have permission to cancel this order', 403, 'FORBIDDEN');
  }

  if (
    user.role === USER_ROLES.CUSTOMER &&
    (order.payment_method || PAYMENT_METHODS.CASH) === PAYMENT_METHODS.BANK_TRANSFER &&
    order.payment_status === 'paid'
  ) {
    throw createError(
      'Paid bank transfer orders cannot be cancelled directly by customer. Please contact market management for manual cancellation and refund.',
      409,
      'PAID_BANK_TRANSFER_CUSTOMER_CANCEL_FORBIDDEN'
    );
  }

  if (TERMINAL_ORDER_STATUSES.includes(order.status) || !canTransitionOrderStatus(order.status, 'cancelled')) {
    throw createError('Order can no longer be cancelled', 409, 'ORDER_CANNOT_BE_CANCELLED');
  }

  // Khóa sản phẩm theo thứ tự ID tăng dần để hoàn tồn kho an toàn, tránh deadlock với createOrder
  const restockItems = await orderRepository.findOrderItemsForRestock(orderId, client);
  if (restockItems.length > 0) {
    const productIdsSorted = restockItems.map((item) => item.product_id).sort();
    await orderRepository.lockProductsForUpdate(productIdsSorted, client);
    for (const item of restockItems) {
      await orderRepository.restockProduct(item.product_id, item.quantity, client);
    }
  }

  const cancelled = await orderRepository.cancelOrderRow(orderId, reason, client);
  if (!cancelled) {
    throw createError('Order can no longer be cancelled', 409, 'ORDER_CANNOT_BE_CANCELLED');
  }

  await orderRepository.createOrderStatusHistory(
    {
      orderId,
      oldStatus: order.status,
      newStatus: 'cancelled',
      changedBy: user.id,
      note: reason,
    },
    client
  );
}

// Admin hoặc khách hàng sở hữu hủy đơn hàng kèm lý do và hoàn tồn kho
async function cancelOrder(userId, orderId, reason) {
  const user = await requireActiveUserWithRoles(userId, [USER_ROLES.ADMIN, USER_ROLES.CUSTOMER]);

  await orderRepository.withTransaction(async (client) => {
    await cancelOrderInTransaction(user, orderId, reason, client);
  });

  return getOrderDetailById(orderId);
}

// Cập nhật trạng thái đơn hàng theo quy trình chuẩn 9 trạng thái (giữ riêng delivered và completed)
async function updateOrderStatus(userId, orderId, payload = {}) {
  const user = await requireActiveUserWithRoles(userId, [
    USER_ROLES.ADMIN,
    USER_ROLES.CUSTOMER,
    USER_ROLES.SHOPPER,
  ]);

  const targetStatus = payload.status;
  if (targetStatus === 'cancelled') {
    await orderRepository.withTransaction(async (client) => {
      await cancelOrderInTransaction(user, orderId, payload.reason, client);
    });
    return getOrderDetailById(orderId);
  }

  if (user.role === USER_ROLES.CUSTOMER) {
    throw createError('Customer is not allowed to update order status', 403, 'FORBIDDEN');
  }

  await orderRepository.withTransaction(async (client) => {
    const order = await orderRepository.findOrderForUpdate(orderId, client);
    if (!order) {
      throw createError('Order not found', 404, 'ORDER_NOT_FOUND');
    }

    if (user.role === USER_ROLES.SHOPPER && order.shopper_id !== user.id) {
      throw createError('You do not have permission to update this order', 403, 'FORBIDDEN');
    }

    if (
      user.role === USER_ROLES.SHOPPER &&
      !(ALLOWED_SHOPPER_ORDER_STATUS_TRANSITIONS[order.status] || []).includes(targetStatus)
    ) {
      throw createError(
        'Shopper can only move the assigned order through shopping, delivering, and delivered',
        409,
        'INVALID_STATUS_TRANSITION'
      );
    }

    if (TERMINAL_ORDER_STATUSES.includes(order.status)) {
      throw createError('Order has already ended', 409, 'ORDER_ALREADY_ENDED');
    }

    if (
      (order.payment_method || PAYMENT_METHODS.CASH) === PAYMENT_METHODS.BANK_TRANSFER &&
      order.payment_status !== 'paid'
    ) {
      throw createError(
        'Bank transfer order must be confirmed as paid by admin before advancing order status',
        409,
        'PAYMENT_REQUIRED'
      );
    }

    if (!canTransitionOrderStatus(order.status, targetStatus)) {
      throw createError(
        `Invalid status transition from ${order.status} to ${targetStatus}`,
        409,
        'INVALID_STATUS_TRANSITION'
      );
    }

    if (targetStatus === 'shopping' && !order.shopper_id) {
      throw createError('Shopper must be assigned before shopping', 409, 'SHOPPER_REQUIRED');
    }

    const updated = await orderRepository.updateOrderStatusRow(
      orderId,
      targetStatus,
      order.status,
      client
    );
    if (!updated) {
      throw createError('Order status changed during processing, please retry', 409, 'CONCURRENCY_CONFLICT');
    }

    await orderRepository.createOrderStatusHistory(
      {
        orderId,
        oldStatus: order.status,
        newStatus: targetStatus,
        changedBy: user.id,
        note: payload.note || null,
      },
      client
    );
  });

  return getOrderDetailById(orderId);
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

    // Chốt chặn bắt buộc trong cùng transaction khóa dòng: đơn chuyển khoản QR phải được BQL xác nhận paid trước khi phân công
    if (
      (order.payment_method || PAYMENT_METHODS.CASH) === PAYMENT_METHODS.BANK_TRANSFER &&
      order.payment_status !== 'paid'
    ) {
      throw createError(
        'Bank transfer order must be confirmed as paid by admin before assigning a shopper',
        409,
        'PAYMENT_REQUIRED_BEFORE_ASSIGN'
      );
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

// BQL đang hoạt động xác nhận đã nhận tiền chuyển khoản QR thủ công (đa chợ, transaction khóa dòng, chống xác nhận lặp)
async function confirmOrderPayment(adminId, orderId, payload = {}) {
  await requireActiveAdmin(adminId);

  const rawNote = payload && payload.note !== undefined ? payload.note : null;
  const note =
    typeof rawNote === 'string' && rawNote.trim() !== '' ? rawNote.trim() : null;

  await orderRepository.withTransaction(async (client) => {
    const order = await orderRepository.findOrderForUpdate(orderId, client);
    if (!order) {
      throw createError('Order not found', 404, 'ORDER_NOT_FOUND');
    }

    const paymentMethod = order.payment_method || PAYMENT_METHODS.CASH;
    if (paymentMethod !== PAYMENT_METHODS.BANK_TRANSFER) {
      throw createError(
        'Only bank transfer QR orders require manual payment confirmation',
        409,
        'PAYMENT_METHOD_NOT_BANK_TRANSFER'
      );
    }

    if (order.status === 'cancelled') {
      throw createError('Cannot confirm payment for a cancelled order', 409, 'ORDER_CANCELLED');
    }

    if (order.payment_status === 'paid') {
      throw createError('Order payment has already been confirmed', 409, 'PAYMENT_ALREADY_CONFIRMED');
    }

    if (!['pending', 'unpaid'].includes(order.payment_status)) {
      throw createError(
        'Order payment cannot be confirmed in its current state',
        409,
        'INVALID_PAYMENT_STATUS'
      );
    }

    const updated = await orderRepository.confirmOrderPaymentRow(orderId, adminId, note, client);
    if (!updated) {
      throw createError('Order payment has already been confirmed', 409, 'PAYMENT_ALREADY_CONFIRMED');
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
  getAssignedOrders,
  getOrderById,
  assignShopper,
  updateOrderStatus,
  cancelOrder,
  confirmOrderPayment,
};
