import '../models/api_order.dart';
import '../models/catalog_failure.dart';
import '../utils/catalog_json.dart';
import 'catalog_http_client.dart';

/// Read-only customer order contract from the mounted Backend order router.
class OrderReadService {
  const OrderReadService(this._client);

  static const _path = 'api/orders/mine';
  static final _uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
    caseSensitive: false,
  );
  final CatalogHttpClient _client;

  Future<OrderReadPage> getMyOrders({
    int page = 1,
    int limit = 20,
    String? marketId,
    String? status,
    String? paymentStatus,
  }) async {
    if (page < 1 ||
        page > CatalogJson.exactLimit ||
        limit < 1 ||
        limit > 100 ||
        (marketId != null && !_uuid.hasMatch(marketId))) {
      throw CatalogFailure.invalid;
    }
    final selectedMarketId = marketId?.toLowerCase();
    final json = await _client.envelope(
      _path,
      query: {
        'page': '$page',
        'limit': '$limit',
        'marketId': ?selectedMarketId,
        'status': ?status,
        'paymentStatus': ?paymentStatus,
      },
    );
    _client.ensureAccess();
    final customerId = _client.session.user!.id;
    final orders = _client.rows(json['data']).map(ApiOrder.fromJson).toList();
    if (orders.any((order) => order.itemCount == null)) {
      throw CatalogFailure.invalid;
    }
    if (orders.any(
      (order) =>
          order.customerId != customerId ||
          (selectedMarketId != null && order.marketId != selectedMarketId) ||
          (status != null && status.isNotEmpty && order.status != status) ||
          (paymentStatus != null &&
              paymentStatus.isNotEmpty &&
              order.paymentStatus != paymentStatus),
    )) {
      throw CatalogFailure.scope;
    }
    final pagination = json['pagination'];
    if (pagination is! Map<String, dynamic>) throw CatalogFailure.invalid;
    final responsePage = CatalogJson.quantity(pagination, 'page');
    final responseLimit = CatalogJson.quantity(pagination, 'limit');
    final total = CatalogJson.quantity(pagination, 'total');
    final totalPages = CatalogJson.quantity(pagination, 'totalPages');
    final expectedPages = total == 0 ? 0 : (total - 1) ~/ limit + 1;
    // The Backend returns empty pages past the end. Its count and rows
    // come from separate queries, so a concurrent write can shift the count.
    if (responsePage != page ||
        responseLimit != limit ||
        totalPages != expectedPages ||
        orders.length > limit) {
      throw CatalogFailure.invalid;
    }
    return OrderReadPage(
      items: orders,
      page: responsePage,
      limit: responseLimit,
      total: total,
      totalPages: totalPages,
    );
  }

  Future<OrderReadDetail> getMyOrder(String orderId) async {
    if (!_uuid.hasMatch(orderId)) throw CatalogFailure.invalid;
    final json = await _client.object('$_path/${orderId.toLowerCase()}');
    _client.ensureAccess();
    final order = ApiOrder.fromJson(json);
    if (order.id != orderId.toLowerCase() ||
        order.customerId != _client.session.user!.id) {
      throw CatalogFailure.scope;
    }
    final items = _client
        .rows(json['items'])
        .map(ApiOrderItem.fromJson)
        .toList();
    final history = _client
        .rows(json['status_history'])
        .map(ApiOrderStatusChange.fromJson)
        .toList();
    final refunds = json['refunds'] == null
        ? const <ApiOrderRefund>[]
        : _client.rows(json['refunds']).map(ApiOrderRefund.fromJson).toList();
    if (items.any(
          (item) => item.orderId != order.id || item.marketId != order.marketId,
        ) ||
        history.any((change) => change.orderId != order.id) ||
        refunds.any((refund) => refund.orderId != order.id)) {
      throw CatalogFailure.scope;
    }
    return OrderReadDetail(
      order: order,
      items: items,
      statusHistory: history,
      refunds: refunds,
    );
  }
}
