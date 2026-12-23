// product.controller.js
// Tầng controller cho sản phẩm – Nhận request, gọi service và trả response

const productService = require('../services/product.service');
const { USER_ROLES } = require('../constants/roles');

// Xử lý request lấy danh sách sản phẩm công khai (Admin có token được lọc mọi trạng thái)
async function getProducts(req, res, next) {
  try {
    const { stallId, marketId = req.query.market_id, areaId, search, status, page, limit } = req.query;
    const result = await productService.getAllProducts({
      stallId,
      marketId,
      areaId,
      search,
      status,
      isAdmin: req.user?.role === USER_ROLES.ADMIN,
      page,
      limit,
    });
    res.json(result);
  } catch (err) {
    next(err);
  }
}

// Xử lý request lấy chi tiết sản phẩm công khai theo ID
async function getProductById(req, res, next) {
  try {
    const product = await productService.getProductById(req.params.id, req.user?.role === 'admin');
    res.json({ data: product });
  } catch (err) {
    next(err);
  }
}

// Xử lý request tiểu thương thêm sản phẩm mới vào sạp của mình
async function createProduct(req, res, next) {
  try {
    const product = await productService.createProduct(req.user.id, req.body);
    res.status(201).json({ data: product });
  } catch (err) {
    next(err);
  }
}

// Xử lý request tiểu thương lấy danh sách sản phẩm thuộc các sạp mình sở hữu
async function getMyProducts(req, res, next) {
  try {
    const { stallId, status, search, page, limit } = req.query;
    const result = await productService.getMyProducts(req.user.id, {
      stallId,
      status,
      search,
      page,
      limit,
    });
    res.json(result);
  } catch (err) {
    next(err);
  }
}

// Xử lý request tiểu thương xem chi tiết sản phẩm thuộc sạp mình sở hữu
async function getMyProductById(req, res, next) {
  try {
    const product = await productService.getMyProductById(req.user.id, req.params.id);
    res.json({ data: product });
  } catch (err) {
    next(err);
  }
}

// Xử lý request tiểu thương cập nhật thông tin cơ bản và tồn kho sản phẩm
async function updateProduct(req, res, next) {
  try {
    const product = await productService.updateProduct(req.user.id, req.params.id, req.body);
    res.json({ data: product });
  } catch (err) {
    next(err);
  }
}

// Xử lý request tiểu thương cập nhật giá sản phẩm
async function updateProductPrice(req, res, next) {
  try {
    const product = await productService.updateProductPrice(
      req.user.id,
      req.params.id,
      req.body.price
    );
    res.json({ data: product });
  } catch (err) {
    next(err);
  }
}

// Xử lý request cập nhật trạng thái sản phẩm (tiểu thương ẩn sản phẩm hoặc Admin kiểm duyệt)
async function updateProductStatus(req, res, next) {
  try {
    if (req.user?.role === USER_ROLES.ADMIN) {
      const product = await productService.updateProductStatusByAdmin(
        req.user,
        req.params.id,
        req.body
      );
      return res.json({ data: product });
    }

    const product = await productService.updateProductStatus(
      req.user.id,
      req.params.id,
      req.body.status
    );
    return res.json({ data: product });
  } catch (err) {
    return next(err);
  }
}

// Admin lấy danh sách sản phẩm (mọi trạng thái)
async function getAdminProducts(req, res, next) {
  try {
    const { status, stallId, marketId, areaId, search, page, limit } = req.query;
    const result = await productService.getAdminProducts(req.user, {
      status,
      stallId,
      marketId,
      areaId,
      search,
      page,
      limit,
    });
    res.json(result);
  } catch (err) {
    next(err);
  }
}

// Admin xem chi tiết sản phẩm
async function getAdminProductById(req, res, next) {
  try {
    const product = await productService.getAdminProductById(req.user, req.params.id);
    res.json({ data: product });
  } catch (err) {
    next(err);
  }
}

// Admin duyệt sản phẩm
async function approveProduct(req, res, next) {
  try {
    const product = await productService.approveProduct(req.user, req.params.id);
    res.json({ message: 'Product approved successfully', data: product });
  } catch (err) {
    next(err);
  }
}

// Admin từ chối sản phẩm
async function rejectProduct(req, res, next) {
  try {
    const product = await productService.rejectProduct(req.user, req.params.id);
    res.json({ message: 'Product rejected successfully', data: product });
  } catch (err) {
    next(err);
  }
}

module.exports = {
  getAdminProducts,
  getAdminProductById,
  approveProduct,
  rejectProduct,
  getProducts,
  getProductById,
  createProduct,
  getMyProducts,
  getMyProductById,
  updateProduct,
  updateProductPrice,
  updateProductStatus,
};
