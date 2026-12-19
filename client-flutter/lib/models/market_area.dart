import '../utils/catalog_json.dart';

class MarketArea {
  const MarketArea({
    required this.id,
    required this.marketId,
    required this.name,
    required this.description,
  });
  final String id;
  final String marketId;
  final String name;
  final String description;
  factory MarketArea.fromJson(Map<String, dynamic> json) => MarketArea(
    id: CatalogJson.text(json, 'id'),
    marketId: CatalogJson.text(json, 'market_id'),
    name: CatalogJson.text(json, 'name'),
    description: CatalogJson.optionalText(json, 'description'),
  );
}
