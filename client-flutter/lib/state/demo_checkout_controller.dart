import 'package:flutter/foundation.dart';
import '../models/checkout.dart';
import '../services/mock_checkout_service.dart';
import 'cart_controller.dart';

// Chỉ trong bộ nhớ; không dùng chung với checkout HTTP 15.3.
class DemoCheckoutDraft {
  const DemoCheckoutDraft({
    this.name = '',
    this.phone = '',
    this.address = '',
    this.slot,
    this.quote,
    this.service,
    this.scenario = MockCheckoutScenario.data,
    this.failCreate = false,
  });
  final String name, phone, address;
  final DeliverySlot? slot;
  final CheckoutQuote? quote;
  final MockCheckoutService? service;
  final MockCheckoutScenario scenario;
  final bool failCreate;
}

class DemoCheckoutController extends ChangeNotifier {
  DemoCheckoutController({required this.cart}) : _generation = cart.generation {
    cart.addListener(_cartChanged);
  }
  final CartController cart;
  int _generation;
  DemoCheckoutDraft _value = const DemoCheckoutDraft();
  DemoCheckoutDraft get value => _value;
  void save(DemoCheckoutDraft draft, {required int generation}) {
    if (cart.generation != generation || _generation != generation) return;
    _value = draft;
    // Màn hình đã setState khi nhập; cache không gây dựng lại từng ký tự.
  }

  DemoCheckoutDraft _copy({
    bool clearSlot = false,
    bool clearQuote = false,
    MockCheckoutService? service,
  }) => DemoCheckoutDraft(
    name: _value.name,
    phone: _value.phone,
    address: _value.address,
    slot: clearSlot ? null : _value.slot,
    quote: clearQuote ? null : _value.quote,
    service: service ?? _value.service,
    scenario: service?.scenario ?? _value.scenario,
    failCreate: _value.failCreate,
  );
  void _cartChanged() {
    if (_generation != cart.generation) {
      _generation = cart.generation;
      _value = const DemoCheckoutDraft();
    } else {
      _value = _copy(clearQuote: true);
    }
    notifyListeners();
  }

  // Gọi khi gắn màn hình hoặc quay lại; không notify trong vòng đời build.
  bool prepare(MockCheckoutService service) {
    final slot = _value.slot;
    final expired = slot != null && !slot.canSelect(service.now());
    final otherMarket = slot != null && slot.marketId != cart.market?.id;
    final changedScenario =
        _value.service != null && _value.scenario != service.scenario;
    final clearSlot = expired || otherMarket || changedScenario;
    final quote = _value.quote;
    final clearQuote =
        clearSlot ||
        !identical(service, _value.service) ||
        (quote != null &&
            (!quote.matches(cart) ||
                quote.slot.id != slot?.id ||
                quote.recipient.name != _value.name.trim() ||
                quote.recipient.phone != _value.phone.trim() ||
                quote.recipient.address != _value.address.trim()));
    _value = _copy(
      clearSlot: clearSlot,
      clearQuote: clearQuote,
      service: service,
    );
    return expired;
  }

  @override
  void dispose() {
    cart.removeListener(_cartChanged);
    super.dispose();
  }
}
