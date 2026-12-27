import 'package:flutter/foundation.dart';

import '../models/cart_item.dart';
import '../models/catalog_failure.dart';
import '../models/stall.dart';
import '../state/cart_controller.dart';
import 'catalog_http_client.dart';
import 'catalog_services.dart';

/// Phân loại vấn đề trạng thái gian hàng theo hợp đồng `GET /api/stalls?marketId=...`
/// (`database/schema.sql` dòng 62–63: `pending | approved | locked | rejected`).
/// Tách rõ gian hàng được xác nhận `locked` với chưa duyệt và vắng dữ liệu.
enum CartStallIssueKind { locked, notApproved, missing }

class CartStallIssue {
  const CartStallIssue({
    required this.stallId,
    required this.stallName,
    required this.kind,
    required this.affectedItems,
    this.serverStatus,
  });

  final String stallId;
  final String stallName;
  final CartStallIssueKind kind;
  final List<CartItem> affectedItems;
  final String? serverStatus;
}

enum CartStallCheckStatus { idle, checking, verified, blocked, error }

class CartStallCheckResult {
  const CartStallCheckResult({
    required this.marketId,
    required this.cartGeneration,
    required this.cartRevision,
    required this.status,
    this.verifiedStallsById = const {},
    this.issues = const [],
    this.failure,
  });

  final String marketId;
  final int cartGeneration;
  final int cartRevision;
  final CartStallCheckStatus status;
  final Map<String, Stall> verifiedStallsById;
  final List<CartStallIssue> issues;
  final CatalogFailure? failure;

  bool get isChecking => status == CartStallCheckStatus.checking;
  bool get isVerified => status == CartStallCheckStatus.verified;
  bool get isBlocked => status == CartStallCheckStatus.blocked;
  bool get isError => status == CartStallCheckStatus.error;
  bool get canSubmitOrder => isVerified && issues.isEmpty;

  List<CartStallIssue> get lockedStalls =>
      issues.where((i) => i.kind == CartStallIssueKind.locked).toList();

  List<CartStallIssue> get nonApprovedStalls =>
      issues.where((i) => i.kind == CartStallIssueKind.notApproved).toList();

  List<CartStallIssue> get missingStalls =>
      issues.where((i) => i.kind == CartStallIssueKind.missing).toList();

  bool get hasLockedStalls => lockedStalls.isNotEmpty;
  bool get hasNonApprovedStalls => nonApprovedStalls.isNotEmpty;
  bool get hasMissingStalls => missingStalls.isNotEmpty;

  CartStallIssue? issueForStall(String stallId) {
    for (final issue in issues) {
      if (issue.stallId == stallId) return issue;
    }
    return null;
  }

  /// Đánh giá thuần theo danh sách gian hàng xác thực từ `GET /api/stalls?marketId=...`.
  /// Chỉ đánh dấu `locked` khi máy chủ trả chính xác `status == 'locked'`.
  factory CartStallCheckResult.evaluateFromStalls({
    required String marketId,
    required int cartGeneration,
    required int cartRevision,
    required List<CartItem> items,
    required Map<String, Stall> stallsById,
  }) {
    final grouped = <String, List<CartItem>>{};
    for (final item in items) {
      grouped.putIfAbsent(item.product.stallId, () => []).add(item);
    }

    final issues = <CartStallIssue>[];
    for (final entry in grouped.entries) {
      final stallId = entry.key;
      final lines = List<CartItem>.unmodifiable(entry.value);
      final fallbackName = lines.first.product.stallName;
      final stall = stallsById[stallId];
      if (stall == null) {
        issues.add(
          CartStallIssue(
            stallId: stallId,
            stallName: fallbackName,
            kind: CartStallIssueKind.missing,
            affectedItems: lines,
          ),
        );
        continue;
      }
      final status = stall.status;
      if (status == 'approved') continue;
      if (status == 'locked') {
        issues.add(
          CartStallIssue(
            stallId: stallId,
            stallName: stall.name,
            kind: CartStallIssueKind.locked,
            affectedItems: lines,
            serverStatus: status,
          ),
        );
      } else {
        issues.add(
          CartStallIssue(
            stallId: stallId,
            stallName: stall.name,
            kind: CartStallIssueKind.notApproved,
            affectedItems: lines,
            serverStatus: status,
          ),
        );
      }
    }

    return CartStallCheckResult(
      marketId: marketId,
      cartGeneration: cartGeneration,
      cartRevision: cartRevision,
      status: issues.isEmpty
          ? CartStallCheckStatus.verified
          : CartStallCheckStatus.blocked,
      verifiedStallsById: Map<String, Stall>.unmodifiable(stallsById),
      issues: List<CartStallIssue>.unmodifiable(issues),
    );
  }
}

/// Kiểm tra lại trạng thái hiện hành của các gian hàng trong giỏ qua `GET /api/stalls?marketId=...`.
class CartStallCheckService {
  const CartStallCheckService(this._directory);

  final HttpMarketDirectoryService _directory;

  Future<CartStallCheckResult> checkCart({
    required String marketId,
    required int cartGeneration,
    required int cartRevision,
    required List<CartItem> items,
  }) async {
    final stalls = await _directory.allStalls(marketId);
    final byId = <String, Stall>{};
    for (final stall in stalls) {
      if (byId.containsKey(stall.id)) {
        throw CatalogFailure.invalid;
      }
      byId[stall.id] = stall;
    }
    return CartStallCheckResult.evaluateFromStalls(
      marketId: marketId,
      cartGeneration: cartGeneration,
      cartRevision: cartRevision,
      items: items,
      stallsById: byId,
    );
  }
}

/// Bộ điều khiển trạng thái xác minh gian hàng gắn với đúng một phiên Render UI và giỏ hàng.
/// - Loại bỏ tuyệt đối phản hồi muộn nếu giỏ đã đổi revision/generation, đổi chợ, mất quyền hoặc có lượt kiểm mới.
/// - Khi người dùng tự xóa hoặc hoàn tác dòng hàng trong cùng chợ, đối chiếu lại ngay trên ảnh chụp trạng thái đã xác minh.
/// - Tuyệt đối không tự động xóa bất kỳ món nào khỏi giỏ.
class CartStallCheckController extends ChangeNotifier {
  CartStallCheckController({
    required CatalogHttpClient transport,
    required CartStallCheckService service,
    required CartController cart,
  }) : _transport = transport,
       _service = service,
       _cart = cart {
    _cart.addListener(_onCartChanged);
  }

  final CatalogHttpClient _transport;
  final CartStallCheckService _service;
  final CartController _cart;

  CartStallCheckResult? _result;
  int _requestToken = 0;
  bool _disposed = false;

  CartStallCheckResult? resultForCart(CartController cart) {
    final current = _result;
    final market = cart.market;
    if (current == null ||
        market == null ||
        cart.items.isEmpty ||
        current.marketId != market.id ||
        current.cartGeneration != cart.generation ||
        current.cartRevision != cart.revision) {
      return null;
    }
    return current;
  }

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  void _onCartChanged() {
    if (_disposed) return;
    final current = _result;
    final market = _cart.market;
    final items = _cart.items;
    if (market == null || items.isEmpty) {
      if (current != null) {
        _requestToken++;
        _result = null;
        _emit();
      }
      return;
    }
    if (current == null) return;
    if (current.marketId != market.id ||
        current.cartGeneration != _cart.generation) {
      _requestToken++;
      _result = null;
      _emit();
      return;
    }
    if (current.cartRevision == _cart.revision) return;

    // Giỏ cùng chợ vừa thay đổi (ví dụ người dùng tự bỏ món hoặc Hoàn tác):
    // vô hiệu mọi request đang bay của revision cũ.
    _requestToken++;
    if (current.verifiedStallsById.isNotEmpty) {
      final allKnown = items.every(
        (item) => current.verifiedStallsById.containsKey(item.product.stallId),
      );
      if (allKnown) {
        _result = CartStallCheckResult.evaluateFromStalls(
          marketId: market.id,
          cartGeneration: _cart.generation,
          cartRevision: _cart.revision,
          items: items,
          stallsById: current.verifiedStallsById,
        );
        _emit();
        return;
      }
    }
    _result = null;
    _emit();
  }

  /// Chủ động kiểm tra tươi trạng thái tất cả gian hàng trong giỏ qua `GET /api/stalls?marketId=...`.
  /// Trả về `null` nếu phản hồi bị hủy/muộn do giỏ thay đổi, phiên hết hạn hoặc có lượt mới hơn.
  Future<CartStallCheckResult?> verifyCart({bool force = false}) async {
    if (_disposed || !_transport.hasAccess) return null;
    final market = _cart.market;
    final snapshotItems = List<CartItem>.of(_cart.items);
    if (market == null || snapshotItems.isEmpty) {
      _requestToken++;
      _result = null;
      _emit();
      return null;
    }
    final expectedMarketId = market.id;
    final expectedGeneration = _cart.generation;
    final expectedRevision = _cart.revision;

    final existing = resultForCart(_cart);
    if (!force && existing != null && existing.isChecking) {
      return null;
    }

    final token = ++_requestToken;
    _result = CartStallCheckResult(
      marketId: expectedMarketId,
      cartGeneration: expectedGeneration,
      cartRevision: expectedRevision,
      status: CartStallCheckStatus.checking,
      verifiedStallsById: existing?.verifiedStallsById ?? const {},
    );
    _emit();

    try {
      final checked = await _service.checkCart(
        marketId: expectedMarketId,
        cartGeneration: expectedGeneration,
        cartRevision: expectedRevision,
        items: snapshotItems,
      );
      if (!_isCurrent(
        token: token,
        marketId: expectedMarketId,
        generation: expectedGeneration,
        revision: expectedRevision,
      )) {
        return null;
      }
      _result = checked;
      _emit();
      return checked;
    } on CatalogFailure catch (failure) {
      if (!_isCurrent(
        token: token,
        marketId: expectedMarketId,
        generation: expectedGeneration,
        revision: expectedRevision,
      )) {
        return null;
      }
      if (failure.kind == CatalogFailureKind.unauthorized ||
          failure.kind == CatalogFailureKind.staleSession) {
        _result = null;
        _emit();
        return null;
      }
      final errored = CartStallCheckResult(
        marketId: expectedMarketId,
        cartGeneration: expectedGeneration,
        cartRevision: expectedRevision,
        status: CartStallCheckStatus.error,
        failure: failure,
      );
      _result = errored;
      _emit();
      return errored;
    } catch (_) {
      if (!_isCurrent(
        token: token,
        marketId: expectedMarketId,
        generation: expectedGeneration,
        revision: expectedRevision,
      )) {
        return null;
      }
      final errored = CartStallCheckResult(
        marketId: expectedMarketId,
        cartGeneration: expectedGeneration,
        cartRevision: expectedRevision,
        status: CartStallCheckStatus.error,
        failure: const CatalogFailure(
          CatalogFailureKind.unavailable,
          'Chưa kiểm tra được trạng thái gian hàng. Vui lòng thử lại.',
        ),
      );
      _result = errored;
      _emit();
      return errored;
    }
  }

  bool _isCurrent({
    required int token,
    required String marketId,
    required int generation,
    required int revision,
  }) =>
      !_disposed &&
      _transport.hasAccess &&
      _requestToken == token &&
      _cart.market?.id == marketId &&
      _cart.generation == generation &&
      _cart.revision == revision;

  @override
  void dispose() {
    _disposed = true;
    _requestToken++;
    _cart.removeListener(_onCartChanged);
    super.dispose();
  }
}
