import 'models/product.dart';
import 'models/stall.dart';
import 'services/catalog_http_client.dart';
import 'services/catalog_services.dart';
import 'state/session_controller.dart';

const int _pageLimit = 20;

// Báo cáo chỉ dùng mã HTTP và số đếm. Không lưu đối tượng request/response.
class ProbeCounts {
  final httpCodes = <int, int>{};
  int login = 0, me = 0, authenticated = 0;
  int markets = 0, areas = 0, stalls = 0, pages = 0, products = 0, details = 0;
  int matched = 0, completed = 0, cleared = 0;
  String get summary => [
    'HTTP ${httpCodes.entries.map((e) => "${e.key} × ${e.value}").join(", ")}',
    'Login $login · /me $me · Bearer $authenticated',
    'Phiên khớp $matched · Chợ $markets · Khu $areas · Sạp $stalls',
    'Trang $pages · Sản phẩm $products · Chi tiết $details',
    'Đạt $completed · Đã xóa phiên và đóng kết nối $cleared',
  ].join('\n');
}

/// Xác minh phiên khách hàng hiện tại qua `/me` và đối chiếu danh mục chỉ đọc
/// trên toàn bộ chợ `active`, khu vực, gian hàng `approved`, mọi trang sản phẩm
/// (kích thước 20) và 1 chi tiết sản phẩm mỗi chợ.
///
/// Trả về số chi tiết sản phẩm đã đối chiếu khớp (bằng số chợ `active`).
/// Ném [StateError] chung khi dữ liệu xác minh không khớp; không ghi log dữ liệu.
Future<int> checkCustomer(
  SessionController session,
  CatalogHttpClient client, {
  ProbeCounts? counts,
}) async {
  if (session.status != SessionStatus.signedIn ||
      !identical(client.session, session) ||
      !client.hasAccess) {
    throw StateError('Phiên khách hàng không hợp lệ để kiểm tra.');
  }
  final sessionUser = session.user;
  final token = session.accessToken;
  if (sessionUser == null ||
      token == null ||
      token.isEmpty ||
      sessionUser.role != 'customer' ||
      sessionUser.status != 'active') {
    throw StateError('Thông tin phiên khách hàng không hợp lệ.');
  }
  final expectedRevision = session.sessionRevision;

  final me = await session.auth.getCurrentUser(token);
  if (session.sessionRevision != expectedRevision || !client.hasAccess) {
    throw StateError('Phiên khách hàng đã thay đổi trong quá trình kiểm tra.');
  }
  if (me.id != sessionUser.id ||
      me.email != sessionUser.email ||
      me.role != 'customer' ||
      me.status != 'active') {
    throw StateError('Thông tin tài khoản từ /me không khớp phiên.');
  }

  final catalog = CatalogServices.http(client);
  counts?.matched = 1;
  final markets = await catalog.markets.getMarkets();
  if (markets.isEmpty) {
    throw StateError('Không có chợ hoạt động để kiểm tra.');
  }

  final seenMarketIds = <String>{};
  counts?.markets = markets.length;
  final seenAreaIds = <String>{};
  final seenStallIds = <String>{};
  final seenProductIds = <String>{};
  var verifiedDetails = 0;

  for (final market in markets) {
    if (market.status != 'active' || !seenMarketIds.add(market.id)) {
      throw StateError('Danh sách chợ hoạt động không hợp lệ.');
    }

    final areas = await catalog.directory.getAreas(market.id);
    counts?.areas += areas.length;
    if (areas.isEmpty) {
      throw StateError('Chợ không có khu vực để kiểm tra.');
    }

    final marketAreaIds = <String>{};
    final approvedStalls = <String, Stall>{};
    for (final area in areas) {
      if (area.marketId != market.id ||
          !marketAreaIds.add(area.id) ||
          !seenAreaIds.add(area.id)) {
        throw StateError('Danh sách khu vực của chợ không hợp lệ.');
      }

      final stalls = await catalog.directory.getStalls(market.id, area.id);
      counts?.stalls += stalls.length;
      for (final stall in stalls) {
        if (stall.marketId != market.id ||
            stall.areaId != area.id ||
            stall.status != 'approved' ||
            approvedStalls.containsKey(stall.id) ||
            !seenStallIds.add(stall.id)) {
          throw StateError('Danh sách gian hàng đã duyệt không hợp lệ.');
        }
        approvedStalls[stall.id] = stall;
      }
    }

    if (approvedStalls.isEmpty) {
      throw StateError('Chợ không có gian hàng đã duyệt để kiểm tra.');
    }

    final marketProducts = <Product>[];
    final marketProductIds = <String>{};
    int? expectedTotal;
    int? expectedTotalPages;
    var page = 1;

    while (true) {
      final result = await catalog.products.getPage(
        marketId: market.id,
        query: '',
        page: page,
        limit: _pageLimit,
      );
      final pagination = result.pagination;
      counts?.pages++;
      counts?.products += result.items.length;
      if (pagination.page != page || pagination.limit != _pageLimit) {
        throw StateError('Thông tin phân trang sản phẩm không hợp lệ.');
      }
      if (expectedTotal == null) {
        expectedTotal = pagination.total;
        expectedTotalPages = pagination.totalPages;
      } else if (pagination.total != expectedTotal ||
          pagination.totalPages != expectedTotalPages) {
        throw StateError('Tổng số sản phẩm hoặc số trang không nhất quán.');
      }

      for (final product in result.items) {
        if (!marketProductIds.add(product.id) ||
            !seenProductIds.add(product.id)) {
          throw StateError('Phát hiện sản phẩm trùng lặp giữa các trang.');
        }
        if (product.marketId != market.id ||
            product.status != 'approved' ||
            product.stallStatus != 'approved') {
          throw StateError(
            'Sản phẩm không khớp phạm vi hoặc trạng thái duyệt.',
          );
        }
        final stall = approvedStalls[product.stallId];
        if (stall == null ||
            stall.marketId != market.id ||
            !marketAreaIds.contains(stall.areaId) ||
            product.stallName != stall.name) {
          throw StateError('Quan hệ sản phẩm và gian hàng không hợp lệ.');
        }
        marketProducts.add(product);
      }

      if (!pagination.hasNext) break;
      page++;
    }

    if (expectedTotal == 0 ||
        marketProducts.isEmpty ||
        marketProducts.length != expectedTotal) {
      throw StateError('Số lượng sản phẩm công khai của chợ không hợp lệ.');
    }

    final sample = marketProducts.first;
    final detail = await catalog.products.getProduct(
      id: sample.id,
      marketId: market.id,
      stallId: sample.stallId,
    );
    if (detail.id != sample.id ||
        detail.marketId != sample.marketId ||
        detail.stallId != sample.stallId ||
        detail.stallName != sample.stallName ||
        detail.name != sample.name ||
        detail.priceVnd != sample.priceVnd ||
        detail.unit != sample.unit ||
        detail.description != sample.description ||
        detail.imageUrl != sample.imageUrl ||
        detail.stockQuantity != sample.stockQuantity ||
        detail.inStock != sample.inStock ||
        detail.status != 'approved' ||
        detail.stallStatus != 'approved') {
      throw StateError('Chi tiết sản phẩm không khớp dữ liệu danh sách.');
    }
    verifiedDetails++;
    counts?.details = verifiedDetails;
  }

  if (session.sessionRevision != expectedRevision || !client.hasAccess) {
    throw StateError('Phiên khách hàng đã thay đổi trong quá trình kiểm tra.');
  }
  if (verifiedDetails != markets.length) {
    throw StateError('Số chi tiết sản phẩm đã xác minh không khớp số chợ.');
  }
  return verifiedDetails;
}
