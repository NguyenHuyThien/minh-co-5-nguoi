import 'dart:typed_data';
import 'dart:ui' as ui;

class ComplaintException implements Exception {
  const ComplaintException(this.message);
  final String message;
}

class ComplaintPhoto {
  ComplaintPhoto._(this.name, this.format, Uint8List bytes)
    : bytes = Uint8List.fromList(bytes).asUnmodifiableView();
  static const maxBytes = 5 * 1024 * 1024;
  final String name;
  final String format;
  final Uint8List bytes;

  ComplaintPhoto copy() => ComplaintPhoto._(name, format, bytes);

  static Future<ComplaintPhoto> fromBytes(String name, Uint8List bytes) async {
    if (bytes.isEmpty || bytes.length > maxBytes) {
      throw const ComplaintException(
        'Mỗi ảnh phải có dữ liệu và không quá 5 MiB.',
      );
    }
    bool prefix(List<int> signature) =>
        bytes.length >= signature.length &&
        List.generate(
          signature.length,
          (i) => bytes[i] == signature[i],
        ).every((value) => value);
    final format = prefix([137, 80, 78, 71, 13, 10, 26, 10])
        ? 'PNG'
        : prefix([255, 216, 255])
        ? 'JPEG'
        : prefix([82, 73, 70, 70]) &&
              bytes.length >= 12 &&
              String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP'
        ? 'WebP'
        : null;
    if (format == null) {
      throw const ComplaintException(
        'Chỉ nhận ảnh JPEG, PNG hoặc WebP hợp lệ.',
      );
    }
    ui.ImmutableBuffer? buffer;
    ui.ImageDescriptor? descriptor;
    ui.Codec? codec;
    ui.Image? decoded;
    try {
      buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      descriptor = await ui.ImageDescriptor.encoded(buffer);
      final longest = descriptor.width > descriptor.height
          ? descriptor.width
          : descriptor.height;
      final scale = longest > 1024 ? 1024 / longest : 1.0;
      codec = await descriptor.instantiateCodec(
        targetWidth: (descriptor.width * scale).round().clamp(1, 1024),
        targetHeight: (descriptor.height * scale).round().clamp(1, 1024),
      );
      decoded = (await codec.getNextFrame()).image;
      return ComplaintPhoto._(name, format, bytes);
    } catch (_) {
      throw const ComplaintException(
        'Ảnh bị hỏng hoặc không thể giải mã. Vui lòng chọn ảnh khác.',
      );
    } finally {
      decoded?.dispose();
      codec?.dispose();
      descriptor?.dispose();
      buffer?.dispose();
    }
  }
}

enum DemoComplaintStatus {
  fresh('MOI', 'Mới tạo — chỉ lưu demo'),
  processing('DANG_XU_LY', 'Đang xử lý'),
  resolved('DA_GIAI_QUYET', 'Đã giải quyết'),
  rejected('TU_CHOI', 'Từ chối');

  const DemoComplaintStatus(this.code, this.label);
  final String code;
  final String label;
}

class DemoComplaint {
  DemoComplaint({
    required this.id,
    required this.orderId,
    required this.marketName,
    required this.content,
    required List<ComplaintPhoto> photos,
    required this.createdAt,
  }) : photos = List.unmodifiable(photos.map((photo) => photo.copy()));
  final String id;
  final String orderId;
  final String marketName;
  final String content;
  final List<ComplaintPhoto> photos;
  final DateTime createdAt;
  DemoComplaintStatus get status => DemoComplaintStatus.fresh;
}
