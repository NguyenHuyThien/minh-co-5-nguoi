import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../models/api_order.dart';
import '../models/catalog_failure.dart';
import '../utils/catalog_json.dart';
import 'catalog_http_client.dart';

/// Bước chuyển trạng thái hợp lệ kế tiếp của người đi chợ hộ theo backend:
/// `ready -> shopping -> delivering -> delivered`.
class ShopperStatusTransition {
  const ShopperStatusTransition({
    required this.targetStatus,
    required this.actionLabel,
    required this.stepTitle,
    required this.confirmTitle,
    required this.confirmMessage,
  });

  final String targetStatus;
  final String actionLabel;
  final String stepTitle;
  final String confirmTitle;
  final String confirmMessage;
}

enum ShopperOrderUpdateFailureKind {
  validation,
  unauthorized,
  forbidden,
  notFound,
  conflict,
  server,
  network,
  timeout,
  invalidResponse,
  staleSession,
  configuration,
}

class ShopperOrderUpdateFailure implements Exception {
  const ShopperOrderUpdateFailure(
    this.kind,
    this.message, {
    this.statusCode,
    this.backendCode,
  });

  final ShopperOrderUpdateFailureKind kind;
  final String message;
  final int? statusCode;
  final String? backendCode;

  bool get isSessionFailure =>
      kind == ShopperOrderUpdateFailureKind.unauthorized ||
      kind == ShopperOrderUpdateFailureKind.staleSession;
}

/// Service đọc đơn được phân công và cập nhật tiến độ giao hàng cho vai trò `shopper`
/// theo đúng hợp đồng `backend/src/routes/order.routes.js`.
class ShopperOrderService {
  const ShopperOrderService(this._client);

  static const int maxNoteLength = 1000;
  static const Set<String> allowedTargetStatuses = {
    'shopping',
    'delivering',
    'delivered',
  };
  static const Set<String> allowedFilterStatuses = {
    'pending',
    'confirmed',
    'preparing',
    'ready',
    'shopping',
    'delivering',
    'delivered',
    'completed',
    'cancelled',
  };
  static final RegExp _uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
    caseSensitive: false,
  );

  final CatalogHttpClient _client;

  /// Trả về bước chuyển trạng thái duy nhất mà server cho phép shopper thực hiện
  /// từ trạng thái hiện tại, hoặc `null` nếu chưa sẵn sàng / đã kết thúc.
  static ShopperStatusTransition? nextTransitionFor(String currentStatus) {
    switch (currentStatus.trim().toLowerCase()) {
      case 'ready':
        return const ShopperStatusTransition(
          targetStatus: 'shopping',
          actionLabel: 'Bắt đầu đi chợ',
          stepTitle: 'Đang đi chợ',
          confirmTitle: 'Xác nhận bắt đầu đi chợ?',
          confirmMessage:
              'Đơn hàng sẽ chuyển sang trạng thái Đang đi chợ để khách hàng theo dõi tiến độ.',
        );
      case 'shopping':
        return const ShopperStatusTransition(
          targetStatus: 'delivering',
          actionLabel: 'Chuyển sang Đang giao',
          stepTitle: 'Đang giao',
          confirmTitle: 'Xác nhận đang giao hàng?',
          confirmMessage:
              'Đơn hàng sẽ chuyển sang trạng thái Đang giao hàng đến địa chỉ người nhận.',
        );
      case 'delivering':
        return const ShopperStatusTransition(
          targetStatus: 'delivered',
          actionLabel: 'Xác nhận Đã giao',
          stepTitle: 'Đã giao',
          confirmTitle: 'Xác nhận đã giao hàng?',
          confirmMessage:
              'Đơn hàng sẽ chuyển sang trạng thái Đã giao. Hệ thống máy chủ sẽ ghi nhận hoàn tất giao hàng.',
        );
      default:
        return null;
    }
  }

  void _ensureShopperAccess() {
    _client.ensureAccess();
    if (_client.session.user?.role != 'shopper') {
      throw const CatalogFailure(
        CatalogFailureKind.forbidden,
        'Chức năng này chỉ dành cho tài khoản người đi chợ hộ.',
      );
    }
  }

  Future<OrderReadPage> getAssignedOrders({
    int page = 1,
    int limit = 20,
    String? status,
  }) async {
    _ensureShopperAccess();
    final normalizedStatus = status?.trim().toLowerCase();
    final effectiveStatus =
        (normalizedStatus == null ||
            normalizedStatus.isEmpty ||
            normalizedStatus == 'all')
        ? null
        : normalizedStatus;
    if (page < 1 ||
        page > CatalogJson.exactLimit ||
        limit < 1 ||
        limit > 100 ||
        (effectiveStatus != null &&
            !allowedFilterStatuses.contains(effectiveStatus))) {
      throw CatalogFailure.invalid;
    }

    final json = await _client.envelope(
      '${_client.paths.orders}/assigned',
      query: {'page': '$page', 'limit': '$limit', 'status': ?effectiveStatus},
    );
    _ensureShopperAccess();
    final shopperId = _client.session.user!.id;
    final orders = _client.rows(json['data']).map(ApiOrder.fromJson).toList();
    if (orders.any((order) => order.itemCount == null)) {
      throw CatalogFailure.invalid;
    }
    if (orders.any(
      (order) =>
          order.shopperId == null ||
          order.shopperId!.toLowerCase() != shopperId.toLowerCase() ||
          (effectiveStatus != null && order.status != effectiveStatus),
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

  Future<OrderReadDetail> getAssignedOrderDetail(String orderId) async {
    _ensureShopperAccess();
    final normalizedId = orderId.trim().toLowerCase();
    if (!_uuid.hasMatch(normalizedId)) throw CatalogFailure.invalid;

    final json = await _client.object('${_client.paths.orders}/$normalizedId');
    _ensureShopperAccess();
    return _parseAssignedDetail(json, expectedOrderId: normalizedId);
  }

  Future<OrderReadDetail> updateOrderStatus({
    required String orderId,
    required String status,
    String? note,
  }) async {
    _ensureUpdateAccess();
    final normalizedId = orderId.trim().toLowerCase();
    if (!_uuid.hasMatch(normalizedId)) {
      throw const ShopperOrderUpdateFailure(
        ShopperOrderUpdateFailureKind.validation,
        'Mã đơn hàng chưa hợp lệ.',
      );
    }
    final targetStatus = status.trim().toLowerCase();
    if (!allowedTargetStatuses.contains(targetStatus)) {
      throw const ShopperOrderUpdateFailure(
        ShopperOrderUpdateFailureKind.validation,
        'Trạng thái cập nhật không thuộc phạm vi người đi chợ hộ.',
      );
    }
    final trimmedNote = note?.trim();
    if (trimmedNote != null && trimmedNote.length > maxNoteLength) {
      throw const ShopperOrderUpdateFailure(
        ShopperOrderUpdateFailureKind.validation,
        'Ghi chú cập nhật tối đa 1.000 ký tự.',
      );
    }

    final payload = <String, Object?>{
      'status': targetStatus,
      if (trimmedNote != null && trimmedNote.isNotEmpty) 'note': trimmedNote,
    };

    final CatalogPostResponse response;
    try {
      response = await _client.patchJsonRaw(
        '${_client.paths.orders}/$normalizedId/status',
        body: payload,
      );
    } on CatalogFailure catch (error) {
      throw _mapCatalogFailure(error);
    } on TimeoutException {
      _ensureUpdateAccess();
      throw const ShopperOrderUpdateFailure(
        ShopperOrderUpdateFailureKind.timeout,
        'Yêu cầu cập nhật trạng thái quá thời gian chờ. Vui lòng tải lại đơn để kiểm tra trạng thái mới nhất.',
      );
    } on SocketException {
      _ensureUpdateAccess();
      throw const ShopperOrderUpdateFailure(
        ShopperOrderUpdateFailureKind.network,
        'Không kết nối được máy chủ. Vui lòng kiểm tra mạng rồi thử lại.',
      );
    } on http.ClientException {
      _ensureUpdateAccess();
      throw const ShopperOrderUpdateFailure(
        ShopperOrderUpdateFailureKind.network,
        'Kết nối bị gián đoạn khi cập nhật đơn. Vui lòng thử lại.',
      );
    } on StateError {
      _ensureUpdateAccess();
      throw const ShopperOrderUpdateFailure(
        ShopperOrderUpdateFailureKind.configuration,
        'Yêu cầu cập nhật đang bị chặn hoặc đang xử lý ở lượt khác.',
      );
    } catch (_) {
      _ensureUpdateAccess();
      throw const ShopperOrderUpdateFailure(
        ShopperOrderUpdateFailureKind.network,
        'Không thể cập nhật trạng thái đơn lúc này. Vui lòng thử lại.',
      );
    }

    _ensureUpdateAccess();
    final statusCode = response.statusCode;
    String? backendCode;
    try {
      final raw = jsonDecode(utf8.decode(response.bodyBytes));
      if (raw is Map<String, dynamic> && raw['code'] is String) {
        backendCode = raw['code'] as String;
      }
    } catch (_) {
      // Không để lỗi parse thông điệp lỗi làm lộ dữ liệu kỹ thuật.
    }

    if (statusCode == 400) {
      throw ShopperOrderUpdateFailure(
        ShopperOrderUpdateFailureKind.validation,
        'Dữ liệu cập nhật trạng thái chưa hợp lệ.',
        statusCode: 400,
        backendCode: backendCode,
      );
    }
    if (statusCode == 403) {
      throw ShopperOrderUpdateFailure(
        ShopperOrderUpdateFailureKind.forbidden,
        'Bạn không có quyền cập nhật đơn hàng này.',
        statusCode: 403,
        backendCode: backendCode,
      );
    }
    if (statusCode == 404) {
      throw ShopperOrderUpdateFailure(
        ShopperOrderUpdateFailureKind.notFound,
        'Không tìm thấy đơn hàng cần cập nhật.',
        statusCode: 404,
        backendCode: backendCode,
      );
    }
    if (statusCode == 409) {
      final message = switch (backendCode) {
        'ORDER_ALREADY_ENDED' =>
          'Đơn hàng đã kết thúc hoặc bị hủy nên không thể cập nhật thêm.',
        'CONCURRENCY_CONFLICT' =>
          'Trạng thái đơn vừa thay đổi trên máy chủ. Vui lòng tải lại đơn.',
        _ =>
          'Không thể chuyển sang trạng thái này ở bước hiện tại. Vui lòng tải lại đơn để xem trạng thái mới nhất.',
      };
      throw ShopperOrderUpdateFailure(
        ShopperOrderUpdateFailureKind.conflict,
        message,
        statusCode: 409,
        backendCode: backendCode,
      );
    }
    if (statusCode >= 500) {
      throw ShopperOrderUpdateFailure(
        ShopperOrderUpdateFailureKind.server,
        'Hệ thống đang gặp sự cố khi cập nhật đơn. Vui lòng tải lại để kiểm tra.',
        statusCode: statusCode,
        backendCode: backendCode,
      );
    }
    if (statusCode != 200) {
      throw ShopperOrderUpdateFailure(
        ShopperOrderUpdateFailureKind.invalidResponse,
        'Chưa nhận được phản hồi hợp lệ từ máy chủ.',
        statusCode: statusCode,
        backendCode: backendCode,
      );
    }

    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map<String, dynamic>) throw const FormatException();
      final data = decoded['data'];
      if (data is! Map<String, dynamic>) throw const FormatException();
      final detail = _parseAssignedDetail(
        data,
        expectedOrderId: normalizedId,
        expectedStatus: targetStatus,
      );
      return detail;
    } catch (_) {
      throw const ShopperOrderUpdateFailure(
        ShopperOrderUpdateFailureKind.invalidResponse,
        'Máy chủ đã phản hồi nhưng dữ liệu đơn trả về chưa hợp lệ. Vui lòng tải lại đơn.',
        statusCode: 200,
      );
    }
  }

  OrderReadDetail _parseAssignedDetail(
    Map<String, dynamic> json, {
    required String expectedOrderId,
    String? expectedStatus,
  }) {
    final order = ApiOrder.fromJson(json);
    final shopperId = _client.session.user!.id;
    if (order.id.toLowerCase() != expectedOrderId ||
        order.shopperId == null ||
        order.shopperId!.toLowerCase() != shopperId.toLowerCase() ||
        (expectedStatus != null && order.status != expectedStatus)) {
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

  void _ensureUpdateAccess() {
    if (!_client.hasAccess) {
      throw const ShopperOrderUpdateFailure(
        ShopperOrderUpdateFailureKind.staleSession,
        'Phiên đăng nhập đã thay đổi. Vui lòng đăng nhập lại.',
      );
    }
    if (_client.session.user?.role != 'shopper') {
      throw const ShopperOrderUpdateFailure(
        ShopperOrderUpdateFailureKind.forbidden,
        'Chức năng này chỉ dành cho tài khoản người đi chợ hộ.',
      );
    }
  }

  ShopperOrderUpdateFailure _mapCatalogFailure(CatalogFailure error) {
    if (error.kind == CatalogFailureKind.unauthorized) {
      return ShopperOrderUpdateFailure(
        ShopperOrderUpdateFailureKind.unauthorized,
        error.message,
        statusCode: error.statusCode,
      );
    }
    if (error.kind == CatalogFailureKind.staleSession) {
      return ShopperOrderUpdateFailure(
        ShopperOrderUpdateFailureKind.staleSession,
        error.message,
        statusCode: error.statusCode,
      );
    }
    return ShopperOrderUpdateFailure(
      ShopperOrderUpdateFailureKind.configuration,
      error.message,
      statusCode: error.statusCode,
    );
  }
}
