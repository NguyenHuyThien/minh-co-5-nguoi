import '../utils/catalog_json.dart';

class Market {
  const Market({
    required this.id,
    required this.name,
    required this.address,
    this.status,
  });
  final String id;
  final String name;
  final String address;
  final String? status;
  factory Market.fromJson(Map<String, dynamic> json) => Market(
    id: CatalogJson.text(json, 'id'),
    name: CatalogJson.text(json, 'name'),
    address: CatalogJson.text(json, 'address'),
    status: CatalogJson.status(json, 'status', ['active', 'inactive']),
  );
}
