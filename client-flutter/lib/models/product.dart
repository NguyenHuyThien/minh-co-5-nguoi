import 'stall.dart';
import 'catalog_failure.dart';
import '../utils/catalog_json.dart';

class Product {
  const Product({
    required this.id,
    required this.marketId,
    required this.stallId,
    required this.stallName,
    required this.name,
    required this.priceVnd,
    required this.unit,
    required this.description,
    required this.inStock,
    this.imageUrl,
    this.status,
    this.stallStatus,
    this.stockQuantity,
  }) : assert(priceVnd >= 0);
  final String id;
  final String marketId;
  final String stallId;
  final String stallName;
  final String name;
  // Số đồng nguyên; parser HTTP không làm tròn phần lẻ.
  final int priceVnd;
  final String unit;
  final String description;
  final bool inStock;
  final String? imageUrl;
  final String? status;
  final String? stallStatus;
  final int? stockQuantity;

  factory Product.fromJson(
    Map<String, dynamic> json, {
    required Stall verifiedStall,
  }) {
    final status = CatalogJson.status(json, 'status', [
      'pending',
      'approved',
      'hidden',
      'rejected',
    ]);
    if (json['stall_id'] != verifiedStall.id ||
        json['market_id'] != verifiedStall.marketId ||
        verifiedStall.status == null) {
      throw CatalogFailure.scope;
    }
    final stallStatus = verifiedStall.status!;
    final stock = CatalogJson.quantity(json, 'stock_quantity');
    final available = CatalogJson.flag(json, 'is_in_stock');
    return Product(
      id: CatalogJson.text(json, 'id'),
      marketId: CatalogJson.text(json, 'market_id'),
      stallId: CatalogJson.text(json, 'stall_id'),
      stallName: CatalogJson.text(json, 'stall_name'),
      name: CatalogJson.text(json, 'name'),
      priceVnd: CatalogJson.price(json['price']),
      unit: CatalogJson.text(json, 'unit'),
      description: CatalogJson.optionalText(json, 'description'),
      imageUrl: CatalogJson.imageUrl(json['image_url']),
      status: status,
      stallStatus: stallStatus,
      stockQuantity: stock,
      inStock:
          available &&
          stock > 0 &&
          status == 'approved' &&
          stallStatus == 'approved',
    );
  }
}
