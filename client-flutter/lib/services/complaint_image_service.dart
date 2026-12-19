import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../models/demo_complaint.dart';

class ComplaintImageService {
  ComplaintImageService({ImagePicker? picker})
    : _picker = picker ?? ImagePicker();
  final ImagePicker _picker;

  Future<ComplaintPhoto?> pick() async {
    try {
      final file = await _picker.pickImage(
        source: ImageSource.gallery,
        requestFullMetadata: false,
      );
      if (file == null) return null;
      return read(file);
    } on PlatformException {
      throw const ComplaintException(
        'Không mở được thư viện ảnh hoặc quyền truy cập bị từ chối. Vui lòng thử lại.',
      );
    } on MissingPluginException {
      throw const ComplaintException(
        'Bộ chọn ảnh chưa sẵn sàng. Vui lòng chạy lại ứng dụng Android.',
      );
    }
  }

  Future<ComplaintPhoto> read(XFile file) async {
    try {
      if (await file.length() > ComplaintPhoto.maxBytes) {
        throw const ComplaintException(
          'Ảnh vượt quá 5 MiB. Vui lòng chọn ảnh nhỏ hơn.',
        );
      }
      // Đọc có giới hạn, không tin tên file hoặc chỉ kích thước báo trước.
      final builder = BytesBuilder(copy: false);
      await for (final chunk in file.openRead()) {
        if (builder.length + chunk.length > ComplaintPhoto.maxBytes) {
          throw const ComplaintException(
            'Ảnh vượt quá 5 MiB. Vui lòng chọn ảnh nhỏ hơn.',
          );
        }
        builder.add(chunk);
      }
      return await ComplaintPhoto.fromBytes(file.name, builder.takeBytes());
    } on ComplaintException {
      rethrow;
    } catch (_) {
      throw const ComplaintException(
        'Không đọc được ảnh đã chọn. Vui lòng chọn lại.',
      );
    }
  }

  Future<bool> discardLostData() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return false;
    try {
      final result = await _picker.retrieveLostData();
      // Đơn local không phục hồi sau restart, tuyệt đối không tự gắn ảnh sang đơn khác.
      return !result.isEmpty;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return true;
    }
  }
}
