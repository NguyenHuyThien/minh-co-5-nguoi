import '../utils/catalog_json.dart';
import 'catalog_failure.dart';

DateTime _parseTimestamp(Map<String, dynamic> json, String key) {
  final value = DateTime.tryParse(CatalogJson.text(json, key));
  if (value == null) throw CatalogFailure.invalid;
  return value;
}

String? _parseNullableText(Map<String, dynamic> json, String key) {
  if (json[key] == null) return null;
  final text = CatalogJson.optionalText(json, key);
  return text.isEmpty ? null : text;
}

/// Hồ sơ đăng ký mở sạp của tiểu thương theo bảng `stall_applications`
/// và `APPLICATION_SELECT` tại `backend/src/repositories/stall-application.repository.js`.
class StallApplication {
  StallApplication.fromJson(Map<String, dynamic> json)
    : id = CatalogJson.text(json, 'id'),
      marketId = CatalogJson.text(json, 'market_id'),
      areaId = CatalogJson.text(json, 'area_id'),
      stallId = _parseNullableText(json, 'stall_id'),
      applicantId = CatalogJson.text(json, 'applicant_id'),
      requestedStallName = CatalogJson.text(json, 'requested_stall_name'),
      businessDescription = _parseNullableText(json, 'business_description'),
      contactPhone = _parseNullableText(json, 'contact_phone'),
      status = CatalogJson.status(json, 'status', const [
        'pending',
        'approved',
        'rejected',
      ]),
      adminNote = _parseNullableText(json, 'admin_note'),
      reviewedAt = json['reviewed_at'] == null
          ? null
          : _parseTimestamp(json, 'reviewed_at'),
      createdAt = _parseTimestamp(json, 'created_at'),
      marketName = _parseNullableText(json, 'market_name'),
      areaName = _parseNullableText(json, 'area_name'),
      applicantName = _parseNullableText(json, 'applicant_name'),
      stallCode = _parseNullableText(json, 'stall_code'),
      stallStatus = _parseNullableText(json, 'stall_status');

  final String id;
  final String marketId;
  final String areaId;
  final String? stallId;
  final String applicantId;
  final String requestedStallName;
  final String? businessDescription;
  final String? contactPhone;
  final String status;
  final String? adminNote;
  final DateTime? reviewedAt;
  final DateTime createdAt;
  final String? marketName;
  final String? areaName;
  final String? applicantName;
  final String? stallCode;
  final String? stallStatus;
}

class StallApplicationPage {
  StallApplicationPage({
    required List<StallApplication> items,
    required this.page,
    required this.limit,
    required this.total,
    required this.totalPages,
  }) : items = List.unmodifiable(items);

  final List<StallApplication> items;
  final int page;
  final int limit;
  final int total;
  final int totalPages;
}
