// product.service.js
// Service layer for product business logic

const productRepository = require('../repositories/product.repository');

// Lấy danh sách sản phẩm với bộ lọc, tìm kiếm và phân trang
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

// Lấy chi tiết sản phẩm theo ID, trả lỗi 404 nếu không tìm thấy
async function getProductById(id) {
  const product = await productRepository.findById(id);
  if (!product) {
    const err = new Error('Product not found');
    err.status = 404;
    throw err;
  }
  return product;
}

module.exports = { getAllProducts, getProductById };
