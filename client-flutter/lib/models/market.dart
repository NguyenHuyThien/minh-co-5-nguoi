import '../utils/catalog_json.dart';

class Market {
  const Market({
    required this.id,
    required this.name,
    required this.address,
    this.status,
    this.latitude,
    this.longitude,
  });
  final String id;
  final String name;
  final String address;
  final String? status;
  final double? latitude;
  final double? longitude;

  bool get hasCoordinates =>
      latitude != null &&
      longitude != null &&
      latitude!.isFinite &&
      longitude!.isFinite &&
      latitude! >= -90 &&
      latitude! <= 90 &&
      longitude! >= -180 &&
      longitude! <= 180;

  factory Market.fromJson(Map<String, dynamic> json) {
    final coords = CatalogJson.coordinates(json);
    return Market(
      id: CatalogJson.text(json, 'id'),
      name: CatalogJson.text(json, 'name'),
      address: CatalogJson.text(json, 'address'),
      status: CatalogJson.status(json, 'status', ['active', 'inactive']),
      latitude: coords.latitude,
      longitude: coords.longitude,
    );
  }
}
