// multipart.js
// Tiện ích phân tích yêu cầu multipart/form-data và kiểm tra ảnh tải lên không cần thư viện ngoài

const MAX_IMAGE_SIZE_BYTES = 5 * 1024 * 1024;
const MULTIPART_OVERHEAD_BYTES = 64 * 1024;

const MIME_TO_EXTENSION = {
  'image/jpeg': 'jpg',
  'image/png': 'png',
  'image/webp': 'webp',
};

// Tạo đối tượng lỗi HTTP cho bước đọc và kiểm tra tệp tải lên
function createUploadError(message, status, code) {
  const error = new Error(message);
  error.status = status;
  error.code = code;
  return error;
}

// Kiểm tra chữ ký byte đầu của ảnh có khớp với định dạng MIME khai báo hay không
function hasValidImageSignature(buffer, mimeType) {
  if (!Buffer.isBuffer(buffer)) {
    return false;
  }
  if (mimeType === 'image/jpeg') {
    return buffer.length >= 3 && buffer[0] === 0xff && buffer[1] === 0xd8 && buffer[2] === 0xff;
  }
  if (mimeType === 'image/png') {
    return (
      buffer.length >= 8 &&
      buffer.subarray(0, 8).equals(Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]))
    );
  }
  if (mimeType === 'image/webp') {
    return (
      buffer.length >= 12 &&
      buffer.toString('ascii', 0, 4) === 'RIFF' &&
      buffer.toString('ascii', 8, 12) === 'WEBP'
    );
  }
  return false;
}

// Tách boundary từ header Content-Type của yêu cầu multipart/form-data
function extractBoundary(contentTypeHeader) {
  if (typeof contentTypeHeader !== 'string') {
    return null;
  }
  const match = /;\s*boundary=(?:"([^"]+)"|([^;\s]+))/i.exec(contentTypeHeader);
  if (!match) {
    return null;
  }
  const boundary = (match[1] || match[2] || '').trim();
  if (!boundary || boundary.length > 200) {
    return null;
  }
  return boundary;
}

// Đọc toàn bộ body của request theo dạng Buffer với giới hạn dung lượng tối đa
function readRequestBuffer(req, maxBytes) {
  return new Promise((resolve, reject) => {
    const contentLengthHeader = req.headers['content-length'];
    if (contentLengthHeader !== undefined) {
      const contentLength = Number(contentLengthHeader);
      if (Number.isFinite(contentLength) && contentLength > maxBytes) {
        return reject(createUploadError('Dung lượng ảnh vượt quá giới hạn 5MB', 413, 'FILE_TOO_LARGE'));
      }
    }

    const chunks = [];
    let totalBytes = 0;
    let settled = false;

    req.on('data', (chunk) => {
      if (settled) {
        return;
      }
      totalBytes += chunk.length;
      if (totalBytes > maxBytes) {
        settled = true;
        req.pause();
        reject(createUploadError('Dung lượng ảnh vượt quá giới hạn 5MB', 413, 'FILE_TOO_LARGE'));
        return;
      }
      chunks.push(chunk);
    });

    req.on('end', () => {
      if (!settled) {
        settled = true;
        resolve(Buffer.concat(chunks, totalBytes));
      }
    });

    req.on('error', (error) => {
      if (!settled) {
        settled = true;
        reject(error);
      }
    });
  });
}

// Phân tích các header của một phần dữ liệu trong gói multipart
function parsePartHeaders(headerText) {
  const headers = {};
  const lines = headerText.split(/\r\n/);
  for (const line of lines) {
    const separatorIndex = line.indexOf(':');
    if (separatorIndex === -1) {
      continue;
    }
    const name = line.slice(0, separatorIndex).trim().toLowerCase();
    const value = line.slice(separatorIndex + 1).trim();
    headers[name] = value;
  }
  return headers;
}

// Tách danh sách các phần tệp và trường văn bản được gửi lên từ buffer multipart/form-data
function parseMultipartParts(bodyBuffer, boundary) {
  const delimiter = Buffer.from(`--${boundary}`);
  const headerSeparator = Buffer.from('\r\n\r\n');
  const files = [];
  const fields = {};

  let position = bodyBuffer.indexOf(delimiter);
  if (position === -1) {
    throw createUploadError('Dữ liệu multipart/form-data không hợp lệ', 400, 'INVALID_MULTIPART');
  }

  while (position !== -1) {
    position += delimiter.length;

    // Gặp dấu kết thúc gói multipart (--boundary--)
    if (
      bodyBuffer[position] === 0x2d &&
      bodyBuffer[position + 1] === 0x2d
    ) {
      break;
    }

    // Bỏ qua CRLF ngay sau boundary
    if (bodyBuffer[position] === 0x0d && bodyBuffer[position + 1] === 0x0a) {
      position += 2;
    }

    const nextBoundaryIndex = bodyBuffer.indexOf(delimiter, position);
    if (nextBoundaryIndex === -1) {
      break;
    }

    let partEnd = nextBoundaryIndex;
    // Loại bỏ CRLF ngay trước boundary kế tiếp
    if (
      partEnd >= 2 &&
      bodyBuffer[partEnd - 2] === 0x0d &&
      bodyBuffer[partEnd - 1] === 0x0a
    ) {
      partEnd -= 2;
    }

    const partBuffer = bodyBuffer.subarray(position, partEnd);
    const headerEndIndex = partBuffer.indexOf(headerSeparator);
    if (headerEndIndex === -1) {
      position = nextBoundaryIndex;
      continue;
    }

    const headerText = partBuffer.subarray(0, headerEndIndex).toString('utf8');
    const contentBuffer = partBuffer.subarray(headerEndIndex + headerSeparator.length);
    const headers = parsePartHeaders(headerText);
    const disposition = headers['content-disposition'] || '';

    const fieldMatch = /;\s*name="([^"]*)"/i.exec(disposition);
    const filenameMatch = /;\s*filename="([^"]*)"/i.exec(disposition);
    const fieldName = fieldMatch ? fieldMatch[1] : '';

    if (filenameMatch !== null) {
      const rawMime = (headers['content-type'] || '').split(';')[0].trim().toLowerCase();
      files.push({
        fieldName,
        originalName: filenameMatch[1],
        mimeType: rawMime,
        buffer: contentBuffer,
      });
    } else if (fieldName) {
      fields[fieldName] = contentBuffer.toString('utf8');
    }

    position = nextBoundaryIndex;
  }

  return { files, fields };
}

// Tách danh sách các phần tệp được gửi lên từ buffer multipart/form-data
function parseMultipartFiles(bodyBuffer, boundary) {
  return parseMultipartParts(bodyBuffer, boundary).files;
}

// Kiểm tra và chuẩn hóa thông tin tệp ảnh tải lên
function validateImageFile(file) {
  if (file.buffer.length === 0) {
    throw createUploadError('File ảnh không được rỗng', 400, 'EMPTY_FILE');
  }

  if (file.buffer.length > MAX_IMAGE_SIZE_BYTES) {
    throw createUploadError('Dung lượng ảnh vượt quá giới hạn 5MB', 413, 'FILE_TOO_LARGE');
  }

  const extension = MIME_TO_EXTENSION[file.mimeType];
  if (!extension) {
    throw createUploadError('Chỉ chấp nhận ảnh JPG, PNG hoặc WEBP', 415, 'INVALID_IMAGE_TYPE');
  }

  if (!hasValidImageSignature(file.buffer, file.mimeType)) {
    throw createUploadError('Nội dung tệp không khớp định dạng ảnh', 400, 'INVALID_IMAGE_CONTENT');
  }

  return {
    buffer: file.buffer,
    mimeType: file.mimeType,
    extension,
    originalName: file.originalName,
    size: file.buffer.length,
  };
}

// Middleware hỗ trợ JSON hoặc multipart/form-data kèm tối đa 1 ảnh minh chứng không bắt buộc
async function parseOptionalImageMultipart(req, res, next) {
  try {
    const contentType = req.headers['content-type'] || '';
    if (!/^multipart\/form-data\b/i.test(contentType)) {
      return next();
    }

    const boundary = extractBoundary(contentType);
    if (!boundary) {
      return next(
        createUploadError('Thiếu hoặc sai boundary trong multipart/form-data', 400, 'INVALID_MULTIPART')
      );
    }

    const bodyBuffer = await readRequestBuffer(req, MAX_IMAGE_SIZE_BYTES + MULTIPART_OVERHEAD_BYTES);
    if (bodyBuffer.length === 0) {
      return next(createUploadError('Dữ liệu multipart/form-data không được rỗng', 400, 'INVALID_MULTIPART'));
    }

    const { files, fields } = parseMultipartParts(bodyBuffer, boundary);
    if (files.length > 1) {
      return next(createUploadError('Chỉ được phép tải lên tối đa một file ảnh minh chứng', 400, 'TOO_MANY_FILES'));
    }

    req.body = fields;
    if (files.length === 1) {
      req.uploadedImage = validateImageFile(files[0]);
    }

    return next();
  } catch (error) {
    return next(error);
  }
}

// Middleware nhận đúng một file ảnh qua multipart/form-data và kiểm tra MIME, chữ ký ảnh, dung lượng
async function parseSingleImageUpload(req, res, next) {
  try {
    const contentType = req.headers['content-type'] || '';
    if (!/^multipart\/form-data\b/i.test(contentType)) {
      return next(
        createUploadError('Yêu cầu phải sử dụng multipart/form-data', 415, 'UNSUPPORTED_MEDIA_TYPE')
      );
    }

    const boundary = extractBoundary(contentType);
    if (!boundary) {
      return next(
        createUploadError('Thiếu hoặc sai boundary trong multipart/form-data', 400, 'INVALID_MULTIPART')
      );
    }

    const bodyBuffer = await readRequestBuffer(req, MAX_IMAGE_SIZE_BYTES + MULTIPART_OVERHEAD_BYTES);
    if (bodyBuffer.length === 0) {
      return next(createUploadError('Vui lòng chọn file ảnh để tải lên', 400, 'FILE_REQUIRED'));
    }

    const files = parseMultipartFiles(bodyBuffer, boundary);
    if (files.length === 0) {
      return next(createUploadError('Vui lòng chọn file ảnh để tải lên', 400, 'FILE_REQUIRED'));
    }

    if (files.length > 1) {
      return next(createUploadError('Chỉ được phép tải lên một file ảnh mỗi lần', 400, 'TOO_MANY_FILES'));
    }

    const file = files[0];
    if (file.buffer.length === 0) {
      return next(createUploadError('File ảnh không được rỗng', 400, 'EMPTY_FILE'));
    }

    if (file.buffer.length > MAX_IMAGE_SIZE_BYTES) {
      return next(createUploadError('Dung lượng ảnh vượt quá giới hạn 5MB', 413, 'FILE_TOO_LARGE'));
    }

    const extension = MIME_TO_EXTENSION[file.mimeType];
    if (!extension) {
      return next(
        createUploadError('Chỉ chấp nhận ảnh JPG, PNG hoặc WEBP', 415, 'INVALID_IMAGE_TYPE')
      );
    }

    if (!hasValidImageSignature(file.buffer, file.mimeType)) {
      return next(
        createUploadError('Nội dung tệp không khớp định dạng ảnh', 400, 'INVALID_IMAGE_CONTENT')
      );
    }

    req.uploadedImage = {
      buffer: file.buffer,
      mimeType: file.mimeType,
      extension,
      originalName: file.originalName,
      size: file.buffer.length,
    };

    return next();
  } catch (error) {
    return next(error);
  }
}

module.exports = {
  MAX_IMAGE_SIZE_BYTES,
  MIME_TO_EXTENSION,
  hasValidImageSignature,
  extractBoundary,
  parseMultipartParts,
  parseMultipartFiles,
  parseSingleImageUpload,
  parseOptionalImageMultipart,
};
