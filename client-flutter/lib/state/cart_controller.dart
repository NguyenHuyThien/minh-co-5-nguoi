import 'package:flutter/foundation.dart';

import '../models/cart_item.dart';
import '../models/market.dart';
import '../models/product.dart';

class CartException implements Exception {
  const CartException(this.message);
  final String message;
}

class CartStockExceededException extends CartException {
  const CartStockExceededException(
    super.message, {
    required this.productId,
    required this.stockLimit,
    required this.currentTotalQuantity,
    required this.otherLinesQuantity,
    required this.maxAllowedForLine,
    required this.unit,
  });

  final String productId;
  final int stockLimit;
  final int currentTotalQuantity;
  final int otherLinesQuantity;
  final int maxAllowedForLine;
  final String unit;
}

/// Thông số giới hạn số lượng của một dòng hàng cụ thể khi chỉnh sửa trực tiếp.
class CartLineQuantityBounds {
  const CartLineQuantityBounds({
    required this.currentLineQuantity,
    required this.currentTotalQuantity,
    required this.otherLinesQuantity,
    required this.stockLimit,
    required this.maxAllowedForLine,
    required this.maxTechnicalQuantity,
  });

  final int currentLineQuantity;
  final int currentTotalQuantity;
  final int otherLinesQuantity;
  final int? stockLimit;

  /// Mức tối đa của dòng này để tổng theo productId <= stockLimit (null nếu Demo / không có giới hạn tồn).
  /// Có thể <= 0 nếu tồn kho bằng 0 hoặc các dòng ghi chú khác đã dùng hết/vượt tồn kho.
  final int? maxAllowedForLine;

  /// Mức tối đa về mặt kỹ thuật (số nguyên chính xác và tạm tính không tràn maxExactInteger).
  final int maxTechnicalQuantity;

  bool get isCurrentlyOverStock =>
      stockLimit != null && currentTotalQuantity > stockLimit!;

  /// Mức tối đa dương có thể áp dụng cho dòng này để vừa thỏa tồn kho vừa thỏa giới hạn kỹ thuật.
  int? get maxApplyQuantity {
    final stockMax = maxAllowedForLine;
    if (stockMax == null || stockMax <= 0) return null;
    if (maxTechnicalQuantity <= 0) return null;
    return stockMax < maxTechnicalQuantity ? stockMax : maxTechnicalQuantity;
  }
}

// Phiếu hoàn tác chỉ dùng một lần và chỉ trong cùng phiên chọn chợ.
class CartRemoval {
  CartRemoval._(this.item, this.index, this._generation, this._owner);
  final CartItem item;
  final int index;
  final int _generation;
  final CartController _owner;
  bool _restored = false;
}

class CartController extends ChangeNotifier {
  // Giới hạn kỹ thuật số nguyên chính xác, kể cả nếu chạy bằng Dart trên web.
  // Không phải giới hạn mua hàng hoặc tồn kho.
  static const maxExactInteger = 9007199254740991;
  final List<CartItem> _items = [];
  final Map<String, int> _verifiedStockByProductId = <String, int>{};
  Market? _market;
  int _nextId = 0;
  int _generation = 0;
  int _revision = 0;
  bool _skipSingleDeleteConfirm = false;
  bool _disposed = false;
  int get revision => _revision;
  // Đổi chợ/tạo đơn thành công bắt đầu phiên giỏ mới.
  int get generation => _generation;
  // Tùy chọn "Không hỏi lại" khi giảm 1 -> 0; chỉ giữ trong bộ nhớ phiên hiện tại.
  bool get skipSingleDeleteConfirm => _skipSingleDeleteConfirm;

  void rememberSkipSingleDeleteConfirm() {
    setSkipSingleDeleteConfirm(true);
  }

  void setSkipSingleDeleteConfirm(bool value) {
    if (_disposed || _skipSingleDeleteConfirm == value) return;
    _skipSingleDeleteConfirm = value;
    notifyListeners();
  }

  Market? get market => _market;
  List<CartItem> get items => List.unmodifiable(_items);
  int get totalVnd => _items.fold(0, (total, item) => total + item.subtotalVnd);

  // Giữ chợ nhưng kết thúc phiên giỏ, vô hiệu mọi phiếu Hoàn tác cũ.
  void clearAfterCheckout({required int expectedRevision}) {
    if (_revision != expectedRevision) {
      throw const CartException('Giỏ đã thay đổi, chưa thể xóa sau checkout.');
    }
    _items.clear();
    _verifiedStockByProductId.clear();
    _generation++;
    _revision++;
    notifyListeners();
  }

  /// Đồng bộ tồn kho đã xác minh từ GET của cùng chợ/phiên giỏ.
  /// Tuyệt đối không tăng [revision] để tránh làm mất khóa OrderSubmitGuard hoặc vòng lặp xác minh.
  void syncVerifiedStock(
    Map<String, int> stockByProductId, {
    required String expectedMarketId,
    required int expectedGeneration,
    int? expectedRevision,
  }) {
    if (_disposed ||
        _market?.id != expectedMarketId ||
        _generation != expectedGeneration ||
        (expectedRevision != null && _revision != expectedRevision)) {
      return;
    }
    var changed = false;
    for (final entry in stockByProductId.entries) {
      final clamped = entry.value < 0 ? 0 : entry.value;
      if (_verifiedStockByProductId[entry.key] != clamped) {
        _verifiedStockByProductId[entry.key] = clamped;
        changed = true;
      }
    }
    if (changed) notifyListeners();
  }

  /// Cập nhật tồn kho tươi cho một sản phẩm vừa tải thành công từ API cùng chợ đang mua.
  /// Không tăng [revision]; bỏ qua nếu khác chợ đang chọn.
  void syncProductStockIfSameMarket({
    required String marketId,
    required String productId,
    required int stockQuantity,
  }) {
    if (_disposed) return;
    if (_market != null && _market!.id != marketId) return;
    final clamped = stockQuantity < 0 ? 0 : stockQuantity;
    if (_verifiedStockByProductId[productId] == clamped) return;
    _verifiedStockByProductId[productId] = clamped;
    notifyListeners();
  }

  /// Trả về giới hạn tồn kho hiệu lực của [productId] (null đối với Demo không có tồn kho).
  /// Ưu tiên tồn kho mới xác minh từ máy chủ trong phiên giỏ hiện tại, sau đó tới [product.stockQuantity]
  /// và ảnh chụp dòng hiện có trong giỏ.
  int? effectiveStockLimit(String productId, {Product? product}) {
    final verified = _verifiedStockByProductId[productId];
    if (verified != null) return verified;
    if (product?.stockQuantity != null) {
      return product!.stockQuantity! < 0 ? 0 : product.stockQuantity!;
    }
    int? itemStock;
    for (final item in _items) {
      if (item.product.id != productId) continue;
      final s = item.product.stockQuantity;
      if (s == null) continue;
      final normalized = s < 0 ? 0 : s;
      if (itemStock == null || normalized < itemStock) {
        itemStock = normalized;
      }
    }
    return itemStock;
  }

  /// Số lượng tối đa còn có thể thêm mới cho [product] (null nếu Demo / không giới hạn tồn kho).
  int? remainingAddableStock(Product product) {
    final limit = effectiveStockLimit(product.id, product: product);
    if (limit == null) return null;
    final remaining = limit - totalQuantityForProduct(product.id);
    return remaining > 0 ? remaining : 0;
  }

  /// Tính giới hạn nhập số lượng trực tiếp cho một dòng hàng [id].
  CartLineQuantityBounds? lineQuantityBounds(String id) {
    final target = itemById(id);
    if (target == null) return null;
    final currentTotal = totalQuantityForProduct(target.product.id);
    final otherLines = currentTotal - target.quantity;
    final limit = effectiveStockLimit(
      target.product.id,
      product: target.product,
    );
    final maxAllowedForLine = limit == null ? null : limit - otherLines;

    final maxExact = BigInt.from(maxExactInteger);
    var otherSubtotal = BigInt.zero;
    for (final item in _items) {
      if (item.id == id) continue;
      otherSubtotal +=
          BigInt.from(item.product.priceVnd) * BigInt.from(item.quantity);
    }
    final remainingVnd = maxExact - otherSubtotal;
    final BigInt maxTechnicalBig;
    if (remainingVnd < BigInt.zero) {
      maxTechnicalBig = BigInt.zero;
    } else if (target.product.priceVnd <= 0) {
      maxTechnicalBig = maxExact;
    } else {
      final bySubtotal = remainingVnd ~/ BigInt.from(target.product.priceVnd);
      maxTechnicalBig = bySubtotal < maxExact ? bySubtotal : maxExact;
    }
    return CartLineQuantityBounds(
      currentLineQuantity: target.quantity,
      currentTotalQuantity: currentTotal,
      otherLinesQuantity: otherLines,
      stockLimit: limit,
      maxAllowedForLine: maxAllowedForLine,
      maxTechnicalQuantity: maxTechnicalBig.toInt(),
    );
  }

  CartItem? itemById(String id) {
    for (final item in _items) {
      if (item.id == id) return item;
    }
    return null;
  }

  /// Trả về dòng không ghi chú của [productId] trong giỏ nếu có.
  CartItem? noNoteItemForProduct(String productId) {
    for (final item in _items) {
      if (item.product.id == productId && item.note.isEmpty) return item;
    }
    return null;
  }

  /// Tổng số lượng của [productId] trên tất cả dòng trong giỏ (gồm cả dòng có ghi chú).
  int totalQuantityForProduct(String productId) => _items
      .where((item) => item.product.id == productId)
      .fold<int>(0, (sum, item) => sum + item.quantity);

  /// Số dòng có ghi chú của [productId] trong giỏ.
  int notedLineCountForProduct(String productId) => _items
      .where((item) => item.product.id == productId && item.note.isNotEmpty)
      .length;

  bool needsMarketChangeConfirmation(Market market) {
    return _items.isNotEmpty && _market?.id != market.id;
  }

  void selectMarket(Market market, {bool clearExisting = false}) {
    if (_market?.id == market.id) return;
    if (needsMarketChangeConfirmation(market) && !clearExisting) {
      throw const CartException('Cần xác nhận đổi chợ và xóa giỏ cũ.');
    }
    _items.clear();
    _verifiedStockByProductId.clear();
    _generation++;
    _market = market;
    _revision++;
    notifyListeners();
  }

  CartStockExceededException _buildStockExceededException({
    required Product product,
    required int stockLimit,
    required int currentTotal,
    required int otherLines,
    required bool isAddOrRestore,
  }) {
    final maxForLine = stockLimit - otherLines;
    final String message;
    if (isAddOrRestore) {
      final remaining = stockLimit - currentTotal;
      if (remaining <= 0) {
        message =
            'Số lượng trong giỏ đã đạt tồn kho hiện có ($stockLimit ${product.unit}).';
      } else {
        message =
            'Tổng số lượng vượt tồn kho hiện có ($stockLimit ${product.unit}). '
            'Chỉ có thể thêm tối đa $remaining ${product.unit}.';
      }
    } else if (stockLimit <= 0) {
      message =
          'Sản phẩm hiện đã hết tồn kho (0 ${product.unit}). Bạn chỉ có thể giảm số lượng hoặc xóa dòng này.';
    } else if (maxForLine <= 0) {
      message =
          'Tổng các dòng ghi chú khác đã đạt tồn kho hiện có ($stockLimit ${product.unit}). '
          'Vui lòng giảm dòng khác hoặc xóa dòng này.';
    } else if (currentTotal >= stockLimit) {
      message =
          'Số lượng trong giỏ đã đạt tồn kho hiện có ($stockLimit ${product.unit}). '
          'Mức tối đa cho dòng này là $maxForLine ${product.unit}.';
    } else {
      message =
          'Tổng số lượng vượt tồn kho hiện có ($stockLimit ${product.unit}). '
          'Mức tối đa cho dòng này là $maxForLine ${product.unit}.';
    }
    return CartStockExceededException(
      message,
      productId: product.id,
      stockLimit: stockLimit,
      currentTotalQuantity: currentTotal,
      otherLinesQuantity: otherLines,
      maxAllowedForLine: maxForLine,
      unit: product.unit,
    );
  }

  void _checkStockForIncrease({
    required Product product,
    required int oldLineQuantity,
    required int newLineQuantity,
    required bool isAddOrRestore,
  }) {
    final stockLimit = effectiveStockLimit(product.id, product: product);
    if (stockLimit == null) return;
    final currentTotal = totalQuantityForProduct(product.id);
    final otherLines = currentTotal - oldLineQuantity;
    final newTotal = BigInt.from(otherLines) + BigInt.from(newLineQuantity);
    if (newTotal <= BigInt.from(stockLimit)) return;
    // Cho phép giảm dòng đang vượt tồn để người dùng tự xử lý giỏ đã vượt.
    if (!isAddOrRestore && newLineQuantity < oldLineQuantity) return;
    throw _buildStockExceededException(
      product: product,
      stockLimit: stockLimit,
      currentTotal: currentTotal,
      otherLines: otherLines,
      isAddOrRestore: isAddOrRestore,
    );
  }

  void _validate(List<CartItem> items) {
    final limit = BigInt.from(maxExactInteger);
    var total = BigInt.zero;
    for (final item in items) {
      if (item.quantity <= 0) {
        throw const CartException('Số lượng phải là số nguyên dương.');
      }
      if (item.product.priceVnd < 0) {
        throw const CartException('Giá sản phẩm không hợp lệ.');
      }
      if (BigInt.from(item.quantity) > limit) {
        throw const CartException(
          'Số lượng vượt giới hạn số nguyên chính xác.',
        );
      }
      total += BigInt.from(item.product.priceVnd) * BigInt.from(item.quantity);
      if (total > limit) {
        throw const CartException(
          'Tạm tính vượt giới hạn số nguyên chính xác.',
        );
      }
    }
  }

  int _sumQuantity(int first, int second) {
    final sum = BigInt.from(first) + BigInt.from(second);
    if (sum > BigInt.from(maxExactInteger)) {
      throw const CartException('Số lượng vượt giới hạn số nguyên chính xác.');
    }
    return sum.toInt();
  }

  void _replaceItems(List<CartItem> items) {
    _validate(items);
    _items
      ..clear()
      ..addAll(items);
    _revision++;
    notifyListeners();
  }

  void add({
    required Market market,
    required Product product,
    int quantity = 1,
    String note = '',
  }) {
    if (product.marketId != market.id ||
        (_market != null && _market!.id != market.id)) {
      throw const CartException(
        'Sản phẩm không thuộc chợ đang mua. Hãy chọn lại chợ.',
      );
    }
    if (!product.inStock) {
      throw const CartException(
        'Sản phẩm đã hết hàng, không thể thêm vào giỏ.',
      );
    }
    if (quantity <= 0) {
      throw const CartException('Số lượng phải là số nguyên dương.');
    }
    // ID sản phẩm phải giữ cùng quan hệ chợ/gian hàng và đơn vị.
    if (_items.any(
      (item) =>
          item.product.id == product.id &&
          (item.product.stallId != product.stallId ||
              item.product.marketId != product.marketId ||
              item.product.unit != product.unit),
    )) {
      throw const CartException('Thông tin sản phẩm không nhất quán.');
    }
    _checkStockForIncrease(
      product: product,
      oldLineQuantity: 0,
      newLineQuantity: quantity,
      isAddOrRestore: true,
    );
    final normalizedNote = note.trim();
    final updated = List<CartItem>.of(_items);
    final index = updated.indexWhere(
      (item) => item.product.id == product.id && item.note == normalizedNote,
    );
    if (index < 0) {
      updated.add(
        CartItem(
          id: 'cart-${_nextId + 1}',
          product: product,
          quantity: quantity,
          note: normalizedNote,
        ),
      );
    } else {
      final item = updated[index];
      updated[index] = item.copyWith(
        quantity: _sumQuantity(item.quantity, quantity),
      );
    }
    _validate(updated);
    if (index < 0) _nextId++;
    _market ??= market;
    _replaceItems(updated);
  }

  void setQuantity(String id, int quantity) {
    final updated = List<CartItem>.of(_items);
    final index = updated.indexWhere((item) => item.id == id);
    if (index < 0) return;
    final current = updated[index];
    if (quantity <= 0) {
      throw const CartException('Số lượng phải là số nguyên dương.');
    }
    _checkStockForIncrease(
      product: current.product,
      oldLineQuantity: current.quantity,
      newLineQuantity: quantity,
      isAddOrRestore: false,
    );
    updated[index] = current.copyWith(quantity: quantity);
    _replaceItems(updated);
  }

  void updateNote(String id, String note) {
    final source = itemById(id);
    if (source == null) return;
    final normalizedNote = note.trim();
    var quantity = source.quantity;
    final updated = <CartItem>[];
    for (final item in _items) {
      if (item.id != id &&
          item.product.id == source.product.id &&
          item.note == normalizedNote) {
        quantity = _sumQuantity(quantity, item.quantity);
      } else {
        updated.add(item);
      }
    }
    final index = updated.indexWhere((item) => item.id == id);
    // Giữ ID của dòng đang chỉnh sửa; chỉ cộng số lượng dòng trùng ghi chú.
    updated[index] = source.copyWith(quantity: quantity, note: normalizedNote);
    _replaceItems(updated);
  }

  CartRemoval? remove(String id) {
    final index = _items.indexWhere((item) => item.id == id);
    if (index < 0) return null;
    final removal = CartRemoval._(_items[index], index, _generation, this);
    _items.removeAt(index);
    _revision++;
    notifyListeners();
    return removal;
  }

  /// Xóa hàng loạt nhiều dòng hàng trong một lần cập nhật.
  int removeAll(Iterable<String> ids) {
    final targets = ids.toSet();
    if (targets.isEmpty) return 0;
    final before = _items.length;
    _items.removeWhere((item) => targets.contains(item.id));
    final removed = before - _items.length;
    if (removed > 0) {
      _revision++;
      notifyListeners();
    }
    return removed;
  }

  bool restore(CartRemoval removal) {
    if (_disposed ||
        !identical(removal._owner, this) ||
        removal._restored ||
        removal._generation != _generation ||
        _market?.id != removal.item.product.marketId) {
      return false;
    }
    _checkStockForIncrease(
      product: removal.item.product,
      oldLineQuantity: 0,
      newLineQuantity: removal.item.quantity,
      isAddOrRestore: true,
    );
    final updated = List<CartItem>.of(_items);
    var quantity = removal.item.quantity;
    // Nếu đã thêm lại sản phẩm cùng ghi chú, gộp và phục hồi ID dòng cũ.
    updated.removeWhere((item) {
      if (item.product.id == removal.item.product.id &&
          item.note == removal.item.note) {
        quantity = _sumQuantity(quantity, item.quantity);
        return true;
      }
      return false;
    });
    final index = removal.index.clamp(0, updated.length);
    updated.insert(index, removal.item.copyWith(quantity: quantity));
    _validate(updated);
    removal._restored = true;
    _replaceItems(updated);
    return true;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
