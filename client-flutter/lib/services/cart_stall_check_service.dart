import 'package:flutter/foundation.dart';

import '../models/cart_item.dart';
import '../models/catalog_failure.dart';
import '../models/product.dart';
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

/// Phân loại vấn đề tồn kho / khả dụng sản phẩm theo hợp đồng `GET /api/products/:id`
/// (chỉ áp dụng cho sản phẩm thuộc sạp đã được duyệt theo C03).
enum CartStockIssueKind {
  insufficientStock,
  outOfStock,
  hiddenOrUnavailable,
  unverified,
}

class CartProductCheckSnapshot {
  const CartProductCheckSnapshot.available({
    required this.productId,
    required Product this.product,
  }) : isHiddenOrUnavailable = false,
       failure = null;

  const CartProductCheckSnapshot.hiddenOrUnavailable({required this.productId})
    : product = null,
      isHiddenOrUnavailable = true,
      failure = null;

  const CartProductCheckSnapshot.unverified({
    required this.productId,
    required CatalogFailure this.failure,
  }) : product = null,
       isHiddenOrUnavailable = false;

  final String productId;
  final Product? product;
  final bool isHiddenOrUnavailable;
  final CatalogFailure? failure;

  bool get isUnverified => failure != null;

  int? get effectiveStock {
    final p = product;
    if (p == null) return null;
    if (!p.inStock) return 0;
    final stock = p.stockQuantity ?? 0;
    return stock < 0 ? 0 : stock;
  }
}

class CartStockIssue {
  const CartStockIssue({
    required this.productId,
    required this.productName,
    required this.stallName,
    required this.unit,
    required this.kind,
    required this.requestedQuantity,
    required this.affectedItems,
    this.availableStock,
    this.failure,
  });

  final String productId;
  final String productName;
  final String stallName;
  final String unit;
  final CartStockIssueKind kind;
  final int requestedQuantity;
  final List<CartItem> affectedItems;
  final int? availableStock;
  final CatalogFailure? failure;
}

enum CartStallCheckStatus { idle, checking, verified, blocked, error }

class CartStallCheckResult {
  const CartStallCheckResult({
    required this.marketId,
    required this.cartGeneration,
    required this.cartRevision,
    required this.status,
    this.verifiedStallsById = const {},
    this.verifiedProductsById = const {},
    this.issues = const [],
    this.stockIssues = const [],
    this.failure,
    this.isStockCheckError = false,
  });

  final String marketId;
  final int cartGeneration;
  final int cartRevision;
  final CartStallCheckStatus status;
  final Map<String, Stall> verifiedStallsById;
  final Map<String, CartProductCheckSnapshot> verifiedProductsById;
  final List<CartStallIssue> issues;
  final List<CartStockIssue> stockIssues;
  final CatalogFailure? failure;

  /// Đánh dấu lỗi mạng/máy chủ xảy ra ở bước kiểm tra tồn kho sản phẩm (sạp vẫn đã đọc được).
  final bool isStockCheckError;

  bool get isChecking => status == CartStallCheckStatus.checking;
  bool get isVerified => status == CartStallCheckStatus.verified;
  bool get isBlocked => status == CartStallCheckStatus.blocked;
  bool get isError => status == CartStallCheckStatus.error;
  bool get isStallCheckError => isError && !isStockCheckError;
  bool get canSubmitOrder =>
      isVerified && issues.isEmpty && stockIssues.isEmpty;

  List<CartStallIssue> get lockedStalls =>
      issues.where((i) => i.kind == CartStallIssueKind.locked).toList();

  List<CartStallIssue> get nonApprovedStalls =>
      issues.where((i) => i.kind == CartStallIssueKind.notApproved).toList();

  List<CartStallIssue> get missingStalls =>
      issues.where((i) => i.kind == CartStallIssueKind.missing).toList();

  bool get hasStallIssues => issues.isNotEmpty;
  bool get hasLockedStalls => lockedStalls.isNotEmpty;
  bool get hasNonApprovedStalls => nonApprovedStalls.isNotEmpty;
  bool get hasMissingStalls => missingStalls.isNotEmpty;

  List<CartStockIssue> get blockingStockIssues => stockIssues
      .where((i) => i.kind != CartStockIssueKind.unverified)
      .toList();

  List<CartStockIssue> get unverifiedStockIssues => stockIssues
      .where((i) => i.kind == CartStockIssueKind.unverified)
      .toList();

  List<CartStockIssue> get insufficientStockIssues => stockIssues
      .where((i) => i.kind == CartStockIssueKind.insufficientStock)
      .toList();

  List<CartStockIssue> get outOfStockIssues => stockIssues
      .where((i) => i.kind == CartStockIssueKind.outOfStock)
      .toList();

  List<CartStockIssue> get hiddenOrUnavailableIssues => stockIssues
      .where((i) => i.kind == CartStockIssueKind.hiddenOrUnavailable)
      .toList();

  bool get hasBlockingStockIssues => blockingStockIssues.isNotEmpty;
  bool get hasUnverifiedStock => unverifiedStockIssues.isNotEmpty;
  bool get hasAnyBlockingOrError =>
      isBlocked || isError || hasStallIssues || stockIssues.isNotEmpty;

  CartStallIssue? issueForStall(String stallId) {
    for (final issue in issues) {
      if (issue.stallId == stallId) return issue;
    }
    return null;
  }

  CartStockIssue? stockIssueForProduct(String productId) {
    for (final issue in stockIssues) {
      if (issue.productId == productId) return issue;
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
    return CartStallCheckResult.evaluateFromSnapshots(
      marketId: marketId,
      cartGeneration: cartGeneration,
      cartRevision: cartRevision,
      items: items,
      stallsById: stallsById,
      productsById: const {},
      checkProducts: false,
    );
  }

  /// Đánh giá kết hợp C03 gian hàng và tồn kho sản phẩm (chỉ cho sản phẩm thuộc sạp `approved`).
  factory CartStallCheckResult.evaluateFromSnapshots({
    required String marketId,
    required int cartGeneration,
    required int cartRevision,
    required List<CartItem> items,
    required Map<String, Stall> stallsById,
    required Map<String, CartProductCheckSnapshot> productsById,
    bool checkProducts = true,
  }) {
    final groupedByStall = <String, List<CartItem>>{};
    for (final item in items) {
      groupedByStall.putIfAbsent(item.product.stallId, () => []).add(item);
    }

    final stallIssues = <CartStallIssue>[];
    final approvedStallIds = <String>{};
    for (final entry in groupedByStall.entries) {
      final stallId = entry.key;
      final lines = List<CartItem>.unmodifiable(entry.value);
      final fallbackName = lines.first.product.stallName;
      final stall = stallsById[stallId];
      if (stall == null) {
        stallIssues.add(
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
      if (status == 'approved') {
        approvedStallIds.add(stallId);
        continue;
      }
      if (status == 'locked') {
        stallIssues.add(
          CartStallIssue(
            stallId: stallId,
            stallName: stall.name,
            kind: CartStallIssueKind.locked,
            affectedItems: lines,
            serverStatus: status,
          ),
        );
      } else {
        stallIssues.add(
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

    final stockIssues = <CartStockIssue>[];
    if (checkProducts) {
      final groupedByProduct = <String, List<CartItem>>{};
      for (final item in items) {
        if (!approvedStallIds.contains(item.product.stallId)) continue;
        groupedByProduct.putIfAbsent(item.product.id, () => []).add(item);
      }

      for (final entry in groupedByProduct.entries) {
        final productId = entry.key;
        final lines = List<CartItem>.unmodifiable(entry.value);
        final first = lines.first;
        final requestedQty = lines.fold<int>(
          0,
          (sum, line) => sum + line.quantity,
        );
        final stallName =
            stallsById[first.product.stallId]?.name ?? first.product.stallName;
        final snapshot = productsById[productId];
        if (snapshot == null || snapshot.isUnverified) {
          stockIssues.add(
            CartStockIssue(
              productId: productId,
              productName: first.product.name,
              stallName: stallName,
              unit: first.product.unit,
              kind: CartStockIssueKind.unverified,
              requestedQuantity: requestedQty,
              affectedItems: lines,
              failure:
                  snapshot?.failure ??
                  const CatalogFailure(
                    CatalogFailureKind.unavailable,
                    'Chưa xác minh được tồn kho sản phẩm. Vui lòng thử lại.',
                  ),
            ),
          );
          continue;
        }
        if (snapshot.isHiddenOrUnavailable) {
          stockIssues.add(
            CartStockIssue(
              productId: productId,
              productName: first.product.name,
              stallName: stallName,
              unit: first.product.unit,
              kind: CartStockIssueKind.hiddenOrUnavailable,
              requestedQuantity: requestedQty,
              affectedItems: lines,
            ),
          );
          continue;
        }
        final fresh = snapshot.product!;
        final availableStock = snapshot.effectiveStock ?? 0;
        if (!fresh.inStock || availableStock <= 0) {
          stockIssues.add(
            CartStockIssue(
              productId: productId,
              productName: fresh.name,
              stallName: stallName,
              unit: fresh.unit,
              kind: CartStockIssueKind.outOfStock,
              requestedQuantity: requestedQty,
              availableStock: 0,
              affectedItems: lines,
            ),
          );
        } else if (requestedQty > availableStock) {
          stockIssues.add(
            CartStockIssue(
              productId: productId,
              productName: fresh.name,
              stallName: stallName,
              unit: fresh.unit,
              kind: CartStockIssueKind.insufficientStock,
              requestedQuantity: requestedQty,
              availableStock: availableStock,
              affectedItems: lines,
            ),
          );
        }
      }
    }

    final blockingStock = stockIssues
        .where((i) => i.kind != CartStockIssueKind.unverified)
        .toList();
    final unverifiedStock = stockIssues
        .where((i) => i.kind == CartStockIssueKind.unverified)
        .toList();

    final CartStallCheckStatus overallStatus;
    CatalogFailure? failure;
    var isStockError = false;
    if (stallIssues.isEmpty && stockIssues.isEmpty) {
      overallStatus = CartStallCheckStatus.verified;
    } else if (stallIssues.isEmpty &&
        blockingStock.isEmpty &&
        unverifiedStock.isNotEmpty) {
      overallStatus = CartStallCheckStatus.error;
      failure = unverifiedStock.first.failure;
      isStockError = true;
    } else {
      overallStatus = CartStallCheckStatus.blocked;
      if (unverifiedStock.isNotEmpty) {
        failure = unverifiedStock.first.failure;
      }
    }

    return CartStallCheckResult(
      marketId: marketId,
      cartGeneration: cartGeneration,
      cartRevision: cartRevision,
      status: overallStatus,
      verifiedStallsById: Map<String, Stall>.unmodifiable(stallsById),
      verifiedProductsById: Map<String, CartProductCheckSnapshot>.unmodifiable(
        productsById,
      ),
      issues: List<CartStallIssue>.unmodifiable(stallIssues),
      stockIssues: List<CartStockIssue>.unmodifiable(stockIssues),
      failure: failure,
      isStockCheckError: isStockError,
    );
  }
}

/// Kiểm tra lại trạng thái gian hàng (`GET /api/stalls?marketId=...`) và tồn kho
/// các sản phẩm duy nhất thuộc sạp được phép (`GET /api/products/:id`).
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
    final stallsById = <String, Stall>{};
    for (final stall in stalls) {
      if (stallsById.containsKey(stall.id)) {
        throw CatalogFailure.invalid;
      }
      stallsById[stall.id] = stall;
    }

    // Chỉ kiểm tra sản phẩm duy nhất thuộc gian hàng được phép (`approved`) theo C03.
    final uniqueApprovedProducts = <String, Stall>{};
    for (final item in items) {
      final stall = stallsById[item.product.stallId];
      if (stall == null || stall.status != 'approved') continue;
      uniqueApprovedProducts.putIfAbsent(item.product.id, () => stall);
    }

    final client = _directory.client;
    final productsById = <String, CartProductCheckSnapshot>{};
    for (final entry in uniqueApprovedProducts.entries) {
      final productId = entry.key;
      final verifiedStall = entry.value;
      client.ensureAccess();
      try {
        final row = await client.object(
          '${client.paths.products}/${catalogId(productId)}',
        );
        if (row['id'] != productId ||
            row['market_id'] != marketId ||
            row['stall_id'] != verifiedStall.id) {
          throw CatalogFailure.scope;
        }
        if (row['area_id'] != null && row['area_id'] != verifiedStall.areaId) {
          throw CatalogFailure.scope;
        }
        final fresh = Product.fromJson(row, verifiedStall: verifiedStall);
        client.ensureAccess();
        if (fresh.status != 'approved') {
          productsById[productId] =
              CartProductCheckSnapshot.hiddenOrUnavailable(
                productId: productId,
              );
        } else {
          productsById[productId] = CartProductCheckSnapshot.available(
            productId: productId,
            product: fresh,
          );
        }
      } on CatalogFailure catch (failure) {
        if (failure.kind == CatalogFailureKind.unauthorized ||
            failure.kind == CatalogFailureKind.staleSession) {
          rethrow;
        }
        if (failure.kind == CatalogFailureKind.notFound) {
          productsById[productId] =
              CartProductCheckSnapshot.hiddenOrUnavailable(
                productId: productId,
              );
        } else {
          productsById[productId] = CartProductCheckSnapshot.unverified(
            productId: productId,
            failure: failure,
          );
        }
      } catch (_) {
        productsById[productId] = CartProductCheckSnapshot.unverified(
          productId: productId,
          failure: const CatalogFailure(
            CatalogFailureKind.unavailable,
            'Chưa kiểm tra được tồn kho sản phẩm. Vui lòng thử lại.',
          ),
        );
      }
    }

    return CartStallCheckResult.evaluateFromSnapshots(
      marketId: marketId,
      cartGeneration: cartGeneration,
      cartRevision: cartRevision,
      items: items,
      stallsById: stallsById,
      productsById: productsById,
    );
  }
}

/// Bộ điều khiển trạng thái xác minh gian hàng và tồn kho gắn với đúng một phiên Render UI và giỏ hàng.
/// - Loại bỏ tuyệt đối phản hồi muộn nếu giỏ đã đổi revision/generation, đổi chợ, mất quyền hoặc có lượt kiểm mới.
/// - Khi người dùng sửa số lượng, tự xóa hoặc hoàn tác dòng hàng trong cùng phiên chợ/generation,
///   đối chiếu lại ngay trên ảnh chụp trạng thái đã xác minh.
/// - Tuyệt đối không tự động xóa hoặc tự động sửa bất kỳ món nào khỏi giỏ.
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
  String? _lastVerifiedMarketId;
  int? _lastVerifiedGeneration;
  Map<String, Stall> _lastVerifiedStallsById = const {};
  Map<String, CartProductCheckSnapshot> _lastVerifiedProductsById = const {};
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

  void _clearLastVerified() {
    _lastVerifiedMarketId = null;
    _lastVerifiedGeneration = null;
    _lastVerifiedStallsById = const {};
    _lastVerifiedProductsById = const {};
  }

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  void _onCartChanged() {
    if (_disposed) return;
    final current = _result;
    final market = _cart.market;
    final items = _cart.items;

    if (market == null ||
        (_lastVerifiedMarketId != null &&
            (_lastVerifiedMarketId != market.id ||
                _lastVerifiedGeneration != _cart.generation))) {
      _clearLastVerified();
    }

    if (market == null || items.isEmpty) {
      if (current != null) {
        _requestToken++;
        _result = null;
        _emit();
      }
      return;
    }

    if (current != null &&
        current.marketId == market.id &&
        current.cartGeneration == _cart.generation &&
        current.cartRevision == _cart.revision) {
      return;
    }

    // Giỏ vừa thay đổi (sửa số lượng, tự xóa hoặc Hoàn tác):
    // vô hiệu mọi request đang bay của revision cũ để tránh áp kết quả cũ lên giỏ mới.
    _requestToken++;
    if (_lastVerifiedMarketId == market.id &&
        _lastVerifiedGeneration == _cart.generation &&
        _lastVerifiedStallsById.isNotEmpty) {
      final allStallsKnown = items.every(
        (item) => _lastVerifiedStallsById.containsKey(item.product.stallId),
      );
      final allApprovedProductsKnown = items.every((item) {
        final stall = _lastVerifiedStallsById[item.product.stallId];
        if (stall == null || stall.status != 'approved') return true;
        return _lastVerifiedProductsById.containsKey(item.product.id);
      });
      if (allStallsKnown && allApprovedProductsKnown) {
        _result = CartStallCheckResult.evaluateFromSnapshots(
          marketId: market.id,
          cartGeneration: _cart.generation,
          cartRevision: _cart.revision,
          items: items,
          stallsById: _lastVerifiedStallsById,
          productsById: _lastVerifiedProductsById,
        );
        _emit();
        return;
      }
    }

    if (current != null) {
      _result = null;
      _emit();
    }
  }

  /// Chủ động kiểm tra tươi trạng thái gian hàng (`GET /api/stalls`) và tồn kho sản phẩm
  /// thuộc sạp được phép (`GET /api/products/:id`).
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
      verifiedProductsById: existing?.verifiedProductsById ?? const {},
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
      _lastVerifiedMarketId = expectedMarketId;
      _lastVerifiedGeneration = expectedGeneration;
      _lastVerifiedStallsById = checked.verifiedStallsById;
      _lastVerifiedProductsById = checked.verifiedProductsById;

      final verifiedStocks = <String, int>{};
      for (final entry in checked.verifiedProductsById.entries) {
        final stock = entry.value.effectiveStock;
        if (stock != null) {
          verifiedStocks[entry.key] = stock;
        }
      }
      if (verifiedStocks.isNotEmpty) {
        _cart.syncVerifiedStock(
          verifiedStocks,
          expectedMarketId: expectedMarketId,
          expectedGeneration: expectedGeneration,
          expectedRevision: expectedRevision,
        );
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
        _clearLastVerified();
        _result = null;
        _emit();
        return null;
      }
      _clearLastVerified();
      final errored = CartStallCheckResult(
        marketId: expectedMarketId,
        cartGeneration: expectedGeneration,
        cartRevision: expectedRevision,
        status: CartStallCheckStatus.error,
        failure: failure,
        isStockCheckError: false,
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
      _clearLastVerified();
      final errored = CartStallCheckResult(
        marketId: expectedMarketId,
        cartGeneration: expectedGeneration,
        cartRevision: expectedRevision,
        status: CartStallCheckStatus.error,
        failure: const CatalogFailure(
          CatalogFailureKind.unavailable,
          'Chưa kiểm tra được trạng thái gian hàng. Vui lòng thử lại.',
        ),
        isStockCheckError: false,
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
    _clearLastVerified();
    _cart.removeListener(_onCartChanged);
    super.dispose();
  }
}
