import 'package:flutter/foundation.dart';
import '../models/checkout.dart';
import '../models/demo_order.dart';
import '../services/mock_checkout_service.dart';
import '../services/mock_order_service.dart';
import 'cart_controller.dart';

class DemoOrderController extends ChangeNotifier {
  final List<DemoOrder> _orders = [];
  final Map<CheckoutQuote, Future<DemoOrder>> _pending = {};
  final Map<CheckoutQuote, DemoOrder> _completed = {};
  bool _creating = false;
  bool _disposed = false;
  int _nextId = 0;
  List<DemoOrder> get orders => List.unmodifiable(_orders);

  DemoOrder? byId(String id) {
    for (final order in _orders) {
      if (order.id == id) return order;
    }
    return null;
  }

  Future<DemoOrder> create({
    required CartController cart,
    required CheckoutQuote quote,
    required MockCheckoutService checkoutService,
    required MockOrderService service,
  }) {
    // Cùng bản báo phí chỉ tạo một lần, kể cả gọi lại sau thành công.
    final completed = _completed[quote];
    if (completed != null) return Future.value(completed);
    final pending = _pending[quote];
    if (pending != null) return pending;
    if (_disposed || _creating) {
      return Future.error(
        const DemoOrderException('Đang xử lý lượt tạo đơn khác.'),
      );
    }
    _creating = true;
    final future = _create(cart, quote, checkoutService, service);
    _pending[quote] = future;
    return future;
  }

  Future<DemoOrder> _create(
    CartController cart,
    CheckoutQuote quote,
    MockCheckoutService checkoutService,
    MockOrderService service,
  ) async {
    final revision = cart.revision;
    final market = cart.market;
    try {
      await Future<void>.value();
      if (market == null ||
          !quote.matches(cart) ||
          !quote.slot.canSelect(checkoutService.now())) {
        throw const DemoOrderException(
          'Giỏ hoặc khung giờ đã thay đổi. Vui lòng xem lại báo phí.',
        );
      }
      await service.prepareCreate();
      // Kiểm tra lại kịch bản mẫu (giá/hết hàng/khóa gian hàng) trước khi lưu.
      final checked = await checkoutService.quote(
        marketId: quote.marketId,
        items: quote.items,
        recipient: quote.recipient,
        slot: quote.slot,
      );
      if (_disposed ||
          revision != cart.revision ||
          !quote.matches(cart) ||
          !quote.slot.canSelect(checkoutService.now())) {
        throw const DemoOrderException(
          'Giỏ hoặc khung giờ đã thay đổi. Chưa tạo đơn; giỏ hiện tại được giữ nguyên.',
        );
      }
      if (checked.subtotalVnd != quote.subtotalVnd ||
          checked.feeVnd != quote.feeVnd) {
        throw const DemoOrderException(
          'Báo phí mẫu đã thay đổi. Vui lòng xem lại trước khi tạo đơn.',
        );
      }
      final at = service.now().toUtc();
      final order = DemoOrder(
        id: 'DEMO-${(++_nextId).toString().padLeft(4, "0")}',
        marketId: market.id,
        marketName: market.name,
        lines: [
          for (final item in quote.items)
            DemoOrderLine(
              productId: item.product.id,
              stallId: item.product.stallId,
              stallName: item.product.stallName,
              name: item.product.name,
              unit: item.product.unit,
              priceVnd: item.product.priceVnd,
              quantity: item.quantity,
              note: item.note,
            ),
        ],
        recipient: DeliveryRecipient(
          name: quote.recipient.name,
          phone: quote.recipient.phone,
          address: quote.recipient.address,
        ),
        slot: DeliverySlot(
          id: quote.slot.id,
          marketId: quote.slot.marketId,
          start: quote.slot.start,
          end: quote.slot.end,
        ),
        subtotalVnd: quote.subtotalVnd,
        feeVnd: quote.feeVnd,
        createdAt: at,
        history: [DemoOrderEvent(status: DemoOrderStatus.waiting, at: at)],
      );
      // Commit local đồng bộ, không await giữa lưu đơn và xóa giỏ.
      _orders.insert(0, order);
      _completed[quote] = order;
      cart.clearAfterCheckout(expectedRevision: revision);
      notifyListeners();
      return order;
    } finally {
      _pending.remove(quote);
      _creating = false;
    }
  }

  void simulateNext(String id, DateTime at) {
    final index = _orders.indexWhere((order) => order.id == id);
    if (index < 0 || _orders[index].status.next == null) return;
    _orders[index] = _orders[index].advance(at.toUtc());
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
