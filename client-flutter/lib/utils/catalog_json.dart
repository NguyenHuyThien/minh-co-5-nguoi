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
}
