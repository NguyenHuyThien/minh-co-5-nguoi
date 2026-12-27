import 'dart:async';

import 'package:flutter/material.dart';

import '../models/api_order.dart';
import '../services/catalog_http_client.dart';
import '../services/complaint_image_service.dart';
import '../services/order_read_service.dart';
import '../utils/render_complaint_rules.dart';
import '../theme/app_theme.dart';
import '../widgets/customer_order_widgets.dart';
import '../widgets/render_skeletons.dart';
import '../widgets/render_ui_surfaces.dart';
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
    final shortCode = formatShortOrderCode(order.id);
    final deliveryNote = order.deliveryNote?.trim();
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
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildItemTile(BuildContext context, ApiOrderItem item, bool isLast) {
    final theme = Theme.of(context);
    final note = item.note?.trim();

    return Column(
      key: ValueKey('customer_order_item_${item.id}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          item.productName,
          style: theme.textTheme.titleSmall?.copyWith(
            color: RenderDesignTokens.inkPrimary,
            fontWeight: FontWeight.w700,
          ),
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
                ),
              ),
              Text(
                formatOrderMoneyMinor(item.lineTotalMinor),
                style: theme.textTheme.titleSmall?.copyWith(
                  color: RenderDesignTokens.deepGreen,
                  fontWeight: FontWeight.w700,
                  fontFeatures: RenderDesignTokens.tabularFigures,
                ),
              ),
            ],
          ),
        ),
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
  }

  Widget _buildItemsSection(BuildContext context, List<ApiOrderItem> items) {
    final theme = Theme.of(context);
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
        const SizedBox(height: 14),
        _buildItemsSection(context, detail.items),
        const SizedBox(height: 14),
        _buildMoneySection(context, detail.order),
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
