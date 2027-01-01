// cart.service.js
// Tầng service kiểm tra tính khả dụng của giỏ hàng dựa trên dữ liệu thực tế trong PostgreSQL

const productRepository = require('../repositories/product.repository');

// Xác định trạng thái khả dụng và lý do không thể mua của một sản phẩm trong giỏ hàng
function evaluateCartItem(item, product, totalRequestedQty) {
  if (!product) {
    return {
      product_id: item.productId,
      requested_quantity: item.quantity,
      available: false,
      can_increase_quantity: false,
      max_orderable_quantity: 0,
      reason_code: 'PRODUCT_NOT_FOUND',
      reason: 'Sản phẩm không còn tồn tại.',
      product_name: null,
      unit: null,
      price: null,
      image_url: null,
      product_status: null,
      stock_quantity: 0,
      stall_id: null,
      stall_code: null,
      stall_name: null,
      stall_status: null,
      stall_lock_reason: null,
      market_id: null,
      market_name: null,
      market_status: null,
    };
  }

  const base = {
    product_id: product.id,
    requested_quantity: item.quantity,
    product_name: product.name,
    unit: product.unit,
    price: product.price,
    image_url: product.image_url,
    product_status: product.status,
    stock_quantity: product.stock_quantity,
    stall_id: product.stall_id,
    stall_code: product.stall_code,
    stall_name: product.stall_name,
    stall_status: product.stall_status,
    stall_lock_reason: product.stall_status === 'locked' ? product.stall_rejection_reason : null,
    market_id: product.market_id,
    market_name: product.market_name,
    market_status: product.market_status,
  };

  if (product.market_status !== 'active') {
    return {
      ...base,
      available: false,
      can_increase_quantity: false,
      max_orderable_quantity: 0,
      reason_code: 'MARKET_INACTIVE',
      reason: `Chợ "${product.market_name}" hiện đang tạm ngưng hoạt động.`,
    };
  }

  if (product.stall_status === 'locked') {
    const lockDetail = product.stall_rejection_reason
      ? ` Lý do: ${product.stall_rejection_reason}`
      : '';
    return {
      ...base,
      available: false,
      can_increase_quantity: false,
      max_orderable_quantity: 0,
      reason_code: 'STALL_LOCKED',
      reason: `Sạp "${product.stall_name}" (${product.stall_code}) hiện đang bị khóa.${lockDetail}`,
    };
  }

  if (product.stall_status !== 'approved') {
    return {
      ...base,
      available: false,
      can_increase_quantity: false,
      max_orderable_quantity: 0,
      reason_code: 'STALL_NOT_APPROVED',
      reason: `Sạp "${product.stall_name}" (${product.stall_code}) chưa sẵn sàng kinh doanh.`,
    };
  }

  if (product.status !== 'approved') {
    return {
      ...base,
      available: false,
      can_increase_quantity: false,
      max_orderable_quantity: 0,
      reason_code: 'PRODUCT_NOT_APPROVED',
      reason: `Sản phẩm "${product.name}" hiện không còn được mở bán.`,
    };
  }

  if (!product.is_in_stock || product.stock_quantity <= 0) {
    return {
      ...base,
      available: false,
      can_increase_quantity: false,
      max_orderable_quantity: 0,
      reason_code: 'OUT_OF_STOCK',
      reason: `Sản phẩm "${product.name}" đã hết hàng.`,
    };
  }

  if (totalRequestedQty > product.stock_quantity) {
    return {
      ...base,
      available: false,
      can_increase_quantity: false,
      max_orderable_quantity: product.stock_quantity,
      reason_code: 'INSUFFICIENT_STOCK',
      reason: `Sản phẩm "${product.name}" chỉ còn ${product.stock_quantity} ${product.unit}.`,
    };
  }

  return {
    ...base,
    available: true,
    can_increase_quantity: totalRequestedQty < product.stock_quantity,
    max_orderable_quantity: product.stock_quantity,
    reason_code: null,
    reason: null,
  };
}

// Kiểm tra toàn bộ danh sách sản phẩm trong giỏ hàng client đối chiếu trạng thái sạp/chợ/sản phẩm/tồn kho thực tế
async function validateCart(cartItems) {
  const totalQtyByProductId = new Map();
  for (const item of cartItems) {
    totalQtyByProductId.set(
      item.productId,
      (totalQtyByProductId.get(item.productId) || 0) + item.quantity
    );
  }
  const uniqueIds = [...totalQtyByProductId.keys()];
  const rows = await productRepository.findAvailabilityByIds(uniqueIds);
  const productMap = new Map(rows.map((row) => [row.id, row]));

  const evaluatedItems = cartItems.map((item) =>
    evaluateCartItem(item, productMap.get(item.productId), totalQtyByProductId.get(item.productId))
  );

  const distinctMarkets = [
    ...new Set(
      evaluatedItems
        .filter((item) => item.market_id)
        .map((item) => item.market_id)
    ),
  ];
  const multipleMarkets = distinctMarkets.length > 1;
  const unavailableItems = evaluatedItems.filter((item) => !item.available);

  return {
    can_checkout: unavailableItems.length === 0 && !multipleMarkets,
    multiple_markets: multipleMarkets,
    unavailable_count: unavailableItems.length,
    note: 'API chỉ kiểm tra khả dụng từ database và không tự động xóa sản phẩm khỏi giỏ hàng phía client.',
    items: evaluatedItems,
  };
}

module.exports = {
  validateCart,
};
