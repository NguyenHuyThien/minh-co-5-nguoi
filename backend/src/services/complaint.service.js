// complaint.service.js
// Tầng service chứa nghiệp vụ tạo khiếu nại, tải/thay thế ảnh và xem chi tiết khiếu nại

const { randomUUID } = require('crypto');
const authRepository = require('../repositories/auth.repository');
const complaintRepository = require('../repositories/complaint.repository');
const storage = require('../utils/supabase-storage');
const { USER_ROLES } = require('../constants/roles');

const CLOSED_COMPLAINT_STATUSES = ['resolved', 'rejected'];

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
    image_url: normalizedImages.length > 0 ? normalizedImages[0].image_url : null,
    images: normalizedImages,
    admin_response: row.admin_response,
    handled_by: row.handled_by,
    resolution_method: row.resolution_method,
    created_at: row.created_at,
    processed_at: row.processed_at,
    resolved_at: row.resolved_at,
    order: {
      id: row.order_id,
      market_id: row.market_id,
      market_name: row.market_name,
      status: row.order_status,
      payment_status: row.order_payment_status,
      total_amount: row.order_total_amount,
      delivery_address: row.order_delivery_address,
      created_at: row.order_created_at,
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

module.exports = {
  CLOSED_COMPLAINT_STATUSES,
  createComplaint,
  uploadComplaintImage,
  getComplaintById,
};
