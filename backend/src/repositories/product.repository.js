// product.repository.js
// Tầng repository cho bảng products – Truy vấn PostgreSQL qua pg pool

const { pool } = require('../config/database');

const PRODUCT_DETAIL_SELECT = `
  SELECT p.*,
         s.name AS stall_name,
         s.stall_code,
         s.owner_id AS stall_owner_id,
         s.status AS stall_status,
         s.market_id,
         s.area_id,
         m.name AS market_name,
         m.status AS market_status,
         ma.name AS area_name
  FROM products p
  JOIN stalls s ON s.id = p.stall_id
  JOIN markets m ON m.id = s.market_id
  LEFT JOIN market_areas ma ON ma.id = s.area_id AND ma.market_id = s.market_id
`;

// Điều kiện hiển thị công khai: sản phẩm approved, sạp approved, chợ active (dùng chung cho danh sách, đếm và chi tiết)
const PUBLIC_VISIBILITY_CONDITIONS = [
  "p.status = 'approved'",
  "s.status = 'approved'",
  "m.status = 'active'",
];

const ALLOWED_UPDATE_COLUMNS = ['name', 'description', 'unit', 'stock_quantity'];

// Chạy các thao tác cơ sở dữ liệu trong một transaction và tự rollback nếu lỗi
async function withTransaction(callback) {
  const client = await pool.connect();

  try {
    await client.query('BEGIN');
    const result = await callback(client);
    await client.query('COMMIT');
    return result;
  } catch (error) {
    try {
      await client.query('ROLLBACK');
    } catch (rollbackError) {
      error.rollbackError = rollbackError.message;
    }
    throw error;
  } finally {
    client.release();
  }
}

// Truy vấn danh sách sản phẩm công khai (Admin có thể lọc mọi trạng thái) theo bộ lọc
async function findAll({ stallId, marketId, areaId, search, status, isAdmin = false, page = 1, limit = 20 } = {}) {
  // Khách công khai chỉ thấy sản phẩm đã duyệt thuộc sạp đã duyệt và chợ đang hoạt động
  const conditions = [];
  const params = [];
  if (!isAdmin) {
    conditions.push(...PUBLIC_VISIBILITY_CONDITIONS);
  } else if (status && status !== 'all') {
    params.push(status);
    conditions.push(`p.status = $${params.length}`);
  }

  if (stallId) {
    params.push(stallId);
    conditions.push(`p.stall_id = $${params.length}`);
  }

  if (marketId) {
    params.push(marketId);
    conditions.push(`s.market_id = $${params.length}`);
  }

  if (areaId) {
    params.push(areaId);
    conditions.push(`s.area_id = $${params.length}`);
  }

  if (search && String(search).trim() !== '') {
    params.push(`%${search.trim()}%`);
    conditions.push(`p.name ILIKE $${params.length}`);
  }

  const whereClause = conditions.length > 0
    ? 'WHERE ' + conditions.join(' AND ')
    : '';

  // Đếm tổng số bản ghi thỏa điều kiện
  const countQuery = `
    SELECT COUNT(*) AS total
    FROM products p
    JOIN stalls s ON s.id = p.stall_id
    JOIN markets m ON m.id = s.market_id
    ${whereClause}
  `;
  const countResult = await pool.query(countQuery, params);
  const total = parseInt(countResult.rows[0].total, 10);

  // Lấy các bản ghi theo trang
  const offset = (page - 1) * limit;
  params.push(limit);
  const limitPlaceholder = `$${params.length}`;
  params.push(offset);
  const offsetPlaceholder = `$${params.length}`;

  const dataQuery = `
    SELECT p.*, s.name AS stall_name, s.stall_code, s.market_id, s.area_id,
           s.owner_id, u.full_name AS owner_name
    FROM products p
    JOIN stalls s ON s.id = p.stall_id
    JOIN markets m ON m.id = s.market_id
    LEFT JOIN users u ON u.id = s.owner_id
    ${whereClause}
    ORDER BY p.created_at DESC, p.id
    LIMIT ${limitPlaceholder} OFFSET ${offsetPlaceholder}
  `;

  const dataResult = await pool.query(dataQuery, params);

  return {
    rows: dataResult.rows,
    total,
  };
}

// Tìm sản phẩm theo ID; khách chỉ thấy sản phẩm đủ điều kiện công khai, Admin thấy mọi trạng thái
async function findById(id, isAdmin = false) {
  const query = `
    SELECT p.*, s.name AS stall_name, s.stall_code, s.market_id, s.area_id,
           s.owner_id, u.full_name AS owner_name
    FROM products p
    JOIN stalls s ON s.id = p.stall_id
    JOIN markets m ON m.id = s.market_id
    LEFT JOIN users u ON u.id = s.owner_id
    WHERE p.id = $1${isAdmin ? '' : ` AND ${PUBLIC_VISIBILITY_CONDITIONS.join(' AND ')}`}
  `;
  const { rows } = await pool.query(query, [id]);
  return rows[0] || null;
}

// Tìm thông tin sạp kèm trạng thái chợ để kiểm tra quyền sở hữu và điều kiện thêm sản phẩm
async function findStallWithMarketById(stallId, db = pool) {
  const query = `
    SELECT s.*,
           m.name AS market_name,
           m.status AS market_status,
           ma.name AS area_name
    FROM stalls s
    JOIN markets m ON m.id = s.market_id
    LEFT JOIN market_areas ma ON ma.id = s.area_id AND ma.market_id = s.market_id
    WHERE s.id = $1
  `;
  const { rows } = await db.query(query, [stallId]);
  return rows[0] || null;
}

// Tạo mới sản phẩm thuộc sạp đã duyệt với trạng thái mặc định pending
async function createProduct(data, db = pool) {
  const query = `
    INSERT INTO products
      (stall_id, name, description, price, unit, stock_quantity, status)
    VALUES ($1, $2, $3, $4, $5, $6, $7)
    RETURNING *
  `;
  const values = [
    data.stallId,
    data.name,
    data.description,
    data.price,
    data.unit,
    data.stockQuantity,
    data.status,
  ];
  const { rows } = await db.query(query, values);
  return rows[0];
}

// Truy vấn danh sách sản phẩm thuộc các sạp do tiểu thương sở hữu
async function findMine({ ownerId, stallId, status, search, page = 1, limit = 20 } = {}, db = pool) {
  const conditions = ['s.owner_id = $1'];
  const params = [ownerId];

  if (stallId) {
    params.push(stallId);
    conditions.push(`p.stall_id = $${params.length}`);
  }

  if (status) {
    params.push(status);
    conditions.push(`p.status = $${params.length}`);
  }

  if (search && String(search).trim() !== '') {
    params.push(`%${String(search).trim()}%`);
    conditions.push(`p.name ILIKE $${params.length}`);
  }

  const whereClause = `WHERE ${conditions.join(' AND ')}`;

  const countQuery = `
    SELECT COUNT(*)::int AS total
    FROM products p
    JOIN stalls s ON s.id = p.stall_id
    ${whereClause}
  `;
  const countResult = await db.query(countQuery, params);
  const total = countResult.rows[0].total;

  const offset = (page - 1) * limit;
  params.push(limit);
  const limitPlaceholder = `$${params.length}`;
  params.push(offset);
  const offsetPlaceholder = `$${params.length}`;

  const dataQuery = `
    ${PRODUCT_DETAIL_SELECT}
    ${whereClause}
    ORDER BY p.created_at DESC
    LIMIT ${limitPlaceholder} OFFSET ${offsetPlaceholder}
  `;
  const { rows } = await db.query(dataQuery, params);

  return {
    rows,
    total,
  };
}

// Truy vấn danh sách sản phẩm cho Admin (mọi trạng thái, có bộ lọc và phân trang)
async function findAllForAdmin(
  { status, stallId, marketId, areaId, search, page = 1, limit = 20 } = {},
  db = pool
) {
  const conditions = [];
  const params = [];

  if (status) {
    params.push(status);
    conditions.push(`p.status = $${params.length}`);
  }

  if (stallId) {
    params.push(stallId);
    conditions.push(`p.stall_id = $${params.length}`);
  }

  if (marketId) {
    params.push(marketId);
    conditions.push(`s.market_id = $${params.length}`);
  }

  if (areaId) {
    params.push(areaId);
    conditions.push(`s.area_id = $${params.length}`);
  }

  if (search && String(search).trim() !== '') {
    params.push(`%${String(search).trim()}%`);
    conditions.push(`p.name ILIKE $${params.length}`);
  }

  const whereClause = conditions.length > 0 ? `WHERE ${conditions.join(' AND ')}` : '';

  const countQuery = `
    SELECT COUNT(*)::int AS total
    FROM products p
    JOIN stalls s ON s.id = p.stall_id
    ${whereClause}
  `;
  const countResult = await db.query(countQuery, params);
  const total = countResult.rows[0].total;

  const offset = (page - 1) * limit;
  params.push(limit);
  const limitPlaceholder = `$${params.length}`;
  params.push(offset);
  const offsetPlaceholder = `$${params.length}`;

  const dataQuery = `
    ${PRODUCT_DETAIL_SELECT}
    ${whereClause}
    ORDER BY p.created_at DESC
    LIMIT ${limitPlaceholder} OFFSET ${offsetPlaceholder}
  `;
  const { rows } = await db.query(dataQuery, params);

  return { rows, total };
}

// Tìm chi tiết sản phẩm kèm thông tin sạp, chợ và chủ sở hữu
async function findDetailById(id, db = pool) {
  const query = `${PRODUCT_DETAIL_SELECT} WHERE p.id = $1`;
  const { rows } = await db.query(query, [id]);
  return rows[0] || null;
}


// Khóa chợ, sạp và sản phẩm để duyệt sản phẩm, theo thứ tự cố định chợ -> sạp -> sản phẩm
// (cùng chiều từ cha xuống con cho mọi transaction liên quan, tránh deadlock).
// Phải gọi bên trong transaction. Trả null nếu sản phẩm không tồn tại.
// consistent = false nếu sạp/chợ của sản phẩm đã đổi giữa lúc đọc và lúc khóa.
async function lockProductHierarchyForUpdate(productId, db) {
  // Đọc không khóa để biết chợ và sạp cần khóa
  const ref = await db.query(
    `SELECT p.stall_id, s.market_id
     FROM products p
     JOIN stalls s ON s.id = p.stall_id
     WHERE p.id = $1`,
    [productId]
  );
  if (ref.rows.length === 0) {
    return null;
  }
  const { stall_id: stallId, market_id: marketId } = ref.rows[0];

  // 1) Chợ: khóa chia sẻ, giữ cho trạng thái chợ không đổi đến khi transaction kết thúc
  await db.query('SELECT id FROM markets WHERE id = $1 FOR SHARE', [marketId]);
  // 2) Sạp: khóa ghi, chờ Admin khác đang đổi trạng thái sạp (khóa/mở khóa) hoàn tất
  await db.query('SELECT id FROM stalls WHERE id = $1 FOR UPDATE', [stallId]);
  // 3) Sản phẩm: khóa ghi, đọc lại dữ liệu mới nhất sau khi đã giữ khóa chợ và sạp
  const { rows } = await db.query(`${PRODUCT_DETAIL_SELECT} WHERE p.id = $1 FOR UPDATE OF p`, [productId]);
  const product = rows[0];
  if (!product) {
    return null;
  }

  const consistent = product.stall_id === stallId && product.market_id === marketId;
  return { product, consistent };
}

// Tìm và khóa dòng sản phẩm trong transaction để cập nhật an toàn
async function findDetailByIdForUpdate(id, db) {
  const query = `${PRODUCT_DETAIL_SELECT} WHERE p.id = $1 FOR UPDATE OF p`;
  const { rows } = await db.query(query, [id]);
  return rows[0] || null;
}

// Cập nhật các trường thông tin cơ bản cho phép của sản phẩm
async function updateProductFields(id, fields, db = pool) {
  const setClauses = [];
  const params = [];

  for (const column of ALLOWED_UPDATE_COLUMNS) {
    if (Object.prototype.hasOwnProperty.call(fields, column)) {
      params.push(fields[column]);
      setClauses.push(`${column} = $${params.length}`);
    }
  }

  if (setClauses.length === 0) {
    return null;
  }

  setClauses.push('updated_at = NOW()');
  params.push(id);

  const query = `
    UPDATE products
    SET ${setClauses.join(', ')}
    WHERE id = $${params.length}
    RETURNING *
  `;
  const { rows } = await db.query(query, params);
  return rows[0] || null;
}

// Cập nhật giá sản phẩm để trigger database tự động ghi lịch sử giá
async function updateProductPrice(id, price, db = pool) {
  const query = `
    UPDATE products
    SET price = $1,
        updated_at = NOW()
    WHERE id = $2
    RETURNING *
  `;
  const { rows } = await db.query(query, [price, id]);
  return rows[0] || null;
}

// Cập nhật trạng thái sản phẩm theo quy tắc nghiệp vụ cho phép
// rejectionReason: undefined = giữ nguyên cột rejection_reason; chuỗi hoặc null = ghi đè
async function updateProductStatus(id, status, db = pool, rejectionReason) {
  const params = [status, id];
  let reasonClause = '';
  if (rejectionReason !== undefined) {
    params.push(rejectionReason);
    reasonClause = `rejection_reason = $${params.length},`;
  }

  const query = `
    UPDATE products
    SET status = $1,
        ${reasonClause}
        updated_at = NOW()
    WHERE id = $2
    RETURNING *
  `;
  const { rows } = await db.query(query, params);
  return rows[0] || null;
}

// Lấy thông tin khả dụng (kèm trạng thái và lý do khóa sạp, trạng thái chợ) của danh sách sản phẩm
async function findAvailabilityByIds(productIds, db = pool) {
  const query = `
    SELECT p.id,
           p.stall_id,
           p.name,
           p.unit,
           p.price,
           p.image_url,
           p.stock_quantity,
           p.is_in_stock,
           p.status,
           s.stall_code,
           s.name AS stall_name,
           s.status AS stall_status,
           s.rejection_reason AS stall_rejection_reason,
           s.market_id,
           m.name AS market_name,
           m.status AS market_status
    FROM products p
    JOIN stalls s ON s.id = p.stall_id
    JOIN markets m ON m.id = s.market_id
    WHERE p.id = ANY($1::uuid[])
  `;
  const { rows } = await db.query(query, [productIds]);
  return rows;
}

module.exports = {
  withTransaction,
  findAll,
  findById,
  findAvailabilityByIds,
  findStallWithMarketById,
  createProduct,
  findMine,
  findAllForAdmin,
  findDetailById,
  findDetailByIdForUpdate,
  lockProductHierarchyForUpdate,
  updateProductFields,
  updateProductPrice,
  updateProductStatus,
};
