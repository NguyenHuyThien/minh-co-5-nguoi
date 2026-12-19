import '../utils/catalog_json.dart';

class Stall {
  const Stall({
    required this.id,
    required this.marketId,
    required this.areaId,
    required this.name,
    required this.location,
    this.code,
    this.status,
  });
  final String id;
  final String marketId;
  final String areaId;
  final String name;
  final String location;
  final String? code;
  final String? status;
  factory Stall.fromJson(Map<String, dynamic> json) => Stall(
    id: CatalogJson.text(json, 'id'),
    marketId: CatalogJson.text(json, 'market_id'),
    areaId: CatalogJson.text(json, 'area_id'),
    name: CatalogJson.text(json, 'name'),
    location: '',
    code: CatalogJson.optionalText(json, 'stall_code'),
    status: CatalogJson.status(json, 'status', [
      'pending',
      'approved',
      'locked',
      'rejected',
    ]),
  );
}
