// stall-application.repository.js
// Repository truy vấn PostgreSQL cho đơn đăng ký mở sạp và sạp được tạo sau duyệt

const { pool } = require('../config/database');

const APPLICATION_SELECT = `
  SELECT sa.*,
         m.name AS market_name,
         ma.name AS area_name,
         u.full_name AS applicant_name,
         u.role AS applicant_role,
         st.stall_code AS stall_code,
         st.status AS stall_status
  FROM stall_applications sa
  LEFT JOIN markets m ON m.id = sa.market_id
  LEFT JOIN market_areas ma ON ma.id = sa.area_id AND ma.market_id = sa.market_id
  LEFT JOIN users u ON u.id = sa.applicant_id
  LEFT JOIN stalls st ON st.id = sa.stall_id
`;
// Chạy chuỗi thao tác trong transaction và rollback khi có lỗi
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
// Kiểm tra chợ có tồn tại hay không
async function marketExists(marketId, db = pool) {
  const { rows } = await db.query('SELECT EXISTS(SELECT 1 FROM markets WHERE id = $1) AS exists', [marketId]);
  return rows[0].exists;
}
// Kiểm tra khu vực có thuộc chợ đã chọn hay không
async function marketAreaExists(marketId, areaId, db = pool) {
  const { rows } = await db.query(
    'SELECT EXISTS(SELECT 1 FROM market_areas WHERE id = $1 AND market_id = $2) AS exists',
    [areaId, marketId]
  );
  return rows[0].exists;
}
// Khóa dòng người dùng trong transaction để tuần tự hóa kiểm tra giới hạn 2 sạp và cấp owner_slot
async function lockUserForUpdate(userId, db) {
  const { rows } = await db.query('SELECT id FROM users WHERE id = $1 FOR UPDATE', [userId]);
  return rows[0] || null;
}
// Tìm đơn đang chờ duyệt của merchant trong cùng một chợ (khớp uq_one_pending_application)
async function findPendingByApplicant(applicantId, marketId, db = pool) {
  const query = `
    SELECT id, status, stall_id, created_at
    FROM stall_applications
    WHERE applicant_id = $1 AND market_id = $2
      AND status = 'pending'
    ORDER BY created_at DESC
    LIMIT 1
  `;
  const { rows } = await db.query(query, [applicantId, marketId]);
  return rows[0] || null;
}
// Đếm số sạp đang được tính vào giới hạn của merchant trong cùng một chợ (pending, approved, locked)
async function countActiveStallsForOwner(ownerId, marketId, db = pool) {
  const query = `
    SELECT COUNT(*)::int AS count
    FROM stalls
    WHERE owner_id = $1 AND market_id = $2 AND status <> 'rejected'
  `;
  const { rows } = await db.query(query, [ownerId, marketId]);
  return rows[0].count;
}
// Khóa và lấy thông tin vị trí sạp để kiểm tra vị trí trống khi đăng ký hoặc duyệt đơn
async function findStallByIdForUpdate(stallId, db) {
  const query = `
    SELECT id, market_id, area_id, stall_code, owner_id, status
    FROM stalls
    WHERE id = $1
    FOR UPDATE
  `;
  const { rows } = await db.query(query, [stallId]);
  return rows[0] || null;
}
// Kiểm tra vị trí sạp trống đã có đơn đang chờ duyệt hay chưa (khớp uq_pending_position)
async function findPendingByStallId(stallId, db = pool) {
  const query = `
    SELECT id, applicant_id, status
    FROM stall_applications
    WHERE stall_id = $1 AND status = 'pending'
    LIMIT 1
  `;
  const { rows } = await db.query(query, [stallId]);
  return rows[0] || null;
}
// Kiểm tra mã sạp đã được dùng trong chợ hay chưa
async function stallCodeExists(marketId, stallCode, db = pool) {
  const { rows } = await db.query(
    'SELECT EXISTS(SELECT 1 FROM stalls WHERE market_id = $1 AND stall_code = $2) AS exists',
    [marketId, stallCode]
  );
  return rows[0].exists;
}
// Tạo bản ghi đơn đăng ký mới trong database (có thể gắn với vị trí sạp trống stall_id)
async function create(data, db = pool) {
  const query = `
    INSERT INTO stall_applications
      (market_id, area_id, stall_id, applicant_id, requested_stall_name, business_description, contact_phone, status)
    VALUES ($1, $2, $3, $4, $5, $6, $7, $8)
    RETURNING *
  `;
  const values = [
    data.marketId,
    data.areaId,
    data.stallId || null,
    data.applicantId,
    data.requestedStallName,
    data.businessDescription || null,
    data.contactPhone || null,
    data.status,
  ];
  const { rows } = await db.query(query, values);
  return rows[0];
}
// Truy vấn danh sách bản ghi theo bộ lọc
async function findAll({ status, marketId, areaId, applicantId, page = 1, limit = 20 } = {}, db = pool) {
  const conditions = [];
  const params = [];

  if (status) {
    params.push(status);
    conditions.push(`sa.status = $${params.length}`);
  }
  if (marketId) {
    params.push(marketId);
    conditions.push(`sa.market_id = $${params.length}`);
  }
  if (areaId) {
    params.push(areaId);
    conditions.push(`sa.area_id = $${params.length}`);
  }
  if (applicantId) {
    params.push(applicantId);
    conditions.push(`sa.applicant_id = $${params.length}`);
  }

  const whereClause = conditions.length > 0 ? ` WHERE ${conditions.join(' AND ')}` : '';
  const query = `${APPLICATION_SELECT}${whereClause}
    ORDER BY sa.created_at DESC
    LIMIT $${params.length + 1} OFFSET $${params.length + 2}`;
  const { rows } = await db.query(query, [...params, limit, (page - 1) * limit]);
  return rows;
}
// Đếm tổng số bản ghi thỏa bộ lọc
async function countAll({ status, marketId, areaId, applicantId } = {}, db = pool) {
  const conditions = [];
  const params = [];

  if (status) {
    params.push(status);
    conditions.push(`status = $${params.length}`);
  }
  if (marketId) {
    params.push(marketId);
    conditions.push(`market_id = $${params.length}`);
  }
  if (areaId) {
    params.push(areaId);
    conditions.push(`area_id = $${params.length}`);
  }
  if (applicantId) {
    params.push(applicantId);
    conditions.push(`applicant_id = $${params.length}`);
  }

  const whereClause = conditions.length > 0 ? ` WHERE ${conditions.join(' AND ')}` : '';
  const { rows } = await db.query(`SELECT COUNT(*)::int AS total FROM stall_applications${whereClause}`, params);
  return rows[0].total;
}
// Tìm bản ghi theo ID
async function findById(id, db = pool) {
  const { rows } = await db.query(`${APPLICATION_SELECT} WHERE sa.id = $1`, [id]);
  return rows[0] || null;
}
// Khóa bản ghi trong transaction để tránh xử lý đồng thời
async function findByIdForUpdate(id, db = pool) {
  const { rows } = await db.query(`${APPLICATION_SELECT} WHERE sa.id = $1 FOR UPDATE OF sa`, [id]);
  return rows[0] || null;
}
// Cập nhật trạng thái xử lý đơn đăng ký và gắn stall_id nếu BQL chọn vị trí trống khi duyệt
async function updateDecision(id, { status, adminNote, reviewedAt, stallId }, db = pool) {
  const query = `
    UPDATE stall_applications
    SET status = $2,
        admin_note = COALESCE($3, admin_note),
        reviewed_at = $4,
        stall_id = COALESCE($5, stall_id)
    WHERE id = $1
    RETURNING *
  `;
  const { rows } = await db.query(query, [
    id,
    status,
    adminNote || null,
    reviewedAt,
    stallId || null,
  ]);
  return rows[0] || null;
}
// Tạo sạp mới trong database
async function createStall(data, db = pool) {
  const query = `
    INSERT INTO stalls
      (market_id, area_id, stall_code, name, description, owner_id, contact_phone, status)
    VALUES ($1, $2, $3, $4, $5, $6, $7, $8)
    RETURNING *
  `;
  const values = [
    data.marketId,
    data.areaId,
    data.stallCode,
    data.name,
    data.description || null,
    data.ownerId,
    data.contactPhone || null,
    data.status,
  ];
  const { rows } = await db.query(query, values);
  return rows[0];
}

// Gán vị trí sạp trống cho merchant khi duyệt đơn (trigger trg_owner_slot tự cấp owner_slot 1 hoặc 2)
async function assignVacantStall(stallId, data, db = pool) {
  const query = `
    UPDATE stalls
    SET owner_id = $2,
        name = $3,
        description = COALESCE($4, description),
        contact_phone = $5,
        status = 'approved',
        rejection_reason = NULL,
        updated_at = NOW()
    WHERE id = $1 AND owner_id IS NULL AND status = 'pending'
    RETURNING *
  `;
  const values = [
    stallId,
    data.ownerId,
    data.name,
    data.description || null,
    data.contactPhone || null,
  ];
  const { rows } = await db.query(query, values);
  return rows[0] || null;
}

module.exports = {
  withTransaction,
  marketExists,
  marketAreaExists,
  lockUserForUpdate,
  findPendingByApplicant,
  countActiveStallsForOwner,
  findStallByIdForUpdate,
  findPendingByStallId,
  stallCodeExists,
  create,
  findAll,
  countAll,
  findById,
  findByIdForUpdate,
  updateDecision,
  createStall,
  assignVacantStall,
};
