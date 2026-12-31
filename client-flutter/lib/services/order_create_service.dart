import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../models/api_order.dart';
import '../models/cart_item.dart';
import '../models/catalog_failure.dart';
import 'catalog_http_client.dart';

enum OrderCreateFailureKind {
  validation,
  unauthorized,
  forbidden,
  notFound,
  conflict,
  uncertainServer,
  uncertainNetwork,
  uncertainTimeout,
  uncertainResponse,
  staleSession,
  configuration,
}

class OrderCreateFailure implements Exception {
  const OrderCreateFailure(this.kind, this.message, {this.statusCode});

  final OrderCreateFailureKind kind;
  final String message;
  final int? statusCode;

  /// Kết quả chưa rõ phía máy chủ (có thể đơn đã commit trước khi lỗi mạng/timeout/5xx/parse 201).
  bool get isUncertainOutcome =>
      kind == OrderCreateFailureKind.uncertainServer ||
      kind == OrderCreateFailureKind.uncertainNetwork ||
      kind == OrderCreateFailureKind.uncertainTimeout ||
      kind == OrderCreateFailureKind.uncertainResponse;

  bool get isSessionFailure =>
      kind == OrderCreateFailureKind.unauthorized ||
      kind == OrderCreateFailureKind.staleSession;
}

/// Tạo đơn hàng khách hàng theo hợp đồng router đang gắn `backend/src/routes/order.routes.js` (`POST /api/orders`).
/// Tuyệt đối không gửi giá/tổng/phí/customerId từ client; chỉ gửi ID, số lượng, ghi chú và thông tin giao.
class OrderCreateService {
  const OrderCreateService(this._client);

  static const int maxItemsPerOrder = 200;
  static const int maxQuantity = 2147483647;
  static const int maxTextLength = 1000;
  static const String paymentMethodCash = 'cash';
  static const String paymentMethodBankTransfer = 'bank_transfer';
  static const Set<String> allowedPaymentMethods = {
    paymentMethodCash,
    paymentMethodBankTransfer,
  };
  static final RegExp _uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
    caseSensitive: false,
  );

  final CatalogHttpClient _client;

  Future<OrderReadDetail> createOrder({
    required String marketId,
    required String deliveryAddress,
    String? deliveryNote,
    required DateTime deliverySlot,
    required List<CartItem> items,
    String paymentMethod = paymentMethodCash,
  }) async {
    _ensureAccess();

    final normalizedPaymentMethod = paymentMethod.trim().toLowerCase();
    if (!allowedPaymentMethods.contains(normalizedPaymentMethod)) {
      throw const OrderCreateFailure(
        OrderCreateFailureKind.validation,
        'Phương thức thanh toán chưa được hỗ trợ.',
      );
    }

    final normalizedMarketId = marketId.trim().toLowerCase();
    if (!_uuid.hasMatch(normalizedMarketId)) {
      throw const OrderCreateFailure(
        OrderCreateFailureKind.validation,
        'Mã chợ chưa hợp lệ để đặt đơn.',
      );
    }

    final trimmedAddress = deliveryAddress.trim();
    if (trimmedAddress.isEmpty || trimmedAddress.length > maxTextLength) {
      throw const OrderCreateFailure(
        OrderCreateFailureKind.validation,
        'Vui lòng nhập địa chỉ giao hàng hợp lệ (tối đa 1.000 ký tự).',
      );
    }

    final trimmedNote = deliveryNote?.trim();
    if (trimmedNote != null && trimmedNote.length > maxTextLength) {
      throw const OrderCreateFailure(
        OrderCreateFailureKind.validation,
        'Ghi chú giao hàng tối đa 1.000 ký tự.',
      );
    }

    if (items.isEmpty || items.length > maxItemsPerOrder) {
      throw const OrderCreateFailure(
        OrderCreateFailureKind.validation,
        'Giỏ hàng cần có từ 1 đến 200 dòng hàng để đặt đơn.',
      );
    }

    final payloadItems = <Map<String, Object?>>[];
    for (final item in items) {
      final productId = item.product.id.trim().toLowerCase();
      final itemMarketId = item.product.marketId.trim().toLowerCase();
      if (!_uuid.hasMatch(productId) || itemMarketId != normalizedMarketId) {
        throw const OrderCreateFailure(
          OrderCreateFailureKind.validation,
          'Có sản phẩm không thuộc chợ đang chọn hoặc sai định dạng mã.',
        );
      }
      if (item.quantity <= 0 || item.quantity > maxQuantity) {
        throw const OrderCreateFailure(
          OrderCreateFailureKind.validation,
          'Số lượng sản phẩm phải là số nguyên dương hợp lệ.',
        );
      }
      final itemNote = item.note.trim();
      if (itemNote.length > maxTextLength) {
        throw const OrderCreateFailure(
          OrderCreateFailureKind.validation,
          'Ghi chú từng món tối đa 1.000 ký tự.',
        );
      }
      payloadItems.add(<String, Object?>{
        'productId': productId,
        'quantity': item.quantity,
        if (itemNote.isNotEmpty) 'note': itemNote,
      });
    }

    // Khớp đúng danh sách khóa cho phép tại backend/src/validators/order.validator.js.
    // Giữ nguyên payload cũ (bỏ trống paymentMethod -> backend mặc định 'cash') cho đơn tiền mặt.
    final payload = <String, Object?>{
      'marketId': normalizedMarketId,
      'deliveryAddress': trimmedAddress,
      'deliveryNote': (trimmedNote == null || trimmedNote.isEmpty)
          ? null
          : trimmedNote,
      'deliverySlot': deliverySlot.toUtc().toIso8601String(),
      if (normalizedPaymentMethod != paymentMethodCash)
        'paymentMethod': normalizedPaymentMethod,
      'items': payloadItems,
    };

    final CatalogPostResponse response;
    try {
      response = await _client.postJsonRaw(_client.paths.orders, body: payload);
    } on CatalogFailure catch (error) {
      throw _mapCatalogFailure(error);
    } on TimeoutException {
      _ensureAccess();
      throw const OrderCreateFailure(
        OrderCreateFailureKind.uncertainTimeout,
        'Yêu cầu đặt đơn quá thời gian chờ nên chưa rõ kết quả. '
        'Giỏ hàng được giữ nguyên; vui lòng kiểm tra Đơn hàng của tôi trước để tránh đặt trùng.',
      );
    } on SocketException {
      _ensureAccess();
      throw const OrderCreateFailure(
        OrderCreateFailureKind.uncertainNetwork,
        'Mất kết nối trong lúc gửi đơn nên chưa rõ máy chủ đã tạo đơn hay chưa. '
        'Giỏ hàng được giữ nguyên; vui lòng kiểm tra Đơn hàng của tôi trước.',
      );
    } on http.ClientException {
      _ensureAccess();
      throw const OrderCreateFailure(
        OrderCreateFailureKind.uncertainNetwork,
        'Kết nối bị gián đoạn khi đặt đơn nên chưa rõ kết quả. '
        'Giỏ hàng được giữ nguyên; vui lòng kiểm tra Đơn hàng của tôi trước.',
      );
    } on StateError {
      _ensureAccess();
      throw const OrderCreateFailure(
        OrderCreateFailureKind.configuration,
        'Chức năng gửi đơn hiện đang bị khóa cấu hình an toàn.',
      );
    } catch (_) {
      _ensureAccess();
      throw const OrderCreateFailure(
        OrderCreateFailureKind.uncertainNetwork,
        'Không xác định được kết quả đặt đơn. Giỏ hàng được giữ nguyên; '
        'vui lòng kiểm tra Đơn hàng của tôi trước.',
      );
    }

    _ensureAccess();

    final status = response.statusCode;
    if (status == 400) {
      throw const OrderCreateFailure(
        OrderCreateFailureKind.validation,
        'Thông tin đặt đơn chưa hợp lệ. Vui lòng kiểm tra lại địa chỉ và giỏ hàng.',
        statusCode: 400,
      );
    }
    if (status == 403) {
      throw const OrderCreateFailure(
        OrderCreateFailureKind.forbidden,
        'Tài khoản hiện không có quyền tạo đơn hàng.',
        statusCode: 403,
      );
    }
    if (status == 404) {
      throw const OrderCreateFailure(
        OrderCreateFailureKind.notFound,
        'Chợ hoặc sản phẩm trong giỏ không còn tồn tại. Vui lòng kiểm tra lại giỏ hàng.',
        statusCode: 404,
      );
    }
    if (status == 409) {
      throw const OrderCreateFailure(
        OrderCreateFailureKind.conflict,
        'Tồn kho hoặc trạng thái chợ/gian hàng/sản phẩm vừa thay đổi nên chưa tạo được đơn. '
        'Giỏ hàng vẫn được giữ nguyên để bạn kiểm tra lại.',
        statusCode: 409,
      );
    }
    if (status == 503 &&
        normalizedPaymentMethod == paymentMethodBankTransfer &&
        _isBankTransferNotConfiguredError(response.bodyBytes)) {
      throw const OrderCreateFailure(
        OrderCreateFailureKind.configuration,
        'Thanh toán chuyển khoản QR hiện chưa được cấu hình trên máy chủ. '
        'Bạn có thể chuyển sang Tiền mặt khi nhận hàng.',
        statusCode: 503,
      );
    }
    if (status != 201) {
      // Với 5xx (ví dụ lỗi sau COMMIT ở order.service.js) hoặc mã ngoài dự kiến: coi là chưa rõ kết quả.
      throw OrderCreateFailure(
        OrderCreateFailureKind.uncertainServer,
        'Máy chủ trả lỗi ($status) nên chưa chắc chắn đơn đã được tạo hay chưa. '
        'Giỏ hàng được giữ nguyên; vui lòng kiểm tra Đơn hàng của tôi trước để tránh đặt trùng.',
        statusCode: status,
      );
    }

    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map<String, dynamic>) throw const FormatException();
      final data = decoded['data'];
      if (data is! Map<String, dynamic>) throw const FormatException();
      final order = ApiOrder.fromJson(data);
      final expectedCustomerId = _client.session.user!.id;
      if (!_uuid.hasMatch(order.id) ||
          order.customerId != expectedCustomerId ||
          order.marketId.toLowerCase() != normalizedMarketId) {
        throw const FormatException();
      }
      final parsedItems = _client
          .rows(data['items'])
          .map(ApiOrderItem.fromJson)
          .toList();
      final parsedHistory = _client
          .rows(data['status_history'])
          .map(ApiOrderStatusChange.fromJson)
          .toList();
      final parsedRefunds = data['refunds'] == null
          ? const <ApiOrderRefund>[]
          : _client.rows(data['refunds']).map(ApiOrderRefund.fromJson).toList();
      if (parsedItems.isEmpty ||
          parsedItems.any(
            (line) =>
                line.orderId != order.id || line.marketId != order.marketId,
          ) ||
          parsedHistory.any((entry) => entry.orderId != order.id) ||
          parsedRefunds.any((refund) => refund.orderId != order.id)) {
        throw const FormatException();
      }
      return OrderReadDetail(
        order: order,
        items: parsedItems,
        statusHistory: parsedHistory,
        refunds: parsedRefunds,
      );
    } catch (_) {
      // HTTP 201 đã về từ máy chủ nhưng payload lỗi/không khớp -> tuyệt đối không cho gửi mù lặp lại.
      throw const OrderCreateFailure(
        OrderCreateFailureKind.uncertainResponse,
        'Máy chủ đã phản hồi 201 nhưng dữ liệu đơn trả về chưa hợp lệ để xác minh mã đơn. '
        'Giỏ hàng được giữ nguyên; vui lòng kiểm tra Đơn hàng của tôi trước khi thao tác tiếp.',
        statusCode: 201,
      );
    }
  }

  bool _isBankTransferNotConfiguredError(List<int> bodyBytes) {
    try {
      final decoded = jsonDecode(utf8.decode(bodyBytes));
      if (decoded is! Map<String, dynamic>) return false;
      if (decoded['code'] == 'BANK_TRANSFER_NOT_CONFIGURED') return true;
      final errorText = decoded['error'];
      return errorText is String &&
          errorText.trim() ==
              'Bank transfer QR payment is currently not configured';
    } catch (_) {
      return false;
    }
  }

  void _ensureAccess() {
    if (!_client.hasAccess) {
      throw const OrderCreateFailure(
        OrderCreateFailureKind.staleSession,
        'Phiên đăng nhập đã thay đổi. Vui lòng mở lại từ phiên hiện tại.',
      );
    }
  }

  OrderCreateFailure _mapCatalogFailure(CatalogFailure error) {
    if (error.kind == CatalogFailureKind.unauthorized) {
      return OrderCreateFailure(
        OrderCreateFailureKind.unauthorized,
        error.message,
        statusCode: error.statusCode,
      );
    }
    if (error.kind == CatalogFailureKind.staleSession) {
      return OrderCreateFailure(
        OrderCreateFailureKind.staleSession,
        error.message,
        statusCode: error.statusCode,
      );
    }
    return OrderCreateFailure(
      OrderCreateFailureKind.configuration,
      error.message,
      statusCode: error.statusCode,
    );
  }
}
