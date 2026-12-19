import '../models/market.dart';
import '../models/market_area.dart';
import '../models/stall.dart';
import '../models/product.dart';
import '../models/product_page.dart';
import '../models/catalog_failure.dart';
import '../utils/catalog_json.dart';
import 'catalog_http_client.dart';

abstract class MarketService {
  CatalogHttpClient? get transport => null;
  bool get isHttp => transport != null;
  Future<List<Market>> getMarkets();
}

abstract class MarketDirectoryService {
  CatalogHttpClient? get transport => null;
  bool get isHttp => transport != null;
  Future<List<MarketArea>> getAreas(String marketId);
  Future<List<Stall>> getStalls(String marketId, String areaId);
}

abstract class ProductService {
  CatalogHttpClient? get transport => null;
  bool get isHttp => transport != null;
  Future<List<Product>> getProducts({
    required String marketId,
    String? stallId,
  });
  Future<List<Product>> searchProducts({
    required String marketId,
    String? stallId,
    required String query,
  }) async => (await getProducts(marketId: marketId, stallId: stallId))
      .where((p) => p.name.toLowerCase().contains(query.trim().toLowerCase()))
      .toList();
  Future<ProductPage> getPage({
    required String marketId,
    String? stallId,
    required String query,
    int page = 1,
    int limit = 20,
  }) async {
    final items = await searchProducts(
      marketId: marketId,
      stallId: stallId,
      query: query,
    );
    return ProductPage(
      items: items,
      pagination: ProductPagination(
        page: 1,
        limit: limit,
        total: items.length,
        totalPages: items.isEmpty ? 0 : 1,
      ),
    );
  }

  Future<Product> getProduct({
    required String id,
    required String marketId,
    String? stallId,
  }) async {
    for (final product in await getProducts(
      marketId: marketId,
      stallId: stallId,
    )) {
      if (product.id == id) return product;
    }
    throw const CatalogFailure(
      CatalogFailureKind.notFound,
      'Không tìm thấy sản phẩm.',
    );
  }
}

class CatalogServices {
  const CatalogServices({
    required this.markets,
    required this.directory,
    required this.products,
  });
  factory CatalogServices.http(CatalogHttpClient client) => CatalogServices(
    markets: HttpMarketService(client),
    directory: HttpMarketDirectoryService(client),
    products: HttpProductService(client),
  );
  final MarketService markets;
  final MarketDirectoryService directory;
  final ProductService products;
}

// Chỉ áp dụng ở biên HTTP; ID demo không thay đổi. Khớp validator Backend.
String catalogId(String value) {
  if (!RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  ).hasMatch(value)) {
    throw CatalogFailure.scope;
  }
  return value;
}

void _rowId(Map<String, dynamic> row, String key) =>
    catalogId(CatalogJson.text(row, key));

class HttpMarketService extends MarketService {
  HttpMarketService(this.client);
  final CatalogHttpClient client;
  @override
  CatalogHttpClient get transport => client;
  @override
  Future<List<Market>> getMarkets() async {
    final rows = await client.list(
      client.paths.markets,
      query: {'status': 'active'},
    );
    for (final row in rows) {
      _rowId(row, 'id');
    }
    return rows
        .map(Market.fromJson)
        .where((m) => m.status == 'active')
        .toList();
  }
}

class HttpMarketDirectoryService extends MarketDirectoryService {
  HttpMarketDirectoryService(this.client);
  final CatalogHttpClient client;
  @override
  CatalogHttpClient get transport => client;
  @override
  Future<List<MarketArea>> getAreas(String marketId) async {
    final rows = await client.list(
      '${client.paths.markets}/${catalogId(marketId)}/areas',
    );
    for (final row in rows) {
      _rowId(row, 'id');
      _rowId(row, 'market_id');
    }
    final areas = rows.map(MarketArea.fromJson).toList();
    if (areas.any((a) => a.marketId != marketId)) throw CatalogFailure.scope;
    return areas;
  }

  Future<List<Stall>> allStalls(String marketId, {String? areaId}) async {
    catalogId(marketId);
    if (areaId != null) catalogId(areaId);
    final query = <String, String>{'marketId': marketId};
    if (areaId != null) query['areaId'] = areaId;
    final rows = await client.list(client.paths.stalls, query: query);
    for (final row in rows) {
      _rowId(row, 'id');
      _rowId(row, 'market_id');
      _rowId(row, 'area_id');
    }
    final stalls = rows.map(Stall.fromJson).toList();
    if (stalls.any(
      (s) => s.marketId != marketId || (areaId != null && s.areaId != areaId),
    )) {
      throw CatalogFailure.scope;
    }
    return stalls;
  }

  @override
  Future<List<Stall>> getStalls(String marketId, String areaId) async =>
      (await allStalls(
        marketId,
        areaId: areaId,
      )).where((s) => s.status == 'approved').toList();
}

class HttpProductService extends ProductService {
  HttpProductService(this.client);
  final CatalogHttpClient client;
  @override
  CatalogHttpClient get transport => client;
  @override
  Future<List<Product>> getProducts({
    required String marketId,
    String? stallId,
  }) async =>
      (await getPage(marketId: marketId, stallId: stallId, query: '')).items;
  @override
  Future<List<Product>> searchProducts({
    required String marketId,
    String? stallId,
    required String query,
  }) async =>
      (await getPage(marketId: marketId, stallId: stallId, query: query)).items;
  Future<Map<String, Stall>> _stalls(String marketId) async {
    final stalls = await HttpMarketDirectoryService(client).allStalls(marketId);
    return {for (final stall in stalls) stall.id: stall};
  }

  Product _product(
    Map<String, dynamic> row,
    String marketId,
    String? stallId,
    Map<String, Stall> stalls,
  ) {
    for (final key in ['id', 'market_id', 'stall_id']) {
      _rowId(row, key);
    }
    if (row['market_id'] != marketId ||
        (stallId != null && row['stall_id'] != stallId)) {
      throw CatalogFailure.scope;
    }
    final stall = stalls[row['stall_id']];
    if (stall == null) {
      throw const CatalogFailure(
        CatalogFailureKind.unavailable,
        'Chưa xác minh được gian hàng. Vui lòng tải lại.',
      );
    }
    if (row['area_id'] != null && row['area_id'] != stall.areaId) {
      throw CatalogFailure.scope;
    }
    return Product.fromJson(row, verifiedStall: stall);
  }

  @override
  Future<ProductPage> getPage({
    required String marketId,
    String? stallId,
    required String query,
    int page = 1,
    int limit = 20,
  }) async {
    catalogId(marketId);
    if (stallId != null) catalogId(stallId);
    if (page < 1 || limit < 1 || limit > 100) throw CatalogFailure.invalid;
    final parameters = <String, String>{
      'marketId': marketId,
      'page': '$page',
      'limit': '$limit',
    };
    if (stallId != null) parameters['stallId'] = stallId;
    if (query.trim().isNotEmpty) parameters['search'] = query.trim();
    final envelope = await client.envelope(
      client.paths.products,
      query: parameters,
    );
    final rows = client.rows(envelope['data']);
    final pagination = ProductPagination.fromJson(
      envelope['pagination'],
      page: page,
      limit: limit,
      rows: rows.length,
    );
    // Không tự giả định stall_status khi Backend chỉ trả Product.
    final stalls = rows.isEmpty ? <String, Stall>{} : await _stalls(marketId);
    final products = rows
        .map((r) => _product(r, marketId, stallId, stalls))
        .toList();
    client.ensureAccess();
    return ProductPage(
      items: products
          .where((p) => p.status == 'approved' && p.stallStatus == 'approved')
          .toList(),
      pagination: pagination,
    );
  }

  @override
  Future<Product> getProduct({
    required String id,
    required String marketId,
    String? stallId,
  }) async {
    catalogId(marketId);
    if (stallId != null) catalogId(stallId);
    final row = await client.object(
      '${client.paths.products}/${catalogId(id)}',
    );
    if (row['id'] != id) throw CatalogFailure.scope;
    final product = _product(row, marketId, stallId, await _stalls(marketId));
    client.ensureAccess();
    if (product.status != 'approved' || product.stallStatus != 'approved') {
      throw const CatalogFailure(
        CatalogFailureKind.unavailable,
        'Sản phẩm hoặc gian hàng hiện không khả dụng.',
      );
    }
    return product;
  }
}
