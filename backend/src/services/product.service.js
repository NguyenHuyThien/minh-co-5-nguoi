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

// Kiểm tra người thao tác là Admin (actor lấy từ JWT, đã được middleware đối chiếu database)
function assertAdmin(actor) {
  if (!actor || actor.role !== USER_ROLES.ADMIN) {
    throw createError('Forbidden: insufficient role', 403, 'FORBIDDEN');
  }
}

// Loại bỏ trường sở hữu nội bộ trước khi trả dữ liệu sản phẩm cho client
function sanitizeMerchantProduct(row) {
  if (!row) {
    return null;
  }
  const { stall_owner_id, ...safeProduct } = row;
  return safeProduct;
}

// Lấy danh sách sản phẩm công khai (Admin được lọc theo mọi trạng thái) có phân trang và bộ lọc
async function getAllProducts({ stallId, marketId, areaId, search, status, isAdmin = false, page, limit } = {}) {
  const parsedPage = Math.max(parseInt(page, 10) || 1, 1);
  const parsedLimit = Math.min(Math.max(parseInt(limit, 10) || 20, 1), 100);

  const { rows, total } = await productRepository.findAll({
    stallId,
    marketId,
    areaId,
    search,
    status,
    isAdmin,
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

// Lấy chi tiết sản phẩm theo ID (Admin được xem mọi trạng thái)
async function getProductById(id, isAdmin = false) {
  const product = await productRepository.findById(id, isAdmin);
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

// Admin cập nhật trạng thái kiểm duyệt sản phẩm qua PATCH /api/products/:id/status
async function updateProductStatusByAdmin(actor, productId, body = {}) {
  assertAdmin(actor);

  const { status } = body || {};
  const allowed = ['pending', 'approved', 'hidden', 'rejected'];
  if (!allowed.includes(status)) {
    throw createError('Invalid status', 400, 'VALIDATION_ERROR');
  }

  const reason = body.rejection_reason ?? body.rejectionReason ?? body.reason ?? null;
  if (reason !== null && typeof reason !== 'string') {
    throw createError('Invalid reason', 400, 'VALIDATION_ERROR');
  }
  if (status === 'rejected' && !reason?.trim()) {
    throw createError('Reason is required', 400, 'VALIDATION_ERROR');
  }
  const rejectionReason = ['rejected', 'hidden'].includes(status) ? reason : null;

  const updatedId = await productRepository.withTransaction(async (client) => {
    let product;
    if (status === 'approved') {
      const locked = await productRepository.lockProductHierarchyForUpdate(productId, client);
      if (!locked) {
        throw createError('Product not found', 404, 'PRODUCT_NOT_FOUND');
      }
      if (!locked.consistent) {
        throw createError('Product was moved by another request, please retry', 409, 'STATUS_CONFLICT');
      }
      product = locked.product;
      if (product.stall_status !== 'approved') {
        throw createError(
          `Cannot approve a product of a stall that is ${product.stall_status}`,
          409,
          'STALL_NOT_APPROVED'
        );
      }
      if (product.market_status !== 'active') {
        throw createError('Cannot approve a product of an inactive market', 409, 'MARKET_INACTIVE');
      }
    } else {
      product = await productRepository.findDetailByIdForUpdate(productId, client);
      if (!product) {
        throw createError('Product not found', 404, 'PRODUCT_NOT_FOUND');
      }
    }

    await productRepository.updateProductStatus(productId, status, client, rejectionReason);
    return product.id;
  });

  return productRepository.findDetailById(updatedId);
}

// Admin lấy danh sách sản phẩm (mọi trạng thái) có phân trang và bộ lọc
async function getAdminProducts(actor, { status, stallId, marketId, areaId, search, page, limit } = {}) {
  assertAdmin(actor);

  const parsedPage = Math.max(parseInt(page, 10) || 1, 1);
  const parsedLimit = Math.min(Math.max(parseInt(limit, 10) || 20, 1), 100);

  const { rows, total } = await productRepository.findAllForAdmin({
    status: status || undefined,
    stallId: stallId || undefined,
    marketId: marketId || undefined,
    areaId: areaId || undefined,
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

// Admin xem chi tiết một sản phẩm ở mọi trạng thái
async function getAdminProductById(actor, productId) {
  assertAdmin(actor);

  const product = await productRepository.findDetailById(productId);
  if (!product) {
    throw createError('Product not found', 404, 'PRODUCT_NOT_FOUND');
  }
  return product;
}

// Admin duyệt hoặc từ chối sản phẩm đang chờ duyệt (pending -> approved | rejected)
async function reviewProduct(actor, productId, targetStatus) {
  assertAdmin(actor);

  const updatedId = await productRepository.withTransaction(async (client) => {
    let product;

    if (targetStatus === 'approved') {
      // Duyệt: khóa chợ -> sạp -> sản phẩm rồi mới kiểm tra, để trạng thái sạp/chợ không đổi
      // (ví dụ Admin khác khóa sạp) trong lúc đang duyệt. Mọi lỗi dưới đây làm rollback transaction.
      const locked = await productRepository.lockProductHierarchyForUpdate(productId, client);
      if (!locked) {
        throw createError('Product not found', 404, 'PRODUCT_NOT_FOUND');
      }
      if (!locked.consistent) {
        throw createError('Product was moved by another request, please retry', 409, 'STATUS_CONFLICT');
      }
      product = locked.product;
    } else {
      // Từ chối không phụ thuộc trạng thái sạp/chợ nên chỉ khóa dòng sản phẩm
      product = await productRepository.findDetailByIdForUpdate(productId, client);
      if (!product) {
        throw createError('Product not found', 404, 'PRODUCT_NOT_FOUND');
      }
    }

    if (product.status !== 'pending') {
      throw createError(
        `Only pending products can be reviewed (current status: ${product.status})`,
        409,
        'INVALID_STATUS_TRANSITION'
      );
    }

    // Chỉ duyệt khi sạp đã duyệt và chợ đang hoạt động (kiểm tra sau khi đã giữ khóa)
    if (targetStatus === 'approved') {
      if (product.stall_status !== 'approved') {
        throw createError(
          `Cannot approve a product of a stall that is ${product.stall_status}`,
          409,
          'STALL_NOT_APPROVED'
        );
      }
      if (product.market_status !== 'active') {
        throw createError('Cannot approve a product of an inactive market', 409, 'MARKET_INACTIVE');
      }
    }

    await productRepository.updateProductStatus(productId, targetStatus, client);
    return product.id;
  });

  return productRepository.findDetailById(updatedId);
}

// Admin duyệt sản phẩm: pending -> approved
async function approveProduct(actor, productId) {
  return reviewProduct(actor, productId, 'approved');
}

// Admin từ chối sản phẩm: pending -> rejected
async function rejectProduct(actor, productId) {
  return reviewProduct(actor, productId, 'rejected');
}

module.exports = {
  getAdminProducts,
  getAdminProductById,
  approveProduct,
  rejectProduct,
  getAllProducts,
  getProductById,
  createProduct,
  getMyProducts,
  getMyProductById,
  updateProduct,
  updateProductPrice,
  updateProductStatus,
  updateProductStatusByAdmin,
};
