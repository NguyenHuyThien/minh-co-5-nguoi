import 'package:flutter/foundation.dart';

import 'cart_controller.dart';

class OrderSubmitBlock {
  const OrderSubmitBlock({required this.message, required this.isUncertain});

  final String message;
  final bool isUncertain;
}

/// Khóa chống gửi trùng đơn hàng theo phiên và theo ảnh chụp giỏ (generation, revision).
/// Khóa ngay cả khi lỗi (400/403/404/409) lẫn khi kết quả chưa rõ (5xx/timeout/mạng/201 lỗi),
/// giữ nguyên khóa kể cả sau khi Back rồi mở lại màn xác nhận cho đến khi người dùng chỉnh sửa giỏ.
class OrderSubmitGuard extends ChangeNotifier {
  bool _submitting = false;
  int? _lockedGeneration;
  int? _lockedRevision;
  OrderSubmitBlock? _lockBlock;
  bool _disposed = false;

  bool get submitting => _submitting;

  bool isLockedForCart(CartController cart) =>
      _lockBlock != null &&
      _lockedGeneration == cart.generation &&
      _lockedRevision == cart.revision;

  OrderSubmitBlock? blockForCart(CartController cart) =>
      isLockedForCart(cart) ? _lockBlock : null;

  bool beginSubmit(CartController cart) {
    if (_disposed ||
        _submitting ||
        isLockedForCart(cart) ||
        cart.items.isEmpty ||
        cart.market == null) {
      return false;
    }
    _submitting = true;
    notifyListeners();
    return true;
  }

  void endSubmit() {
    if (_disposed || !_submitting) return;
    _submitting = false;
    notifyListeners();
  }

  void markAttemptBlocked(
    CartController cart,
    String message, {
    required bool isUncertain,
  }) {
    if (_disposed) return;
    _lockedGeneration = cart.generation;
    _lockedRevision = cart.revision;
    _lockBlock = OrderSubmitBlock(message: message, isUncertain: isUncertain);
    _submitting = false;
    notifyListeners();
  }

  void clearLock() {
    if (_disposed) return;
    _lockedGeneration = null;
    _lockedRevision = null;
    _lockBlock = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
