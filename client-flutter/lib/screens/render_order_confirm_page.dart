import 'dart:async';

import 'package:flutter/material.dart';

import '../models/api_order.dart';
import '../models/cart_item.dart';
import '../services/cart_stall_check_service.dart';
import '../services/catalog_http_client.dart';
import '../services/order_create_service.dart';
import '../state/cart_controller.dart';
import '../state/cart_scope.dart';
import '../state/render_order_flow_scope.dart';
import '../theme/app_theme.dart';
import '../utils/currency_formatter.dart';
import '../utils/keyboard_layout.dart';
import '../utils/render_delivery_slot.dart';
import '../widgets/cart_quantity_dialog.dart';
import '../widgets/catalog_access_boundary.dart';
import '../widgets/render_ui_surfaces.dart';
import 'customer_order_list_page.dart';
import 'render_delivery_slot_page.dart';

/// Màn hình xác nhận đặt đơn Render UI (chỉ dùng dữ liệu phiên hiện tại, tách khỏi demo và 5 nháp 15.3).
/// Chống gửi trùng cả khi đang gửi lẫn khi kết quả chưa rõ; giữ nguyên giỏ nếu có lỗi.
class RenderOrderConfirmPage extends StatefulWidget {
  const RenderOrderConfirmPage({super.key, required this.transport});

  /// Phí giao hàng dự kiến cố định cho đơn mới (15.000 ₫/đơn).
  /// Chỉ dùng hiển thị ước tính trước khi đặt; máy chủ vẫn quyết định phí thực thu và tổng cuối.
  static const int estimatedDeliveryFeeVnd = 15000;

  final CatalogHttpClient transport;

  @override
  State<RenderOrderConfirmPage> createState() => _RenderOrderConfirmPageState();
}

class _RenderOrderConfirmPageState extends State<RenderOrderConfirmPage>
    with KeepFieldVisibleOnResize<RenderOrderConfirmPage> {
  final _formKey = GlobalKey<FormState>();
  final _addressController = TextEditingController();
  final _noteController = TextEditingController();
  RenderDeliverySlot? _selectedSlot;
  String _paymentMethod = OrderCreateService.paymentMethodCash;
  String? _localMessage;
  bool _initialStallCheckScheduled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialStallCheckScheduled) return;
    final flow = RenderOrderFlowScope.maybeOf(context, widget.transport);
    final cart = CartScope.maybeOfTransport(context, widget.transport);
    if (flow == null || cart == null || cart.items.isEmpty) return;
    _initialStallCheckScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !widget.transport.hasAccess) return;
      unawaited(flow.stallCheck.verifyCart(force: true));
    });
  }

  @override
  void dispose() {
    _addressController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _editStockItemQuantity(
    CartController cart,
    CartItem item,
    bool submitting,
  ) async {
    if (submitting || !widget.transport.hasAccess) return;
    final bounds = cart.lineQuantityBounds(item.id);
    if (bounds == null) return;
    final nextQty = await showDialog<int>(
      context: context,
      builder: (_) => CartQuantityDialog(item: item, bounds: bounds),
    );
    if (!mounted || nextQty == null || !widget.transport.hasAccess) return;
    if (cart.itemById(item.id) == null) return;
    try {
      cart.setQuantity(item.id, nextQty);
    } on CartException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  Future<void> _removeBlockedItem(
    CartController cart,
    CartItem item,
    bool submitting,
  ) async {
    if (submitting || !widget.transport.hasAccess) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Row(
          children: [
            DecoratedBox(
              decoration: const BoxDecoration(
                color: RenderDesignTokens.errorSurface,
                shape: BoxShape.circle,
              ),
              child: const Padding(
                padding: EdgeInsets.all(8),
                child: Icon(
                  Icons.delete_outline,
                  size: 20,
                  color: RenderDesignTokens.errorForeground,
                ),
              ),
            ),
            const SizedBox(width: 10),
            const Expanded(child: Text('Xóa dòng hàng?')),
          ],
        ),
        content: Text('Xóa "${item.product.name}" khỏi giỏ hàng?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            key: const ValueKey('confirm_cart_delete'),
            style: FilledButton.styleFrom(
              backgroundColor: RenderDesignTokens.errorForeground,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || !widget.transport.hasAccess) return;
    final removal = cart.remove(item.id);
    if (removal == null) return;
    final transport = widget.transport;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Đã xóa ${item.product.name}'),
          action: SnackBarAction(
            label: 'Hoàn tác',
            onPressed: () {
              if (!transport.hasAccess) return;
              try {
                if (!cart.restore(removal) && mounted) {
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Không thể hoàn tác dòng hàng trong phiên chợ hiện tại.',
                        ),
                      ),
                    );
                }
              } on CartException catch (error) {
                if (mounted) {
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(SnackBar(content: Text(error.message)));
                }
              }
            },
          ),
        ),
      );
  }

  Future<void> _openMyOrders(
    RenderOrderFlowScope flow, {
    String? highlightedOrderId,
    ApiOrder? createdOrder,
    bool clearStackToAccount = false,
  }) async {
    if (!mounted || !widget.transport.hasAccess) return;
    if (clearStackToAccount && flow.openOrdersTab != null) {
      flow.openOrdersTab!(
        highlightedOrderId: highlightedOrderId,
        createdOrder: createdOrder,
      );
      Navigator.of(context).popUntil((r) => r.isFirst);
      return;
    }
    final route = MaterialPageRoute<void>(
      builder: (_) => CustomerOrderListPage(
        service: flow.readService,
        transport: widget.transport,
        highlightedOrderId: highlightedOrderId,
        createdOrder: createdOrder,
      ),
    );
    if (clearStackToAccount) {
      await Navigator.of(context).pushAndRemoveUntil(route, (r) => r.isFirst);
    } else {
      await Navigator.of(context).push(route);
    }
  }

  Future<void> _pickDeliverySlot(RenderOrderFlowScope flow) async {
    if (flow.submitGuard.submitting || !widget.transport.hasAccess) return;
    FocusScope.of(context).unfocus();
    final picked = await Navigator.of(context).push<RenderDeliverySlot>(
      MaterialPageRoute<RenderDeliverySlot>(
        builder: (_) => RenderDeliverySlotPage(
          transport: widget.transport,
          now: flow.now,
          selectedSlot: _selectedSlot,
        ),
      ),
    );
    if (!mounted || picked == null || !widget.transport.hasAccess) return;
    setState(() {
      _selectedSlot = picked;
      _localMessage = null;
    });
  }

  Future<void> _submit(RenderOrderFlowScope flow, CartController cart) async {
    final guard = flow.submitGuard;
    final currentCheck = flow.stallCheck.resultForCart(cart);
    if (!flow.allowOrderCreation ||
        guard.submitting ||
        guard.isLockedForCart(cart) ||
        currentCheck == null ||
        !currentCheck.canSubmitOrder ||
        !widget.transport.hasAccess) {
      return;
    }
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final selectedSlot = _selectedSlot;
    if (selectedSlot == null) {
      setState(() {
        _localMessage =
            'Vui lòng chọn khung giờ giao hàng (hôm nay hoặc ngày mai theo giờ Việt Nam: '
            '08:00–10:00, 10:00–12:00 hoặc 14:00–16:00).';
      });
      return;
    }
    if (!selectedSlot.isSelectableAt(flow.now())) {
      setState(() {
        _selectedSlot = null;
        _localMessage =
            'Khung giờ giao còn ít hơn 30 phút nên đã hết hiệu lực. '
            'Vui lòng chọn lại khung giờ giao.';
      });
      return;
    }
    final market = cart.market;
    final snapshotItems = List<CartItem>.of(cart.items);
    if (market == null || snapshotItems.isEmpty) {
      setState(() => _localMessage = 'Giỏ hàng hiện đang trống.');
      return;
    }
    if (!guard.beginSubmit(cart)) return;

    FocusScope.of(context).unfocus();
    final snapshotRevision = cart.revision;
    if (mounted) setState(() => _localMessage = null);

    try {
      // Kiểm tra tươi trạng thái gian hàng ngay trước khi gửi POST /api/orders
      // để chặn kịp thời nếu gian hàng vừa bị khóa trong lúc khách đang nhập biểu mẫu.
      final freshCheck = await flow.stallCheck.verifyCart(force: true);
      if (!mounted || !widget.transport.hasAccess) return;
      if (freshCheck == null ||
          !freshCheck.canSubmitOrder ||
          cart.revision != snapshotRevision) {
        // Chưa phát POST /api/orders: không khóa OrderSubmitGuard để người dùng
        // có thể tự bỏ món thuộc sạp bị khóa hoặc kiểm tra lại trạng thái.
        guard.endSubmit();
        return;
      }

      final created = await flow.createService.createOrder(
        marketId: market.id,
        deliveryAddress: _addressController.text,
        deliveryNote: _noteController.text,
        deliverySlot: selectedSlot.startUtc,
        items: snapshotItems,
        paymentMethod: _paymentMethod,
      );
      if (!mounted || !widget.transport.hasAccess) return;

      // Chỉ xóa giỏ khi server xác nhận 201 hợp lệ và giỏ chưa bị thay đổi.
      if (cart.revision == snapshotRevision) {
        cart.clearAfterCheckout(expectedRevision: snapshotRevision);
      }
      guard.clearLock();
      guard.endSubmit();
      await _openMyOrders(
        flow,
        highlightedOrderId: created.order.id,
        createdOrder: created.order,
        clearStackToAccount: true,
      );
    } on OrderCreateFailure catch (error) {
      if (error.isSessionFailure) {
        guard.endSubmit();
      } else if (error.kind == OrderCreateFailureKind.configuration &&
          error.statusCode == 503) {
        // Lỗi thiếu cấu hình chuyển khoản xảy ra trước khi mở giao dịch tạo đơn:
        // giữ nguyên giỏ và không khóa nút gửi để khách chuyển ngay sang Tiền mặt.
        guard.endSubmit();
        if (mounted) {
          setState(() => _localMessage = error.message);
        }
      } else if (error.isUncertainOutcome) {
        // Kết quả chưa rõ: giữ nguyên giỏ và khóa gửi lại cho ảnh chụp giỏ hiện tại.
        guard.markAttemptBlocked(cart, error.message, isUncertain: true);
      } else {
        // Chặn gửi lặp ngay cả lỗi trước commit: giữ giỏ, khóa nút gửi cho ảnh chụp giỏ hiện tại,
        // chỉ cho tra cứu Đơn hàng của tôi hoặc quay lại chỉnh sửa giỏ.
        guard.markAttemptBlocked(
          cart,
          '${error.message} Nút gửi lại đã tạm khóa cho giỏ hiện tại để tránh gửi lặp; '
          'bạn có thể kiểm tra Đơn hàng của tôi hoặc quay lại chỉnh sửa giỏ hàng.',
          isUncertain: false,
        );
        // Nếu 409 Conflict do sạp vừa bị khóa trong cửa sổ race: đối chiếu chỉ đọc qua
        // GET /api/stalls?marketId=... (tuyệt đối không đoán từ chuỗi lỗi 409).
        if (error.kind == OrderCreateFailureKind.conflict &&
            mounted &&
            widget.transport.hasAccess &&
            cart.revision == snapshotRevision) {
          await flow.stallCheck.verifyCart(force: true);
        }
      }
    } catch (_) {
      guard.markAttemptBlocked(
        cart,
        'Không xác định được kết quả đặt đơn. Giỏ hàng được giữ nguyên; '
        'vui lòng kiểm tra Đơn hàng của tôi trước để tránh đặt trùng.',
        isUncertain: true,
      );
    } finally {
      if (guard.submitting) guard.endSubmit();
    }
  }

  Widget _buildPaymentMethodOption(
    BuildContext context, {
    required String value,
    required ValueKey<String> tileKey,
    required IconData icon,
    required String title,
    required String subtitle,
    required bool enabled,
  }) {
    final theme = Theme.of(context);
    final selected = _paymentMethod == value;
    return Material(
      color: selected
          ? RenderDesignTokens.softGreenSurface
          : RenderDesignTokens.softCreamTint,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(RenderDesignTokens.radiusControl),
        side: BorderSide(
          color: selected
              ? RenderDesignTokens.deepGreen
              : RenderDesignTokens.cardBorder,
          width: selected ? 1.5 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: tileKey,
        onTap: enabled
            ? () {
                if (_paymentMethod != value) {
                  setState(() {
                    _paymentMethod = value;
                    _localMessage = null;
                  });
                }
              }
            : null,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(
                  selected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                  size: 20,
                  color: selected
                      ? RenderDesignTokens.deepGreen
                      : RenderDesignTokens.inkSecondary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          icon,
                          size: 18,
                          color: selected
                              ? RenderDesignTokens.deepGreenDark
                              : RenderDesignTokens.inkPrimary,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            title,
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: selected
                                  ? RenderDesignTokens.deepGreenDark
                                  : RenderDesignTokens.inkPrimary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: RenderDesignTokens.inkSecondary,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String? _validateAddress(String? value) {
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) {
      return 'Vui lòng nhập địa chỉ giao hàng.';
    }
    if (trimmed.length > OrderCreateService.maxTextLength) {
      return 'Địa chỉ giao hàng tối đa 1.000 ký tự.';
    }
    return null;
  }

  String? _validateNote(String? value) {
    final trimmed = (value ?? '').trim();
    if (trimmed.length > OrderCreateService.maxTextLength) {
      return 'Ghi chú giao hàng tối đa 1.000 ký tự.';
    }
    return null;
  }

  Widget _buildIssueGroupBanner(
    BuildContext context, {
    required Key key,
    required String title,
    required String description,
    required List<CartStallIssue> issues,
    required bool submitting,
    required RenderOrderFlowScope flow,
    required bool isLockedStyle,
    bool showRetryButton = false,
  }) {
    final theme = Theme.of(context);
    final bg = isLockedStyle
        ? RenderDesignTokens.errorSurface
        : RenderDesignTokens.warningSurface;
    final border = isLockedStyle
        ? RenderDesignTokens.errorBorder
        : RenderDesignTokens.warningBorder;
    final titleColor = isLockedStyle
        ? RenderDesignTokens.errorForeground
        : RenderDesignTokens.warningForeground;
    return RenderSurfaceCard(
      key: key,
      backgroundColor: bg,
      borderColor: border,
      borderRadius: RenderDesignTokens.radiusBanner,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(
                  isLockedStyle ? Icons.lock_outline : Icons.info_outline,
                  size: 20,
                  color: titleColor,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: titleColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            description,
            style: theme.textTheme.bodySmall?.copyWith(
              color: RenderDesignTokens.inkPrimary,
            ),
          ),
          const SizedBox(height: 8),
          for (final issue in issues) ...[
            Text(
              '• Gian hàng: ${issue.stallName}',
              style: TextStyle(color: titleColor, fontWeight: FontWeight.w600),
            ),
            for (final item in issue.affectedItems)
              Padding(
                padding: const EdgeInsets.only(left: 12, top: 2),
                child: Text(
                  '– ${item.product.name} (×${item.quantity} ${item.product.unit}'
                  '${item.note.isEmpty ? "" : " · ${item.note}"})',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: RenderDesignTokens.inkPrimary,
                    fontFeatures: RenderDesignTokens.tabularFigures,
                  ),
                ),
              ),
          ],
          if (showRetryButton) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                key: const ValueKey('retry_stall_status_check'),
                style: OutlinedButton.styleFrom(
                  backgroundColor: RenderDesignTokens.cardSurface,
                  foregroundColor: titleColor,
                  side: BorderSide(color: border),
                ),
                onPressed: submitting
                    ? null
                    : () => unawaited(flow.stallCheck.verifyCart(force: true)),
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Kiểm tra lại trạng thái'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStockIssuesBanner(
    BuildContext context, {
    required CartStallCheckResult result,
    required bool submitting,
    required RenderOrderFlowScope flow,
  }) {
    final theme = Theme.of(context);
    final issues = result.blockingStockIssues;
    final hasOutOrHidden =
        result.outOfStockIssues.isNotEmpty ||
        result.hiddenOrUnavailableIssues.isNotEmpty;
    final bg = hasOutOrHidden
        ? RenderDesignTokens.errorSurface
        : RenderDesignTokens.warningSurface;
    final border = hasOutOrHidden
        ? RenderDesignTokens.errorBorder
        : RenderDesignTokens.warningBorder;
    final titleColor = hasOutOrHidden
        ? RenderDesignTokens.errorForeground
        : RenderDesignTokens.warningForeground;
    return RenderSurfaceCard(
      key: const ValueKey('checkout_stock_issues_banner'),
      backgroundColor: bg,
      borderColor: border,
      borderRadius: RenderDesignTokens.radiusBanner,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(
                  Icons.inventory_2_outlined,
                  size: 20,
                  color: titleColor,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Tồn kho hoặc khả dụng sản phẩm đã thay đổi',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: titleColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Giỏ hàng vẫn được giữ nguyên. Vui lòng giảm số lượng theo tồn kho '
            'hoặc bỏ món hết hàng / tạm ẩn trước khi đặt đơn.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: RenderDesignTokens.inkPrimary,
            ),
          ),
          const SizedBox(height: 8),
          for (final issue in issues)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                switch (issue.kind) {
                  CartStockIssueKind.insufficientStock =>
                    '• ${issue.productName}: trong giỏ ${issue.requestedQuantity} ${issue.unit}, '
                        'tồn kho hiện có ${issue.availableStock} ${issue.unit}.',
                  CartStockIssueKind.outOfStock =>
                    '• ${issue.productName}: hiện đã hết hàng (tồn kho: 0 ${issue.unit}).',
                  CartStockIssueKind.hiddenOrUnavailable =>
                    '• ${issue.productName}: sản phẩm đang tạm ẩn hoặc không còn bán.',
                  CartStockIssueKind.unverified =>
                    '• ${issue.productName}: chưa xác minh được tồn kho.',
                },
                style: theme.textTheme.bodySmall?.copyWith(
                  color: titleColor,
                  fontWeight: FontWeight.w600,
                  fontFeatures: RenderDesignTokens.tabularFigures,
                ),
              ),
            ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              key: const ValueKey('retry_stock_check'),
              style: OutlinedButton.styleFrom(
                backgroundColor: RenderDesignTokens.cardSurface,
                foregroundColor: titleColor,
                side: BorderSide(color: border),
              ),
              onPressed: submitting
                  ? null
                  : () => unawaited(flow.stallCheck.verifyCart(force: true)),
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Kiểm tra lại tồn kho'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStockStatusBadge(CartStockIssue issue) {
    final isError =
        issue.kind == CartStockIssueKind.outOfStock ||
        issue.kind == CartStockIssueKind.hiddenOrUnavailable;
    final label = switch (issue.kind) {
      CartStockIssueKind.insufficientStock =>
        'Vượt tồn kho (còn ${issue.availableStock} ${issue.unit})',
      CartStockIssueKind.outOfStock => 'Hết hàng (tồn kho: 0)',
      CartStockIssueKind.hiddenOrUnavailable => 'Tạm ẩn / không còn bán',
      CartStockIssueKind.unverified => 'Chưa xác minh tồn kho',
    };
    return RenderStatusPill(
      key: ValueKey('stock_status_badge_${issue.productId}'),
      label: label,
      icon: isError ? Icons.block_outlined : Icons.inventory_2_outlined,
      backgroundColor: isError
          ? RenderDesignTokens.errorSurface
          : RenderDesignTokens.warningSurface,
      borderColor: isError
          ? RenderDesignTokens.errorBorder
          : RenderDesignTokens.warningBorder,
      foregroundColor: isError
          ? RenderDesignTokens.errorForeground
          : RenderDesignTokens.warningForeground,
      compact: true,
    );
  }

  Widget _buildStallStatusBadge(CartStallIssue issue) {
    final isLocked = issue.kind == CartStallIssueKind.locked;
    final label = switch (issue.kind) {
      CartStallIssueKind.locked => 'Gian hàng bị khóa',
      CartStallIssueKind.notApproved =>
        issue.serverStatus == 'rejected'
            ? 'Gian hàng bị từ chối'
            : 'Gian hàng chưa duyệt',
      CartStallIssueKind.missing => 'Chưa xác minh được sạp',
    };
    return RenderStatusPill(
      key: ValueKey('stall_status_badge_${issue.stallId}'),
      label: label,
      icon: isLocked ? Icons.lock_outline : Icons.info_outline,
      backgroundColor: isLocked
          ? RenderDesignTokens.errorSurface
          : RenderDesignTokens.warningSurface,
      borderColor: isLocked
          ? RenderDesignTokens.errorBorder
          : RenderDesignTokens.warningBorder,
      foregroundColor: isLocked
          ? RenderDesignTokens.errorForeground
          : RenderDesignTokens.warningForeground,
      compact: true,
    );
  }

  int _estimatedDeliveryFeeVnd(CartController cart) =>
      cart.items.isEmpty ? 0 : RenderOrderConfirmPage.estimatedDeliveryFeeVnd;

  String _formatEstimatedTotalVnd(CartController cart) {
    final total =
        BigInt.from(cart.totalVnd) +
        BigInt.from(_estimatedDeliveryFeeVnd(cart));
    final digits = total.toString();
    final result = StringBuffer();
    for (var index = 0; index < digits.length; index++) {
      if (index > 0 && (digits.length - index) % 3 == 0) {
        result.write('.');
      }
      result.write(digits[index]);
    }
    return '$result ₫';
  }

  Widget _buildPinnedSubmitBar(
    BuildContext context, {
    required RenderOrderFlowScope flow,
    required CartController cart,
    required bool submitting,
    required bool canSubmit,
  }) {
    final theme = Theme.of(context);
    return Material(
      key: const ValueKey('confirm_pinned_bottom_bar'),
      color: RenderDesignTokens.cardSurface,
      elevation: 0,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: RenderDesignTokens.cardBorder)),
        ),
        child: SafeArea(
          top: false,
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: RenderDesignTokens.maxContentWidth,
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Tổng dự kiến: ${_formatEstimatedTotalVnd(cart)}',
                      key: const ValueKey('confirm_estimated_total'),
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: RenderDesignTokens.deepGreenDark,
                        fontWeight: FontWeight.w800,
                        fontFeatures: RenderDesignTokens.tabularFigures,
                      ),
                    ),
                    const SizedBox(height: 10),
                    FilledButton(
                      key: const ValueKey('submit_api_order'),
                      style: FilledButton.styleFrom(
                        backgroundColor: RenderDesignTokens.deepGreen,
                        foregroundColor: Colors.white,
                        minimumSize: const Size.fromHeight(
                          RenderDesignTokens.minTouchTarget,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                      ),
                      onPressed: canSubmit ? () => _submit(flow, cart) : null,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (submitting)
                            const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          else
                            const Icon(Icons.check_circle_outline, size: 20),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              submitting
                                  ? 'Đang gửi đơn hàng…'
                                  : 'Xác nhận đặt đơn',
                              textAlign: TextAlign.center,
                              softWrap: true,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final flow = RenderOrderFlowScope.maybeOf(context, widget.transport);
    final cart = CartScope.maybeOfTransport(context, widget.transport);
    final useFallbackSurface = !AppTheme.isRenderTheme(context);
    final theme = Theme.of(context);
    if (flow == null || cart == null) {
      return CatalogAccessBoundary(
        transport: widget.transport,
        child: Scaffold(
          backgroundColor: useFallbackSurface
              ? RenderDesignTokens.creamBackground
              : null,
          appBar: AppBar(title: const Text('Xác nhận đặt đơn')),
          body: const SafeArea(
            child: Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: RenderStatusStateView(
                  icon: Icons.error_outline,
                  iconBackground: RenderDesignTokens.errorSurface,
                  iconColor: RenderDesignTokens.errorForeground,
                  title: 'Phiên giỏ hàng không còn hợp lệ',
                  message:
                      'Phiên giỏ hàng không còn hợp lệ. Vui lòng quay lại.',
                ),
              ),
            ),
          ),
        ),
      );
    }

    return ListenableBuilder(
      listenable: Listenable.merge([flow.submitGuard, flow.stallCheck]),
      builder: (context, _) {
        final guard = flow.submitGuard;
        final submitting = guard.submitting;
        final block = guard.blockForCart(cart);
        final lockedByAttempt = block != null;
        final items = cart.items;
        final market = cart.market;
        final stallCheck = flow.stallCheck.resultForCart(cart);
        final checkingStalls =
            items.isNotEmpty && (stallCheck == null || stallCheck.isChecking);
        final stallsVerified = stallCheck != null && stallCheck.canSubmitOrder;

        final groups = <String, List<CartItem>>{};
        for (final item in items) {
          groups.putIfAbsent(item.product.stallId, () => []).add(item);
        }

        final canSubmit =
            flow.allowOrderCreation &&
            !submitting &&
            !lockedByAttempt &&
            stallsVerified &&
            market != null &&
            items.isNotEmpty &&
            widget.transport.hasAccess;
        final tightKeyboard = hasTightKeyboardSpace(context);

        return CatalogAccessBoundary(
          transport: widget.transport,
          child: PopScope<void>(
            canPop: !submitting,
            child: Scaffold(
              backgroundColor: useFallbackSurface
                  ? RenderDesignTokens.creamBackground
                  : null,
              appBar: tightKeyboard
                  ? null
                  : AppBar(
                      title: const Text('Xác nhận đặt đơn'),
                      automaticallyImplyLeading: !submitting,
                    ),
              bottomNavigationBar: tightKeyboard
                  ? null
                  : _buildPinnedSubmitBar(
                      context,
                      flow: flow,
                      cart: cart,
                      submitting: submitting,
                      canSubmit: canSubmit,
                    ),
              body: SafeArea(
                bottom: tightKeyboard,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: RenderDesignTokens.maxContentWidth,
                    ),
                    child: SingleChildScrollView(
                      key: const ValueKey('render_order_confirm_scroll'),
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // 1. Các cảnh báo trạng thái nổi bật trên đầu để dễ quét nhanh.
                            if (!flow.allowOrderCreation) ...[
                              const RenderInfoBanner(
                                key: ValueKey('order_submit_pending_decision'),
                                icon: Icons.shield_outlined,
                                message:
                                    'Chức năng gửi đơn hiện tạm khóa an toàn. '
                                    'Bạn vẫn có thể kiểm tra giỏ hàng, nhập địa chỉ và '
                                    'chọn khung giờ giao dự kiến.',
                                backgroundColor:
                                    RenderDesignTokens.warningSurface,
                                borderColor: RenderDesignTokens.warningBorder,
                                iconColor: RenderDesignTokens.warningForeground,
                                textColor: RenderDesignTokens.inkPrimary,
                              ),
                              const SizedBox(
                                height: RenderDesignTokens.spaceMd,
                              ),
                            ],
                            if (checkingStalls && !submitting) ...[
                              const RenderSurfaceCard(
                                key: ValueKey('checkout_stall_check_loading'),
                                backgroundColor:
                                    RenderDesignTokens.softCreamTint,
                                borderColor: RenderDesignTokens.cardBorder,
                                borderRadius: RenderDesignTokens.radiusBanner,
                                padding: EdgeInsets.all(14),
                                child: Row(
                                  children: [
                                    SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.2,
                                        color: RenderDesignTokens.deepGreen,
                                      ),
                                    ),
                                    SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        'Đang kiểm tra trạng thái gian hàng và tồn kho…',
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(
                                height: RenderDesignTokens.spaceMd,
                              ),
                            ],
                            if (stallCheck != null &&
                                stallCheck.isStallCheckError) ...[
                              RenderSurfaceCard(
                                key: const ValueKey(
                                  'checkout_stall_check_error',
                                ),
                                backgroundColor:
                                    RenderDesignTokens.warningSurface,
                                borderColor: RenderDesignTokens.warningBorder,
                                borderRadius: RenderDesignTokens.radiusBanner,
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const Padding(
                                          padding: EdgeInsets.only(top: 1),
                                          child: Icon(
                                            Icons.wifi_off_outlined,
                                            size: 19,
                                            color: RenderDesignTokens
                                                .warningForeground,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            stallCheck.failure?.message ??
                                                'Chưa kiểm tra được trạng thái gian hàng.',
                                            style: theme.textTheme.titleSmall
                                                ?.copyWith(
                                                  color: RenderDesignTokens
                                                      .warningForeground,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      'Không khẳng định gian hàng bị khóa. Giỏ hàng vẫn được giữ nguyên; vui lòng kiểm tra lại trạng thái trước khi đặt đơn.',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color:
                                                RenderDesignTokens.inkPrimary,
                                          ),
                                    ),
                                    const SizedBox(height: 10),
                                    Align(
                                      alignment: Alignment.centerLeft,
                                      child: OutlinedButton.icon(
                                        key: const ValueKey(
                                          'retry_stall_status_check',
                                        ),
                                        style: OutlinedButton.styleFrom(
                                          backgroundColor:
                                              RenderDesignTokens.cardSurface,
                                          foregroundColor: RenderDesignTokens
                                              .warningForeground,
                                          side: const BorderSide(
                                            color: RenderDesignTokens
                                                .warningBorder,
                                          ),
                                        ),
                                        onPressed: submitting
                                            ? null
                                            : () => unawaited(
                                                flow.stallCheck.verifyCart(
                                                  force: true,
                                                ),
                                              ),
                                        icon: const Icon(
                                          Icons.refresh,
                                          size: 18,
                                        ),
                                        label: const Text('Thử kiểm tra lại'),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(
                                height: RenderDesignTokens.spaceMd,
                              ),
                            ],
                            if (stallCheck != null &&
                                (stallCheck.isStockCheckError ||
                                    stallCheck.hasUnverifiedStock)) ...[
                              RenderSurfaceCard(
                                key: const ValueKey(
                                  'checkout_stock_check_error',
                                ),
                                backgroundColor:
                                    RenderDesignTokens.warningSurface,
                                borderColor: RenderDesignTokens.warningBorder,
                                borderRadius: RenderDesignTokens.radiusBanner,
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const Padding(
                                          padding: EdgeInsets.only(top: 1),
                                          child: Icon(
                                            Icons.wifi_off_outlined,
                                            size: 19,
                                            color: RenderDesignTokens
                                                .warningForeground,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            stallCheck.failure?.message ??
                                                'Chưa xác minh được tồn kho sản phẩm.',
                                            style: theme.textTheme.titleSmall
                                                ?.copyWith(
                                                  color: RenderDesignTokens
                                                      .warningForeground,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      'Không khẳng định sản phẩm hết hàng hay gian hàng bị khóa. '
                                      'Giỏ hàng vẫn được giữ nguyên; vui lòng kiểm tra lại tồn kho trước khi đặt đơn.',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color:
                                                RenderDesignTokens.inkPrimary,
                                          ),
                                    ),
                                    const SizedBox(height: 10),
                                    Align(
                                      alignment: Alignment.centerLeft,
                                      child: OutlinedButton.icon(
                                        key: const ValueKey(
                                          'retry_stock_check_error',
                                        ),
                                        style: OutlinedButton.styleFrom(
                                          backgroundColor:
                                              RenderDesignTokens.cardSurface,
                                          foregroundColor: RenderDesignTokens
                                              .warningForeground,
                                          side: const BorderSide(
                                            color: RenderDesignTokens
                                                .warningBorder,
                                          ),
                                        ),
                                        onPressed: submitting
                                            ? null
                                            : () => unawaited(
                                                flow.stallCheck.verifyCart(
                                                  force: true,
                                                ),
                                              ),
                                        icon: const Icon(
                                          Icons.refresh,
                                          size: 18,
                                        ),
                                        label: const Text('Thử kiểm tra lại'),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(
                                height: RenderDesignTokens.spaceMd,
                              ),
                            ],
                            if (stallCheck != null &&
                                stallCheck.hasBlockingStockIssues) ...[
                              _buildStockIssuesBanner(
                                context,
                                result: stallCheck,
                                submitting: submitting,
                                flow: flow,
                              ),
                              const SizedBox(
                                height: RenderDesignTokens.spaceMd,
                              ),
                            ],
                            if (stallCheck != null && stallCheck.isBlocked) ...[
                              if (stallCheck.hasLockedStalls) ...[
                                _buildIssueGroupBanner(
                                  context,
                                  key: const ValueKey(
                                    'checkout_locked_stalls_banner',
                                  ),
                                  title: 'Có gian hàng trong giỏ đang bị khóa',
                                  description:
                                      'Vui lòng tự bỏ các món thuộc gian hàng bị khóa khỏi giỏ trước khi đặt đơn. '
                                      'Ứng dụng không tự xóa món; các món hợp lệ còn lại vẫn được giữ nguyên.',
                                  issues: stallCheck.lockedStalls,
                                  submitting: submitting,
                                  flow: flow,
                                  isLockedStyle: true,
                                  showRetryButton: true,
                                ),
                                const SizedBox(
                                  height: RenderDesignTokens.spaceMd,
                                ),
                              ],
                              if (stallCheck.hasNonApprovedStalls) ...[
                                _buildIssueGroupBanner(
                                  context,
                                  key: const ValueKey(
                                    'checkout_non_approved_stalls_banner',
                                  ),
                                  title:
                                      'Có gian hàng chưa được duyệt hoạt động',
                                  description:
                                      'Gian hàng chưa ở trạng thái được duyệt kinh doanh (không phải trạng thái bị khóa). '
                                      'Vui lòng tự bỏ các món sau khỏi giỏ trước khi đặt đơn.',
                                  issues: stallCheck.nonApprovedStalls,
                                  submitting: submitting,
                                  flow: flow,
                                  isLockedStyle: false,
                                  showRetryButton: !stallCheck.hasLockedStalls,
                                ),
                                const SizedBox(
                                  height: RenderDesignTokens.spaceMd,
                                ),
                              ],
                              if (stallCheck.hasMissingStalls) ...[
                                _buildIssueGroupBanner(
                                  context,
                                  key: const ValueKey(
                                    'checkout_missing_stalls_banner',
                                  ),
                                  title:
                                      'Không tìm thấy thông tin gian hàng trên máy chủ',
                                  description:
                                      'Chưa đủ căn cứ kết luận gian hàng bị khóa. '
                                      'Vui lòng kiểm tra lại trạng thái hoặc tự bỏ các món không xác minh được khỏi giỏ.',
                                  issues: stallCheck.missingStalls,
                                  submitting: submitting,
                                  flow: flow,
                                  isLockedStyle: false,
                                  showRetryButton:
                                      !stallCheck.hasLockedStalls &&
                                      !stallCheck.hasNonApprovedStalls,
                                ),
                                const SizedBox(
                                  height: RenderDesignTokens.spaceMd,
                                ),
                              ],
                            ],
                            if (block != null) ...[
                              RenderSurfaceCard(
                                key: ValueKey(
                                  block.isUncertain
                                      ? 'order_uncertain_banner'
                                      : 'order_submit_error',
                                ),
                                backgroundColor:
                                    RenderDesignTokens.errorSurface,
                                borderColor: RenderDesignTokens.errorBorder,
                                borderRadius: RenderDesignTokens.radiusBanner,
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            top: 1,
                                          ),
                                          child: Icon(
                                            block.isUncertain
                                                ? Icons.help_outline
                                                : Icons.error_outline,
                                            size: 20,
                                            color: RenderDesignTokens
                                                .errorForeground,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            block.message,
                                            style: theme.textTheme.bodyMedium
                                                ?.copyWith(
                                                  color: RenderDesignTokens
                                                      .errorForeground,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 10),
                                    OutlinedButton.icon(
                                      key: ValueKey(
                                        block.isUncertain
                                            ? 'check_orders_after_uncertain'
                                            : 'check_orders_after_error',
                                      ),
                                      style: OutlinedButton.styleFrom(
                                        backgroundColor:
                                            RenderDesignTokens.cardSurface,
                                        foregroundColor:
                                            RenderDesignTokens.errorForeground,
                                        side: const BorderSide(
                                          color: RenderDesignTokens.errorBorder,
                                        ),
                                      ),
                                      onPressed: submitting
                                          ? null
                                          : () => _openMyOrders(flow),
                                      icon: const Icon(
                                        Icons.receipt_long_outlined,
                                      ),
                                      label: const Text(
                                        'Kiểm tra Đơn hàng của tôi',
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(
                                height: RenderDesignTokens.spaceMd,
                              ),
                            ],
                            if (_localMessage != null) ...[
                              RenderInfoBanner(
                                key: const ValueKey('order_submit_local_error'),
                                icon: Icons.warning_amber_rounded,
                                message: _localMessage!,
                                backgroundColor:
                                    RenderDesignTokens.errorSurface,
                                borderColor: RenderDesignTokens.errorBorder,
                                iconColor: RenderDesignTokens.errorForeground,
                                textColor: RenderDesignTokens.errorForeground,
                              ),
                              const SizedBox(
                                height: RenderDesignTokens.spaceMd,
                              ),
                            ],
                            // 2. Thẻ chợ đang đặt.
                            RenderSurfaceCard(
                              borderColor: RenderDesignTokens.softGreenBorder,
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      const Icon(
                                        Icons.storefront_rounded,
                                        size: 19,
                                        color: RenderDesignTokens.deepGreen,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          market?.name ?? 'Chưa chọn chợ',
                                          style: theme.textTheme.titleLarge
                                              ?.copyWith(
                                                color: RenderDesignTokens
                                                    .inkPrimary,
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'Đơn hàng được tạo theo giá và tồn kho hiện tại trên máy chủ. '
                                    'Nếu gửi lỗi, giỏ hàng vẫn được giữ nguyên.',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: RenderDesignTokens.inkSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: RenderDesignTokens.spaceMd),
                            // 3. Thẻ Thông tin giao hàng & khung giờ UTC+7.
                            RenderSurfaceCard(
                              padding: const EdgeInsets.all(
                                RenderDesignTokens.spaceLg,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const RenderSectionHeader(
                                    title: 'Thông tin giao hàng',
                                    icon: Icons.local_shipping_outlined,
                                    showDivider: false,
                                  ),
                                  const SizedBox(
                                    height: RenderDesignTokens.spaceMd,
                                  ),
                                  if (_addressController.text
                                      .trim()
                                      .isEmpty) ...[
                                    const RenderInfoBanner(
                                      key: ValueKey(
                                        'confirm_missing_address_notice',
                                      ),
                                      icon: Icons.location_off_outlined,
                                      message:
                                          'Chưa có địa chỉ giao hàng. Vui lòng nhập địa chỉ nhận hàng bên dưới.',
                                      backgroundColor:
                                          RenderDesignTokens.warningSurface,
                                      borderColor:
                                          RenderDesignTokens.warningBorder,
                                      iconColor:
                                          RenderDesignTokens.warningForeground,
                                      textColor: RenderDesignTokens.inkPrimary,
                                    ),
                                    const SizedBox(
                                      height: RenderDesignTokens.spaceMd,
                                    ),
                                  ],
                                  TextFormField(
                                    key: const ValueKey(
                                      'order_delivery_address',
                                    ),
                                    controller: _addressController,
                                    enabled: !submitting,
                                    minLines: 1,
                                    maxLines: 3,
                                    textInputAction: TextInputAction.next,
                                    onChanged: (_) => setState(() {}),
                                    validator: _validateAddress,
                                    decoration: const InputDecoration(
                                      labelText: 'Địa chỉ giao hàng *',
                                      hintText: 'Ví dụ: 42 Lê Lợi, Quận 1',
                                      prefixIcon: Icon(
                                        Icons.location_on_outlined,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(
                                    height: RenderDesignTokens.spaceMd,
                                  ),
                                  TextFormField(
                                    key: const ValueKey('order_delivery_note'),
                                    controller: _noteController,
                                    enabled: !submitting,
                                    minLines: 1,
                                    maxLines: 3,
                                    textInputAction: TextInputAction.done,
                                    validator: _validateNote,
                                    decoration: const InputDecoration(
                                      labelText:
                                          'Ghi chú giao hàng (không bắt buộc)',
                                      hintText: 'Ví dụ: Gọi trước khi đến',
                                      prefixIcon: Icon(
                                        Icons.sticky_note_2_outlined,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(
                                    height: RenderDesignTokens.spaceMd,
                                  ),
                                  DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: _selectedSlot != null
                                          ? RenderDesignTokens.softGreenSurface
                                          : RenderDesignTokens.softCreamTint,
                                      borderRadius: BorderRadius.circular(
                                        RenderDesignTokens.radiusBanner,
                                      ),
                                      border: Border.all(
                                        color: _selectedSlot != null
                                            ? RenderDesignTokens.softGreenBorder
                                            : RenderDesignTokens.cardBorder,
                                      ),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.all(14),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              const Padding(
                                                padding: EdgeInsets.only(
                                                  top: 2,
                                                ),
                                                child: Icon(
                                                  Icons.schedule_outlined,
                                                  size: 18,
                                                  color: RenderDesignTokens
                                                      .deepGreen,
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              Expanded(
                                                child: Text(
                                                  'Khung giờ giao *',
                                                  style: theme
                                                      .textTheme
                                                      .titleSmall
                                                      ?.copyWith(
                                                        color:
                                                            RenderDesignTokens
                                                                .inkPrimary,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                      ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 6),
                                          Align(
                                            alignment: Alignment.centerLeft,
                                            child: RenderStatusPill(
                                              label: _selectedSlot != null
                                                  ? 'Đã chọn'
                                                  : 'Bắt buộc',
                                              icon: _selectedSlot != null
                                                  ? Icons.check_circle_outline
                                                  : Icons.schedule_outlined,
                                              backgroundColor:
                                                  _selectedSlot != null
                                                  ? RenderDesignTokens
                                                        .cardSurface
                                                  : RenderDesignTokens
                                                        .warningSurface,
                                              borderColor: _selectedSlot != null
                                                  ? RenderDesignTokens
                                                        .softGreenBorder
                                                  : RenderDesignTokens
                                                        .warningBorder,
                                              foregroundColor:
                                                  _selectedSlot != null
                                                  ? RenderDesignTokens.deepGreen
                                                  : RenderDesignTokens
                                                        .warningForeground,
                                              compact: true,
                                            ),
                                          ),
                                          const SizedBox(height: 8),
                                          Text(
                                            _selectedSlot == null
                                                ? 'Chưa chọn khung giờ giao (bắt buộc)'
                                                : _selectedSlot!.labelFor(
                                                    flow.now(),
                                                  ),
                                            key: const ValueKey(
                                              'selected_delivery_slot',
                                            ),
                                            style: theme.textTheme.bodyMedium
                                                ?.copyWith(
                                                  color: _selectedSlot != null
                                                      ? RenderDesignTokens
                                                            .deepGreenDark
                                                      : RenderDesignTokens
                                                            .inkSecondary,
                                                  fontWeight:
                                                      _selectedSlot != null
                                                      ? FontWeight.w700
                                                      : FontWeight.w400,
                                                  fontFeatures:
                                                      RenderDesignTokens
                                                          .tabularFigures,
                                                ),
                                          ),
                                          if (_selectedSlot != null) ...[
                                            const SizedBox(height: 4),
                                            Text(
                                              'Bắt đầu giao: ${_selectedSlot!.serverStartLabel}',
                                              style: theme.textTheme.bodySmall
                                                  ?.copyWith(
                                                    color: RenderDesignTokens
                                                        .inkSecondary,
                                                    fontFeatures:
                                                        RenderDesignTokens
                                                            .tabularFigures,
                                                  ),
                                            ),
                                          ],
                                          const SizedBox(height: 10),
                                          Align(
                                            alignment: Alignment.centerLeft,
                                            child: OutlinedButton.icon(
                                              key: const ValueKey(
                                                'open_delivery_slot_picker',
                                              ),
                                              style: OutlinedButton.styleFrom(
                                                backgroundColor:
                                                    RenderDesignTokens
                                                        .cardSurface,
                                              ),
                                              onPressed: submitting
                                                  ? null
                                                  : () =>
                                                        _pickDeliverySlot(flow),
                                              icon: const Icon(
                                                Icons.schedule_outlined,
                                                size: 18,
                                              ),
                                              label: Text(
                                                _selectedSlot == null
                                                    ? 'Chọn khung giờ'
                                                    : 'Đổi khung giờ',
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: RenderDesignTokens.spaceMd),
                            // 4. Thẻ Danh sách món gom theo gian hàng.
                            RenderSurfaceCard(
                              padding: const EdgeInsets.all(
                                RenderDesignTokens.spaceLg,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  RenderSectionHeader(
                                    title:
                                        'Danh sách món (${items.length} dòng)',
                                    icon: Icons.shopping_bag_outlined,
                                    showDivider: false,
                                  ),
                                  if (items.isEmpty) ...[
                                    const SizedBox(height: 12),
                                    const RenderInfoBanner(
                                      icon: Icons.shopping_basket_outlined,
                                      message: 'Giỏ hàng đang trống.',
                                      backgroundColor:
                                          RenderDesignTokens.softCreamTint,
                                      borderColor:
                                          RenderDesignTokens.cardBorder,
                                      iconColor:
                                          RenderDesignTokens.inkSecondary,
                                      textColor:
                                          RenderDesignTokens.inkSecondary,
                                    ),
                                  ] else
                                    for (final entry in groups.entries) ...[
                                      Builder(
                                        builder: (context) {
                                          final stallIssue = stallCheck
                                              ?.issueForStall(entry.key);
                                          final isLocked =
                                              stallIssue?.kind ==
                                              CartStallIssueKind.locked;
                                          return Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              Padding(
                                                padding: const EdgeInsets.only(
                                                  top: 14,
                                                  bottom: 8,
                                                ),
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Row(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .start,
                                                      children: [
                                                        Padding(
                                                          padding:
                                                              const EdgeInsets.only(
                                                                top: 2,
                                                              ),
                                                          child: Icon(
                                                            Icons
                                                                .storefront_outlined,
                                                            size: 17,
                                                            color: isLocked
                                                                ? RenderDesignTokens
                                                                      .errorForeground
                                                                : RenderDesignTokens
                                                                      .deepGreen,
                                                          ),
                                                        ),
                                                        const SizedBox(
                                                          width: 6,
                                                        ),
                                                        Expanded(
                                                          child: Text(
                                                            'Gian hàng: ${stallIssue?.stallName ?? entry.value.first.product.stallName}',
                                                            style: theme
                                                                .textTheme
                                                                .titleSmall
                                                                ?.copyWith(
                                                                  color: RenderDesignTokens
                                                                      .inkPrimary,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w700,
                                                                ),
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                    if (stallIssue != null) ...[
                                                      const SizedBox(height: 6),
                                                      _buildStallStatusBadge(
                                                        stallIssue,
                                                      ),
                                                    ],
                                                  ],
                                                ),
                                              ),
                                              for (final item in entry.value)
                                                Builder(
                                                  builder: (context) {
                                                    final stockIssue = stallCheck
                                                        ?.stockIssueForProduct(
                                                          item.product.id,
                                                        );
                                                    final isStockError =
                                                        stockIssue?.kind ==
                                                            CartStockIssueKind
                                                                .outOfStock ||
                                                        stockIssue?.kind ==
                                                            CartStockIssueKind
                                                                .hiddenOrUnavailable;
                                                    final canRemove =
                                                        stallIssue != null ||
                                                        isStockError;
                                                    final canEditQty =
                                                        stallIssue == null &&
                                                        stockIssue?.kind ==
                                                            CartStockIssueKind
                                                                .insufficientStock;
                                                    return Padding(
                                                      padding:
                                                          const EdgeInsets.only(
                                                            bottom: 8,
                                                          ),
                                                      child: RenderSurfaceCard(
                                                        key: ValueKey(
                                                          'confirm_item_${item.id}',
                                                        ),
                                                        backgroundColor:
                                                            isLocked ||
                                                                isStockError
                                                            ? RenderDesignTokens
                                                                  .errorSurface
                                                            : RenderDesignTokens
                                                                  .softCreamTint,
                                                        borderColor:
                                                            isLocked ||
                                                                isStockError
                                                            ? RenderDesignTokens
                                                                  .errorBorder
                                                            : (stallIssue !=
                                                                          null ||
                                                                      stockIssue !=
                                                                          null
                                                                  ? RenderDesignTokens
                                                                        .warningBorder
                                                                  : RenderDesignTokens
                                                                        .cardBorder),
                                                        borderRadius:
                                                            RenderDesignTokens
                                                                .radiusControl,
                                                        padding:
                                                            const EdgeInsets.all(
                                                              12,
                                                            ),
                                                        child: Column(
                                                          crossAxisAlignment:
                                                              CrossAxisAlignment
                                                                  .stretch,
                                                          children: [
                                                            Text(
                                                              item.product.name,
                                                              style: theme
                                                                  .textTheme
                                                                  .titleMedium
                                                                  ?.copyWith(
                                                                    color: RenderDesignTokens
                                                                        .inkPrimary,
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w700,
                                                                  ),
                                                            ),
                                                            const SizedBox(
                                                              height: 4,
                                                            ),
                                                            Text(
                                                              'Giá: ${formatVnd(item.product.priceVnd)} / ${item.product.unit} × ${item.quantity}',
                                                              style: theme
                                                                  .textTheme
                                                                  .bodySmall
                                                                  ?.copyWith(
                                                                    color: RenderDesignTokens
                                                                        .inkSecondary,
                                                                    fontFeatures:
                                                                        RenderDesignTokens
                                                                            .tabularFigures,
                                                                  ),
                                                            ),
                                                            if (item
                                                                .note
                                                                .isNotEmpty) ...[
                                                              const SizedBox(
                                                                height: 4,
                                                              ),
                                                              Text(
                                                                'Ghi chú: ${item.note}',
                                                                style: theme
                                                                    .textTheme
                                                                    .bodySmall
                                                                    ?.copyWith(
                                                                      color: RenderDesignTokens
                                                                          .inkPrimary,
                                                                    ),
                                                              ),
                                                            ],
                                                            const SizedBox(
                                                              height: 4,
                                                            ),
                                                            Text(
                                                              'Thành tiền: ${formatVnd(item.subtotalVnd)}',
                                                              style: theme
                                                                  .textTheme
                                                                  .titleSmall
                                                                  ?.copyWith(
                                                                    color: RenderDesignTokens
                                                                        .deepGreenDark,
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w700,
                                                                    fontFeatures:
                                                                        RenderDesignTokens
                                                                            .tabularFigures,
                                                                  ),
                                                            ),
                                                            if (stockIssue !=
                                                                null) ...[
                                                              const SizedBox(
                                                                height: 6,
                                                              ),
                                                              Align(
                                                                alignment: Alignment
                                                                    .centerLeft,
                                                                child:
                                                                    _buildStockStatusBadge(
                                                                      stockIssue,
                                                                    ),
                                                              ),
                                                            ],
                                                            if (canEditQty ||
                                                                canRemove) ...[
                                                              const SizedBox(
                                                                height: 10,
                                                              ),
                                                              Wrap(
                                                                spacing: 8,
                                                                runSpacing: 8,
                                                                children: [
                                                                  if (canEditQty)
                                                                    OutlinedButton.icon(
                                                                      key: ValueKey(
                                                                        'edit_stock_item_${item.id}',
                                                                      ),
                                                                      style: OutlinedButton.styleFrom(
                                                                        backgroundColor:
                                                                            RenderDesignTokens.cardSurface,
                                                                        foregroundColor:
                                                                            RenderDesignTokens.deepGreenDark,
                                                                        side: const BorderSide(
                                                                          color:
                                                                              RenderDesignTokens.softGreenBorder,
                                                                        ),
                                                                      ),
                                                                      onPressed:
                                                                          submitting
                                                                          ? null
                                                                          : () => _editStockItemQuantity(
                                                                              cart,
                                                                              item,
                                                                              submitting,
                                                                            ),
                                                                      icon: const Icon(
                                                                        Icons
                                                                            .edit_outlined,
                                                                        size:
                                                                            18,
                                                                      ),
                                                                      label: const Text(
                                                                        'Chỉnh số lượng',
                                                                      ),
                                                                    ),
                                                                  if (canRemove)
                                                                    OutlinedButton.icon(
                                                                      key: ValueKey(
                                                                        'remove_blocked_item_${item.id}',
                                                                      ),
                                                                      style: OutlinedButton.styleFrom(
                                                                        backgroundColor:
                                                                            RenderDesignTokens.cardSurface,
                                                                        foregroundColor:
                                                                            RenderDesignTokens.errorForeground,
                                                                        side: const BorderSide(
                                                                          color:
                                                                              RenderDesignTokens.errorBorder,
                                                                        ),
                                                                      ),
                                                                      onPressed:
                                                                          submitting
                                                                          ? null
                                                                          : () => _removeBlockedItem(
                                                                              cart,
                                                                              item,
                                                                              submitting,
                                                                            ),
                                                                      icon: const Icon(
                                                                        Icons
                                                                            .delete_outline,
                                                                        size:
                                                                            18,
                                                                      ),
                                                                      label: const Text(
                                                                        'Bỏ món khỏi giỏ',
                                                                      ),
                                                                    ),
                                                                ],
                                                              ),
                                                            ],
                                                          ],
                                                        ),
                                                      ),
                                                    );
                                                  },
                                                ),
                                            ],
                                          );
                                        },
                                      ),
                                    ],
                                ],
                              ),
                            ),
                            const SizedBox(height: RenderDesignTokens.spaceMd),
                            // 4b. Chọn phương thức thanh toán: giữ Tiền mặt mặc định và bổ sung Chuyển khoản QR.
                            RenderSurfaceCard(
                              key: const ValueKey(
                                'confirm_payment_method_card',
                              ),
                              padding: const EdgeInsets.all(
                                RenderDesignTokens.spaceLg,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const RenderSectionHeader(
                                    title: 'Phương thức thanh toán',
                                    icon: Icons.account_balance_outlined,
                                    showDivider: false,
                                  ),
                                  const SizedBox(height: 10),
                                  _buildPaymentMethodOption(
                                    context,
                                    value: OrderCreateService.paymentMethodCash,
                                    tileKey: const ValueKey(
                                      'payment_method_cash',
                                    ),
                                    icon: Icons.payments_outlined,
                                    title: 'Tiền mặt khi nhận hàng',
                                    subtitle:
                                        'Thanh toán trực tiếp cho người đi chợ hộ khi nhận hàng.',
                                    enabled: !submitting,
                                  ),
                                  const SizedBox(height: 8),
                                  _buildPaymentMethodOption(
                                    context,
                                    value: OrderCreateService
                                        .paymentMethodBankTransfer,
                                    tileKey: const ValueKey(
                                      'payment_method_bank_transfer',
                                    ),
                                    icon: Icons.qr_code_2_outlined,
                                    title: 'Chuyển khoản ngân hàng (QR)',
                                    subtitle:
                                        'Hiển thị mã VietQR, số tiền chính thức từ hệ thống, tài khoản nhận '
                                        'và mã đối soát sau khi tạo đơn. BQL xác nhận đã nhận tiền '
                                        'trước khi phân công người đi chợ hộ.',
                                    enabled: !submitting,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: RenderDesignTokens.spaceMd),
                            // 5. Thẻ Tóm tắt tiền dự kiến & nút Xác nhận đặt đơn.
                            RenderSurfaceCard(
                              borderColor: RenderDesignTokens.softGreenBorder,
                              padding: const EdgeInsets.all(
                                RenderDesignTokens.spaceLg,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const RenderSectionHeader(
                                    title: 'Tóm tắt thanh toán',
                                    icon: Icons.payments_outlined,
                                    showDivider: false,
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    'Tạm tính tiền hàng: ${formatVnd(cart.totalVnd)}',
                                    key: const ValueKey('confirm_subtotal'),
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: RenderDesignTokens.inkPrimary,
                                      fontWeight: FontWeight.w600,
                                      fontFeatures:
                                          RenderDesignTokens.tabularFigures,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Phí giao hàng dự kiến: ${formatVnd(_estimatedDeliveryFeeVnd(cart))}',
                                    key: const ValueKey(
                                      'confirm_estimated_delivery_fee',
                                    ),
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: RenderDesignTokens.inkSecondary,
                                      fontFeatures:
                                          RenderDesignTokens.tabularFigures,
                                    ),
                                  ),
                                  const Padding(
                                    padding: EdgeInsets.symmetric(vertical: 10),
                                    child: Divider(
                                      height: 1,
                                      color: RenderDesignTokens.hairlineDivider,
                                    ),
                                  ),
                                  Text(
                                    'Sau khi đặt đơn, ứng dụng hiển thị đúng tổng tiền '
                                    'và phí giao hàng được hệ thống xác nhận.',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: RenderDesignTokens.inkSecondary,
                                    ),
                                  ),
                                  if (tightKeyboard) ...[
                                    const SizedBox(height: 12),
                                    DecoratedBox(
                                      decoration: BoxDecoration(
                                        color:
                                            RenderDesignTokens.softGreenSurface,
                                        borderRadius: BorderRadius.circular(
                                          RenderDesignTokens.radiusControl,
                                        ),
                                        border: Border.all(
                                          color: RenderDesignTokens
                                              .softGreenBorder,
                                        ),
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 10,
                                        ),
                                        child: Text(
                                          'Tổng dự kiến: ${_formatEstimatedTotalVnd(cart)}',
                                          key: const ValueKey(
                                            'confirm_estimated_total',
                                          ),
                                          style: theme.textTheme.titleLarge
                                              ?.copyWith(
                                                color: RenderDesignTokens
                                                    .deepGreenDark,
                                                fontWeight: FontWeight.w700,
                                                fontFeatures: RenderDesignTokens
                                                    .tabularFigures,
                                              ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 14),
                                    FilledButton(
                                      key: const ValueKey('submit_api_order'),
                                      style: FilledButton.styleFrom(
                                        minimumSize: const Size.fromHeight(
                                          RenderDesignTokens.minTouchTarget,
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                          vertical: 10,
                                        ),
                                      ),
                                      onPressed: canSubmit
                                          ? () => _submit(flow, cart)
                                          : null,
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          if (submitting)
                                            const SizedBox(
                                              width: 18,
                                              height: 18,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: Colors.white,
                                              ),
                                            )
                                          else
                                            const Icon(
                                              Icons.check_circle_outline,
                                              size: 20,
                                            ),
                                          const SizedBox(width: 8),
                                          Flexible(
                                            child: Text(
                                              submitting
                                                  ? 'Đang gửi đơn hàng…'
                                                  : 'Xác nhận đặt đơn',
                                              textAlign: TextAlign.center,
                                              softWrap: true,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
