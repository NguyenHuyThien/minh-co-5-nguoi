import 'dart:async';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:dichoho/models/market.dart';
import 'package:dichoho/models/market_area.dart';
import 'package:dichoho/models/stall.dart';
import 'package:dichoho/services/api_config.dart';
import 'package:dichoho/services/catalog_http_client.dart';
import 'package:dichoho/services/catalog_services.dart';
import 'package:dichoho/state/session_controller.dart';
import 'auth_test_support.dart';

const marketOne = '10000000-0000-4000-8000-000000000001';
const marketTwo = '10000000-0000-4000-8000-000000000002';
const areaOne = '20000000-0000-4000-8000-000000000001';
const stallOne = '30000000-0000-4000-8000-000000000001';
const stallTwo = '30000000-0000-4000-8000-000000000002';
const productOne = '40000000-0000-4000-8000-000000000001';
const productTwo = '40000000-0000-4000-8000-000000000002';
Map<String, dynamic> marketJson({
  String id = marketOne,
  String status = 'active',
}) => {
  'id': id,
  'name': 'Chợ $id',
  'address': 'Địa chỉ thử nghiệm $id',
  'status': status,
};
Map<String, dynamic> areaJson({
  String id = areaOne,
  String marketId = marketOne,
}) => {
  'id': id,
  'market_id': marketId,
  'name': 'Khu rau củ',
  'description': null,
};
Map<String, dynamic> stallJson({
  String id = stallOne,
  String marketId = marketOne,
  String areaId = areaOne,
  String status = 'approved',
}) => {
  'id': id,
  'market_id': marketId,
  'area_id': areaId,
  'name': 'Gian rau',
  'stall_code': 'R01',
  'status': status,
};
Map<String, dynamic> productJson({
  String id = productOne,
  String marketId = marketOne,
  String stallId = stallOne,
  String name = 'Cải xanh',
  String status = 'approved',
  Object price = '18000.00',
  int stock = 3,
}) => {
  'id': id,
  'market_id': marketId,
  'area_id': areaOne,
  'stall_id': stallId,
  'stall_name': 'Gian rau',
  'name': name,
  'price': price,
  'unit': 'kg',
  'description': null,
  'image_url': null,
  'status': status,
  'stock_quantity': stock,
  'is_in_stock': stock > 0,
};
// Envelope đúng Backend; không tự chuyển response trong MockClient.
http.Response catalogResponse(Object data, [int status = 200]) => status != 200
    ? jsonResponse(data, status)
    : jsonResponse({
        'data': data,
        if (data is List)
          'pagination': {
            'page': 1,
            'limit': 20,
            'total': data.length,
            'totalPages': data.isEmpty ? 0 : 1,
          },
      });
http.Response productPageResponse(
  List<Map<String, dynamic>> data, {
  int page = 1,
  int limit = 20,
  int? total,
}) => jsonResponse({
  'data': data,
  'pagination': {
    'page': page,
    'limit': limit,
    'total': total ?? data.length,
    'totalPages': (total ?? data.length) == 0
        ? 0
        : ((total ?? data.length) - 1) ~/ limit + 1,
  },
});

class CatalogFixture {
  CatalogFixture() {
    session = fixtureSession(
      tokens,
      (_) =>
          jsonResponse({'token': fixtureToken, 'user': userJson(id: userId)}),
    );
  }
  String userId = 'user-1';
  final tokens = MemoryTokenStore();
  late final SessionController session;
  CatalogHttpClient? client;
  late CatalogServices services;
  final requests = <http.Request>[];
  Market get market => Market.fromJson(marketJson());
  MarketArea get area => MarketArea.fromJson(areaJson());
  Stall get stall => Stall.fromJson(stallJson());
  Future<void> initialize(
    FutureOr<http.Response> Function(http.Request) handler, {
    bool login = true,
    Duration timeout = const Duration(seconds: 3),
  }) async {
    await session.restoreSession();
    if (login) {
      await session.login(
        email: 'user-1@example.invalid',
        password: 'fixture-only-password',
      );
    }
    client = CatalogHttpClient(
      client: MockClient((r) async {
        requests.add(r);
        return handler(r);
      }),
      config: ApiConfig(
        baseUri: Uri.parse('https://catalog.fixture.invalid/root/'),
        timeout: timeout,
      ),
      session: session,
    );
    services = CatalogServices.http(client!);
  }

  void dispose() {
    client?.close();
    session.dispose();
  }
}
