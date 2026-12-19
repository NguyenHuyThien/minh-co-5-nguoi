import '../state/demo_checkout_controller.dart';
import '../utils/keyboard_layout.dart';
import '../state/demo_checkout_scope.dart';
import '../services/mock_order_service.dart';
import '../state/demo_order_scope.dart';
import 'demo_order_detail_page.dart';
import 'package:flutter/material.dart';
import '../models/checkout.dart';
import '../services/mock_checkout_service.dart';
import '../state/cart_scope.dart';
import '../utils/currency_formatter.dart';
import '../validators/auth_validators.dart';
import 'delivery_slot_page.dart';

class CheckoutPage extends StatefulWidget {
  const CheckoutPage({super.key, this.service, this.orderService});
  final MockCheckoutService? service;
  final MockOrderService? orderService;
  @override
  State<CheckoutPage> createState() => _CheckoutPageState();
}

class _CheckoutPageState extends State<CheckoutPage> {
  DemoCheckoutController? _draft, _ownedDraft;
  int _draftGeneration = -1;
  int? _boundRevision;
  final _pageFocus = FocusNode(
    debugLabel: 'checkout_navigation',
    skipTraversal: true,
  );
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();
  late MockCheckoutService _service;
  DeliverySlot? _slot;
  CheckoutQuote? _quote;
  String? _error;
  bool _busy = false;
  bool _creating = false;
  bool _failCreate = false;
  MockCheckoutScenario _scenario = MockCheckoutScenario.data;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? MockCheckoutService();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final cart = CartScope.maybeOf(context);
    final shared = DemoCheckoutScope.maybeOf(context);
    final provided = identical(shared?.cart, cart) ? shared : null;
    if (provided != null) {
      _ownedDraft?.dispose();
      _ownedDraft = null;
    } else if (cart != null && !identical(_ownedDraft?.cart, cart)) {
      _ownedDraft?.dispose();
      _ownedDraft = DemoCheckoutController(cart: cart);
    }
    final next = provided ?? _ownedDraft;
    final cartChanged =
        identical(next, _draft) &&
        _boundRevision != cart?.revision &&
        _draftGeneration == cart?.generation;
    if (!identical(next, _draft) || _boundRevision != cart?.revision) {
      _draft = next;
      _restoreDraft(cartChanged: cartChanged);
    }
  }

  void _restoreDraft({bool cartChanged = false}) {
    final draft = _draft;
    if (draft == null) return;
    _service =
        widget.service ??
        draft.value.service ??
        MockCheckoutService(scenario: draft.value.scenario);
    final expired = draft.prepare(_service);
    final value = draft.value;
    void restore(TextEditingController controller, String text) {
      if (controller.text != text) controller.text = text;
    }

    restore(_name, value.name);
    restore(_phone, value.phone);
    restore(_address, value.address);
    _slot = value.slot;
    _quote = value.quote;
    _scenario = value.scenario;
    _failCreate = value.failCreate;
    _draftGeneration = draft.cart.generation;
    _boundRevision = draft.cart.revision;
    _error = expired
        ? 'Khung giờ đã hết hiệu lực. Vui lòng chọn lại và xem báo phí.'
        : cartChanged
        ? 'Giỏ đã thay đổi. Vui lòng xem lại báo phí mẫu.'
        : null;
  }

  void _saveDraft() {
    _draft?.save(
      DemoCheckoutDraft(
        name: _name.text,
        phone: _phone.text,
        address: _address.text,
        slot: _slot,
        quote: _quote,
        service: _service,
        scenario: _scenario,
        failCreate: _failCreate,
      ),
      generation: _draftGeneration,
    );
  }

  @override
  void dispose() {
    _ownedDraft?.dispose();
    _pageFocus.dispose();
    _name.dispose();
    _phone.dispose();
    _address.dispose();
    super.dispose();
  }

  void _invalidate() {
    setState(() {
      _quote = null;
      _error = null;
    });
    _saveDraft();
  }

  Future<void> _chooseSlot() async {
    final cart = CartScope.maybeOf(context);
    final marketId = cart?.market?.id;
    if (marketId == null) return;
    // Chuyển focus sang vùng không nhập liệu trước khi Navigator ghi nhớ focus.
    _pageFocus.requestFocus();
    await Future<void>.value();
    if (!mounted) return;
    final result = await Navigator.push<DeliverySlot>(
      context,
      MaterialPageRoute(
        builder: (_) => DeliverySlotPage(marketId: marketId, service: _service),
      ),
    );
    if (!mounted) return;
    _pageFocus.requestFocus();
    if (!mounted || result == null) return;
    if (CartScope.maybeOf(context)?.market?.id != result.marketId) return;
    setState(() {
      _slot = result;
      _quote = null;
      _error = null;
    });
    _saveDraft();
  }

  Future<void> _loadQuote() async {
    if (_busy || !_form.currentState!.validate()) return;
    final cart = CartScope.maybeOf(context);
    if (cart == null || cart.market == null || cart.items.isEmpty) return;
    if (_slot == null) {
      setState(() => _error = 'Vui lòng chọn khung giờ nhận hàng.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
      _quote = null;
    });
    _saveDraft();
    try {
      final quote = await _service.quote(
        marketId: cart.market!.id,
        items: cart.items,
        slot: _slot!,
        recipient: DeliveryRecipient(
          name: _name.text.trim(),
          phone: _phone.text.trim(),
          address: _address.text.trim(),
        ),
      );
      if (!mounted) return;
      if (!quote.matches(cart)) {
        setState(
          () => _error = 'Giỏ đã thay đổi. Vui lòng xem lại báo phí mẫu.',
        );
      } else {
        setState(() => _quote = quote);
      }
    } on CheckoutException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Không tải được báo phí mẫu. Vui lòng thử lại.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        _saveDraft();
      }
    }
  }

  Future<void> _confirm() async {
    final quote = _quote;
    final cart = CartScope.maybeOf(context);
    final orders = DemoOrderScope.maybeOf(context);
    if (_busy || quote == null || cart == null) return;
    if (orders == null) {
      setState(
        () => _error =
            'Chưa có phiên đơn mẫu. Vui lòng mở từ luồng demo của ứng dụng.',
      );
      return;
    }
    if (!quote.matches(cart) || !quote.slot.canSelect(_service.now())) {
      setState(() {
        _quote = null;
        _error =
            'Giỏ hoặc khung giờ đã thay đổi. Vui lòng chọn lại giờ và xem báo phí.';
      });
      _saveDraft();
      return;
    }
    setState(() => _busy = true);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Tạo đơn mẫu?'),
        content: Text(
          'Tổng mẫu: ${formatVnd(quote.totalVnd)}. Chỉ lưu trong bộ nhớ, chưa gửi Backend và chưa thanh toán. Thành công sẽ xóa giỏ nhưng giữ chợ.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            key: const ValueKey('confirm_checkout_demo'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Tạo đơn mẫu'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (confirmed != true) {
      setState(() => _busy = false);
      return;
    }
    setState(() {
      _creating = true;
      _error = null;
    });
    try {
      final order = await orders.create(
        cart: cart,
        quote: quote,
        checkoutService: _service,
        service:
            widget.orderService ??
            MockOrderService(now: _service.now, failCreate: _failCreate),
      );
      if (!mounted) return;
      // Mở lại quyền điều hướng trước khi thay thế checkout đã sử dụng.
      setState(() {
        _creating = false;
        _busy = false;
      });
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => DemoOrderDetailPage(orderId: order.id),
        ),
      );
    } on DemoOrderException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on CheckoutException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Không tạo được đơn mẫu. Giỏ được giữ nguyên, vui lòng thử lại.',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _creating = false;
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cart = CartScope.maybeOf(context);
    final quote = _quote;
    final stale = quote != null && (cart == null || !quote.matches(cart));
    return PopScope(
      canPop: !_creating,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _creating) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Đang tạo đơn mẫu. Vui lòng chờ kết quả.'),
            ),
          );
        }
      },
      child: Focus(
        focusNode: _pageFocus,
        child: Scaffold(
          appBar: hasTightKeyboardSpace(context)
              ? null
              : AppBar(title: const Text('Checkout · Demo')),
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: Form(
                  key: _form,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    children: [
                      const Text(
                        'Checkout demo — dữ liệu mẫu, chưa tạo đơn thật. Không xác thực người dùng hoặc gọi Backend API.',
                      ),
                      const SizedBox(height: 16),
                      Text(
                        cart?.market?.name ?? 'Chưa chọn chợ',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      if (cart == null || cart.items.isEmpty)
                        const Text(
                          'Giỏ hàng đang trống. Hãy quay lại thêm sản phẩm.',
                        )
                      else ...[
                        for (final item in cart.items)
                          Card(
                            child: ListTile(
                              title: Text(item.product.name),
                              subtitle: Text(
                                'Gian hàng: ${item.product.stallName}\n${item.quantity} ${item.product.unit} × ${formatVnd(item.product.priceVnd)} (giá mẫu)\nGhi chú: ${item.note.isEmpty ? "Chưa có" : item.note}',
                              ),
                            ),
                          ),
                        TextFormField(
                          key: const ValueKey('recipient_name'),
                          controller: _name,
                          enabled: !_busy,
                          decoration: const InputDecoration(
                            labelText: 'Họ tên người nhận',
                          ),
                          validator: AuthValidators.fullName,
                          onChanged: (_) => _invalidate(),
                          textInputAction: TextInputAction.next,
                        ),
                        TextFormField(
                          key: const ValueKey('recipient_phone'),
                          controller: _phone,
                          enabled: !_busy,
                          decoration: const InputDecoration(
                            labelText: 'Số điện thoại người nhận',
                          ),
                          keyboardType: TextInputType.phone,
                          validator: AuthValidators.phone,
                          onChanged: (_) => _invalidate(),
                          textInputAction: TextInputAction.next,
                        ),
                        TextFormField(
                          key: const ValueKey('recipient_address'),
                          controller: _address,
                          enabled: !_busy,
                          decoration: const InputDecoration(
                            labelText: 'Địa chỉ nhận hàng',
                          ),
                          maxLines: 3,
                          validator: (value) => (value ?? '').trim().isEmpty
                              ? 'Vui lòng nhập địa chỉ nhận hàng'
                              : null,
                          onChanged: (_) => _invalidate(),
                        ),
                        const SizedBox(height: 16),
                        if (widget.service == null)
                          DropdownButton<MockCheckoutScenario>(
                            key: const ValueKey('checkout_scenario'),
                            isExpanded: true,
                            value: _scenario,
                            items: const [
                              DropdownMenuItem(
                                value: MockCheckoutScenario.data,
                                child: Text('Mẫu: dữ liệu bình thường'),
                              ),
                              DropdownMenuItem(
                                value: MockCheckoutScenario.empty,
                                child: Text('Mẫu: không có khung giờ'),
                              ),
                              DropdownMenuItem(
                                value: MockCheckoutScenario.error,
                                child: Text('Mẫu: lỗi tải dữ liệu'),
                              ),
                              DropdownMenuItem(
                                value: MockCheckoutScenario.outOfStock,
                                child: Text('Mẫu: sản phẩm hết hàng'),
                              ),
                              DropdownMenuItem(
                                value: MockCheckoutScenario.lockedStall,
                                child: Text('Mẫu: gian hàng bị khóa'),
                              ),
                              DropdownMenuItem(
                                value: MockCheckoutScenario.priceChanged,
                                child: Text('Mẫu: giá thay đổi'),
                              ),
                            ],
                            onChanged: _busy
                                ? null
                                : (value) {
                                    if (value == null) return;
                                    setState(() {
                                      _scenario = value;
                                      _service = MockCheckoutService(
                                        scenario: value,
                                      );
                                      _slot = null;
                                      _quote = null;
                                      _error = null;
                                    });
                                    _saveDraft();
                                  },
                          ),
                        OutlinedButton(
                          key: const ValueKey('choose_delivery_slot'),
                          onPressed: _busy ? null : _chooseSlot,
                          child: Text(
                            _slot?.label ?? 'Chọn khung giờ nhận hàng mẫu',
                          ),
                        ),
                        const Text(
                          'Giờ Việt Nam (UTC+7) · Hôm nay/ngày mai · Chọn trước ít nhất 30 phút. Phí mẫu cố định 15.000 đồng/đơn.',
                        ),
                        if (widget.orderService == null)
                          SwitchListTile(
                            key: const ValueKey('fail_create_order'),
                            title: const Text('Mô phỏng lỗi tạo đơn local'),
                            value: _failCreate,
                            onChanged: _busy
                                ? null
                                : (value) {
                                    setState(() => _failCreate = value);
                                    _saveDraft();
                                  },
                          ),
                        if (_creating)
                          const Text('Đang tạo đơn mẫu. Vui lòng chờ kết quả.'),
                        if (stale)
                          const Text(
                            'Giỏ đã thay đổi. Vui lòng xem lại báo phí mẫu.',
                          ),
                        if (_error != null)
                          Text(
                            _error!,
                            key: const ValueKey('checkout_error'),
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        if ((_busy && _quote == null) || _creating)
                          const Center(child: CircularProgressIndicator()),
                        FilledButton(
                          key: const ValueKey('load_checkout_quote'),
                          onPressed: _busy ? null : _loadQuote,
                          child: Text(
                            _error == null
                                ? 'Xem báo phí mẫu'
                                : 'Thử lại báo phí mẫu',
                          ),
                        ),
                        if (quote != null && !stale) ...[
                          Text(
                            'Tiền hàng mẫu: ${formatVnd(quote.subtotalVnd)}',
                          ),
                          Text('Phí dịch vụ mẫu: ${formatVnd(quote.feeVnd)}'),
                          Text(
                            'Tổng mẫu: ${formatVnd(quote.totalVnd)}',
                            key: const ValueKey('checkout_total'),
                          ),
                          const Text(
                            'Không phải giá thanh toán chính thức. Backend phải kiểm tra lại giá, phí và trạng thái khi có API thật.',
                          ),
                          FilledButton(
                            key: const ValueKey('checkout_demo'),
                            onPressed: _busy ? null : _confirm,
                            child: const Text('Tạo đơn mẫu'),
                          ),
                        ],
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
