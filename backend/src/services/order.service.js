// order.service.js
// Tầng service chứa nghiệp vụ khách hàng đặt hàng và xem đơn hàng của mình

const crypto = require('node:crypto');
const authRepository = require('../repositories/auth.repository');
const orderRepository = require('../repositories/order.repository');
const stallRepository = require('../repositories/stall.repository');
const shopperRepository = require('../repositories/shopper.repository');
const notificationRepository = require('../repositories/notification.repository');
const { USER_ROLES } = require('../constants/roles');
const { MANUAL_REVIEW_ORDER_STATUSES } = require('../constants/stall-statuses');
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
const {
  parsePositiveQuantity,
  parsePositiveWholeVndToCents,
} = require('../validators/order.validator');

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

// Tính tổng hợp trạng thái và số tiền các khoản hoàn tiền thủ công gắn với đơn hàng
function buildRefundSummary(refunds = []) {
  let pendingCount = 0;
  let completedCount = 0;
  let pendingCents = 0n;
  let completedCents = 0n;

  for (const row of refunds) {
    if (!row || row.status === 'cancelled') continue;
    const cents = parseMoneyToCents(row.amount);
    if (row.status === 'completed') {
      completedCount += 1;
      completedCents += cents;
    } else if (row.status === 'pending_manual') {
      pendingCount += 1;
      pendingCents += cents;
    }
  }

  return {
    pending_count: pendingCount,
    completed_count: completedCount,
    pending_amount: formatCentsToDecimal(pendingCents),
    completed_amount: formatCentsToDecimal(completedCents),
  };
}

// Đọc danh sách hoàn tiền của đơn hàng (tương thích ngược với mock repository cũ)
async function safeFindOrderRefunds(orderId, db) {
  if (typeof orderRepository.findOrderRefundsByOrderId !== 'function') {
    return [];
  }
  return orderRepository.findOrderRefundsByOrderId(orderId, db);
}

// Lưu danh sách thông báo nội bộ vào bảng notifications trong transaction (tương thích ngược mock)
async function safeCreateNotifications(notifications, db) {
  if (
    !Array.isArray(notifications) ||
    notifications.length === 0 ||
    typeof notificationRepository.createNotifications !== 'function'
  ) {
    return [];
  }
  return notificationRepository.createNotifications(notifications, db);
}

// Lấy danh sách ID admin đang hoạt động để gửi thông báo nghiệp vụ (tương thích ngược mock)
async function safeFindActiveAdminIds(db) {
  if (typeof notificationRepository.findActiveAdminIds !== 'function') {
    return [];
  }
  return notificationRepository.findActiveAdminIds(db);
}

// Tính số tiền thực tế đã thu cho đơn QR đã thanh toán (ưu tiên paid_amount -> original_total_amount -> total_amount)
function resolvePaidAmountCents(order) {
  const raw =
    order.paid_amount !== undefined && order.paid_amount !== null
      ? order.paid_amount
      : order.original_total_amount !== undefined && order.original_total_amount !== null
        ? order.original_total_amount
        : order.total_amount;
  return parseMoneyToCents(raw);
}

// Tính tổng số tiền hoàn đang chờ hoặc đã hoàn (không tính bản ghi cancelled)
function sumNonCancelledRefundCents(refunds = []) {
  let total = 0n;
  for (const row of refunds) {
    if (row && row.status !== 'cancelled') {
      total += parseMoneyToCents(row.amount);
    }
  }
  return total;
}

// Hoàn tồn kho đúng một lần cho một dòng chi tiết đơn hàng dựa trên stock_deducted, stock_restored_at và stock_movements
async function restoreOrderItemStockOnce(item, movementType, reason, actorId, client) {
  const lockedItem = typeof orderRepository.lockOrderItemForStockRestore === 'function'
    ? await orderRepository.lockOrderItemForStockRestore(item.id, client)
    : item;
  if (!lockedItem || lockedItem.stock_deducted === false || lockedItem.stock_restored_at) {
    return false;
  }

  const inserted = await orderRepository.recordRestoreMovementOnce(
    {
      orderId: lockedItem.order_id,
      orderItemId: lockedItem.id,
      productId: lockedItem.product_id,
      quantity: lockedItem.quantity,
      movementType,
      reason,
      performedBy: actorId,
    },
    client
  );
  const existingMovement = !inserted && typeof orderRepository.findRestoreMovement === 'function'
    ? await orderRepository.findRestoreMovement(lockedItem.id, client)
    : null;
  if (!inserted && !existingMovement) {
    return false;
  }

  // The movement and stock update share the caller's transaction. For a legacy
  // movement with no restored marker, apply the missing stock update here.
  const restocked = await orderRepository.restockProduct(lockedItem.product_id, lockedItem.quantity, client);
  if (!restocked) {
    throw new Error(`Failed to restock product for order item ${lockedItem.id}`);
  }
  const marked = await orderRepository.markOrderItemRestored(lockedItem.id, lockedItem.quantity, client);
  if (!marked) {
    throw new Error(`Failed to mark order item ${lockedItem.id} as restored`);
  }
  return true;
}

// Kiểm tra lỗi có phải vi phạm ràng buộc duy nhất uq_orders_payment_reference hay không
function isPaymentReferenceCollisionError(err) {
  if (!err || err.code !== '23505') {
    return false;
  }
  const detail = `${err.constraint || ''} ${err.message || ''}`;
  return detail.includes('uq_orders_payment_reference') || detail.includes('payment_reference');
}

// Tạo bản ghi đơn hàng kèm cơ chế sinh lại payment_reference tối đa 3 lần khi trùng mã đối soát
async function createOrderWithReferenceRetry(orderData, client) {
  const maxAttempts = orderData.paymentMethod === PAYMENT_METHODS.BANK_TRANSFER ? 3 : 1;
  const canUseSavepoint = Boolean(client && typeof client.query === 'function' && maxAttempts > 1);

  for (let attempt = 1; attempt <= maxAttempts; attempt += 1) {
    const savepointName = `sp_create_order_${attempt}`;
    if (canUseSavepoint) {
      await client.query(`SAVEPOINT ${savepointName}`);
    }
    try {
      const order = await orderRepository.createOrder(orderData, client);
      if (canUseSavepoint) {
        await client.query(`RELEASE SAVEPOINT ${savepointName}`);
      }
      return order;
    } catch (err) {
      if (canUseSavepoint) {
        await client.query(`ROLLBACK TO SAVEPOINT ${savepointName}`).catch(() => {});
      }
      if (attempt < maxAttempts && isPaymentReferenceCollisionError(err)) {
        orderData.paymentReference = generatePaymentReference();
        continue;
      }
      throw err;
    }
  }

  throw createError('Unable to generate unique payment reference', 503, 'PAYMENT_REFERENCE_CONFLICT');
}

// Chuẩn hóa trường thanh toán/hoàn tiền và đính kèm bank_transfer_info (chỉ tạo qr_payload khi đơn còn chờ thanh toán)
function enrichOrderHeader(header, { includeBankTransferInfo = true, refunds = null } = {}) {
  const paymentMethod = header.payment_method || PAYMENT_METHODS.CASH;
  const enriched = {
    ...header,
    payment_method: paymentMethod,
    payment_reference: header.payment_reference ?? null,
    payment_confirmed_by: header.payment_confirmed_by ?? null,
    payment_confirmed_at: header.payment_confirmed_at ?? null,
    payment_confirmation_note: header.payment_confirmation_note ?? null,
    original_subtotal: header.original_subtotal ?? null,
    original_total_amount: header.original_total_amount ?? null,
    paid_amount: header.paid_amount ?? null,
    manual_review_required: Boolean(header.manual_review_required),
    manual_review_reason: header.manual_review_reason ?? null,
    manual_review_at: header.manual_review_at ?? null,
  };

  if (Array.isArray(refunds)) {
    enriched.refund_summary = buildRefundSummary(refunds);
  }

  if (includeBankTransferInfo && paymentMethod === PAYMENT_METHODS.BANK_TRANSFER) {
    const canShowActiveQr =
      ['pending', 'unpaid'].includes(header.payment_status) && header.status !== 'cancelled';
    enriched.bank_transfer_info = buildBankTransferInfo({
      totalAmount: header.total_amount,
      paymentReference: header.payment_reference,
      bankConfig: getBankTransferConfig(),
      includeQrPayload: canShowActiveQr,
    });
  }

  return enriched;
}

// Lấy thông tin chi tiết đơn hàng kèm danh sách mặt hàng, lịch sử trạng thái và lịch sử hoàn tiền
async function getOrderDetailById(orderId) {
  const header = await orderRepository.findOrderHeaderById(orderId);
  if (!header) {
    return null;
  }

  const [items, statusHistory, refunds] = await Promise.all([
    orderRepository.findOrderItemsByOrderId(orderId),
    orderRepository.findOrderStatusHistoryByOrderId(orderId),
    safeFindOrderRefunds(orderId),
  ]);

  return {
    ...enrichOrderHeader(header, { includeBankTransferInfo: true, refunds }),
    items,
    status_history: statusHistory,
    refunds,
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
    const order = await createOrderWithReferenceRetry(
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

    const createdItems = await orderRepository.createOrderItems(
      preparedItems.map((item) => ({
        ...item,
        orderId: order.id,
        marketId: resolvedMarketId,
      })),
      client
    );

    // Ghi nhận lịch sử trừ tồn kho cho từng dòng hàng vừa đặt
    for (const createdItem of createdItems) {
      await orderRepository.createStockDeductionMovement(
        {
          orderId: order.id,
          orderItemId: createdItem.id,
          productId: createdItem.product_id,
          quantity: createdItem.quantity,
          performedBy: customerId,
          reason: 'Trừ tồn kho khi tạo đơn hàng',
        },
        client
      );
    }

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

  const [items, statusHistory, refunds] = await Promise.all([
    orderRepository.findOrderItemsByOrderId(orderId),
    orderRepository.findOrderStatusHistoryByOrderId(orderId),
    safeFindOrderRefunds(orderId),
  ]);

  return {
    ...enrichOrderHeader(header, { includeBankTransferInfo: true, refunds }),
    items,
    status_history: statusHistory,
    refunds,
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

  const [items, statusHistory, refunds] = await Promise.all([
    orderRepository.findOrderItemsByOrderId(orderId),
    orderRepository.findOrderStatusHistoryByOrderId(orderId),
    safeFindOrderRefunds(orderId),
  ]);

  return {
    ...enrichOrderHeader(header, { includeBankTransferInfo: true, refunds }),
    items,
    status_history: statusHistory,
    refunds,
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

  // Chỉ tự động hoàn tồn kho cho đơn chưa bắt đầu đi chợ/giao hàng (tránh cộng lại hàng đã mua rời sạp)
  if (!MANUAL_REVIEW_ORDER_STATUSES.includes(order.status)) {
    const restockItems = await orderRepository.findOrderItemsForRestock(orderId, client);
    if (restockItems.length > 0) {
      const productIdsSorted = [...new Set(restockItems.map((item) => item.product_id))].sort();
      await orderRepository.lockProductsForUpdate(productIdsSorted, client);
      for (const item of restockItems) {
        await restoreOrderItemStockOnce(item, 'restore_order_cancelled', reason, user.id, client);
      }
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

  // Nếu BQL hủy thủ công đơn QR đã thanh toán -> ghi nhận khoản chờ hoàn phần số tiền đã thu chưa hoàn
  if (
    (order.payment_method || PAYMENT_METHODS.CASH) === PAYMENT_METHODS.BANK_TRANSFER &&
    order.payment_status === 'paid' &&
    typeof orderRepository.createOrderRefund === 'function'
  ) {
    if (typeof orderRepository.freezeOrderOriginalAmounts === 'function') {
      await orderRepository.freezeOrderOriginalAmounts(
        orderId,
        order.subtotal,
        order.total_amount,
        client
      );
    }
    const existingRefunds = await safeFindOrderRefunds(orderId, client);
    const paidAmountCents = resolvePaidAmountCents(order);
    const existingRefundCents = sumNonCancelledRefundCents(existingRefunds);
    const remainingRefundCents = paidAmountCents - existingRefundCents;
    if (remainingRefundCents > 0n) {
      const createdRefund = await orderRepository.createOrderRefund(
        {
          orderId,
          marketId: order.market_id,
          refundType: existingRefundCents === 0n ? 'full' : 'partial',
          triggerSource: 'admin_manual_cancel',
          triggerStallId: null,
          amount: formatCentsToDecimal(remainingRefundCents),
          idempotencyKey: `admin_cancel:${orderId}`,
          reason: `Hoàn tiền thủ công do BQL hủy đơn QR đã thanh toán: ${reason}`,
          createdBy: user.id,
        },
        client
      );
      if (createdRefund) {
        await safeCreateNotifications(
          [
            {
              userId: order.customer_id,
              type: 'order_refund_created',
              title: 'Đã ghi nhận yêu cầu hoàn tiền',
              message: `Đơn hàng đã bị hủy. BQL đã ghi nhận khoản chờ hoàn thủ công ${createdRefund.amount} VND.`,
              entityType: 'order',
              entityId: orderId,
              metadata: { refund_id: createdRefund.id, amount: createdRefund.amount, trigger_source: 'admin_manual_cancel' },
            },
          ],
          client
        );
      }
    }
  }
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
  const clearManualReview = Boolean(payload.clearManualReview || payload.clear_manual_review);
  const decisionNote =
    typeof payload.note === 'string' && payload.note.trim() !== '' ? payload.note.trim() : null;

  if (clearManualReview && user.role !== USER_ROLES.ADMIN) {
    throw createError('Only admin can resolve and clear manual review flag', 403, 'FORBIDDEN');
  }

  if (targetStatus === 'cancelled') {
    await orderRepository.withTransaction(async (client) => {
      await cancelOrderInTransaction(user, orderId, payload.reason, client);
      if (clearManualReview && user.role === USER_ROLES.ADMIN) {
        const orderAfterCancel = await orderRepository.findOrderForUpdate(orderId, client);
        if (orderAfterCancel && orderAfterCancel.manual_review_required) {
          await orderRepository.clearOrderManualReviewRequired(orderId, client);
          await orderRepository.createOrderStatusHistory(
            {
              orderId,
              oldStatus: 'cancelled',
              newStatus: 'cancelled',
              changedBy: user.id,
              note: `BQL đã rà soát thủ công và gỡ cờ rà soát khi hủy đơn: ${decisionNote || payload.reason}`,
            },
            client
          );
        }
      }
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

    // Chặn shopper (và admin chưa xác nhận gỡ cờ) tiếp tục chuyển trạng thái khi đơn đang cần rà soát thủ công
    const isManualReviewActive = Boolean(order.manual_review_required);
    const adminResolvedManualReview =
      user.role === USER_ROLES.ADMIN && isManualReviewActive && clearManualReview;
    if (isManualReviewActive && !adminResolvedManualReview) {
      throw createError(
        'Order requires manual review by admin before status can be updated',
        409,
        'MANUAL_REVIEW_REQUIRED'
      );
    }

    if (adminResolvedManualReview && !decisionNote) {
      throw createError(
        'note is required when admin resolves and clears manual review flag',
        400,
        'VALIDATION_ERROR'
      );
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

    // Không cho shopper hay admin tiếp tục đi chợ/giao hàng/đã giao khi hết món hợp lệ
    // hoặc còn bất kỳ dòng active nào thuộc sạp đang khóa (kể cả khi truyền clearManualReview)
    if (
      targetStatus === 'shopping' ||
      targetStatus === 'delivering' ||
      targetStatus === 'delivered'
    ) {
      const activeCount = await orderRepository.countActiveItemsInOrder(orderId, client);
      if (activeCount <= 0) {
        throw createError(
          'Order has no deliverable active items remaining',
          409,
          'NO_DELIVERABLE_ITEMS'
        );
      }
      const lockedActiveItems = await orderRepository.findLockedActiveItemsInOrder(orderId, client);
      if (lockedActiveItems.length > 0) {
        throw createError(
          'Order still contains active items from a locked stall',
          409,
          'STALL_LOCKED_ITEM_IN_ORDER'
        );
      }
    }

    const updated = await orderRepository.updateOrderStatusRow(
      orderId,
      targetStatus,
      order.status,
      client,
      { allowManualReview: adminResolvedManualReview }
    );
    if (!updated) {
      throw createError('Order status changed during processing, please retry', 409, 'CONCURRENCY_CONFLICT');
    }

    if (adminResolvedManualReview) {
      await orderRepository.clearOrderManualReviewRequired(orderId, client);
    }

    const historyNote = adminResolvedManualReview
      ? `BQL đã rà soát thủ công và gỡ cờ rà soát: ${decisionNote}`
      : decisionNote;
    await orderRepository.createOrderStatusHistory(
      {
        orderId,
        oldStatus: order.status,
        newStatus: targetStatus,
        changedBy: user.id,
        note: historyNote,
      },
      client
    );

    if (adminResolvedManualReview) {
      const notifications = [
        {
          userId: order.customer_id,
          type: 'order_manual_review_resolved',
          title: 'Đơn hàng đã được BQL rà soát',
          message: `Ban quản lý đã xử lý xong rà soát thủ công cho đơn hàng: ${decisionNote}`,
          entityType: 'order',
          entityId: orderId,
          metadata: { resolved_by: user.id, target_status: targetStatus },
        },
      ];
      if (order.shopper_id) {
        notifications.push({
          userId: order.shopper_id,
          type: 'order_manual_review_resolved',
          title: 'Có thể tiếp tục xử lý đơn hàng',
          message: `Ban quản lý đã rà soát thủ công đơn hàng: ${decisionNote}`,
          entityType: 'order',
          entityId: orderId,
          metadata: { resolved_by: user.id, target_status: targetStatus },
        });
      }
      await safeCreateNotifications(notifications, client);
    }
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

// BQL xác nhận đã nhận tiền chuyển khoản QR thủ công (transaction khóa dòng, chống lặp, xử lý chuyển dư)
async function confirmOrderPayment(adminId, orderId, payload = {}) {
  await requireActiveAdmin(adminId);

  const rawNote = payload && payload.note !== undefined ? payload.note : null;
  const note =
    typeof rawNote === 'string' && rawNote.trim() !== '' ? rawNote.trim() : null;

  let receivedAmountCents =
    payload && typeof payload.receivedAmountCents === 'bigint'
      ? payload.receivedAmountCents
      : null;
  if (receivedAmountCents === null && payload) {
    const rawReceived =
      payload.receivedAmount !== undefined ? payload.receivedAmount : payload.received_amount;
    if (rawReceived !== undefined && rawReceived !== null && rawReceived !== '') {
      receivedAmountCents = parsePositiveWholeVndToCents(rawReceived);
      if (receivedAmountCents === null) {
        throw createError('receivedAmount must be a positive whole VND amount', 400, 'VALIDATION_ERROR');
      }
    }
  }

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

    const currentTotalCents = parseMoneyToCents(order.total_amount);
    const hasReducedOriginalTotal =
      order.original_total_amount !== undefined &&
      order.original_total_amount !== null &&
      parseMoneyToCents(order.original_total_amount) > currentTotalCents;
    if (hasReducedOriginalTotal && receivedAmountCents === null) {
      throw createError(
        'receivedAmount is required when confirming a QR order whose total was reduced after a stall lock',
        400,
        'RECEIVED_AMOUNT_REQUIRED_AFTER_ADJUSTMENT'
      );
    }

    const effectivePaidCents = receivedAmountCents !== null ? receivedAmountCents : currentTotalCents;
    if (effectivePaidCents < currentTotalCents) {
      throw createError(
        'Received transfer amount is lower than current order total',
        400,
        'INSUFFICIENT_RECEIVED_AMOUNT'
      );
    }

    const paidAmountDecimal = formatCentsToDecimal(effectivePaidCents);
    const updated = await orderRepository.confirmOrderPaymentRow(
      orderId,
      adminId,
      note,
      client,
      paidAmountDecimal
    );
    if (!updated) {
      throw createError('Order payment has already been confirmed', 409, 'PAYMENT_ALREADY_CONFIRMED');
    }

    const notifications = [
      {
        userId: order.customer_id,
        type: 'order_payment_confirmed',
        title: 'Đã xác nhận thanh toán chuyển khoản',
        message: `Ban quản lý đã xác nhận nhận ${paidAmountDecimal} VND cho đơn hàng của bạn.`,
        entityType: 'order',
        entityId: orderId,
        metadata: { paid_amount: paidAmountDecimal, payment_reference: order.payment_reference || null },
      },
    ];

    // Nếu khách đã chuyển theo mã QR cũ trước khi đơn giảm tổng do khóa sạp -> ghi nhận đúng phần dư chờ hoàn
    const overpaidCents = effectivePaidCents - currentTotalCents;
    if (overpaidCents > 0n && typeof orderRepository.createOrderRefund === 'function') {
      const overpaidDecimal = formatCentsToDecimal(overpaidCents);
      const createdRefund = await orderRepository.createOrderRefund(
        {
          orderId,
          marketId: order.market_id,
          refundType: 'partial',
          triggerSource: 'qr_overpayment_after_adjustment',
          triggerStallId: null,
          amount: overpaidDecimal,
          idempotencyKey: `qr_overpay:${orderId}`,
          reason:
            note ||
            `Khách đã chuyển thực nhận ${paidAmountDecimal} VND vượt tổng đơn sau điều chỉnh ${formatCentsToDecimal(currentTotalCents)} VND; cần hoàn phần chuyển dư.`,
          createdBy: adminId,
        },
        client
      );
      await orderRepository.createOrderStatusHistory(
        {
          orderId,
          oldStatus: order.status,
          newStatus: order.status,
          changedBy: adminId,
          note: `BQL xác nhận đã nhận ${paidAmountDecimal} VND (chuyển dư ${overpaidDecimal} VND so với tổng đơn hiện hành) và ghi nhận chờ hoàn phần dư.`,
        },
        client
      );
      if (createdRefund) {
        notifications.push({
          userId: order.customer_id,
          type: 'order_refund_created',
          title: 'Đã ghi nhận khoản chuyển dư chờ hoàn tiền',
          message: `Bạn đã chuyển dư ${overpaidDecimal} VND sau khi đơn được điều chỉnh. BQL đã tạo khoản chờ hoàn tiền thủ công.`,
          entityType: 'order',
          entityId: orderId,
          metadata: { refund_id: createdRefund.id, amount: overpaidDecimal, trigger_source: 'qr_overpayment_after_adjustment' },
        });
      }
    }

    await safeCreateNotifications(notifications, client);
  });

  return getOrderDetailById(orderId);
}

// BQL tạo khoản chờ hoàn tiền thủ công cho đơn QR đã hủy chưa xác nhận (có chuyển thực tế) hoặc đơn QR đã paid
async function createOrderRefund(adminId, orderId, payload = {}) {
  await requireActiveAdmin(adminId);

  const amountCents =
    typeof payload.amountCents === 'bigint'
      ? payload.amountCents
      : parsePositiveWholeVndToCents(payload.amount);
  if (amountCents === null || amountCents <= 0n) {
    throw createError('amount must be a positive whole VND amount', 400, 'VALIDATION_ERROR');
  }
  const reason = typeof payload.reason === 'string' ? payload.reason.trim() : '';
  if (!reason) {
    throw createError('reason is required', 400, 'VALIDATION_ERROR');
  }

  let createdRefund = null;

  await orderRepository.withTransaction(async (client) => {
    const order = await orderRepository.findOrderForUpdate(orderId, client);
    if (!order) {
      throw createError('Order not found', 404, 'ORDER_NOT_FOUND');
    }

    if ((order.payment_method || PAYMENT_METHODS.CASH) !== PAYMENT_METHODS.BANK_TRANSFER) {
      throw createError(
        'Manual QR refunds apply only to bank transfer QR orders',
        409,
        'PAYMENT_METHOD_NOT_BANK_TRANSFER'
      );
    }

    const existingRefunds = await safeFindOrderRefunds(orderId, client);
    const amountDecimal = formatCentsToDecimal(amountCents);
    const notifications = [];

    if (order.status === 'cancelled' && ['pending', 'unpaid'].includes(order.payment_status)) {
      const recorded = await orderRepository.recordCancelledUnconfirmedQrReceipt(
        orderId,
        adminId,
        amountDecimal,
        `BQL đối soát thực nhận ${amountDecimal} VND cho đơn QR đã hủy`,
        client
      );
      if (!recorded) {
        throw createError('Order payment state changed, please reload', 409, 'CONCURRENCY_CONFLICT');
      }

      const idempotencyKey =
        payload.idempotencyKey || `unconfirmed_cancel_refund:${orderId}`;
      createdRefund = await orderRepository.createOrderRefund(
        {
          orderId,
          marketId: order.market_id,
          refundType: 'full',
          triggerSource: 'cancelled_qr_unconfirmed_transfer',
          triggerStallId: null,
          amount: amountDecimal,
          idempotencyKey,
          reason,
          createdBy: adminId,
        },
        client
      );
      if (!createdRefund) {
        throw createError(
          'A manual refund record with this key already exists for the order',
          409,
          'REFUND_ALREADY_EXISTS'
        );
      }

      await orderRepository.createOrderStatusHistory(
        {
          orderId,
          oldStatus: order.status,
          newStatus: order.status,
          changedBy: adminId,
          note: `BQL đối soát đơn QR đã hủy có khách chuyển thực nhận ${amountDecimal} VND; ghi chờ hoàn thủ công: ${reason}`,
        },
        client
      );

      notifications.push({
        userId: order.customer_id,
        type: 'order_refund_created',
        title: 'Đã ghi nhận yêu cầu hoàn tiền',
        message: `BQL đã đối soát khoản chuyển ${amountDecimal} VND của đơn đã hủy và tạo yêu cầu hoàn tiền thủ công.`,
        entityType: 'order',
        entityId: orderId,
        metadata: { refund_id: createdRefund.id, amount: amountDecimal, refund_type: 'full', trigger_source: 'cancelled_qr_unconfirmed_transfer' },
      });
      await safeCreateNotifications(notifications, client);
      return;
    }

    if (order.payment_status !== 'paid') {
      throw createError(
        'Manual refund can only be recorded for paid QR orders or cancelled QR orders with verified receipt',
        409,
        'ORDER_NOT_ELIGIBLE_FOR_REFUND'
      );
    }

    const paidAmountCents = resolvePaidAmountCents(order);
    const existingRefundCents = sumNonCancelledRefundCents(existingRefunds);
    if (existingRefundCents + amountCents > paidAmountCents) {
      throw createError(
        'Total refund amount cannot exceed verified paid amount',
        409,
        'REFUND_EXCEEDS_PAID_AMOUNT'
      );
    }

    const inferredType =
      order.status === 'cancelled' && existingRefundCents + amountCents === paidAmountCents
        ? 'full'
        : payload.refundType || 'partial';
    const idempotencyKey =
      payload.idempotencyKey || `manual_adj:${orderId}:${crypto.randomUUID()}`;

    createdRefund = await orderRepository.createOrderRefund(
      {
        orderId,
        marketId: order.market_id,
        refundType: inferredType,
        triggerSource: 'admin_manual_adjustment',
        triggerStallId: null,
        amount: amountDecimal,
        idempotencyKey,
        reason,
        createdBy: adminId,
      },
      client
    );
    if (!createdRefund) {
      throw createError(
        'A manual refund record with this key already exists for the order',
        409,
        'REFUND_ALREADY_EXISTS'
      );
    }

    if (payload.clearManualReview && order.manual_review_required) {
      await orderRepository.clearOrderManualReviewRequired(orderId, client);
    }

    await orderRepository.createOrderStatusHistory(
      {
        orderId,
        oldStatus: order.status,
        newStatus: order.status,
        changedBy: adminId,
        note: `BQL tạo khoản chờ hoàn tiền thủ công ${amountDecimal} VND (${inferredType}): ${reason}`,
      },
      client
    );

    notifications.push({
      userId: order.customer_id,
      type: 'order_refund_created',
      title: 'Đã ghi nhận yêu cầu hoàn tiền',
      message: `BQL đã tạo khoản chờ hoàn tiền thủ công ${amountDecimal} VND (${inferredType}). Lý do: ${reason}`,
      entityType: 'order',
      entityId: orderId,
      metadata: { refund_id: createdRefund.id, amount: amountDecimal, refund_type: inferredType, trigger_source: 'admin_manual_adjustment' },
    });
    await safeCreateNotifications(notifications, client);
  });

  const detail = await getOrderDetailById(orderId);
  return { order: detail, refund: createdRefund };
}

// BQL xác nhận đã chuyển hoàn thủ công bên ngoài hệ thống (chống xác nhận lặp nguyên tử)
async function completeOrderRefund(adminId, orderId, refundId, payload = {}) {
  await requireActiveAdmin(adminId);

  const externalReference =
    typeof payload.externalReference === 'string' && payload.externalReference.trim() !== ''
      ? payload.externalReference.trim()
      : null;
  const completionNote =
    typeof payload.note === 'string' && payload.note.trim() !== '' ? payload.note.trim() : null;

  let completedRefund = null;

  await orderRepository.withTransaction(async (client) => {
    const order = await orderRepository.findOrderForUpdate(orderId, client);
    if (!order) {
      throw createError('Order not found', 404, 'ORDER_NOT_FOUND');
    }

    const refund = await orderRepository.findOrderRefundForUpdate(orderId, refundId, client);
    if (!refund) {
      throw createError('Refund record not found', 404, 'REFUND_NOT_FOUND');
    }

    if (refund.status === 'completed') {
      throw createError('Refund has already been completed', 409, 'REFUND_ALREADY_COMPLETED');
    }
    if (refund.status !== 'pending_manual') {
      throw createError('Refund cannot be completed in its current state', 409, 'INVALID_REFUND_STATUS');
    }

    completedRefund = await orderRepository.completeOrderRefundRow(
      orderId,
      refundId,
      adminId,
      { externalReference, completionNote },
      client
    );
    if (!completedRefund) {
      throw createError('Refund has already been completed', 409, 'REFUND_ALREADY_COMPLETED');
    }

    // Chỉ chuyển orders.payment_status = 'refunded' khi đơn đã hủy toàn phần và hoàn đủ số tiền đã thu
    const allRefunds = await safeFindOrderRefunds(orderId, client);
    const summary = buildRefundSummary(allRefunds);
    const paidAmountCents = resolvePaidAmountCents(order);
    const completedCents = parseMoneyToCents(summary.completed_amount);

    if (
      order.status === 'cancelled' &&
      order.payment_status === 'paid' &&
      summary.pending_count === 0 &&
      completedCents >= paidAmountCents
    ) {
      await orderRepository.markOrderPaymentRefunded(orderId, client);
    }

    const refSuffix = externalReference ? ` · Mã giao dịch: ${externalReference}` : '';
    const noteSuffix = completionNote ? ` · Ghi chú: ${completionNote}` : '';
    await orderRepository.createOrderStatusHistory(
      {
        orderId,
        oldStatus: order.status,
        newStatus: order.status,
        changedBy: adminId,
        note: `BQL xác nhận đã hoàn tiền thủ công ${completedRefund.amount} VND${refSuffix}${noteSuffix}`,
      },
      client
    );

    const activeAdminIds = await safeFindActiveAdminIds(client);
    const notifications = [
      {
        userId: order.customer_id,
        type: 'order_refund_completed',
        title: 'Hoàn tiền thành công',
        message: `BQL xác nhận đã hoàn tiền ${completedRefund.amount} VND${refSuffix}.`,
        entityType: 'order',
        entityId: orderId,
        metadata: { refund_id: completedRefund.id, amount: completedRefund.amount, external_reference: externalReference },
      },
    ];
    for (const targetAdminId of activeAdminIds) {
      if (targetAdminId !== adminId) {
        notifications.push({
          userId: targetAdminId,
          type: 'order_refund_completed',
          title: 'Khoản hoàn tiền đã được xử lý',
          message: `Admin đã xác nhận hoàn ${completedRefund.amount} VND cho đơn ${orderId}${refSuffix}.`,
          entityType: 'order',
          entityId: orderId,
          metadata: { refund_id: completedRefund.id, amount: completedRefund.amount, completed_by: adminId },
        });
      }
    }
    await safeCreateNotifications(notifications, client);
  });

  const detail = await getOrderDetailById(orderId);
  return { order: detail, refund: completedRefund };
}

// Admin loại riêng một dòng sản phẩm thuộc sạp bị khóa khỏi đơn hỗn hợp đang shopping hoặc delivering
async function removeLockedOrderItem(adminId, orderId, itemId, payload = {}) {
  await requireActiveAdmin(adminId);

  const reason = typeof payload.reason === 'string' ? payload.reason.trim() : '';
  if (!reason) {
    throw createError('reason is required', 400, 'VALIDATION_ERROR');
  }

  let removedItem = null;
  let stockRestored = false;
  let createdRefund = null;
  let manualReviewCleared = false;

  await orderRepository.withTransaction(async (client) => {
    // 1. Khóa dòng đơn hàng và kiểm tra chỉ xử lý đơn shopping hoặc delivering
    const order = await orderRepository.findOrderForUpdate(orderId, client);
    if (!order) {
      throw createError('Order not found', 404, 'ORDER_NOT_FOUND');
    }

    if (!MANUAL_REVIEW_ORDER_STATUSES.includes(order.status)) {
      throw createError(
        'Locked-item removal is only allowed for shopping or delivering orders',
        409,
        'INVALID_ORDER_STATUS'
      );
    }

    // 2. Khóa toàn bộ dòng order_items của đơn theo thứ tự nhất quán và xác minh dòng thuộc đơn
    const orderItems = await stallRepository.lockOrderItemsByOrderIds([order.id], client);
    const targetItem = orderItems.find((item) => item.id === itemId);
    if (!targetItem) {
      throw createError('Order item not found in this order', 404, 'ORDER_ITEM_NOT_FOUND');
    }

    if (targetItem.item_status === 'removed_stall_locked' || targetItem.item_status !== 'active') {
      throw createError('Order item has already been removed', 409, 'ORDER_ITEM_ALREADY_REMOVED');
    }

    // 3. Kiểm tra sạp của dòng sản phẩm hiện phải đang ở trạng thái locked (không khóa ngược tránh deadlock với lockStall)
    const stall = await stallRepository.findById(targetItem.stall_id, client);
    if (!stall) {
      throw createError('Stall not found', 404, 'STALL_NOT_FOUND');
    }
    if (stall.status !== 'locked') {
      throw createError(
        'Cannot remove an item belonging to a stall that is not locked',
        409,
        'STALL_NOT_LOCKED'
      );
    }

    // 4. Không cho loại dòng active cuối cùng để tiếp tục giao (phải hủy toàn bộ đơn)
    const otherActiveItems = orderItems.filter(
      (item) => item.id !== targetItem.id && item.item_status === 'active'
    );
    if (otherActiveItems.length === 0) {
      throw createError(
        'Cannot remove the last remaining active item. Use PATCH /api/orders/:id/cancel to cancel the entire order.',
        409,
        'LAST_ACTIVE_ITEM_USE_CANCEL'
      );
    }

    // 5. Đánh dấu riêng dòng sản phẩm thành removed_stall_locked (giữ nguyên snapshot lịch sử)
    removedItem = await stallRepository.markOrderItemRemovedStallLocked(
      targetItem.id,
      reason,
      adminId,
      client
    );
    if (!removedItem) {
      throw createError('Order item has already been removed', 409, 'ORDER_ITEM_ALREADY_REMOVED');
    }

    // 6. Backend tự quyết định hoàn tồn kho dựa trên stock_deducted, stock_restored_at và stock_movements (chống hoàn trùng)
    if (targetItem.stock_deducted && !targetItem.stock_restored_at) {
      await orderRepository.lockProductsForUpdate([targetItem.product_id], client);
      stockRestored = await restoreOrderItemStockOnce(
        targetItem,
        'restore_item_removed_stall_locked',
        reason,
        adminId,
        client
      );
    }

    // 7. Đóng băng tổng gốc và tính lại subtotal/total_amount từ các dòng còn active (giữ nguyên delivery_fee)
    const updatedTotals = await stallRepository.recalculateOrderTotalsFromActiveItems(order.id, client);
    const stallLabel = stall.stall_code ? `${stall.name} (${stall.stall_code})` : stall.name || stall.id;

    // 8. Nếu đơn QR đã thanh toán -> tạo refund phần sản phẩm bị loại bằng idempotency key cố định
    const isPaidQr =
      (order.payment_method || PAYMENT_METHODS.CASH) === PAYMENT_METHODS.BANK_TRANSFER &&
      order.payment_status === 'paid';
    if (isPaidQr) {
      const existingRefunds = await safeFindOrderRefunds(order.id, client);
      const paidAmountCents = resolvePaidAmountCents(order);
      const existingRefundCents = sumNonCancelledRefundCents(existingRefunds);
      const maxAllowedCents = paidAmountCents - existingRefundCents;
      const itemSubtotalCents = parseMoneyToCents(targetItem.line_total);
      const partialRefundCents =
        itemSubtotalCents <= maxAllowedCents ? itemSubtotalCents : maxAllowedCents;

      if (partialRefundCents > 0n) {
        const refundAmount = formatCentsToDecimal(partialRefundCents);
        const idempotencyKey = `admin_remove_locked:${order.id}:${targetItem.id}`;
        createdRefund = await orderRepository.createOrderRefund(
          {
            orderId: order.id,
            marketId: order.market_id,
            refundType: 'partial',
            triggerSource: 'stall_locked_partial',
            triggerStallId: targetItem.stall_id,
            amount: refundAmount,
            idempotencyKey,
            reason: `Hoàn tiền món "${targetItem.product_name}" bị loại do sạp ${stallLabel} bị khóa: ${reason}`,
            createdBy: adminId,
          },
          client
        );
      }
    }

    // 9. Chỉ gỡ cờ manual_review_required khi không còn dòng active nào thuộc sạp đang khóa
    const remainingLockedActiveItems = await orderRepository.findLockedActiveItemsInOrder(
      order.id,
      client
    );
    if (remainingLockedActiveItems.length === 0 && Boolean(order.manual_review_required)) {
      await orderRepository.clearOrderManualReviewRequired(order.id, client);
      manualReviewCleared = true;
    }

    // 10. Ghi lịch sử xử lý và gửi thông báo nội bộ cho khách hàng, shopper và Admin khác
    const restockText = stockRestored ? 'đã hoàn tồn kho' : 'không hoàn tồn kho (đã hoàn hoặc chưa trừ tồn)';
    const refundText = createdRefund ? ` · tạo chờ hoàn ${createdRefund.amount} VND` : '';
    const clearText = manualReviewCleared ? ' · đã tự gỡ cờ rà soát thủ công' : ' · vẫn còn món sạp khóa nên giữ cờ rà soát';
    const newTotalText = updatedTotals ? updatedTotals.total_amount : order.total_amount;
    const historyNote = `BQL loại món "${targetItem.product_name}" thuộc sạp bị khóa ${stallLabel}: ${reason} (${restockText}; tổng mới ${newTotalText} VND${refundText}${clearText}).`;

    await orderRepository.createOrderStatusHistory(
      {
        orderId: order.id,
        oldStatus: order.status,
        newStatus: order.status,
        changedBy: adminId,
        note: historyNote,
      },
      client
    );

    const notifications = [
      {
        userId: order.customer_id,
        type: 'order_item_removed_stall_locked',
        title: 'Một phần sản phẩm trong đơn đã được loại bỏ',
        message: historyNote,
        entityType: 'order',
        entityId: order.id,
        metadata: {
          order_item_id: targetItem.id,
          stall_id: targetItem.stall_id,
          stall_code: stall.stall_code || null,
          stock_restored: stockRestored,
          refund_id: createdRefund ? createdRefund.id : null,
          refund_amount: createdRefund ? createdRefund.amount : null,
        },
      },
    ];

    if (order.shopper_id) {
      notifications.push({
        userId: order.shopper_id,
        type: 'order_item_removed_stall_locked',
        title: 'Cập nhật danh sách hàng cần giao',
        message: manualReviewCleared
          ? `Không lấy/giao "${targetItem.product_name}" (sạp ${stallLabel}). Các món còn lại có thể tiếp tục giao.`
          : `Không lấy/giao "${targetItem.product_name}" (sạp ${stallLabel}). Đơn vẫn còn món thuộc sạp khóa cần BQL xử lý thêm.`,
        entityType: 'order',
        entityId: order.id,
        metadata: {
          order_item_id: targetItem.id,
          stall_id: targetItem.stall_id,
          stall_code: stall.stall_code || null,
          manual_review_cleared: manualReviewCleared,
        },
      });
    }

    const activeAdminIds = await safeFindActiveAdminIds(client);
    for (const targetAdminId of activeAdminIds) {
      if (targetAdminId !== adminId) {
        notifications.push({
          userId: targetAdminId,
          type: createdRefund ? 'order_refund_created' : 'order_item_removed_stall_locked',
          title: createdRefund
            ? 'Cần hoàn tiền một phần đơn QR sau rà soát'
            : 'Admin đã loại món sạp khóa khỏi đơn đang xử lý',
          message: historyNote,
          entityType: 'order',
          entityId: order.id,
          metadata: {
            order_item_id: targetItem.id,
            stall_id: targetItem.stall_id,
            removed_by: adminId,
            refund_id: createdRefund ? createdRefund.id : null,
            manual_review_cleared: manualReviewCleared,
          },
        });
      }
    }

    await safeCreateNotifications(notifications, client);
  });

  const detail = await getOrderDetailById(orderId);
  return {
    order: detail,
    removed_item: removedItem,
    stock_restored: stockRestored,
    refund: createdRefund,
    manual_review_cleared: manualReviewCleared,
  };
}

module.exports = {
  FIXED_DELIVERY_FEE_VND,
  FIXED_DELIVERY_FEE_CENTS,
  ASSIGN_SHOPPER_NEXT_STATUS,
  parseMoneyToCents,
  formatCentsToDecimal,
  buildRefundSummary,
  resolvePaidAmountCents,
  sumNonCancelledRefundCents,
  createOrder,
  getMyOrders,
  getMyOrderById,
  getAssignedOrders,
  getOrderById,
  assignShopper,
  updateOrderStatus,
  cancelOrder,
  confirmOrderPayment,
  createOrderRefund,
  completeOrderRefund,
  removeLockedOrderItem,
  restoreOrderItemStockOnce,
};
