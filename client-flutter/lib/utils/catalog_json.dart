import '../models/catalog_failure.dart';

class CatalogJson {
  static const exactLimit =
      9007199254740991; // Giới hạn kỹ thuật, không phải giá tối đa nghiệp vụ.
  static String text(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value is! String || value.trim().isEmpty) throw CatalogFailure.invalid;
    return value.trim();
  }

  static String optionalText(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value == null) return '';
    if (value is! String) throw CatalogFailure.invalid;
    return value.trim();
  }

  static String status(
    Map<String, dynamic> json,
    String key,
    List<String> allowed,
  ) {
    final value = text(json, key);
    if (!allowed.contains(value)) throw CatalogFailure.invalid;
    return value;
  }

  static int quantity(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value is! int || value < 0 || value > exactLimit) {
      throw CatalogFailure.invalid;
    }
    return value;
  }

  static bool flag(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value is! bool) throw CatalogFailure.invalid;
    return value;
  }

  static int price(Object? value) {
    BigInt amount;
    if (value is int) {
      amount = BigInt.from(value);
    } else if (value is double &&
        value.isFinite &&
        value == value.truncateToDouble()) {
      amount = BigInt.from(value);
    } else if (value is String &&
        RegExp(r'^\d+(?:\.0+)?$').hasMatch(value.trim())) {
      amount = BigInt.parse(value.trim().split('.').first);
    } else {
      throw CatalogFailure.invalid;
    }
    if (amount < BigInt.zero || amount > BigInt.from(exactLimit)) {
      throw CatalogFailure.invalid;
    }
    return amount.toInt();
  }

  static String? imageUrl(Object? value) {
    if (value is! String) return null;
    final uri = Uri.tryParse(value.trim());
    return uri != null &&
            ['http', 'https'].contains(uri.scheme) &&
            uri.hasAuthority &&
            uri.host.isNotEmpty &&
            uri.userInfo.isEmpty
        ? uri.toString()
        : null;
  }

  static double? _coordinate(Object? value, double min, double max) {
    double? parsed;
    if (value is num) {
      if (!value.isFinite) return null;
      parsed = value.toDouble();
    } else if (value is String) {
      final trimmed = value.trim();
      if (!RegExp(r'^[+-]?(?:\d+(?:\.\d+)?|\.\d+)$').hasMatch(trimmed)) {
        return null;
      }
      parsed = double.tryParse(trimmed);
    }
    if (parsed == null || !parsed.isFinite || parsed < min || parsed > max) {
      return null;
    }
    return parsed;
  }

  // Chợ thiếu hoặc sai tọa độ vẫn hợp lệ để người dùng chọn thủ công.
  static ({double? latitude, double? longitude}) coordinates(
    Map<String, dynamic> json,
  ) {
    final latitude = _coordinate(json['latitude'], -90, 90);
    final longitude = _coordinate(json['longitude'], -180, 180);
    if (latitude == null || longitude == null) {
      return (latitude: null, longitude: null);
    }
    return (latitude: latitude, longitude: longitude);
  }
}
