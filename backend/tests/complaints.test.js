// complaints.test.js
// Kiểm thử API tạo khiếu nại, upload/thay thế ảnh multipart và xem chi tiết khiếu nại (mock repository + storage)

const { describe, it, before, after, beforeEach } = require('node:test');
const assert = require('node:assert/strict');
const Module = require('node:module');
const { randomUUID } = require('node:crypto');
const t = require('./helpers/test-env');

t.setupEnv({
  extra: {
    SUPABASE_URL: 'https://storage-test.example.local',
    SUPABASE_SECRET_KEY: 'test-storage-secret',
    STORAGE_BUCKET: 'product-images',
  },
});

const MARKET_1 = '11111111-1111-4111-8111-111111111111';
const ORDER_CUST1 = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const ORDER_CUST2 = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
const ORDER_MISSING = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
const COMPLAINT_MISSING = 'dddddddd-dddd-4ddd-8ddd-dddddddddddd';

const CUSTOMER_1_ID = 'c0000000-0000-4000-8000-000000000001';
const CUSTOMER_2_ID = 'c0000000-0000-4000-8000-000000000002';
const LOCKED_CUSTOMER_ID = 'c0000000-0000-4000-8000-000000000003';
const MERCHANT_ID = 'd0000000-0000-4000-8000-000000000001';
const SHOPPER_ID = 'e0000000-0000-4000-8000-000000000001';
const ADMIN_ID = 'a0000000-0000-4000-8000-000000000001';

const VALID_PNG = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82]);
const VALID_JPEG = Buffer.from([0xff, 0xd8, 0xff, 0xe0, 0x00, 0x10, 0x4a, 0x46, 0x49, 0x46]);
const VALID_WEBP = Buffer.concat([
  Buffer.from('RIFF', 'ascii'),
  Buffer.from([0x20, 0x00, 0x00, 0x00]),
  Buffer.from('WEBP', 'ascii'),
  Buffer.from('VP8 ', 'ascii'),
]);

const users = {
  customer1: { id: CUSTOMER_1_ID, role: 'customer', status: 'active', full_name: 'Khach 1', phone: '0901000001', email: 'khach1@test.local' },
  customer2: { id: CUSTOMER_2_ID, role: 'customer', status: 'active', full_name: 'Khach 2', phone: '0901000002', email: 'khach2@test.local' },
  lockedCustomer: { id: LOCKED_CUSTOMER_ID, role: 'customer', status: 'locked', full_name: 'Khach Khoa', phone: '0901000003', email: 'locked@test.local' },
  merchant: { id: MERCHANT_ID, role: 'merchant', status: 'active', full_name: 'Tieu Thuong', phone: '0902000001', email: 'merchant@test.local' },
  shopper: { id: SHOPPER_ID, role: 'shopper', status: 'active', full_name: 'Shopper', phone: '0903000001', email: 'shopper@test.local' },
  admin: { id: ADMIN_ID, role: 'admin', status: 'active', full_name: 'Admin BQL', phone: '0909000001', email: 'admin@test.local' },
  lockedAdmin: { id: 'a0000000-0000-4000-8000-000000000002', role: 'admin', status: 'locked', full_name: 'Admin Khoa', phone: '0909000002', email: 'lockedadmin@test.local' },
};

const initialOrders = {
  [ORDER_CUST1]: {
    id: ORDER_CUST1,
    customer_id: CUSTOMER_1_ID,
    market_id: MARKET_1,
    market_name: 'Chợ Bến Thành',
    status: 'completed',
    payment_status: 'paid',
    total_amount: '150000.00',
    delivery_address: '123 Lê Lợi, Q.1',
    delivery_note: 'Gọi trước khi giao',
    created_at: '2026-12-25T10:00:00.000Z',
  },
  [ORDER_CUST2]: {
    id: ORDER_CUST2,
    customer_id: CUSTOMER_2_ID,
    market_id: MARKET_1,
    market_name: 'Chợ Bến Thành',
    status: 'delivering',
    payment_status: 'pending',
    total_amount: '90000.00',
    delivery_address: '456 Nguyễn Huệ, Q.1',
    delivery_note: null,
    created_at: '2026-12-25T11:00:00.000Z',
  },
};

let orders = {};
let complaints = [];
let complaintImages = [];
let storageCalls = { uploaded: [], removed: [] };
let storageMode = { failUpload: false, failReplaceDb: false, failRemoveOld: false };
let repoMode = { failUpdateDb: false };
let txLog = [];

// Tìm người dùng theo id trong dữ liệu mô phỏng
function findUserById(id) {
  return Object.values(users).find((user) => user.id === id) || null;
}

// Mô phỏng repository xác thực người dùng
const fakeAuthRepository = {
  findById: findUserById,
  findAuthById: findUserById,
};

// Dựng bản ghi chi tiết khiếu nại kèm thông tin đơn hàng, khách hàng và người xử lý
function hydrateComplaint(found) {
  const order = orders[found.order_id];
  const customer = findUserById(found.customer_id);
  const handler = found.handled_by ? findUserById(found.handled_by) : null;
  const imgs = complaintImages
    .filter((img) => img.complaint_id === found.id)
    .sort((a, b) => b.created_at.localeCompare(a.created_at));
  return {
    ...found,
    market_id: order.market_id,
    market_name: order.market_name,
    order_status: order.status,
    order_payment_status: order.payment_status,
    order_total_amount: order.total_amount,
    order_delivery_address: order.delivery_address,
    order_delivery_note: order.delivery_note,
    order_created_at: order.created_at,
    customer_name: customer ? customer.full_name : null,
    customer_phone: customer ? customer.phone : null,
    customer_email: customer ? customer.email : null,
    handler_name: handler ? handler.full_name : null,
    image_url: imgs.length > 0 ? imgs[0].image_url : null,
    image_count: imgs.length,
  };
}

// Mô phỏng repository khiếu nại và giao dịch PostgreSQL (có rollback snapshot thật)
const fakeComplaintRepository = {
  withTransaction: async (callback) => {
    const snapshot = JSON.stringify({ complaints, complaintImages });
    txLog.push('BEGIN');
    try {
      const result = await callback({ __tx: true });
      txLog.push('COMMIT');
      return result;
    } catch (error) {
      const restored = JSON.parse(snapshot);
      complaints = restored.complaints;
      complaintImages = restored.complaintImages;
      txLog.push('ROLLBACK');
      throw error;
    }
  },
  findOrderOwnerById: async (orderId) => orders[orderId] || null,
  createComplaint: async ({ orderId, customerId, title, content }) => {
    const row = {
      id: randomUUID(),
      order_id: orderId,
      customer_id: customerId,
      title,
      content,
      status: 'pending',
      category: null,
      admin_response: null,
      handled_by: null,
      resolution_method: null,
      created_at: new Date().toISOString(),
      processed_at: null,
      resolved_at: null,
    };
    complaints.push(row);
    return { ...row };
  },
  findComplaintById: async (complaintId) => {
    const found = complaints.find((row) => row.id === complaintId);
    return found ? { ...found } : null;
  },
  findComplaintByIdForUpdate: async (complaintId) => {
    const found = complaints.find((row) => row.id === complaintId);
    return found ? { ...found } : null;
  },
  findComplaints: async (filters = {}) => {
    let filtered = complaints.map(hydrateComplaint);
    if (filters.marketId) {
      filtered = filtered.filter((row) => row.market_id === filters.marketId);
    }
    if (filters.orderId) {
      filtered = filtered.filter((row) => row.order_id === filters.orderId);
    }
    if (filters.customerId) {
      filtered = filtered.filter((row) => row.customer_id === filters.customerId);
    }
    if (filters.status && filters.status !== 'all') {
      filtered = filtered.filter((row) => row.status === filters.status);
    }
    if (filters.category) {
      filtered = filtered.filter((row) => row.category === filters.category);
    }
    if (filters.search) {
      const needle = String(filters.search).toLowerCase();
      filtered = filtered.filter(
        (row) =>
          row.order_id.toLowerCase().includes(needle) ||
          row.title.toLowerCase().includes(needle) ||
          row.content.toLowerCase().includes(needle)
      );
    }
    filtered.sort((a, b) => b.created_at.localeCompare(a.created_at));
    const total = filtered.length;
    const page = filters.page || 1;
    const limit = filters.limit || 100;
    const offset = (page - 1) * limit;
    return {
      rows: filtered.slice(offset, offset + limit),
      total,
    };
  },
  findImagesByComplaintId: async (complaintId) =>
    complaintImages
      .filter((img) => img.complaint_id === complaintId)
      .sort((a, b) => b.created_at.localeCompare(a.created_at)),
  replaceComplaintImage: async (complaintId, imageUrl) => {
    if (storageMode.failReplaceDb) {
      const dbErr = new Error('Simulated DB failure during image update');
      dbErr.code = '08006';
      throw dbErr;
    }
    const previousUrls = complaintImages
      .filter((img) => img.complaint_id === complaintId)
      .map((img) => img.image_url);
    complaintImages = complaintImages.filter((img) => img.complaint_id !== complaintId);
    const image = {
      id: randomUUID(),
      complaint_id: complaintId,
      image_url: imageUrl,
      created_at: new Date().toISOString(),
    };
    complaintImages.push(image);
    return { image, previousUrls };
  },
  findComplaintDetailById: async (complaintId) => {
    const found = complaints.find((row) => row.id === complaintId);
    return found ? hydrateComplaint(found) : null;
  },
  updateComplaintRecord: async (complaintId, fields = {}) => {
    const found = complaints.find((row) => row.id === complaintId);
    if (!found) return null;
    if (Object.prototype.hasOwnProperty.call(fields, 'status')) found.status = fields.status;
    if (Object.prototype.hasOwnProperty.call(fields, 'category')) found.category = fields.category;
    if (Object.prototype.hasOwnProperty.call(fields, 'resolution_method')) {
      found.resolution_method = fields.resolution_method;
    }
    if (Object.prototype.hasOwnProperty.call(fields, 'admin_response')) {
      found.admin_response = fields.admin_response;
    }
    if (Object.prototype.hasOwnProperty.call(fields, 'handled_by')) {
      found.handled_by = fields.handled_by;
    }
    if (fields.markProcessed && !found.processed_at) {
      found.processed_at = new Date().toISOString();
    }
    if (fields.markResolved) {
      found.resolved_at = new Date().toISOString();
    }
    if (repoMode.failUpdateDb) {
      const dbErr = new Error('Simulated DB failure during complaint update');
      dbErr.code = '08006';
      throw dbErr;
    }
    return { ...found };
  },
};

// Mô phỏng tiện ích Supabase Storage nhưng giữ nguyên logic kiểm tra cấu hình và tách đường dẫn thật
const realStorage = require('../src/utils/supabase-storage');
const fakeStorage = {
  assertStorageConfigured: realStorage.assertStorageConfigured,
  getPublicObjectUrl: realStorage.getPublicObjectUrl,
  extractObjectPathFromUrl: realStorage.extractObjectPathFromUrl,
  uploadObject: async (objectPath, fileBuffer, mimeType) => {
    storageCalls.uploaded.push({ objectPath, size: fileBuffer.length, mimeType });
    if (storageMode.failUpload) {
      const err = new Error('Không thể tải ảnh lên Storage: Upstream error');
      err.status = 502;
      throw err;
    }
    return realStorage.getPublicObjectUrl(objectPath);
  },
  removeObject: async (objectPath) => {
    storageCalls.removed.push(objectPath);
    if (storageMode.failRemoveOld) {
      throw new Error('Cleanup failed');
    }
  },
};

// Lưu lịch sử truy vấn pool để kiểm tra GET /api/complaints của admin vẫn không bị xung đột
const originalDatabase = require('../src/config/database');
const originalPoolQuery = originalDatabase.pool.query.bind(originalDatabase.pool);
let poolCalls = [];
originalDatabase.pool.query = async (sql, params) => {
  poolCalls.push({ sql, params });
  if (/SELECT role, status FROM users WHERE id = \$1/i.test(sql)) {
    const user = findUserById(params[0]);
    return { rows: user ? [{ role: user.role, status: user.status }] : [] };
  }
  if (/SELECT COUNT\(\*\) AS total FROM/i.test(sql)) {
    return { rows: [{ total: complaints.length }] };
  }
  if (/SELECT \* FROM/i.test(sql)) {
    return { rows: complaints };
  }
  return originalPoolQuery(sql, params);
};

// Gắn các module mô phỏng trước khi nạp Express app thật
const originalLoad = Module._load;
Module._load = function load(request, parent, isMain) {
  if (request === '../repositories/auth.repository') return fakeAuthRepository;
  if (request === '../repositories/complaint.repository') return fakeComplaintRepository;
  if (request === '../utils/supabase-storage') return fakeStorage;
  return originalLoad.call(this, request, parent, isMain);
};

const { generateToken } = require('../src/utils/jwt');
const { extractObjectPathFromUrl } = realStorage;
let app;

// Tạo JWT cho người dùng mô phỏng theo khóa trong bảng users
const tokenFor = (key) => generateToken({ id: users[key].id, role: users[key].role });

// Dựng body multipart/form-data hợp lệ để gửi file ảnh qua HTTP thật
function buildMultipartPayload(parts, boundary = '----TestBoundary123456') {
  const chunks = [];
  for (const part of parts) {
    chunks.push(Buffer.from(`--${boundary}\r\n`, 'utf8'));
    if (part.filename !== undefined) {
      chunks.push(
        Buffer.from(
          `Content-Disposition: form-data; name="${part.name}"; filename="${part.filename}"\r\n` +
            `Content-Type: ${part.contentType}\r\n\r\n`,
          'utf8'
        )
      );
      chunks.push(part.data);
      chunks.push(Buffer.from('\r\n', 'utf8'));
    } else {
      chunks.push(
        Buffer.from(
          `Content-Disposition: form-data; name="${part.name}"\r\n\r\n${part.value}\r\n`,
          'utf8'
        )
      );
    }
  }
  chunks.push(Buffer.from(`--${boundary}--\r\n`, 'utf8'));
  return {
    contentType: `multipart/form-data; boundary=${boundary}`,
    body: Buffer.concat(chunks),
  };
}

// Gửi request multipart/form-data trực tiếp tới server test
async function sendMultipart(path, { token, parts, contentType, rawBody }) {
  const payload = rawBody !== undefined ? { contentType, body: rawBody } : buildMultipartPayload(parts);
  const response = await fetch(app.base + path, {
    method: 'PUT',
    headers: {
      ...(contentType || payload.contentType ? { 'content-type': contentType || payload.contentType } : {}),
      ...(token ? { authorization: `Bearer ${token}` } : {}),
    },
    body: payload.body,
  });
  let json = null;
  try {
    json = await response.json();
  } catch (error) {
    json = null;
  }
  return { status: response.status, json };
}

describe('API khiếu nại: tạo, upload ảnh multipart và xem chi tiết (mock repository + storage)', () => {
  before(async () => {
    app = await t.startApp();
  });

  after(async () => {
    originalDatabase.pool.query = originalPoolQuery;
    Module._load = originalLoad;
    if (app) await app.close();
  });

  beforeEach(() => {
    orders = JSON.parse(JSON.stringify(initialOrders));
    complaints = [];
    complaintImages = [];
    storageCalls = { uploaded: [], removed: [] };
    storageMode = { failUpload: false, failReplaceDb: false, failRemoveOld: false };
    repoMode = { failUpdateDb: false };
    txLog = [];
    poolCalls = [];
  });

  describe('POST /api/complaints', () => {
    it('customer tạo khiếu nại hợp lệ và trả về complaintId cùng status pending', async () => {
      const res = await app.call('POST', '/api/complaints', {
        token: tokenFor('customer1'),
        body: {
          orderId: ORDER_CUST1,
          title: '  Rau bị dập  ',
          content: '  Giao đến nơi thì rau bị dập nhiều lá  ',
        },
      });
      assert.equal(res.status, 201);
      assert.ok(res.json.complaintId);
      assert.equal(res.json.data.id, res.json.complaintId);
      assert.equal(res.json.data.customer_id, CUSTOMER_1_ID);
      assert.equal(res.json.data.order_id, ORDER_CUST1);
      assert.equal(res.json.data.title, 'Rau bị dập');
      assert.equal(res.json.data.content, 'Giao đến nơi thì rau bị dập nhiều lá');
      assert.equal(res.json.data.status, 'pending');
      assert.equal(res.json.data.image_url, null);
      assert.deepEqual(res.json.data.images, []);
      assert.equal(complaints.length, 1);
    });

    it('chặn khi không có JWT, sai role hoặc tài khoản bị khóa', async () => {
      const body = { orderId: ORDER_CUST1, title: 'Lỗi', content: 'Chi tiết lỗi' };
      assert.equal((await app.call('POST', '/api/complaints', { body })).status, 401);
      assert.equal(
        (await app.call('POST', '/api/complaints', { token: tokenFor('merchant'), body })).status,
        403
      );
      assert.equal(
        (await app.call('POST', '/api/complaints', { token: tokenFor('shopper'), body })).status,
        403
      );
      assert.equal(
        (await app.call('POST', '/api/complaints', { token: tokenFor('admin'), body })).status,
        403
      );
      assert.equal(
        (await app.call('POST', '/api/complaints', { token: tokenFor('lockedCustomer'), body })).status,
        403
      );
      assert.equal(complaints.length, 0);
    });

    it('trả 404 khi đơn hàng không tồn tại và 403 khi khiếu nại đơn của khách khác', async () => {
      const notFound = await app.call('POST', '/api/complaints', {
        token: tokenFor('customer1'),
        body: { orderId: ORDER_MISSING, title: 'Lỗi', content: 'Chi tiết lỗi' },
      });
      assert.equal(notFound.status, 404);

      const forbidden = await app.call('POST', '/api/complaints', {
        token: tokenFor('customer1'),
        body: { orderId: ORDER_CUST2, title: 'Lỗi', content: 'Chi tiết lỗi' },
      });
      assert.equal(forbidden.status, 403);
      assert.equal(complaints.length, 0);
    });

    it('chặn thiếu dữ liệu, sai định dạng và các trường định danh/quản trị bị cấm', async () => {
      const badCases = [
        {},
        { orderId: 'bad-uuid', title: 'Tiêu đề', content: 'Nội dung' },
        { orderId: ORDER_CUST1, title: '   ', content: 'Nội dung' },
        { orderId: ORDER_CUST1, title: 'Tiêu đề', content: '' },
        { orderId: ORDER_CUST1, title: 'a'.repeat(201), content: 'Nội dung' },
        { orderId: ORDER_CUST1, title: 'Tiêu đề', content: 'Nội dung', customer_id: CUSTOMER_2_ID },
        { orderId: ORDER_CUST1, title: 'Tiêu đề', content: 'Nội dung', status: 'resolved' },
        { orderId: ORDER_CUST1, title: 'Tiêu đề', content: 'Nội dung', handled_by: ADMIN_ID },
        { orderId: ORDER_CUST1, title: 'Tiêu đề', content: 'Nội dung', processed_at: '2026-12-26T00:00:00Z' },
        { orderId: ORDER_CUST1, title: 'Tiêu đề', content: 'Nội dung', resolution_method: 'refund' },
        { orderId: ORDER_CUST1, title: 'Tiêu đề', content: 'Nội dung', image_url: 'https://evil.test/x.png' },
      ];
      for (const body of badCases) {
        const res = await app.call('POST', '/api/complaints', {
          token: tokenFor('customer1'),
          body,
        });
        assert.equal(res.status, 400, `Expected 400 for ${JSON.stringify(body)}`);
      }
    });
  });

  describe('PUT /api/complaints/:complaintId/image', () => {
    it('upload lần đầu và lần hai thay thế ảnh trên cùng complaintId, không tạo khiếu nại mới và xóa ảnh cũ', async () => {
      const created = await app.call('POST', '/api/complaints', {
        token: tokenFor('customer1'),
        body: { orderId: ORDER_CUST1, title: 'Hàng lỗi', content: 'Mô tả lỗi sản phẩm' },
      });
      const complaintId = created.json.complaintId;

      const firstUpload = await sendMultipart(`/api/complaints/${complaintId}/image`, {
        token: tokenFor('customer1'),
        parts: [{ name: 'image', filename: 'anh1.png', contentType: 'image/png', data: VALID_PNG }],
      });
      assert.equal(firstUpload.status, 200);
      assert.equal(firstUpload.json.complaintId, complaintId);
      assert.match(firstUpload.json.image_url, new RegExp(`/complaints/${complaintId}/.+\\.png$`));
      assert.equal(complaints.length, 1);
      assert.equal(complaintImages.length, 1);
      assert.equal(storageCalls.removed.length, 0);

      const firstPath = extractObjectPathFromUrl(firstUpload.json.image_url, `complaints/${complaintId}/`);
      assert.ok(firstPath);

      const secondUpload = await sendMultipart(`/api/complaints/${complaintId}/image`, {
        token: tokenFor('customer1'),
        parts: [{ name: 'file', filename: 'anh2.jpg', contentType: 'image/jpeg', data: VALID_JPEG }],
      });
      assert.equal(secondUpload.status, 200);
      assert.equal(secondUpload.json.complaintId, complaintId);
      assert.notEqual(secondUpload.json.image_url, firstUpload.json.image_url);
      assert.match(secondUpload.json.image_url, new RegExp(`/complaints/${complaintId}/.+\\.jpg$`));
      assert.equal(complaints.length, 1);
      assert.equal(complaintImages.length, 1);
      assert.deepEqual(storageCalls.removed, [firstPath]);

      const thirdUpload = await sendMultipart(`/api/complaints/${complaintId}/image`, {
        token: tokenFor('customer1'),
        parts: [{ name: 'image', filename: 'anh3.webp', contentType: 'image/webp', data: VALID_WEBP }],
      });
      assert.equal(thirdUpload.status, 200);
      assert.match(thirdUpload.json.image_url, /\.webp$/);
      assert.equal(complaints.length, 1);
      assert.equal(complaintImages.length, 1);
    });

    it('chặn người khác upload ảnh, chặn thiếu/sai complaintId và chặn khiếu nại đã resolved/rejected', async () => {
      const created = await app.call('POST', '/api/complaints', {
        token: tokenFor('customer1'),
        body: { orderId: ORDER_CUST1, title: 'Hàng lỗi', content: 'Mô tả lỗi sản phẩm' },
      });
      const complaintId = created.json.complaintId;

      const otherUser = await sendMultipart(`/api/complaints/${complaintId}/image`, {
        token: tokenFor('customer2'),
        parts: [{ name: 'image', filename: 'anh.png', contentType: 'image/png', data: VALID_PNG }],
      });
      assert.equal(otherUser.status, 403);
      assert.equal(storageCalls.uploaded.length, 0);

      const notFound = await sendMultipart(`/api/complaints/${COMPLAINT_MISSING}/image`, {
        token: tokenFor('customer1'),
        parts: [{ name: 'image', filename: 'anh.png', contentType: 'image/png', data: VALID_PNG }],
      });
      assert.equal(notFound.status, 404);

      const invalidId = await sendMultipart('/api/complaints/not-a-uuid/image', {
        token: tokenFor('customer1'),
        parts: [{ name: 'image', filename: 'anh.png', contentType: 'image/png', data: VALID_PNG }],
      });
      assert.equal(invalidId.status, 400);

      complaints[0].status = 'resolved';
      const closedRes = await sendMultipart(`/api/complaints/${complaintId}/image`, {
        token: tokenFor('customer1'),
        parts: [{ name: 'image', filename: 'anh.png', contentType: 'image/png', data: VALID_PNG }],
      });
      assert.equal(closedRes.status, 409);
      assert.equal(storageCalls.uploaded.length, 0);
    });

    it('từ chối không có file, sai MIME type, MIME giả mạo và vượt quá giới hạn 5MB', async () => {
      const created = await app.call('POST', '/api/complaints', {
        token: tokenFor('customer1'),
        body: { orderId: ORDER_CUST1, title: 'Hàng lỗi', content: 'Mô tả lỗi sản phẩm' },
      });
      const complaintId = created.json.complaintId;

      const noFile = await sendMultipart(`/api/complaints/${complaintId}/image`, {
        token: tokenFor('customer1'),
        parts: [{ name: 'note', value: 'không có ảnh' }],
      });
      assert.equal(noFile.status, 400);

      const wrongContentType = await sendMultipart(`/api/complaints/${complaintId}/image`, {
        token: tokenFor('customer1'),
        contentType: 'application/json',
        rawBody: Buffer.from('{}'),
      });
      assert.equal(wrongContentType.status, 415);

      const wrongMime = await sendMultipart(`/api/complaints/${complaintId}/image`, {
        token: tokenFor('customer1'),
        parts: [{ name: 'image', filename: 'script.txt', contentType: 'text/plain', data: Buffer.from('hello') }],
      });
      assert.equal(wrongMime.status, 415);

      const spoofedMime = await sendMultipart(`/api/complaints/${complaintId}/image`, {
        token: tokenFor('customer1'),
        parts: [
          { name: 'image', filename: 'fake.jpg', contentType: 'image/jpeg', data: Buffer.from('<html>evil</html>') },
        ],
      });
      assert.equal(spoofedMime.status, 400);

      const oversized = await sendMultipart(`/api/complaints/${complaintId}/image`, {
        token: tokenFor('customer1'),
        parts: [
          {
            name: 'image',
            filename: 'big.png',
            contentType: 'image/png',
            data: Buffer.concat([VALID_PNG, Buffer.alloc(5 * 1024 * 1024)]),
          },
        ],
      });
      assert.equal(oversized.status, 413);
      assert.equal(storageCalls.uploaded.length, 0);
    });

    it('xử lý lỗi Storage (502) và xóa file mồ côi khi cập nhật database thất bại', async () => {
      const created = await app.call('POST', '/api/complaints', {
        token: tokenFor('customer1'),
        body: { orderId: ORDER_CUST1, title: 'Hàng lỗi', content: 'Mô tả lỗi sản phẩm' },
      });
      const complaintId = created.json.complaintId;

      storageMode.failUpload = true;
      const storageFail = await sendMultipart(`/api/complaints/${complaintId}/image`, {
        token: tokenFor('customer1'),
        parts: [{ name: 'image', filename: 'anh.png', contentType: 'image/png', data: VALID_PNG }],
      });
      assert.equal(storageFail.status, 502);
      assert.equal(complaintImages.length, 0);

      storageMode.failUpload = false;
      storageMode.failReplaceDb = true;
      const dbFail = await sendMultipart(`/api/complaints/${complaintId}/image`, {
        token: tokenFor('customer1'),
        parts: [{ name: 'image', filename: 'anh.png', contentType: 'image/png', data: VALID_PNG }],
      });
      assert.equal(dbFail.status, 500);
      assert.equal(complaintImages.length, 0);
      assert.equal(storageCalls.removed.length, 1);
      assert.equal(storageCalls.removed[0], storageCalls.uploaded[storageCalls.uploaded.length - 1].objectPath);
    });
  });

  describe('GET /api/complaints/:id và giữ nguyên GET /api/complaints (Admin)', () => {
    it('admin và chủ sở hữu xem được chi tiết; khách khác, role sai hoặc thiếu JWT bị chặn', async () => {
      const created = await app.call('POST', '/api/complaints', {
        token: tokenFor('customer1'),
        body: { orderId: ORDER_CUST1, title: 'Thiếu hàng', content: 'Giao thiếu 1 bó rau' },
      });
      const complaintId = created.json.complaintId;

      const uploaded = await sendMultipart(`/api/complaints/${complaintId}/image`, {
        token: tokenFor('customer1'),
        parts: [{ name: 'image', filename: 'proof.png', contentType: 'image/png', data: VALID_PNG }],
      });
      assert.equal(uploaded.status, 200);

      const ownerRes = await app.call('GET', `/api/complaints/${complaintId}`, {
        token: tokenFor('customer1'),
      });
      assert.equal(ownerRes.status, 200);
      assert.equal(ownerRes.json.data.id, complaintId);
      assert.equal(ownerRes.json.data.image_url, uploaded.json.image_url);
      assert.equal(ownerRes.json.data.images.length, 1);
      assert.equal(ownerRes.json.data.order.market_name, 'Chợ Bến Thành');
      assert.equal(JSON.stringify(ownerRes.json).includes('password'), false);

      const adminRes = await app.call('GET', `/api/complaints/${complaintId}`, {
        token: tokenFor('admin'),
      });
      assert.equal(adminRes.status, 200);
      assert.equal(adminRes.json.data.id, complaintId);

      assert.equal(
        (await app.call('GET', `/api/complaints/${complaintId}`, { token: tokenFor('customer2') })).status,
        403
      );
      assert.equal(
        (await app.call('GET', `/api/complaints/${complaintId}`, { token: tokenFor('merchant') })).status,
        403
      );
      assert.equal(
        (await app.call('GET', `/api/complaints/${complaintId}`, { token: tokenFor('shopper') })).status,
        403
      );
      assert.equal((await app.call('GET', `/api/complaints/${complaintId}`)).status, 401);
      assert.equal(
        (await app.call('GET', `/api/complaints/${COMPLAINT_MISSING}`, { token: tokenFor('admin') })).status,
        404
      );
      assert.equal(
        (await app.call('GET', '/api/complaints/invalid-uuid', { token: tokenFor('admin') })).status,
        400
      );
    });

    it('giữ nguyên API GET /api/complaints cho admin và không xung đột route', async () => {
      const adminListRes = await app.call('GET', '/api/complaints?page=1&limit=10', {
        token: tokenFor('admin'),
      });
      assert.equal(adminListRes.status, 200);
      assert.ok(Array.isArray(adminListRes.json.data));
      assert.ok(adminListRes.json.pagination);

      const customerListRes = await app.call('GET', '/api/complaints', {
        token: tokenFor('customer1'),
      });
      assert.equal(customerListRes.status, 403);
    });
  });

  describe('Luồng Admin/BQL xử lý khiếu nại', () => {
    it('admin xem danh sách có phân trang, lọc trạng thái/category/mã đơn hàng và chặn người không có quyền', async () => {
      const c1 = await app.call('POST', '/api/complaints', {
        token: tokenFor('customer1'),
        body: { orderId: ORDER_CUST1, title: 'Rau bị héo', content: 'Rau muống không tươi' },
      });
      const c2 = await app.call('POST', '/api/complaints', {
        token: tokenFor('customer2'),
        body: { orderId: ORDER_CUST2, title: 'Giao trễ', content: 'Trễ 30 phút' },
      });
      const id1 = c1.json.complaintId;
      const id2 = c2.json.complaintId;

      await sendMultipart(`/api/complaints/${id1}/image`, {
        token: tokenFor('customer1'),
        parts: [{ name: 'image', filename: 'rau.png', contentType: 'image/png', data: VALID_PNG }],
      });
      await app.call('PATCH', `/api/complaints/${id1}/accept`, { token: tokenFor('admin') });
      await app.call('PATCH', `/api/complaints/${id1}`, {
        token: tokenFor('admin'),
        body: { category: 'quality' },
      });

      const listAll = await app.call('GET', '/api/complaints?page=1&limit=1', {
        token: tokenFor('admin'),
      });
      assert.equal(listAll.status, 200);
      assert.equal(listAll.json.data.length, 1);
      assert.equal(listAll.json.pagination.total, 2);
      assert.equal(listAll.json.pagination.totalPages, 2);
      assert.equal(JSON.stringify(listAll.json).includes('password'), false);

      const byStatus = await app.call('GET', '/api/complaints?status=processing', {
        token: tokenFor('admin'),
      });
      assert.equal(byStatus.status, 200);
      assert.equal(byStatus.json.data.length, 1);
      assert.equal(byStatus.json.data[0].id, id1);
      assert.equal(byStatus.json.data[0].category, 'quality');
      assert.equal(byStatus.json.data[0].customer_name, 'Khach 1');
      assert.equal(byStatus.json.data[0].handler_name, 'Admin BQL');
      assert.equal(byStatus.json.data[0].image_count, 1);
      assert.ok(byStatus.json.data[0].image_url);

      const byCategory = await app.call('GET', '/api/complaints?category=quality', {
        token: tokenFor('admin'),
      });
      assert.equal(byCategory.status, 200);
      assert.equal(byCategory.json.data.length, 1);
      assert.equal(byCategory.json.data[0].id, id1);

      const byOrderSearch = await app.call('GET', `/api/complaints?search=${ORDER_CUST2.slice(0, 8)}`, {
        token: tokenFor('admin'),
      });
      assert.equal(byOrderSearch.status, 200);
      assert.equal(byOrderSearch.json.data.length, 1);
      assert.equal(byOrderSearch.json.data[0].id, id2);

      const byStatusAll = await app.call('GET', '/api/complaints?status=all', {
        token: tokenFor('admin'),
      });
      assert.equal(byStatusAll.status, 200);
      assert.equal(byStatusAll.json.data.length, 2);

      assert.equal((await app.call('GET', '/api/complaints?status=unknown', { token: tokenFor('admin') })).status, 400);
      assert.equal((await app.call('GET', '/api/complaints?orderId=bad-uuid', { token: tokenFor('admin') })).status, 400);
      assert.equal((await app.call('GET', '/api/complaints')).status, 401);
      assert.equal((await app.call('GET', '/api/complaints', { token: tokenFor('merchant') })).status, 403);
      assert.equal((await app.call('GET', '/api/complaints', { token: tokenFor('shopper') })).status, 403);
      assert.equal((await app.call('GET', '/api/complaints', { token: tokenFor('lockedAdmin') })).status, 403);
    });

    it('admin đi đủ luồng tiếp nhận -> phân loại & hướng xử lý -> phản hồi -> đóng resolved và giữ nguyên đơn hàng', async () => {
      const created = await app.call('POST', '/api/complaints', {
        token: tokenFor('customer1'),
        body: { orderId: ORDER_CUST1, title: 'Thiếu hàng', content: 'Thiếu 1 bó rau cải' },
      });
      const id = created.json.complaintId;

      const accepted = await app.call('PATCH', `/api/complaints/${id}/accept`, {
        token: tokenFor('admin'),
      });
      assert.equal(accepted.status, 200);
      assert.equal(accepted.json.data.status, 'processing');
      assert.equal(accepted.json.data.handled_by, ADMIN_ID);
      assert.equal(accepted.json.data.handler.full_name, 'Admin BQL');
      assert.ok(accepted.json.data.processed_at);
      assert.equal(accepted.json.data.resolved_at, null);
      assert.equal(accepted.json.data.customer.full_name, 'Khach 1');

      const acceptAgain = await app.call('PATCH', `/api/complaints/${id}/accept`, {
        token: tokenFor('admin'),
      });
      assert.equal(acceptAgain.status, 409);

      const handled = await app.call('PATCH', `/api/complaints/${id}`, {
        token: tokenFor('admin'),
        body: {
          category: 'missing_item',
          resolution_method: 'Hoàn tiền phần thiếu',
          admin_response: 'BQL đã xác minh và đang hoàn tiền.',
        },
      });
      assert.equal(handled.status, 200);
      assert.equal(handled.json.data.status, 'processing');
      assert.equal(handled.json.data.category, 'missing_item');
      assert.equal(handled.json.data.resolution_method, 'Hoàn tiền phần thiếu');
      assert.equal(handled.json.data.admin_response, 'BQL đã xác minh và đang hoàn tiền.');

      const resolved = await app.call('PATCH', `/api/complaints/${id}/status`, {
        token: tokenFor('admin'),
        body: { status: 'resolved' },
      });
      assert.equal(resolved.status, 200);
      assert.equal(resolved.json.data.status, 'resolved');
      assert.ok(resolved.json.data.resolved_at);

      // Không được tự động thay đổi trạng thái đơn hàng hay thanh toán
      assert.equal(orders[ORDER_CUST1].status, 'completed');
      assert.equal(orders[ORDER_CUST1].payment_status, 'paid');

      // Không được sửa đổi hay chuyển trạng thái sau khi đã đóng
      assert.equal(
        (
          await app.call('PATCH', `/api/complaints/${id}`, {
            token: tokenFor('admin'),
            body: { admin_response: 'Cố sửa lại' },
          })
        ).status,
        409
      );
      assert.equal(
        (
          await app.call('PATCH', `/api/complaints/${id}/status`, {
            token: tokenFor('admin'),
            body: { status: 'processing' },
          })
        ).status,
        409
      );
      assert.equal(
        (await app.call('PATCH', `/api/complaints/${id}/accept`, { token: tokenFor('admin') })).status,
        409
      );
    });

    it('kiểm tra quy tắc chuyển đổi trạng thái, từ chối thiếu dữ liệu đóng và chặn khiếu nại rejected chỉnh sửa tiếp', async () => {
      const c1 = await app.call('POST', '/api/complaints', {
        token: tokenFor('customer1'),
        body: { orderId: ORDER_CUST1, title: 'Cần kiểm tra', content: 'Mô tả' },
      });
      const id1 = c1.json.complaintId;

      // Không được nhảy thẳng pending -> resolved mà chưa tiếp nhận
      const skipAccept = await app.call('PATCH', `/api/complaints/${id1}/status`, {
        token: tokenFor('admin'),
        body: {
          status: 'resolved',
          resolution_method: 'Đổi hàng',
          admin_response: 'Đã xong',
        },
      });
      assert.equal(skipAccept.status, 409);

      // Đóng resolved khi thiếu resolution_method / admin_response phải trả 400
      await app.call('PATCH', `/api/complaints/${id1}/accept`, { token: tokenFor('admin') });
      const missingFields = await app.call('PATCH', `/api/complaints/${id1}/status`, {
        token: tokenFor('admin'),
        body: { status: 'resolved' },
      });
      assert.equal(missingFields.status, 400);

      // Từ chối khiếu nại pending không có admin_response phải trả 400
      const rejectMissingReason = await app.call('PATCH', `/api/complaints/${id1}/status`, {
        token: tokenFor('admin'),
        body: { status: 'rejected' },
      });
      assert.equal(rejectMissingReason.status, 400);

      const rejected = await app.call('PATCH', `/api/complaints/${id1}/status`, {
        token: tokenFor('admin'),
        body: {
          status: 'rejected',
          admin_response: 'Không đủ bằng chứng xác minh khiếu nại.',
        },
      });
      assert.equal(rejected.status, 200);
      assert.equal(rejected.json.data.status, 'rejected');
      assert.ok(rejected.json.data.resolved_at);

      assert.equal(
        (
          await app.call('PATCH', `/api/complaints/${id1}`, {
            token: tokenFor('admin'),
            body: { category: 'spam' },
          })
        ).status,
        409
      );
    });

    it('chặn customer/merchant/shopper xử lý, chặn ID không tồn tại và dữ liệu không hợp lệ', async () => {
      const created = await app.call('POST', '/api/complaints', {
        token: tokenFor('customer1'),
        body: { orderId: ORDER_CUST1, title: 'Lỗi', content: 'Chi tiết' },
      });
      const id = created.json.complaintId;

      for (const role of ['customer1', 'merchant', 'shopper', 'lockedAdmin']) {
        assert.equal(
          (await app.call('PATCH', `/api/complaints/${id}/accept`, { token: tokenFor(role) })).status,
          403
        );
        assert.equal(
          (
            await app.call('PATCH', `/api/complaints/${id}`, {
              token: tokenFor(role),
              body: { category: 'quality' },
            })
          ).status,
          403
        );
        assert.equal(
          (
            await app.call('PATCH', `/api/complaints/${id}/status`, {
              token: tokenFor(role),
              body: { status: 'processing' },
            })
          ).status,
          403
        );
      }

      assert.equal(
        (await app.call('PATCH', `/api/complaints/${COMPLAINT_MISSING}/accept`, { token: tokenFor('admin') })).status,
        404
      );
      assert.equal(
        (await app.call('PATCH', `/api/complaints/${COMPLAINT_MISSING}`, { token: tokenFor('admin'), body: { category: 'other' } })).status,
        404
      );
      assert.equal(
        (await app.call('PATCH', `/api/complaints/${COMPLAINT_MISSING}/status`, { token: tokenFor('admin'), body: { status: 'processing' } })).status,
        404
      );
      assert.equal(
        (await app.call('PATCH', '/api/complaints/invalid-uuid/accept', { token: tokenFor('admin') })).status,
        400
      );

      const badBodies = [
        { path: `/api/complaints/${id}/accept`, body: { status: 'processing' } },
        { path: `/api/complaints/${id}`, body: {} },
        { path: `/api/complaints/${id}`, body: { category: '   ' } },
        { path: `/api/complaints/${id}`, body: { category: 'a'.repeat(101) } },
        { path: `/api/complaints/${id}`, body: { status: 'resolved' } },
        { path: `/api/complaints/${id}`, body: { handled_by: ADMIN_ID } },
        { path: `/api/complaints/${id}`, body: { admin_response: 'a', adminResponse: 'b' } },
        { path: `/api/complaints/${id}/status`, body: { status: 'closed' } },
        { path: `/api/complaints/${id}/status`, body: { status: 'processing', resolved_at: '2026-12-30T00:00:00Z' } },
      ];
      for (const bad of badBodies) {
        const res = await app.call('PATCH', bad.path, { token: tokenFor('admin'), body: bad.body });
        assert.equal(res.status, 400, `Expected 400 for ${bad.path} ${JSON.stringify(bad.body)}`);
      }
    });

    it('rollback transaction khi cập nhật database thất bại và không làm thay đổi trạng thái cũ', async () => {
      const created = await app.call('POST', '/api/complaints', {
        token: tokenFor('customer1'),
        body: { orderId: ORDER_CUST1, title: 'Lỗi DB', content: 'Kiểm tra rollback' },
      });
      const id = created.json.complaintId;

      repoMode.failUpdateDb = true;
      txLog = [];
      const res = await app.call('PATCH', `/api/complaints/${id}/accept`, {
        token: tokenFor('admin'),
      });
      assert.equal(res.status, 500);
      assert.deepEqual(txLog, ['BEGIN', 'ROLLBACK']);
      assert.equal(complaints[0].status, 'pending');
      assert.equal(complaints[0].handled_by, null);
      assert.equal(complaints[0].processed_at, null);
    });
  });

  describe('Câu SQL parameterized của complaint.repository.js', () => {
    it('dùng parameterized SQL đúng tên bảng complaints và complaint_images, không cập nhật bảng orders', async () => {
      const realRepo = require('../src/repositories/complaint.repository');
      const captured = [];
      const mockDb = {
        query: async (sql, params) => {
          captured.push({ sql, params });
          if (/SELECT COUNT\(\*\) AS total/i.test(sql)) return { rows: [{ total: 1 }] };
          if (/DELETE FROM complaint_images/i.test(sql)) return { rows: [] };
          return { rows: [{ id: '1', image_url: 'https://x/y.png' }] };
        },
      };

      await realRepo.createComplaint(
        { orderId: ORDER_CUST1, customerId: CUSTOMER_1_ID, title: 'T', content: 'C' },
        mockDb
      );
      assert.match(captured[0].sql, /INSERT INTO complaints/i);
      assert.deepEqual(captured[0].params, [ORDER_CUST1, CUSTOMER_1_ID, 'T', 'C']);

      captured.length = 0;
      await realRepo.findComplaints(
        { status: 'processing', category: 'quality', search: '50%_off', page: 2, limit: 10 },
        mockDb
      );
      assert.match(captured[0].sql, /SELECT COUNT\(\*\) AS total/i);
      assert.match(captured[1].sql, /ORDER BY c\.created_at DESC/i);
      assert.match(captured[1].sql, /ESCAPE '\\'/i);
      assert.equal(captured[1].params.includes('%50\\%\\_off%'), true);
      assert.equal(captured[1].params.includes('processing'), true);
      assert.equal(captured[1].params.includes('quality'), true);
      assert.equal(captured[1].params[captured[1].params.length - 2], 10);
      assert.equal(captured[1].params[captured[1].params.length - 1], 10);

      captured.length = 0;
      await realRepo.updateComplaintRecord(
        COMPLAINT_MISSING,
        {
          status: 'resolved',
          category: 'quality',
          resolution_method: 'Hoàn tiền',
          admin_response: 'Đã xử lý',
          handled_by: ADMIN_ID,
          markProcessed: true,
          markResolved: true,
        },
        mockDb
      );
      assert.match(captured[0].sql, /UPDATE complaints/i);
      assert.doesNotMatch(captured[0].sql, /UPDATE orders/i);
      assert.match(captured[0].sql, /COALESCE\(processed_at, NOW\(\)\)/i);
      assert.match(captured[0].sql, /resolved_at = NOW\(\)/i);
      assert.deepEqual(captured[0].params, [
        'resolved',
        'quality',
        'Hoàn tiền',
        'Đã xử lý',
        ADMIN_ID,
        COMPLAINT_MISSING,
      ]);

      captured.length = 0;
      await realRepo.replaceComplaintImage(COMPLAINT_MISSING, 'https://x/new.png', mockDb);
      assert.match(captured[0].sql, /SELECT id, image_url\s+FROM complaint_images/i);
      assert.match(captured[1].sql, /DELETE FROM complaint_images/i);
      assert.match(captured[2].sql, /INSERT INTO complaint_images/i);
      assert.deepEqual(captured[2].params, [COMPLAINT_MISSING, 'https://x/new.png']);
    });
  });
});
