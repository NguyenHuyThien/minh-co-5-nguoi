// complaint.service.js
// Tầng service chứa nghiệp vụ tạo khiếu nại, tải/thay thế ảnh, xem chi tiết và xử lý khiếu nại phía Admin/BQL

const { randomUUID } = require('crypto');
const authRepository = require('../repositories/auth.repository');
const complaintRepository = require('../repositories/complaint.repository');
const storage = require('../utils/supabase-storage');
const { USER_ROLES } = require('../constants/roles');
const {
  CLOSED_COMPLAINT_STATUSES,
  canTransitionComplaintStatus,
} = require('../constants/complaint-statuses');

// Tạo đối tượng lỗi HTTP kèm mã trạng thái và mã lỗi nghiệp vụ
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

// Kiểm tra tài khoản Admin/BQL tồn tại, đang hoạt động và đúng role admin
async function requireActiveAdmin(userId) {
  const user = await authRepository.findById(userId);
  if (!user || user.status !== 'active' || user.role !== USER_ROLES.ADMIN) {
    throw createError('Admin access required', 403, 'FORBIDDEN');
  }
  return user;
}

// Kiểm tra tài khoản có quyền xem khiếu nại (customer hoặc admin đang hoạt động)
async function requireActiveViewer(userId) {
  const user = await authRepository.findById(userId);
  if (
    !user ||
    user.status !== 'active' ||
    (user.role !== USER_ROLES.CUSTOMER && user.role !== USER_ROLES.ADMIN)
  ) {
    throw createError('User is not authorized for this action', 403, 'FORBIDDEN');
  }
  return user;
}

// Chuyển đổi dữ liệu lỗi ràng buộc PostgreSQL của bảng complaints sang lỗi HTTP phù hợp
function mapComplaintDatabaseError(error) {
  if (error && error.code === '23503') {
    if (error.constraint === 'fk_complaint_order_customer') {
      return createError('You do not have permission to complain about this order', 403, 'FORBIDDEN');
    }
    if (error.constraint === 'fk_complaint_order') {
      return createError('Order not found', 404, 'ORDER_NOT_FOUND');
    }
  }
  if (error && error.code === '23514') {
    return createError('Invalid complaint data', 400, 'VALIDATION_ERROR');
  }
  return error;
}

// Kiểm tra khiếu nại tồn tại và chưa bị đóng trước khi Admin thực hiện xử lý
function assertComplaintNotClosed(complaint) {
  if (!complaint) {
    throw createError('Complaint not found', 404, 'COMPLAINT_NOT_FOUND');
  }
  if (CLOSED_COMPLAINT_STATUSES.includes(complaint.status)) {
    throw createError(
      'Cannot modify a resolved or rejected complaint',
      409,
      'COMPLAINT_CLOSED'
    );
  }
}

// Kiểm tra quyền sở hữu và trạng thái khiếu nại trước khi cho phép tải hoặc thay thế ảnh
function assertComplaintCanUpdateImage(complaint, customerId) {
  if (!complaint) {
    throw createError('Complaint not found', 404, 'COMPLAINT_NOT_FOUND');
  }
  if (complaint.customer_id !== customerId) {
    throw createError('You do not have permission to update this complaint image', 403, 'FORBIDDEN');
  }
  if (CLOSED_COMPLAINT_STATUSES.includes(complaint.status)) {
    throw createError(
      'Cannot update image for a resolved or rejected complaint',
      409,
      'COMPLAINT_CLOSED'
    );
  }
}

// Chuẩn hóa các trường xử lý khiếu nại từ request body của Admin (chỉ lấy trường có truyền)
function extractHandlingUpdates(payload = {}) {
  const updates = {};

  if (Object.prototype.hasOwnProperty.call(payload, 'category')) {
    updates.category = payload.category === null ? null : payload.category.trim();
  }

  const rawResolutionMethod =
    payload.resolutionMethod !== undefined ? payload.resolutionMethod : payload.resolution_method;
  if (rawResolutionMethod !== undefined) {
    updates.resolution_method = rawResolutionMethod.trim();
  }

  const rawAdminResponse =
    payload.adminResponse !== undefined ? payload.adminResponse : payload.admin_response;
  if (rawAdminResponse !== undefined) {
    updates.admin_response = rawAdminResponse.trim();
  }

  return updates;
}

// Kiểm tra điều kiện bắt buộc khi Admin đóng khiếu nại theo trạng thái resolved hoặc rejected
function assertCloseRequirements(targetStatus, lockedComplaint, updates) {
  const effectiveResponse = Object.prototype.hasOwnProperty.call(updates, 'admin_response')
    ? updates.admin_response
    : lockedComplaint.admin_response;
  const effectiveMethod = Object.prototype.hasOwnProperty.call(updates, 'resolution_method')
    ? updates.resolution_method
    : lockedComplaint.resolution_method;

  if (targetStatus === 'resolved') {
    if (!effectiveMethod || !String(effectiveMethod).trim()) {
      throw createError(
        'resolution_method is required when resolving a complaint',
        400,
        'VALIDATION_ERROR'
      );
    }
    if (!effectiveResponse || !String(effectiveResponse).trim()) {
      throw createError(
        'admin_response is required when resolving a complaint',
        400,
        'VALIDATION_ERROR'
      );
    }
  }

  if (targetStatus === 'rejected') {
    if (!effectiveResponse || !String(effectiveResponse).trim()) {
      throw createError(
        'admin_response is required when rejecting a complaint',
        400,
        'VALIDATION_ERROR'
      );
    }
  }
}

// Định dạng dữ liệu chi tiết khiếu nại trả về cho client (không lộ thông tin nhạy cảm)
function formatComplaintDetail(row, images = []) {
  const normalizedImages = images.map((img) => ({
    id: img.id,
    image_url: img.image_url,
    created_at: img.created_at,
  }));

  return {
    id: row.id,
    complaintId: row.id,
    order_id: row.order_id,
    customer_id: row.customer_id,
    title: row.title,
    content: row.content,
    status: row.status,
    category: row.category !== undefined ? row.category : null,
    image_url: normalizedImages.length > 0 ? normalizedImages[0].image_url : null,
    images: normalizedImages,
    admin_response: row.admin_response,
    handled_by: row.handled_by,
    resolution_method: row.resolution_method,
    created_at: row.created_at,
    processed_at: row.processed_at,
    resolved_at: row.resolved_at,
    customer: {
      id: row.customer_id,
      full_name: row.customer_name || null,
      phone: row.customer_phone || null,
      email: row.customer_email || null,
    },
    handler: row.handled_by
      ? {
          id: row.handled_by,
          full_name: row.handler_name || null,
        }
      : null,
    order: {
      id: row.order_id,
      market_id: row.market_id,
      market_name: row.market_name,
      status: row.order_status,
      payment_status: row.order_payment_status,
      total_amount: row.order_total_amount,
      delivery_address: row.order_delivery_address,
      delivery_note: row.order_delivery_note !== undefined ? row.order_delivery_note : null,
      created_at: row.order_created_at,
    },
  };
}

// Đọc lại chi tiết khiếu nại kèm ảnh sau khi cập nhật trong cùng transaction
async function loadComplaintDetail(complaintId, db) {
  const detail = await complaintRepository.findComplaintDetailById(complaintId, db);
  if (!detail) {
    throw createError('Complaint not found', 404, 'COMPLAINT_NOT_FOUND');
  }
  const images = await complaintRepository.findImagesByComplaintId(complaintId, db);
  return formatComplaintDetail(detail, images);
}

// Admin/BQL lấy danh sách toàn bộ khiếu nại kèm bộ lọc và phân trang
async function listComplaints(adminId, query = {}) {
  await requireActiveAdmin(adminId);

  const marketId = query.marketId || query.market_id || null;
  const orderId = query.orderId || query.order_id || null;
  const customerId = query.customerId || query.customer_id || null;
  const rawStatus = query.status ? String(query.status).trim() : null;
  const status = rawStatus && rawStatus !== 'all' ? rawStatus : null;
  const category = query.category ? String(query.category).trim() : null;
  const rawSearch = query.search || query.q || query.orderCode || query.order_code || null;
  const search = rawSearch ? String(rawSearch).trim() : null;
  const page = query.page !== undefined && query.page !== '' ? Number(query.page) : 1;
  const limit = query.limit !== undefined && query.limit !== '' ? Number(query.limit) : 100;

  const { rows, total } = await complaintRepository.findComplaints({
    marketId,
    orderId,
    customerId,
    status,
    category,
    search,
    page,
    limit,
  });

  return {
    data: rows,
    pagination: {
      page,
      limit,
      total,
      totalPages: Math.ceil(total / limit),
    },
  };
}

// Khách hàng tạo khiếu nại mới cho đơn hàng thuộc quyền sở hữu của mình
async function createComplaint(customerId, payload) {
  await requireActiveCustomer(customerId);

  const rawOrderId = payload.orderId !== undefined ? payload.orderId : payload.order_id;
  const orderId = String(rawOrderId).trim();
  const title = payload.title.trim();
  const content = payload.content.trim();

  const order = await complaintRepository.findOrderOwnerById(orderId);
  if (!order) {
    throw createError('Order not found', 404, 'ORDER_NOT_FOUND');
  }
  if (order.customer_id !== customerId) {
    throw createError('You do not have permission to complain about this order', 403, 'FORBIDDEN');
  }

  let created;
  try {
    created = await complaintRepository.createComplaint({
      orderId,
      customerId,
      title,
      content,
    });
  } catch (error) {
    throw mapComplaintDatabaseError(error);
  }

  return {
    ...created,
    category: created.category !== undefined ? created.category : null,
    complaintId: created.id,
    image_url: null,
    images: [],
  };
}

// Chủ sở hữu khiếu nại tải hoặc thay thế ảnh khiếu nại trên Supabase Storage và cập nhật complaint_images
async function uploadComplaintImage(customerId, complaintId, uploadedImage) {
  await requireActiveCustomer(customerId);

  const complaint = await complaintRepository.findComplaintById(complaintId);
  assertComplaintCanUpdateImage(complaint, customerId);

  storage.assertStorageConfigured();

  const objectPrefix = `complaints/${complaintId}/`;
  const objectPath = `${objectPrefix}${randomUUID()}.${uploadedImage.extension}`;

  // Tải ảnh mới lên Storage trước để không giữ khóa dòng database trong lúc truyền mạng
  const imageUrl = await storage.uploadObject(
    objectPath,
    uploadedImage.buffer,
    uploadedImage.mimeType
  );

  let replaceResult;
  try {
    replaceResult = await complaintRepository.withTransaction(async (client) => {
      const lockedComplaint = await complaintRepository.findComplaintByIdForUpdate(
        complaintId,
        client
      );
      assertComplaintCanUpdateImage(lockedComplaint, customerId);

      return complaintRepository.replaceComplaintImage(complaintId, imageUrl, client);
    });
  } catch (error) {
    // Dọn tệp vừa tải lên Storage nếu kiểm tra lại thất bại hoặc cập nhật database lỗi
    await storage.removeObject(objectPath).catch(() => {});
    throw mapComplaintDatabaseError(error);
  }

  // Xóa ảnh cũ trên Storage sau khi transaction database đã commit thành công để tránh rác
  const previousUrls = Array.isArray(replaceResult.previousUrls) ? replaceResult.previousUrls : [];
  for (const previousUrl of previousUrls) {
    const oldObjectPath = storage.extractObjectPathFromUrl(previousUrl, objectPrefix);
    if (oldObjectPath && oldObjectPath !== objectPath) {
      await storage.removeObject(oldObjectPath).catch((cleanupError) => {
        console.warn(
          `[complaints] Không thể xóa ảnh cũ trên Storage (${oldObjectPath}): ${cleanupError.message}`
        );
      });
    }
  }

  return {
    complaintId,
    image_url: replaceResult.image.image_url,
  };
}

// Lấy chi tiết một khiếu nại cho Admin hoặc chính khách hàng tạo khiếu nại đó
async function getComplaintById(userId, complaintId) {
  const viewer = await requireActiveViewer(userId);

  const detail = await complaintRepository.findComplaintDetailById(complaintId);
  if (!detail) {
    throw createError('Complaint not found', 404, 'COMPLAINT_NOT_FOUND');
  }

  if (viewer.role === USER_ROLES.CUSTOMER && detail.customer_id !== viewer.id) {
    throw createError('You do not have permission to view this complaint', 403, 'FORBIDDEN');
  }

  const images = await complaintRepository.findImagesByComplaintId(complaintId);
  return formatComplaintDetail(detail, images);
}

// Admin/BQL tiếp nhận khiếu nại đang chờ (pending -> processing) và ghi nhận người/thời điểm xử lý
async function acceptComplaint(adminId, complaintId) {
  await requireActiveAdmin(adminId);

  try {
    return await complaintRepository.withTransaction(async (client) => {
      const locked = await complaintRepository.findComplaintByIdForUpdate(complaintId, client);
      assertComplaintNotClosed(locked);

      if (!canTransitionComplaintStatus(locked.status, 'processing')) {
        throw createError(
          `Cannot accept complaint from status ${locked.status}`,
          409,
          'INVALID_STATUS_TRANSITION'
        );
      }

      await complaintRepository.updateComplaintRecord(
        complaintId,
        {
          status: 'processing',
          handled_by: adminId,
          markProcessed: true,
        },
        client
      );

      return loadComplaintDetail(complaintId, client);
    });
  } catch (error) {
    throw mapComplaintDatabaseError(error);
  }
}

// Admin/BQL phân loại, ghi hướng xử lý hoặc gửi phản hồi cho khiếu nại chưa đóng
async function updateComplaintHandling(adminId, complaintId, payload) {
  await requireActiveAdmin(adminId);

  const updates = extractHandlingUpdates(payload);

  try {
    return await complaintRepository.withTransaction(async (client) => {
      const locked = await complaintRepository.findComplaintByIdForUpdate(complaintId, client);
      assertComplaintNotClosed(locked);

      await complaintRepository.updateComplaintRecord(
        complaintId,
        {
          ...updates,
          handled_by: adminId,
          markProcessed: true,
        },
        client
      );

      return loadComplaintDetail(complaintId, client);
    });
  } catch (error) {
    throw mapComplaintDatabaseError(error);
  }
}

// Admin/BQL cập nhật kết quả xử lý hoặc đóng khiếu nại theo chuyển đổi trạng thái hợp lệ
async function updateComplaintStatus(adminId, complaintId, payload) {
  await requireActiveAdmin(adminId);

  const targetStatus = payload.status.trim();
  const updates = extractHandlingUpdates(payload);

  try {
    return await complaintRepository.withTransaction(async (client) => {
      const locked = await complaintRepository.findComplaintByIdForUpdate(complaintId, client);
      assertComplaintNotClosed(locked);

      if (!canTransitionComplaintStatus(locked.status, targetStatus)) {
        throw createError(
          `Cannot transition complaint status from ${locked.status} to ${targetStatus}`,
          409,
          'INVALID_STATUS_TRANSITION'
        );
      }

      assertCloseRequirements(targetStatus, locked, updates);

      await complaintRepository.updateComplaintRecord(
        complaintId,
        {
          status: targetStatus,
          ...updates,
          handled_by: adminId,
          markProcessed: true,
          markResolved: CLOSED_COMPLAINT_STATUSES.includes(targetStatus),
        },
        client
      );

      return loadComplaintDetail(complaintId, client);
    });
  } catch (error) {
    throw mapComplaintDatabaseError(error);
  }
}

module.exports = {
  CLOSED_COMPLAINT_STATUSES,
  listComplaints,
  createComplaint,
  uploadComplaintImage,
  getComplaintById,
  acceptComplaint,
  updateComplaintHandling,
  updateComplaintStatus,
};
