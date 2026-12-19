// product.service.js
// Service layer for product business logic

const productRepository = require('../repositories/product.repository');

// Lấy danh sách sản phẩm với bộ lọc, tìm kiếm và phân trang
async function getAllProducts({ stallId, marketId, areaId, search, status, isAdmin, page, limit } = {}) {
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

// Lấy chi tiết sản phẩm theo ID, trả lỗi 404 nếu không tìm thấy
async function getProductById(id, isAdmin = false) {
  const product = await productRepository.findById(id, isAdmin);
  if (!product) {
    const err = new Error('Product not found');
    err.status = 404;
    throw err;
  }
  return product;
}

async function updateStatus(id, body = {}) {
  const { status } = body || {};
  const allowed = ["pending","approved","hidden","rejected"];
  if (!allowed.includes(status)) {
    const err = new Error('Invalid status'); err.status = 400; throw err;
  }
  const reason = body.rejection_reason ?? body.rejectionReason ?? body.reason ?? null;
  if (reason !== null && typeof reason !== 'string') {
    const err = new Error('Invalid reason'); err.status = 400; throw err;
  }
  if (status === 'rejected' && !reason?.trim()) {
    const err = new Error('Reason is required'); err.status = 400; throw err;
  }
  const result = await productRepository.updateStatus(id, status, ['locked','rejected','hidden'].includes(status) ? reason : null);
  if (!result) { const err = new Error('Product not found'); err.status = 404; throw err; }
  return result;
}

module.exports = { getAllProducts, getProductById, updateStatus };

