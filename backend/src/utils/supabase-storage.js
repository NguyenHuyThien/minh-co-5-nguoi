// supabase-storage.js
// Tiện ích tải lên, tạo đường dẫn công khai và xóa tệp trên Supabase Storage

const { config } = require('../config/env');

// Kiểm tra cấu hình Supabase Storage đã đầy đủ trước khi gọi API
function assertStorageConfigured() {
  if (!config.SUPABASE_URL || !config.SUPABASE_SECRET_KEY) {
    const error = new Error('Backend chưa cấu hình SUPABASE_URL hoặc SUPABASE_SECRET_KEY');
    error.status = 500;
    error.code = 'STORAGE_NOT_CONFIGURED';
    throw error;
  }
}

// Mã hóa từng đoạn đường dẫn object trên Supabase Storage để giữ nguyên dấu gạch chéo
function encodeObjectPath(objectPath) {
  return objectPath.split('/').map(encodeURIComponent).join('/');
}

// Tạo URL công khai cho tệp đã tải lên Supabase Storage
function getPublicObjectUrl(objectPath) {
  const baseUrl = config.SUPABASE_URL.replace(/\/$/, '');
  return `${baseUrl}/storage/v1/object/public/${config.STORAGE_BUCKET}/${encodeObjectPath(objectPath)}`;
}

// Tách đường dẫn object nội bộ từ URL công khai nếu URL thuộc đúng bucket hiện tại và tiền tố cho phép
function extractObjectPathFromUrl(publicUrl, requiredPrefix = '') {
  if (typeof publicUrl !== 'string' || !publicUrl.trim() || !config.SUPABASE_URL) {
    return null;
  }

  const baseUrl = config.SUPABASE_URL.replace(/\/$/, '');
  const marker = `${baseUrl}/storage/v1/object/public/${config.STORAGE_BUCKET}/`;
  if (!publicUrl.startsWith(marker)) {
    return null;
  }

  const rawPath = publicUrl.slice(marker.length).split('?')[0].split('#')[0];
  let decodedPath;
  try {
    decodedPath = rawPath.split('/').map(decodeURIComponent).join('/');
  } catch (error) {
    return null;
  }

  if (!decodedPath || decodedPath.includes('..') || decodedPath.startsWith('/')) {
    return null;
  }

  if (requiredPrefix && !decodedPath.startsWith(requiredPrefix)) {
    return null;
  }

  return decodedPath;
}

// Tải dữ liệu nhị phân của ảnh lên Supabase Storage
async function uploadObject(objectPath, fileBuffer, mimeType) {
  assertStorageConfigured();

  const baseUrl = config.SUPABASE_URL.replace(/\/$/, '');
  const url = `${baseUrl}/storage/v1/object/${config.STORAGE_BUCKET}/${encodeObjectPath(objectPath)}`;
  const response = await fetch(url, {
    method: 'POST',
    headers: {
      apikey: config.SUPABASE_SECRET_KEY,
      'Content-Type': mimeType,
      'x-upsert': 'false',
      'cache-control': '3600',
    },
    body: fileBuffer,
  });

  if (!response.ok) {
    const detail = await response.text();
    const error = new Error(`Không thể tải ảnh lên Storage: ${detail}`);
    error.status = response.status >= 500 ? 502 : 400;
    error.code = 'STORAGE_UPLOAD_FAILED';
    throw error;
  }

  return getPublicObjectUrl(objectPath);
}

// Xóa tệp khỏi Supabase Storage theo đường dẫn object
async function removeObject(objectPath) {
  assertStorageConfigured();

  const baseUrl = config.SUPABASE_URL.replace(/\/$/, '');
  const url = `${baseUrl}/storage/v1/object/${config.STORAGE_BUCKET}/${encodeObjectPath(objectPath)}`;
  const response = await fetch(url, {
    method: 'DELETE',
    headers: {
      apikey: config.SUPABASE_SECRET_KEY,
    },
  });

  if (!response.ok && response.status !== 404) {
    const detail = await response.text();
    const error = new Error(`Không thể xóa ảnh trên Storage: ${detail}`);
    error.status = 502;
    error.code = 'STORAGE_DELETE_FAILED';
    throw error;
  }
}

module.exports = {
  assertStorageConfigured,
  getPublicObjectUrl,
  extractObjectPathFromUrl,
  uploadObject,
  removeObject,
};
