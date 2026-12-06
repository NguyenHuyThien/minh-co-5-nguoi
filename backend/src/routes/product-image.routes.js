// product-image.routes.js
// Router xử lý endpoint tải ảnh sản phẩm lên Supabase Storage

const express = require('express');
const authMiddleware = require('../middleware/auth.middleware');
const roleMiddleware = require('../middleware/role.middleware');
const { USER_ROLES } = require('../constants/roles');
const { uploadProductImage } = require('../controllers/product-image.controller');

const router = express.Router();
const imageBody = express.raw({
  type: ['image/jpeg', 'image/png', 'image/webp'],
  limit: '5mb',
});

// PUT /api/products/:id/image - Admin hoặc tiểu thương sở hữu sản phẩm tải ảnh sản phẩm
router.put(
  '/:id/image',
  authMiddleware,
  roleMiddleware([USER_ROLES.MERCHANT, USER_ROLES.ADMIN]),
  imageBody,
  uploadProductImage
);

module.exports = router;
