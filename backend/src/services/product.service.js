// product.service.js
// Tầng service chứa nghiệp vụ đọc và quản lý sản phẩm cho tiểu thương

const authRepository = require('../repositories/auth.repository');
const productRepository = require('../repositories/product.repository');
const { USER_ROLES } = require('../constants/roles');

// Tạo đối tượng lỗi HTTP kèm mã trạng thái và mã nghiệp vụ
function createError(message, status, code) {
  const error = new Error(message);
  error.status = status;
  error.code = code;
  return error;
}

// Kiểm tra tài khoản tiểu thương tồn tại, đang hoạt động và đúng role trong database
async function requireActiveMerchant(userId) {
  const user = await authRepository.findById(userId);
  if (!user || user.status !== 'active' || user.role !== USER_ROLES.MERCHANT) {
    throw createError('User is not authorized for this action', 403, 'FORBIDDEN');
  }
  return user;
}

// Loại bỏ trường sở hữu nội bộ trước khi trả dữ liệu sản phẩm cho client
function sanitizeMerchantProduct(row) {
  if (!row) {
    return null;
  }
  const { stall_owner_id, ...safeProduct } = row;
  return safeProduct;
}

// Lấy danh sách sản phẩm công khai có phân trang và bộ lọc
async function getAllProducts({ stallId, marketId, areaId, search, page, limit } = {}) {
  const parsedPage = Math.max(parseInt(page, 10) || 1, 1);
  const parsedLimit = Math.min(Math.max(parseInt(limit, 10) || 20, 1), 100);

  const { rows, total } = await productRepository.findAll({
    stallId,
    marketId,
    areaId,
    search,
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

// Lấy chi tiết sản phẩm công khai theo ID
async function getProductById(id) {
  const product = await productRepository.findById(id);
  if (!product) {
    throw createError('Product not found', 404, 'PRODUCT_NOT_FOUND');
  }
  return product;
}

// Tiểu thương thêm sản phẩm mới vào sạp đã được duyệt thuộc quyền sở hữu
async function createProduct(userId, data) {
  await requireActiveMerchant(userId);

  const stallId = data.stallId !== undefined ? data.stallId : data.stall_id;
  const rawStock = data.stockQuantity !== undefined ? data.stockQuantity : data.stock_quantity;

  const stall = await productRepository.findStallWithMarketById(stallId);
  if (!stall) {
    throw createError('Stall not found', 404, 'STALL_NOT_FOUND');
  }

  if (stall.owner_id !== userId) {
    throw createError('You do not own this stall', 403, 'FORBIDDEN');
  }

  if (stall.status !== 'approved') {
    throw createError('Stall must be approved before adding products', 403, 'STALL_NOT_APPROVED');
  }

  if (stall.market_status !== 'active') {
    throw createError('Market is not active', 403, 'MARKET_INACTIVE');
  }

  const created = await productRepository.createProduct({
    stallId,
    name: data.name.trim(),
    description:
      data.description !== undefined && data.description !== null
        ? data.description.trim()
        : null,
    price: Number(data.price),
    unit: data.unit.trim(),
    stockQuantity: rawStock === undefined ? 0 : Number(rawStock),
    status: 'pending',
  });

  const detail = await productRepository.findDetailById(created.id);
  return sanitizeMerchantProduct(detail);
}

// Tiểu thương lấy danh sách sản phẩm thuộc tất cả các sạp mình sở hữu
async function getMyProducts(userId, { stallId, status, search, page, limit } = {}) {
  await requireActiveMerchant(userId);

  const parsedPage = Math.max(parseInt(page, 10) || 1, 1);
  const parsedLimit = Math.min(Math.max(parseInt(limit, 10) || 20, 1), 100);

  const { rows, total } = await productRepository.findMine({
    ownerId: userId,
    stallId,
    status,
    search,
    page: parsedPage,
    limit: parsedLimit,
  });

  return {
    data: rows.map(sanitizeMerchantProduct),
    pagination: {
      page: parsedPage,
      limit: parsedLimit,
      total,
      totalPages: Math.ceil(total / parsedLimit),
    },
  };
}

// Tiểu thương xem chi tiết một sản phẩm thuộc sạp mình sở hữu
async function getMyProductById(userId, productId) {
  await requireActiveMerchant(userId);

  const product = await productRepository.findDetailById(productId);
  if (!product) {
    throw createError('Product not found', 404, 'PRODUCT_NOT_FOUND');
  }

  if (product.stall_owner_id !== userId) {
    throw createError('You do not have permission to access this product', 403, 'FORBIDDEN');
  }

  return sanitizeMerchantProduct(product);
}

// Tiểu thương cập nhật thông tin cơ bản và tồn kho cho sản phẩm mình sở hữu
async function updateProduct(userId, productId, data) {
  await requireActiveMerchant(userId);

  const updates = {};
  if (data.name !== undefined) {
    updates.name = data.name.trim();
  }
  if (data.description !== undefined) {
    updates.description = data.description === null ? null : data.description.trim();
  }
  if (data.unit !== undefined) {
    updates.unit = data.unit.trim();
  }
  const rawStock = data.stockQuantity !== undefined ? data.stockQuantity : data.stock_quantity;
  if (rawStock !== undefined) {
    updates.stock_quantity = Number(rawStock);
  }

  const updatedId = await productRepository.withTransaction(async (client) => {
    const product = await productRepository.findDetailByIdForUpdate(productId, client);
    if (!product) {
      throw createError('Product not found', 404, 'PRODUCT_NOT_FOUND');
    }

    if (product.stall_owner_id !== userId) {
      throw createError('You do not have permission to update this product', 403, 'FORBIDDEN');
    }

    await productRepository.updateProductFields(productId, updates, client);
    return product.id;
  });

  const detail = await productRepository.findDetailById(updatedId);
  return sanitizeMerchantProduct(detail);
}

// Tiểu thương cập nhật giá sản phẩm trong transaction để trigger ghi price_history
async function updateProductPrice(userId, productId, rawPrice) {
  await requireActiveMerchant(userId);

  const newPrice = Number(rawPrice);
  const updatedId = await productRepository.withTransaction(async (client) => {
    const product = await productRepository.findDetailByIdForUpdate(productId, client);
    if (!product) {
      throw createError('Product not found', 404, 'PRODUCT_NOT_FOUND');
    }

    if (product.stall_owner_id !== userId) {
      throw createError('You do not have permission to update this product', 403, 'FORBIDDEN');
    }

    await productRepository.updateProductPrice(productId, newPrice, client);
    return product.id;
  });

  const detail = await productRepository.findDetailById(updatedId);
  return sanitizeMerchantProduct(detail);
}

// Tiểu thương cập nhật trạng thái sản phẩm theo chuyển đổi hợp lệ
async function updateProductStatus(userId, productId, targetStatus) {
  await requireActiveMerchant(userId);

  const updatedId = await productRepository.withTransaction(async (client) => {
    const product = await productRepository.findDetailByIdForUpdate(productId, client);
    if (!product) {
      throw createError('Product not found', 404, 'PRODUCT_NOT_FOUND');
    }

    if (product.stall_owner_id !== userId) {
      throw createError('You do not have permission to update this product', 403, 'FORBIDDEN');
    }

    if ((product.status === 'pending' || product.status === 'rejected') && targetStatus === 'approved') {
      throw createError(
        'Merchants cannot approve pending or rejected products',
        403,
        'FORBIDDEN_STATUS_TRANSITION'
      );
    }

    if (targetStatus === 'rejected') {
      throw createError(
        'Merchants cannot reject products',
        403,
        'FORBIDDEN_STATUS_TRANSITION'
      );
    }

    if (product.status === 'hidden' && (targetStatus === 'approved' || targetStatus === 'pending')) {
      throw createError(
        'Unhiding a product requires confirmed business rule between direct restore and re-approval',
        409,
        'UNCONFIRMED_STATUS_TRANSITION'
      );
    }

    if (product.status !== 'approved' || targetStatus !== 'hidden') {
      throw createError(
        `Invalid status transition from ${product.status} to ${targetStatus}`,
        409,
        'INVALID_STATUS_TRANSITION'
      );
    }

    await productRepository.updateProductStatus(productId, targetStatus, client);
    return product.id;
  });

  const detail = await productRepository.findDetailById(updatedId);
  return sanitizeMerchantProduct(detail);
}

module.exports = {
  getAllProducts,
  getProductById,
  createProduct,
  getMyProducts,
  getMyProductById,
  updateProduct,
  updateProductPrice,
  updateProductStatus,
};
