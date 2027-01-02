import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/api_order.dart';
import '../services/catalog_http_client.dart';
import '../services/complaint_image_service.dart';
import '../services/order_read_service.dart';
import '../utils/render_complaint_rules.dart';
import '../theme/app_theme.dart';
import '../widgets/customer_order_widgets.dart';
import '../widgets/render_skeletons.dart';
import '../widgets/render_ui_surfaces.dart';
import '../widgets/viet_qr_code_box.dart';
import 'render_complaint_form_page.dart';

/// Chi tiết đơn hàng chỉ đọc của khách hàng: tổng quan, danh sách món, chi tiết tiền và lịch sử trạng thái.
class CustomerOrderDetailPage extends StatefulWidget {
  const CustomerOrderDetailPage({
    super.key,
    required this.orderId,
    required this.service,
    required this.transport,
    this.complaintImageService,
  });

  final String orderId;
  final OrderReadService service;
  final CatalogHttpClient transport;
  final ComplaintImageService? complaintImageService;

  @override
  State<CustomerOrderDetailPage> createState() =>
      _CustomerOrderDetailPageState();
}

class _CustomerOrderDetailPageState extends State<CustomerOrderDetailPage> {
  int _generation = 0;
  bool _loading = true;
  bool _sessionBlocked = false;
  bool _openingComplaint = false;

  Future<void>? _activeLoad;
  Future<void>? _activeRefresh;

  OrderReadDetail? _detail;
  String? _error;

  bool get _hasAccess => !_sessionBlocked && widget.transport.hasAccess;

  @override
  void initState() {
    super.initState();
    widget.transport.session.addListener(_onSessionChanged);
    if (_hasAccess) {
      _startInitialLoad();
    } else {
      _loading = false;
    }
  }

  @override
  void didUpdateWidget(covariant CustomerOrderDetailPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.transport != widget.transport) {
      oldWidget.transport.session.removeListener(_onSessionChanged);
      widget.transport.session.addListener(_onSessionChanged);
    }
    if (oldWidget.orderId != widget.orderId ||
        oldWidget.service != widget.service ||
        oldWidget.transport != widget.transport) {
      _sessionBlocked = false;
      _activeRefresh = null;
      if (_hasAccess) {
        _startInitialLoad();
      } else {
        _clearOnAccessLoss();
      }
    }
  }

  @override
  void dispose() {
    _generation++;
    _activeLoad = null;
    _activeRefresh = null;
    widget.transport.session.removeListener(_onSessionChanged);
    _detail = null;
    super.dispose();
  }

  void _onSessionChanged() {
    if (!mounted) return;
    if (!_sessionBlocked && !widget.transport.hasAccess) {
      _clearOnAccessLoss();
    }
  }

  void _clearOnAccessLoss() {
    _generation++;
    _activeLoad = null;
    _activeRefresh = null;
    if (!mounted) return;
    setState(() {
      _sessionBlocked = true;
      _loading = false;
      _detail = null;
      _error = null;
    });
  }

  void _startInitialLoad() {
    final generation = ++_generation;
    _activeRefresh = null;
    _loading = true;
    _detail = null;
    _error = null;
    final request = _fetchDetail(generation);
    _activeLoad = request;
    unawaited(request);
  }

  Future<void> _fetchDetail(int generation) async {
    try {
      final detail = await widget.service.getMyOrder(widget.orderId);
      if (!mounted || generation != _generation || !_hasAccess) return;
      setState(() {
        _detail = detail;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted || generation != _generation) return;
      if (!_hasAccess || isOrderSessionFailure(error)) {
        _clearOnAccessLoss();
        return;
      }
      setState(() {
        _loading = false;
        _error = customerOrderErrorMessage(error, isDetail: true);
      });
    } finally {
      if (mounted && generation == _generation) {
        _activeLoad = null;
      }
    }
  }

  void _retry() {
    if (!_hasAccess || _loading) return;
    setState(_startInitialLoad);
  }

  Future<void> _refresh() {
    if (!_hasAccess) return Future<void>.value();
    if (_activeRefresh != null) return _activeRefresh!;
    if (_loading && _activeLoad != null) return _activeLoad!;

    final generation = ++_generation;
    final request = _runRefresh(generation);
    _activeRefresh = request;
    return request;
  }

  Future<void> _runRefresh(int generation) async {
    try {
      final detail = await widget.service.getMyOrder(widget.orderId);
      if (!mounted || generation != _generation || !_hasAccess) return;
      setState(() {
        _detail = detail;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted || generation != _generation) return;
      if (!_hasAccess || isOrderSessionFailure(error)) {
        _clearOnAccessLoss();
        return;
      }
      if (_detail != null && canKeepOrderData(error)) {
        if (ModalRoute.of(context)?.isCurrent ?? true) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              const SnackBar(
                content: Text('Chưa thể cập nhật đơn. Kéo xuống để thử lại.'),
              ),
            );
        }
      } else {
        setState(() {
          _loading = false;
          _detail = null;
          _error = customerOrderErrorMessage(error, isDetail: true);
        });
      }
    } finally {
      if (mounted && generation == _generation) {
        _activeRefresh = null;
      }
    }
  }

  Widget _buildScrollablePlaceholder(Widget child) => LayoutBuilder(
    builder: (context, constraints) => SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: constraints.maxHeight > 40
              ? constraints.maxHeight - 40
              : 0,
        ),
        child: Center(child: child),
      ),
    ),
  );

  Widget _buildSummaryCard(BuildContext context, ApiOrder order) {
    final theme = Theme.of(context);
    final statusVisual = resolveOrderStatusVisual(order.status);
    final paymentVisual = resolvePaymentStatusVisual(order.paymentStatus);
    final methodVisual = resolvePaymentMethodVisual(order.paymentMethod);
    final shortCode = formatShortOrderCode(order.id);
    final deliveryNote = order.deliveryNote?.trim();
    final cancelReason = order.cancellationReason?.trim();
    final recipient = widget.transport.session.user;
    final recipientPhone = recipient?.phone?.trim();
    final recipientText = recipient == null
        ? null
        : (recipientPhone != null && recipientPhone.isNotEmpty
              ? '${recipient.fullName} · $recipientPhone'
              : recipient.fullName);

    return RenderSurfaceCard(
      key: const ValueKey('customer_order_summary_card'),
      padding: EdgeInsets.zero,
      borderRadius: RenderDesignTokens.radiusDialog,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DecoratedBox(
            decoration: const BoxDecoration(
              color: RenderDesignTokens.softGreenSurface,
              borderRadius: BorderRadius.vertical(top: Radius.circular(17)),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: double.infinity,
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          'Đơn $shortCode',
                          style: theme.textTheme.titleLarge?.copyWith(
                            color: RenderDesignTokens.deepGreenDark,
                            fontWeight: FontWeight.w800,
                            fontFeatures: RenderDesignTokens.tabularFigures,
                          ),
                        ),
                        CustomerOrderPillBadge(visual: statusVisual),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      CustomerOrderPillBadge(
                        visual: methodVisual,
                        compact: true,
                      ),
                      CustomerOrderPillBadge(
                        visual: paymentVisual,
                        compact: true,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                CustomerOrderInfoRow(
                  icon: Icons.storefront_outlined,
                  label: 'Chợ phục vụ',
                  value: order.marketName,
                ),
                CustomerOrderInfoRow(
                  icon: Icons.tag_rounded,
                  label: 'Mã đơn đầy đủ',
                  value: order.id,
                  tabular: true,
                ),
                CustomerOrderInfoRow(
                  icon: Icons.event_note_outlined,
                  label: 'Thời gian đặt',
                  value: formatOrderDateTime(
                    order.createdAt,
                    showTimezone: true,
                  ),
                  tabular: true,
                ),
                CustomerOrderInfoRow(
                  icon: Icons.update_outlined,
                  label: 'Cập nhật gần nhất',
                  value: formatOrderDateTime(
                    order.updatedAt,
                    showTimezone: true,
                  ),
                  tabular: true,
                ),
                CustomerOrderInfoRow(
                  key: const ValueKey('customer_order_delivery_slot'),
                  icon: Icons.schedule_outlined,
                  label: 'Khung giờ giao',
                  value: formatOrderDeliverySlot(order.deliverySlot),
                  tabular: order.deliverySlot != null,
                ),
                if (recipientText != null && recipientText.isNotEmpty)
                  CustomerOrderInfoRow(
                    icon: Icons.person_outline_rounded,
                    label: 'Người nhận',
                    value: recipientText,
                  ),
                CustomerOrderInfoRow(
                  icon: Icons.location_on_outlined,
                  label: 'Địa chỉ giao hàng',
                  value: order.deliveryAddress,
                ),
                if (deliveryNote != null && deliveryNote.isNotEmpty)
                  CustomerOrderInfoRow(
                    icon: Icons.notes_rounded,
                    label: 'Ghi chú giao hàng',
                    value: deliveryNote,
                  ),
                if (cancelReason != null && cancelReason.isNotEmpty)
                  CustomerOrderInfoRow(
                    key: const ValueKey('customer_order_cancel_reason'),
                    icon: Icons.cancel_outlined,
                    label: 'Lý do hủy',
                    value: cancelReason,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildManualReviewBanner(BuildContext context, ApiOrder order) {
    final reason = order.manualReviewReason?.trim();
    final message = reason != null && reason.isNotEmpty
        ? 'Đơn đang chờ Ban quản lý rà soát thủ công do có gian hàng bị khóa trong quá trình xử lý. '
              'Tiến độ đơn tạm dừng cho đến khi BQL xác nhận hoặc xử lý xong. Lý do: $reason'
        : 'Đơn đang chờ Ban quản lý rà soát thủ công do có gian hàng bị khóa trong quá trình xử lý. '
              'Tiến độ đơn tạm dừng cho đến khi BQL xác nhận hoặc xử lý xong.';
    return RenderInfoBanner(
      key: const ValueKey('customer_order_manual_review_banner'),
      icon: Icons.warning_amber_rounded,
      backgroundColor: RenderDesignTokens.warningSurface,
      borderColor: RenderDesignTokens.warningBorder,
      iconColor: RenderDesignTokens.warningForeground,
      textColor: RenderDesignTokens.warningForeground,
      message: message,
    );
  }

  Widget _buildItemTile(BuildContext context, ApiOrderItem item, bool isLast) {
    final theme = Theme.of(context);
    final note = item.note?.trim();
    final removed = item.isRemovedStallLocked;
    final pendingReview = item.isActivePendingManualReview;
    final removalReason = item.removalReason?.trim();
    final stallLockReason = item.stallLockReason?.trim();

    final tileBody = Column(
      key: ValueKey('customer_order_item_${item.id}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              item.productName,
              style: theme.textTheme.titleSmall?.copyWith(
                color: removed
                    ? RenderDesignTokens.inkSecondary
                    : RenderDesignTokens.inkPrimary,
                fontWeight: FontWeight.w700,
                decoration: removed ? TextDecoration.lineThrough : null,
              ),
            ),
            if (removed)
              const RenderStatusPill(
                label: 'Đã loại (sạp khóa)',
                icon: Icons.lock_outline_rounded,
                backgroundColor: RenderDesignTokens.errorSurface,
                borderColor: RenderDesignTokens.errorBorder,
                foregroundColor: RenderDesignTokens.errorForeground,
                compact: true,
              )
            else if (pendingReview)
              RenderStatusPill(
                key: ValueKey('customer_order_item_pending_review_${item.id}'),
                label: 'Sạp bị khóa · Chờ BQL xử lý',
                icon: Icons.warning_amber_rounded,
                backgroundColor: RenderDesignTokens.warningSurface,
                borderColor: RenderDesignTokens.warningBorder,
                foregroundColor: RenderDesignTokens.warningForeground,
                compact: true,
              ),
          ],
        ),
        const SizedBox(height: 4),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 1),
              child: Icon(
                Icons.store_mall_directory_outlined,
                size: 15,
                color: RenderDesignTokens.inkSecondary,
              ),
            ),
            const SizedBox(width: 5),
            Expanded(
              child: Text(
                item.stallName,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: RenderDesignTokens.inkSecondary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '${item.quantity} ${item.unit} × ${formatOrderMoneyMinor(item.unitPriceMinor)}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: RenderDesignTokens.inkSecondary,
                  fontFeatures: RenderDesignTokens.tabularFigures,
                  decoration: removed ? TextDecoration.lineThrough : null,
                ),
              ),
              Text(
                formatOrderMoneyMinor(item.lineTotalMinor),
                style: theme.textTheme.titleSmall?.copyWith(
                  color: removed
                      ? RenderDesignTokens.inkSecondary
                      : RenderDesignTokens.deepGreen,
                  fontWeight: FontWeight.w700,
                  fontFeatures: RenderDesignTokens.tabularFigures,
                  decoration: removed ? TextDecoration.lineThrough : null,
                ),
              ),
            ],
          ),
        ),
        if (removed &&
            ((removalReason != null && removalReason.isNotEmpty) ||
                item.removedAt != null)) ...[
          const SizedBox(height: 8),
          DecoratedBox(
            decoration: BoxDecoration(
              color: RenderDesignTokens.errorSurface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: RenderDesignTokens.errorBorder),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (removalReason != null && removalReason.isNotEmpty)
                    Text(
                      'Lý do loại món: $removalReason',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: RenderDesignTokens.errorForeground,
                        height: 1.35,
                      ),
                    ),
                  if (item.removedAt != null) ...[
                    if (removalReason != null && removalReason.isNotEmpty)
                      const SizedBox(height: 4),
                    Text(
                      'Thời điểm loại: ${formatOrderDateTime(item.removedAt!, showTimezone: true)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: RenderDesignTokens.errorForeground,
                        fontFeatures: RenderDesignTokens.tabularFigures,
                        height: 1.35,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ] else if (pendingReview) ...[
          const SizedBox(height: 8),
          DecoratedBox(
            decoration: BoxDecoration(
              color: RenderDesignTokens.warningSurface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: RenderDesignTokens.warningBorder),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Text(
                stallLockReason != null && stallLockReason.isNotEmpty
                    ? 'Món vẫn thuộc đơn và đang chờ BQL xử lý do sạp bị khóa. Lý do khóa sạp: $stallLockReason'
                    : 'Món vẫn thuộc đơn và đang chờ BQL rà soát do sạp bị khóa (chưa bị loại khỏi đơn).',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: RenderDesignTokens.warningForeground,
                  height: 1.35,
                ),
              ),
            ),
          ),
        ],
        if (note != null && note.isNotEmpty) ...[
          const SizedBox(height: 8),
          DecoratedBox(
            decoration: BoxDecoration(
              color: RenderDesignTokens.softCreamTint,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 1),
                    child: Icon(
                      Icons.sticky_note_2_outlined,
                      size: 15,
                      color: RenderDesignTokens.deepGreen,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Ghi chú: $note',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: RenderDesignTokens.inkPrimary,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
        if (!isLast)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Divider(
              height: 1,
              thickness: 1,
              color: RenderDesignTokens.hairlineDivider,
            ),
          ),
      ],
    );

    return tileBody;
  }

  Widget _buildItemsSection(BuildContext context, List<ApiOrderItem> items) {
    final theme = Theme.of(context);
    final activeItems = items
        .where((item) => !item.isRemovedStallLocked)
        .toList();
    final removedItems = items
        .where((item) => item.isRemovedStallLocked)
        .toList();

    if (removedItems.isEmpty) {
      return CustomerOrderSectionCard(
        title: 'Món đã đặt (${items.length})',
        icon: Icons.shopping_bag_outlined,
        child: items.isEmpty
            ? Text(
                'Đơn hàng chưa có thông tin món.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: RenderDesignTokens.inkSecondary,
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < items.length; i++)
                    _buildItemTile(context, items[i], i == items.length - 1),
                ],
              ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (activeItems.isNotEmpty) ...[
          CustomerOrderSectionCard(
            key: const ValueKey('customer_active_items_section'),
            title: 'Món còn giao (${activeItems.length})',
            icon: Icons.shopping_bag_outlined,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < activeItems.length; i++)
                  _buildItemTile(
                    context,
                    activeItems[i],
                    i == activeItems.length - 1,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        CustomerOrderSectionCard(
          key: const ValueKey('customer_excluded_items_section'),
          title: 'Món đã loại do sạp bị khóa (${removedItems.length})',
          icon: Icons.block_outlined,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const RenderInfoBanner(
                icon: Icons.info_outline_rounded,
                backgroundColor: RenderDesignTokens.errorSurface,
                borderColor: RenderDesignTokens.errorBorder,
                iconColor: RenderDesignTokens.errorForeground,
                textColor: RenderDesignTokens.errorForeground,
                message:
                    'Các món sau thuộc gian hàng bị khóa nên đã được loại khỏi phần giao và giữ lại làm lịch sử đối soát.',
              ),
              const SizedBox(height: 12),
              for (var i = 0; i < removedItems.length; i++)
                _buildItemTile(
                  context,
                  removedItems[i],
                  i == removedItems.length - 1,
                ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _copyTransferValue(String label, String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('Đã sao chép $label.')));
  }

  Widget _buildCopyableRow(
    BuildContext context, {
    required String label,
    required String value,
    required ValueKey<String> copyKey,
    String? copyValue,
    bool emphasize = false,
  }) {
    final theme = Theme.of(context);
    final clipboardValue = copyValue ?? value;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: RenderDesignTokens.inkSecondary,
                  ),
                ),
                const SizedBox(height: 2),
                SelectableText(
                  value,
                  style:
                      (emphasize
                              ? theme.textTheme.titleMedium
                              : theme.textTheme.bodyMedium)
                          ?.copyWith(
                            color: emphasize
                                ? RenderDesignTokens.deepGreenDark
                                : RenderDesignTokens.inkPrimary,
                            fontWeight: emphasize
                                ? FontWeight.w800
                                : FontWeight.w700,
                            fontFeatures: RenderDesignTokens.tabularFigures,
                          ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton.icon(
            key: copyKey,
            style: OutlinedButton.styleFrom(
              foregroundColor: RenderDesignTokens.deepGreen,
              side: const BorderSide(color: RenderDesignTokens.softGreenBorder),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              minimumSize: const Size(0, 36),
            ),
            onPressed: () =>
                unawaited(_copyTransferValue(label, clipboardValue)),
            icon: const Icon(Icons.copy_rounded, size: 15),
            label: const Text('Sao chép'),
          ),
        ],
      ),
    );
  }

  Widget _buildBankTransferSection(
    BuildContext context,
    ApiOrder order, {
    required bool hasRefunds,
  }) {
    final theme = Theme.of(context);
    final info = order.bankTransferInfo;
    final reference =
        info?.transferContent ??
        order.paymentReference ??
        formatShortOrderCode(order.id);
    final exactAmountMinor = info?.amountMinor ?? order.totalMinor;
    final paidDisplayMinor = order.paidAmountMinor ?? exactAmountMinor;
    final exactAmountVnd = exactAmountMinor ~/ 100;
    final exactAmountText = formatOrderMoneyMinor(exactAmountMinor);

    return CustomerOrderSectionCard(
      key: const ValueKey('customer_order_bank_transfer_card'),
      title: 'Chuyển khoản ngân hàng (QR)',
      icon: Icons.account_balance_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (order.isPaid) ...[
            DecoratedBox(
              key: const ValueKey('customer_order_payment_confirmed_banner'),
              decoration: BoxDecoration(
                color: RenderDesignTokens.softGreenSurface,
                borderRadius: BorderRadius.circular(
                  RenderDesignTokens.radiusControl,
                ),
                border: Border.all(color: RenderDesignTokens.softGreenBorder),
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.verified_rounded,
                          size: 18,
                          color: RenderDesignTokens.deepGreen,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'BQL đã xác nhận nhận đủ tiền chuyển khoản.',
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: RenderDesignTokens.deepGreenDark,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Mã đối soát: $reference · Số tiền: ${formatOrderMoneyMinor(paidDisplayMinor)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: RenderDesignTokens.inkPrimary,
                        fontWeight: FontWeight.w600,
                        fontFeatures: RenderDesignTokens.tabularFigures,
                      ),
                    ),
                    if (order.paymentConfirmedAt != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Thời điểm xác nhận: ${formatOrderDateTime(order.paymentConfirmedAt!, showTimezone: true)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: RenderDesignTokens.inkSecondary,
                          fontFeatures: RenderDesignTokens.tabularFigures,
                        ),
                      ),
                    ],
                    if (order.paymentConfirmationNote != null &&
                        order.paymentConfirmationNote!.trim().isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Ghi chú đối soát: ${order.paymentConfirmationNote!.trim()}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: RenderDesignTokens.inkSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            if (order.isCancelled)
              const RenderInfoBanner(
                key: ValueKey('customer_order_paid_cancelled_refund_notice'),
                icon: Icons.currency_exchange_outlined,
                message:
                    'Đơn hàng đã bị hủy sau khi thanh toán. Vui lòng theo dõi khoản hoàn tiền thủ công từ Ban quản lý ở mục bên dưới.',
              )
            else
              const RenderInfoBanner(
                key: ValueKey('customer_order_paid_cancel_notice'),
                icon: Icons.support_agent_outlined,
                message:
                    'Đơn chuyển khoản đã được xác nhận thanh toán không hỗ trợ tự hủy trên ứng dụng. '
                    'Nếu cần hủy hoặc hoàn tiền, vui lòng liên hệ Ban quản lý chợ để xử lý thủ công.',
              ),
          ] else if (order.isCancelled) ...[
            RenderInfoBanner(
              icon: hasRefunds
                  ? Icons.currency_exchange_outlined
                  : Icons.cancel_outlined,
              message: hasRefunds
                  ? 'Đơn hàng đã bị hủy. Xem mục Hoàn tiền thủ công bên dưới để theo dõi kết quả hoàn tiền từ Ban quản lý.'
                  : 'Đơn hàng đã bị hủy nên không cần thực hiện chuyển khoản cho mã đối soát $reference.',
            ),
          ] else ...[
            RenderInfoBanner(
              icon: Icons.schedule_outlined,
              message:
                  'Vui lòng chuyển đúng số tiền chính thức và nhập chính xác mã đối soát bên dưới. '
                  'Đơn ở trạng thái chờ thanh toán cho đến khi BQL đối soát và xác nhận thủ công '
                  '(trước khi phân công người đi chợ hộ).',
            ),
            const SizedBox(height: 12),
            if (info != null) ...[
              VietQrCodeBox(
                qrPayload: info.qrPayload,
                amountText: exactAmountText,
                reference: reference,
                bankLabel: '${info.bankName} (${info.bankCode})',
              ),
              const SizedBox(height: 12),
              CustomerOrderInfoRow(
                icon: Icons.account_balance_outlined,
                label: 'Ngân hàng thụ hưởng',
                value: '${info.bankName} (${info.bankCode})',
              ),
              CustomerOrderInfoRow(
                icon: Icons.person_outline_rounded,
                label: 'Chủ tài khoản',
                value: info.accountName,
              ),
              _buildCopyableRow(
                context,
                label: 'Số tài khoản',
                value: info.accountNo,
                copyKey: const ValueKey('copy_bank_account_no'),
              ),
            ] else ...[
              const RenderInfoBanner(
                key: ValueKey('bank_transfer_missing_info_banner'),
                icon: Icons.info_outline,
                message:
                    'Chưa nhận được thông tin tài khoản nhận và mã VietQR từ cấu hình máy chủ. '
                    'Vui lòng kéo làm mới hoặc liên hệ BQL.',
              ),
              const SizedBox(height: 10),
            ],
            _buildCopyableRow(
              context,
              label: 'Số tiền chính thức',
              value: exactAmountText,
              copyValue: exactAmountMinor % 100 == 0
                  ? '$exactAmountVnd'
                  : exactAmountText,
              copyKey: const ValueKey('copy_bank_amount'),
              emphasize: true,
            ),
            _buildCopyableRow(
              context,
              label: 'Mã đối soát (nội dung chuyển khoản)',
              value: reference,
              copyKey: const ValueKey('copy_bank_transfer_content'),
              emphasize: true,
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (info != null)
                  OutlinedButton.icon(
                    key: const ValueKey('copy_bank_transfer_all'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: RenderDesignTokens.deepGreen,
                      side: const BorderSide(
                        color: RenderDesignTokens.deepGreen,
                      ),
                    ),
                    onPressed: () => unawaited(
                      _copyTransferValue(
                        'thông tin chuyển khoản',
                        'Ngân hàng: ${info.bankName} (${info.bankCode})\n'
                            'Số tài khoản: ${info.accountNo}\n'
                            'Chủ tài khoản: ${info.accountName}\n'
                            'Số tiền: $exactAmountVnd VND\n'
                            'Nội dung: $reference',
                      ),
                    ),
                    icon: const Icon(Icons.copy_all_rounded, size: 18),
                    label: const Text('Sao chép toàn bộ'),
                  ),
                FilledButton.icon(
                  key: const ValueKey('refresh_payment_status_button'),
                  style: FilledButton.styleFrom(
                    backgroundColor: RenderDesignTokens.deepGreen,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () => unawaited(_refresh()),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Làm mới trạng thái thanh toán'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMoneySection(BuildContext context, ApiOrder order) {
    final theme = Theme.of(context);
    final paymentVisual = resolvePaymentStatusVisual(order.paymentStatus);

    return CustomerOrderSectionCard(
      key: const ValueKey('customer_order_money_card'),
      title: 'Thanh toán',
      icon: Icons.payments_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (order.hasAdjustedTotal) ...[
            KeyedSubtree(
              key: const ValueKey('customer_order_original_total_row'),
              child: CustomerOrderMoneyRow(
                label: 'Tổng gốc trước điều chỉnh',
                amountText: formatOrderMoneyMinor(order.originalTotalMinor!),
              ),
            ),
            const SizedBox(height: 10),
          ],
          CustomerOrderMoneyRow(
            label: 'Tiền hàng',
            amountText: formatOrderMoneyMinor(order.subtotalMinor),
          ),
          const SizedBox(height: 10),
          CustomerOrderMoneyRow(
            label: 'Phí giao hàng',
            amountText: formatOrderMoneyMinor(order.deliveryFeeMinor),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Divider(
              height: 1,
              thickness: 1,
              color: RenderDesignTokens.hairlineDivider,
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              color: RenderDesignTokens.softCreamTint,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              child: CustomerOrderMoneyRow(
                label: 'Tổng đơn hàng',
                amountText: formatOrderMoneyMinor(order.totalMinor),
                emphasize: true,
              ),
            ),
          ),
          if (order.paidAmountMinor != null) ...[
            const SizedBox(height: 10),
            KeyedSubtree(
              key: const ValueKey('customer_order_paid_amount_row'),
              child: CustomerOrderMoneyRow(
                label: 'Đã thực nhận từ khách',
                amountText: formatOrderMoneyMinor(order.paidAmountMinor!),
              ),
            ),
          ],
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Phương thức thanh toán',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: RenderDesignTokens.inkSecondary,
                  ),
                ),
                Text(
                  formatPaymentMethodLabel(order.paymentMethod),
                  key: const ValueKey('customer_order_payment_method_value'),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: RenderDesignTokens.inkPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Trạng thái thanh toán',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: RenderDesignTokens.inkSecondary,
                  ),
                ),
                CustomerOrderPillBadge(visual: paymentVisual, compact: true),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRefundsSection(
    BuildContext context,
    List<ApiOrderRefund> refunds,
  ) {
    final theme = Theme.of(context);
    return CustomerOrderSectionCard(
      key: const ValueKey('customer_order_refunds_card'),
      title: 'Hoàn tiền thủ công (${refunds.length})',
      icon: Icons.currency_exchange_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const RenderInfoBanner(
            icon: Icons.support_agent_outlined,
            message:
                'Ban quản lý chợ thực hiện chuyển hoàn thủ công bên ngoài hệ thống và ghi nhận kết quả đối soát tại đây.',
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < refunds.length; i++)
            _buildRefundTile(
              context,
              theme,
              refunds[i],
              i == refunds.length - 1,
            ),
        ],
      ),
    );
  }

  Widget _buildRefundTile(
    BuildContext context,
    ThemeData theme,
    ApiOrderRefund refund,
    bool isLast,
  ) {
    final typeLabel = refund.isFull ? 'Hoàn toàn phần' : 'Hoàn một phần';
    final (
      statusLabel,
      statusIcon,
      bgColor,
      borderColor,
      fgColor,
    ) = refund.isCompleted
        ? (
            'Đã hoàn tiền',
            Icons.check_circle_outline_rounded,
            RenderDesignTokens.softGreenSurface,
            RenderDesignTokens.softGreenBorder,
            RenderDesignTokens.deepGreen,
          )
        : refund.isPendingManual
        ? (
            'Chờ BQL hoàn thủ công',
            Icons.schedule_outlined,
            RenderDesignTokens.warningSurface,
            RenderDesignTokens.warningBorder,
            RenderDesignTokens.warningForeground,
          )
        : (
            'Đã hủy yêu cầu hoàn',
            Icons.cancel_outlined,
            RenderDesignTokens.errorSurface,
            RenderDesignTokens.errorBorder,
            RenderDesignTokens.errorForeground,
          );

    final reason = refund.reason?.trim();
    final refCode = refund.externalReference?.trim();
    final completedBy = refund.completedByName?.trim();
    final completionNote = refund.completionNote?.trim();

    return Column(
      key: ValueKey('customer_order_refund_${refund.id}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              '$typeLabel · ${formatOrderMoneyMinor(refund.amountMinor)}',
              style: theme.textTheme.titleSmall?.copyWith(
                color: RenderDesignTokens.deepGreenDark,
                fontWeight: FontWeight.w800,
                fontFeatures: RenderDesignTokens.tabularFigures,
              ),
            ),
            RenderStatusPill(
              label: statusLabel,
              icon: statusIcon,
              backgroundColor: bgColor,
              borderColor: borderColor,
              foregroundColor: fgColor,
              compact: true,
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'Tạo lúc: ${formatOrderDateTime(refund.createdAt, showTimezone: true)}',
          style: theme.textTheme.bodySmall?.copyWith(
            color: RenderDesignTokens.inkSecondary,
            fontFeatures: RenderDesignTokens.tabularFigures,
          ),
        ),
        if (reason != null && reason.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            'Lý do: $reason',
            style: theme.textTheme.bodySmall?.copyWith(
              color: RenderDesignTokens.inkPrimary,
              height: 1.35,
            ),
          ),
        ],
        if (refund.isCompleted) ...[
          if (refCode != null && refCode.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Mã tham chiếu hoàn: $refCode',
              style: theme.textTheme.bodySmall?.copyWith(
                color: RenderDesignTokens.deepGreenDark,
                fontWeight: FontWeight.w700,
                fontFeatures: RenderDesignTokens.tabularFigures,
              ),
            ),
          ],
          if (refund.completedAt != null) ...[
            const SizedBox(height: 4),
            Text(
              'Hoàn tất lúc: ${formatOrderDateTime(refund.completedAt!, showTimezone: true)}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: RenderDesignTokens.inkSecondary,
                fontFeatures: RenderDesignTokens.tabularFigures,
              ),
            ),
          ],
          if (completedBy != null && completedBy.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Người xác nhận: $completedBy',
              style: theme.textTheme.bodySmall?.copyWith(
                color: RenderDesignTokens.inkSecondary,
              ),
            ),
          ],
          if (completionNote != null && completionNote.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Ghi chú hoàn: $completionNote',
              style: theme.textTheme.bodySmall?.copyWith(
                color: RenderDesignTokens.inkPrimary,
              ),
            ),
          ],
        ],
        if (!isLast)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Divider(
              height: 1,
              thickness: 1,
              color: RenderDesignTokens.hairlineDivider,
            ),
          ),
      ],
    );
  }

  Widget _buildHistorySection(
    BuildContext context,
    List<ApiOrderStatusChange> history,
  ) {
    final theme = Theme.of(context);
    return CustomerOrderSectionCard(
      key: const ValueKey('customer_order_history_card'),
      title: 'Lịch sử trạng thái (${history.length})',
      icon: Icons.timeline_rounded,
      child: history.isEmpty
          ? Text(
              'Chưa có lịch sử cập nhật trạng thái.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: RenderDesignTokens.inkSecondary,
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < history.length; i++)
                  _buildHistoryEntry(
                    context,
                    history[i],
                    isLatest: i == history.length - 1,
                    showConnector: i < history.length - 1,
                  ),
              ],
            ),
    );
  }

  Widget _buildHistoryEntry(
    BuildContext context,
    ApiOrderStatusChange change, {
    required bool isLatest,
    required bool showConnector,
  }) {
    final theme = Theme.of(context);
    final newVisual = resolveOrderStatusVisual(change.newStatus);
    final oldStatus = change.oldStatus?.trim();
    final note = change.note?.trim();

    return IntrinsicHeight(
      key: ValueKey('customer_order_history_${change.id}'),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 22,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isLatest
                          ? newVisual.foreground
                          : newVisual.background,
                      border: Border.all(
                        color: newVisual.foreground,
                        width: 1.6,
                      ),
                    ),
                    child: Icon(
                      newVisual.icon,
                      size: 11,
                      color: isLatest ? Colors.white : newVisual.foreground,
                    ),
                  ),
                ),
                if (showConnector)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      color: RenderDesignTokens.softGreenBorder,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: showConnector ? 16 : 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        newVisual.label,
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: isLatest
                              ? RenderDesignTokens.deepGreenDark
                              : RenderDesignTokens.inkPrimary,
                          fontWeight: isLatest
                              ? FontWeight.w700
                              : FontWeight.w600,
                        ),
                      ),
                      if (isLatest)
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: RenderDesignTokens.softGreenSurface,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            child: Text(
                              'Hiện tại',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: RenderDesignTokens.deepGreen,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  if (oldStatus != null && oldStatus.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      'Từ ${resolveOrderStatusVisual(oldStatus).label} → ${newVisual.label}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: RenderDesignTokens.inkSecondary,
                      ),
                    ),
                  ],
                  const SizedBox(height: 3),
                  Text(
                    formatOrderDateTime(change.createdAt, showTimezone: true),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: RenderDesignTokens.inkSecondary,
                      fontFeatures: RenderDesignTokens.tabularFigures,
                    ),
                  ),
                  if (note != null && note.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: RenderDesignTokens.softCreamTint,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        child: Text(
                          note,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: RenderDesignTokens.inkPrimary,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openComplaintForm(ApiOrder order) async {
    if (_openingComplaint || !_hasAccess) return;
    _openingComplaint = true;
    try {
      await Navigator.push<void>(
        context,
        MaterialPageRoute<void>(
          builder: (_) => RenderComplaintFormPage(
            order: order,
            transport: widget.transport,
            imageService: widget.complaintImageService,
          ),
        ),
      );
    } finally {
      _openingComplaint = false;
    }
  }

  Widget _buildComplaintSection(BuildContext context, ApiOrder order) {
    final theme = Theme.of(context);
    final eligibility = RenderComplaintRules.evaluateEligibility(
      order: order,
      currentUser: widget.transport.session.user,
    );

    return CustomerOrderSectionCard(
      key: const ValueKey('customer_order_complaint_card'),
      title: 'Khiếu nại đơn hàng',
      icon: Icons.report_problem_outlined,
      child: eligibility.eligible
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Đơn đã giao đủ điều kiện soạn khiếu nại kèm 1–3 ảnh minh chứng. '
                  'Chức năng gửi khiếu nại trực tuyến hiện tạm khóa, bạn vẫn có thể soạn trước và kiểm tra ảnh.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: RenderDesignTokens.inkSecondary,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    key: const ValueKey('open_render_complaint_form'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: RenderDesignTokens.deepGreen,
                      side: const BorderSide(
                        color: RenderDesignTokens.deepGreen,
                      ),
                    ),
                    onPressed: () => unawaited(_openComplaintForm(order)),
                    icon: const Icon(Icons.add_photo_alternate_outlined),
                    label: const Text('Soạn khiếu nại kèm ảnh'),
                  ),
                ),
              ],
            )
          : Text(
              eligibility.reason!,
              key: const ValueKey('render_complaint_ineligible_reason'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: RenderDesignTokens.inkSecondary,
                height: 1.4,
              ),
            ),
    );
  }

  Widget _buildContent(BuildContext context) {
    if (_loading && _detail == null) {
      return const SingleChildScrollView(
        physics: AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(16, 16, 16, 28),
        child: RenderOrderDetailSkeleton(),
      );
    }

    if (_error != null && _detail == null) {
      return _buildScrollablePlaceholder(
        CustomerOrderStateView(
          icon: Icons.error_outline_rounded,
          iconBackground: RenderDesignTokens.errorSurface,
          iconColor: RenderDesignTokens.errorForeground,
          title: 'Chưa tải được chi tiết đơn hàng',
          message: _error!,
          action: FilledButton.icon(
            key: const ValueKey('customer_order_detail_retry'),
            style: FilledButton.styleFrom(
              backgroundColor: RenderDesignTokens.deepGreen,
              foregroundColor: Colors.white,
            ),
            onPressed: _retry,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Thử lại'),
          ),
        ),
      );
    }

    final detail = _detail;
    if (detail == null) return const SizedBox.shrink();

    return ListView(
      key: const ValueKey('customer_order_detail_list'),
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: [
        _buildSummaryCard(context, detail.order),
        if (detail.order.manualReviewRequired) ...[
          const SizedBox(height: 14),
          _buildManualReviewBanner(context, detail.order),
        ],
        if (detail.order.isBankTransfer) ...[
          const SizedBox(height: 14),
          _buildBankTransferSection(
            context,
            detail.order,
            hasRefunds: detail.refunds.isNotEmpty,
          ),
        ],
        const SizedBox(height: 14),
        _buildItemsSection(context, detail.items),
        const SizedBox(height: 14),
        _buildMoneySection(context, detail.order),
        if (detail.refunds.isNotEmpty) ...[
          const SizedBox(height: 14),
          _buildRefundsSection(context, detail.refunds),
        ],
        const SizedBox(height: 14),
        _buildHistorySection(context, detail.statusHistory),
        const SizedBox(height: 14),
        _buildComplaintSection(context, detail.order),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => CustomerOrderAccessBoundary(
    transport: widget.transport,
    blocked: _sessionBlocked,
    title: 'Chi tiết đơn hàng',
    child: Scaffold(
      backgroundColor: RenderDesignTokens.creamBackground,
      appBar: buildCustomerOrderAppBar('Chi tiết đơn hàng'),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: RefreshIndicator(
              color: RenderDesignTokens.deepGreen,
              backgroundColor: Colors.white,
              onRefresh: _refresh,
              child: _buildContent(context),
            ),
          ),
        ),
      ),
    ),
  );
}
