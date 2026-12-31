import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../models/catalog_failure.dart';
import '../models/stall_application.dart';
import '../utils/catalog_json.dart';
import 'catalog_http_client.dart';

enum StallApplicationSubmitFailureKind {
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

class StallApplicationSubmitFailure implements Exception {
  const StallApplicationSubmitFailure(
    this.kind,
    this.message, {
    this.statusCode,
    this.backendCode,
  });

  final StallApplicationSubmitFailureKind kind;
  final String message;
  final int? statusCode;
  final String? backendCode;

  bool get isSessionFailure =>
      kind == StallApplicationSubmitFailureKind.unauthorized ||
      kind == StallApplicationSubmitFailureKind.staleSession;
}

/// Service gửi và theo dõi hồ sơ mở sạp của tiểu thương (`merchant`)
/// theo hợp đồng `backend/src/routes/stall-application.routes.js`.
/// Đợt 1 luôn gửi hồ sơ chưa gán vị trí sạp (không gửi `stallId`).
class MerchantStallApplicationService {
  const MerchantStallApplicationService(this._client);

  static const int maxStallNameLength = 150;
  static const int maxPhoneLength = 20;
  static const int maxDescriptionLength = 1000;
  static const Set<String> allowedStatuses = {
    'pending',
    'approved',
    'rejected',
  };
  static final RegExp _uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
    caseSensitive: false,
  );

  final CatalogHttpClient _client;

  void _ensureMerchantAccess() {
    _client.ensureAccess();
    if (_client.session.user?.role != 'merchant') {
      throw const CatalogFailure(
        CatalogFailureKind.forbidden,
        'Chức năng này chỉ dành cho tài khoản tiểu thương.',
      );
    }
  }

  Future<StallApplicationPage> getMyApplications({
    int page = 1,
    int limit = 20,
    String? status,
  }) async {
    _ensureMerchantAccess();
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
            !allowedStatuses.contains(effectiveStatus))) {
      throw CatalogFailure.invalid;
    }

    final json = await _client.envelope(
      '${_client.paths.stallApplications}/mine',
      query: {'page': '$page', 'limit': '$limit', 'status': ?effectiveStatus},
    );
    _ensureMerchantAccess();
    final merchantId = _client.session.user!.id;
    final items = _client
        .rows(json['data'])
        .map(StallApplication.fromJson)
        .toList();
    if (items.any(
      (app) =>
          app.applicantId.toLowerCase() != merchantId.toLowerCase() ||
          (effectiveStatus != null && app.status != effectiveStatus),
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
        items.length > limit) {
      throw CatalogFailure.invalid;
    }
    return StallApplicationPage(
      items: items,
      page: responsePage,
      limit: responseLimit,
      total: total,
      totalPages: totalPages,
    );
  }

  Future<StallApplication> getMyApplicationDetail(String applicationId) async {
    _ensureMerchantAccess();
    final normalizedId = applicationId.trim().toLowerCase();
    if (!_uuid.hasMatch(normalizedId)) throw CatalogFailure.invalid;

    final json = await _client.object(
      '${_client.paths.stallApplications}/mine/$normalizedId',
    );
    _ensureMerchantAccess();
    final app = StallApplication.fromJson(json);
    if (app.id.toLowerCase() != normalizedId ||
        app.applicantId.toLowerCase() !=
            _client.session.user!.id.toLowerCase()) {
      throw CatalogFailure.scope;
    }
    return app;
  }

  /// Gửi hồ sơ mở sạp chưa gán vị trí sạp (`stallId` không được gửi).
  Future<StallApplication> submitApplication({
    required String marketId,
    required String areaId,
    required String requestedStallName,
    String? businessDescription,
    String? contactPhone,
  }) async {
    _ensureSubmitAccess();

    final normalizedMarketId = marketId.trim().toLowerCase();
    final normalizedAreaId = areaId.trim().toLowerCase();
    if (!_uuid.hasMatch(normalizedMarketId) ||
        !_uuid.hasMatch(normalizedAreaId)) {
      throw const StallApplicationSubmitFailure(
        StallApplicationSubmitFailureKind.validation,
        'Vui lòng chọn chợ và khu vực hợp lệ.',
      );
    }

    final trimmedName = requestedStallName.trim();
    if (trimmedName.isEmpty || trimmedName.length > maxStallNameLength) {
      throw const StallApplicationSubmitFailure(
        StallApplicationSubmitFailureKind.validation,
        'Tên gian hàng dự kiến không được trống và tối đa 150 ký tự.',
      );
    }

    final trimmedDesc = businessDescription?.trim();
    if (trimmedDesc != null && trimmedDesc.length > maxDescriptionLength) {
      throw const StallApplicationSubmitFailure(
        StallApplicationSubmitFailureKind.validation,
        'Mô tả kinh doanh tối đa 1.000 ký tự.',
      );
    }

    final trimmedPhone = contactPhone?.trim();
    if (trimmedPhone != null && trimmedPhone.length > maxPhoneLength) {
      throw const StallApplicationSubmitFailure(
        StallApplicationSubmitFailureKind.validation,
        'Số điện thoại liên hệ tối đa 20 ký tự.',
      );
    }

    // Tuyệt đối không gửi stallId/stall_id/applicantId/merchantId.
    final payload = <String, Object?>{
      'marketId': normalizedMarketId,
      'areaId': normalizedAreaId,
      'requestedStallName': trimmedName,
      if (trimmedDesc != null && trimmedDesc.isNotEmpty)
        'businessDescription': trimmedDesc,
      if (trimmedPhone != null && trimmedPhone.isNotEmpty)
        'contactPhone': trimmedPhone,
    };

    final CatalogPostResponse response;
    try {
      response = await _client.postJsonRaw(
        _client.paths.stallApplications,
        body: payload,
      );
    } on CatalogFailure catch (error) {
      throw _mapCatalogFailure(error);
    } on TimeoutException {
      _ensureSubmitAccess();
      throw const StallApplicationSubmitFailure(
        StallApplicationSubmitFailureKind.timeout,
        'Gửi hồ sơ quá thời gian chờ. Vui lòng kiểm tra mục Hồ sơ của tôi trước khi gửi lại.',
      );
    } on SocketException {
      _ensureSubmitAccess();
      throw const StallApplicationSubmitFailure(
        StallApplicationSubmitFailureKind.network,
        'Không kết nối được máy chủ. Vui lòng kiểm tra mạng rồi thử lại.',
      );
    } on http.ClientException {
      _ensureSubmitAccess();
      throw const StallApplicationSubmitFailure(
        StallApplicationSubmitFailureKind.network,
        'Kết nối bị gián đoạn khi gửi hồ sơ. Vui lòng thử lại.',
      );
    } on StateError {
      _ensureSubmitAccess();
      throw const StallApplicationSubmitFailure(
        StallApplicationSubmitFailureKind.configuration,
        'Yêu cầu gửi hồ sơ đang bị chặn hoặc đang xử lý ở lượt khác.',
      );
    } catch (_) {
      _ensureSubmitAccess();
      throw const StallApplicationSubmitFailure(
        StallApplicationSubmitFailureKind.network,
        'Không thể gửi hồ sơ lúc này. Vui lòng thử lại.',
      );
    }

    _ensureSubmitAccess();
    final statusCode = response.statusCode;
    String? backendCode;
    try {
      final raw = jsonDecode(utf8.decode(response.bodyBytes));
      if (raw is Map<String, dynamic> && raw['code'] is String) {
        backendCode = raw['code'] as String;
      }
    } catch (_) {
      // Không để lỗi parse làm lộ dữ liệu kỹ thuật.
    }

    if (statusCode == 400) {
      throw StallApplicationSubmitFailure(
        StallApplicationSubmitFailureKind.validation,
        'Thông tin hồ sơ chưa hợp lệ. Vui lòng kiểm tra lại chợ, khu vực và tên gian hàng.',
        statusCode: 400,
        backendCode: backendCode,
      );
    }
    if (statusCode == 403) {
      throw StallApplicationSubmitFailure(
        StallApplicationSubmitFailureKind.forbidden,
        'Tài khoản hiện không có quyền gửi hồ sơ mở sạp.',
        statusCode: 403,
        backendCode: backendCode,
      );
    }
    if (statusCode == 404) {
      throw StallApplicationSubmitFailure(
        StallApplicationSubmitFailureKind.notFound,
        'Chợ hoặc khu vực đã chọn không còn tồn tại. Vui lòng chọn lại.',
        statusCode: 404,
        backendCode: backendCode,
      );
    }
    if (statusCode == 409) {
      final message = switch (backendCode) {
        'APPLICATION_EXISTS' =>
          'Bạn đã có một hồ sơ đang chờ duyệt tại chợ này. Vui lòng chờ Ban quản lý xử lý trước khi gửi hồ sơ mới.',
        'STALL_LIMIT_REACHED' =>
          'Bạn đã đạt giới hạn tối đa 2 sạp tại chợ này nên không thể đăng ký thêm.',
        _ =>
          'Không thể gửi hồ sơ do đã có hồ sơ chờ duyệt hoặc chạm giới hạn sở hữu sạp tại chợ này.',
      };
      throw StallApplicationSubmitFailure(
        StallApplicationSubmitFailureKind.conflict,
        message,
        statusCode: 409,
        backendCode: backendCode,
      );
    }
    if (statusCode >= 500) {
      throw StallApplicationSubmitFailure(
        StallApplicationSubmitFailureKind.server,
        'Hệ thống đang gặp sự cố khi tiếp nhận hồ sơ. Vui lòng kiểm tra Hồ sơ của tôi trước khi gửi lại.',
        statusCode: statusCode,
        backendCode: backendCode,
      );
    }
    if (statusCode != 201) {
      throw StallApplicationSubmitFailure(
        StallApplicationSubmitFailureKind.invalidResponse,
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
      final created = StallApplication.fromJson(data);
      final merchantId = _client.session.user!.id.toLowerCase();
      if (!_uuid.hasMatch(created.id) ||
          created.applicantId.toLowerCase() != merchantId ||
          created.marketId.toLowerCase() != normalizedMarketId ||
          created.areaId.toLowerCase() != normalizedAreaId) {
        throw const FormatException();
      }
      return created;
    } catch (_) {
      throw const StallApplicationSubmitFailure(
        StallApplicationSubmitFailureKind.invalidResponse,
        'Hồ sơ có thể đã được ghi nhận nhưng dữ liệu trả về chưa hợp lệ. Vui lòng kiểm tra Hồ sơ của tôi.',
        statusCode: 201,
      );
    }
  }

  void _ensureSubmitAccess() {
    if (!_client.hasAccess) {
      throw const StallApplicationSubmitFailure(
        StallApplicationSubmitFailureKind.staleSession,
        'Phiên đăng nhập đã thay đổi. Vui lòng đăng nhập lại.',
      );
    }
    if (_client.session.user?.role != 'merchant') {
      throw const StallApplicationSubmitFailure(
        StallApplicationSubmitFailureKind.forbidden,
        'Chức năng này chỉ dành cho tài khoản tiểu thương.',
      );
    }
  }

  StallApplicationSubmitFailure _mapCatalogFailure(CatalogFailure error) {
    if (error.kind == CatalogFailureKind.unauthorized) {
      return StallApplicationSubmitFailure(
        StallApplicationSubmitFailureKind.unauthorized,
        error.message,
        statusCode: error.statusCode,
      );
    }
    if (error.kind == CatalogFailureKind.staleSession) {
      return StallApplicationSubmitFailure(
        StallApplicationSubmitFailureKind.staleSession,
        error.message,
        statusCode: error.statusCode,
      );
    }
    return StallApplicationSubmitFailure(
      StallApplicationSubmitFailureKind.configuration,
      error.message,
      statusCode: error.statusCode,
    );
  }
}
