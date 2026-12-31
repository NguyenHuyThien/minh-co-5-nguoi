import 'dart:async';

import 'package:flutter/material.dart';

import '../models/api_order.dart';
import '../models/catalog_failure.dart';
import '../services/catalog_http_client.dart';
import '../services/order_read_service.dart';
import '../theme/app_theme.dart';
import '../widgets/customer_order_widgets.dart';
import '../widgets/render_skeletons.dart';
import '../widgets/render_ui_surfaces.dart';
import 'customer_order_detail_page.dart';

/// Danh sách đơn hàng chỉ đọc của khách hàng trong phiên API hiện tại.
/// Hỗ trợ phân trang, kéo để làm mới và vô hiệu phản hồi cũ khi đổi phiên hoặc rời màn.
class CustomerOrderListPage extends StatefulWidget {
  const CustomerOrderListPage({
    super.key,
    required this.service,
    required this.transport,
    this.pageSize = 20,
    this.highlightedOrderId,
    this.createdOrder,
    this.embedded = false,
    this.reloadToken = 0,
  });

  final OrderReadService service;
  final CatalogHttpClient transport;
  final int pageSize;
  final String? highlightedOrderId;
  final ApiOrder? createdOrder;
  final bool embedded;
  final int reloadToken;

  @override
  State<CustomerOrderListPage> createState() => _CustomerOrderListPageState();
}

class _CustomerOrderListPageState extends State<CustomerOrderListPage> {
  final _tabScrollController = ScrollController(keepScrollOffset: false);
  int _generation = 0;
  bool _loading = true;
  bool _refreshing = false;
  bool _loadingMore = false;
  bool _openingDetail = false;
  bool _sessionBlocked = false;

  Future<void>? _activeLoad;
  Future<void>? _activeRefresh;

  List<ApiOrder>? _orders;
  CustomerOrderTab _selectedTab = CustomerOrderTab.all;
  int _page = 0;
  int _limit = 20;
  int _total = 0;
  int _totalPages = 0;
  String? _loadError;
  String? _moreError;

  bool get _hasAccess => !_sessionBlocked && widget.transport.hasAccess;

  bool get _hasNext =>
      _orders != null && _totalPages > 0 && _page < _totalPages;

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
  void didUpdateWidget(covariant CustomerOrderListPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.transport != widget.transport) {
      oldWidget.transport.session.removeListener(_onSessionChanged);
      widget.transport.session.addListener(_onSessionChanged);
    }
    if (oldWidget.service != widget.service ||
        oldWidget.transport != widget.transport ||
        oldWidget.pageSize != widget.pageSize ||
        oldWidget.reloadToken != widget.reloadToken) {
      _sessionBlocked = false;
      _activeRefresh = null;
      if (widget.highlightedOrderId != null &&
          (oldWidget.reloadToken != widget.reloadToken ||
              oldWidget.highlightedOrderId != widget.highlightedOrderId)) {
        _selectedTab = CustomerOrderTab.all;
        if (_tabScrollController.hasClients) {
          _tabScrollController.jumpTo(0);
        }
      }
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
    _tabScrollController.dispose();
    widget.transport.session.removeListener(_onSessionChanged);
    _orders = null;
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
      _refreshing = false;
      _loadingMore = false;
      _orders = null;
      _page = 0;
      _total = 0;
      _totalPages = 0;
      _loadError = null;
      _moreError = null;
    });
  }

  void _startInitialLoad() {
    final generation = ++_generation;
    _activeRefresh = null;
    _loading = true;
    _refreshing = false;
    _loadingMore = false;
    _orders = null;
    _page = 0;
    _limit = widget.pageSize;
    _total = 0;
    _totalPages = 0;
    _loadError = null;
    _moreError = null;
    final request = _fetchFirstPage(generation);
    _activeLoad = request;
    unawaited(request);
  }

  Future<void> _fetchFirstPage(int generation) async {
    try {
      final result = await widget.service.getMyOrders(
        page: 1,
        limit: widget.pageSize,
      );
      if (!mounted || generation != _generation || !_hasAccess) return;
      setState(() {
        _orders = result.items;
        _page = result.page;
        _limit = result.limit;
        _total = result.total;
        _totalPages = result.totalPages;
        _loading = false;
        _loadError = null;
        _moreError = null;
      });
    } catch (error) {
      if (!mounted || generation != _generation) return;
      if (!_hasAccess || isOrderSessionFailure(error)) {
        _clearOnAccessLoss();
        return;
      }
      setState(() {
        _loading = false;
        _loadError = customerOrderErrorMessage(error, isDetail: false);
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
    setState(() {
      _refreshing = true;
      _loadingMore = false;
    });
    final request = _runRefresh(generation);
    _activeRefresh = request;
    return request;
  }

  Future<void> _runRefresh(int generation) async {
    try {
      final result = await widget.service.getMyOrders(
        page: 1,
        limit: widget.pageSize,
      );
      if (!mounted || generation != _generation || !_hasAccess) return;
      setState(() {
        _orders = result.items;
        _page = result.page;
        _limit = result.limit;
        _total = result.total;
        _totalPages = result.totalPages;
        _loading = false;
        _loadError = null;
        _moreError = null;
      });
    } catch (error) {
      if (!mounted || generation != _generation) return;
      if (!_hasAccess || isOrderSessionFailure(error)) {
        _clearOnAccessLoss();
        return;
      }
      if (_orders != null && canKeepOrderData(error)) {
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
          _orders = null;
          _loadError = customerOrderErrorMessage(error, isDetail: false);
        });
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _refreshing = false);
        _activeRefresh = null;
      }
    }
  }

  Future<void> _loadMore() async {
    if (_loading ||
        _refreshing ||
        _loadingMore ||
        !_hasNext ||
        !_hasAccess ||
        _orders == null) {
      return;
    }
    final generation = _generation;
    final existing = _orders!;
    final nextPage = _page + 1;
    final expectedTotal = _total;
    final expectedLimit = _limit;

    setState(() {
      _loadingMore = true;
      _moreError = null;
    });

    try {
      final result = await widget.service.getMyOrders(
        page: nextPage,
        limit: expectedLimit,
      );
      if (!mounted || generation != _generation || !_hasAccess) return;

      final existingIds = {for (final order in existing) order.id};
      if (result.total != expectedTotal ||
          result.limit != expectedLimit ||
          result.items.isEmpty ||
          result.items.any((order) => existingIds.contains(order.id))) {
        throw CatalogFailure.invalid;
      }

      setState(() {
        _orders = [...existing, ...result.items];
        _page = result.page;
        _limit = result.limit;
        _total = result.total;
        _totalPages = result.totalPages;
        _moreError = null;
      });
    } catch (error) {
      if (!mounted || generation != _generation) return;
      if (!_hasAccess || isOrderSessionFailure(error)) {
        _clearOnAccessLoss();
        return;
      }
      setState(() {
        _moreError =
            'Không tải được trang tiếp theo. Kéo để làm mới hoặc thử tải thêm.';
      });
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loadingMore = false);
      }
    }
  }

  Future<void> _openOrderDetailById(String orderId) async {
    if (_openingDetail || !_hasAccess) return;
    _openingDetail = true;
    try {
      await Navigator.push<void>(
        context,
        MaterialPageRoute<void>(
          builder: (_) => CustomerOrderDetailPage(
            orderId: orderId,
            service: widget.service,
            transport: widget.transport,
          ),
        ),
      );
    } finally {
      _openingDetail = false;
    }
  }

  Future<void> _openOrderDetail(ApiOrder order) =>
      _openOrderDetailById(order.id);

  Widget? _buildHighlightedBanner(BuildContext context, List<ApiOrder> orders) {
    final targetId = widget.highlightedOrderId?.trim().toLowerCase();
    if (targetId == null || targetId.isEmpty) return null;
    ApiOrder? matched;
    for (final order in orders) {
      if (order.id.toLowerCase() == targetId) {
        matched = order;
        break;
      }
    }
    final found = matched != null;
    final serverOrder = matched ?? widget.createdOrder;
    final shortCode = formatShortOrderCode(targetId);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: RenderSurfaceCard(
        key: ValueKey(
          found
              ? 'highlighted_order_found_banner'
              : 'highlighted_order_missing_banner',
        ),
        backgroundColor: found
            ? RenderDesignTokens.softGreenSurface
            : RenderDesignTokens.warningSurface,
        borderColor: found
            ? RenderDesignTokens.deepGreen
            : RenderDesignTokens.warningBorder,
        borderWidth: found ? 1.4 : 1,
        borderRadius: RenderDesignTokens.radiusBanner,
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: RenderStatusPill(
                label: found ? 'Đã đối chiếu đơn' : 'Chưa thấy ở trang đầu',
                icon: found
                    ? Icons.check_circle_outline
                    : Icons.manage_search_outlined,
                backgroundColor: RenderDesignTokens.cardSurface,
                borderColor: found
                    ? RenderDesignTokens.softGreenBorder
                    : RenderDesignTokens.warningBorder,
                foregroundColor: found
                    ? RenderDesignTokens.deepGreen
                    : RenderDesignTokens.warningForeground,
                compact: true,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              found
                  ? 'Đặt đơn thành công: đã đối chiếu đúng đơn $shortCode trong Đơn hàng của tôi.'
                  : 'Đã nhận mã đơn mới $shortCode nhưng chưa thấy ở trang đầu danh sách. '
                        'Bạn có thể kéo tải lại hoặc mở chi tiết theo mã đơn.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: RenderDesignTokens.inkPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (serverOrder != null) ...[
              const SizedBox(height: 8),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: RenderDesignTokens.cardSurface,
                  borderRadius: BorderRadius.circular(
                    RenderDesignTokens.radiusControl,
                  ),
                  border: Border.all(color: RenderDesignTokens.cardBorder),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Số tiền máy chủ trả về — Tiền hàng: ${formatOrderMoneyMinor(serverOrder.subtotalMinor)} · '
                        'Phí giao: ${formatOrderMoneyMinor(serverOrder.deliveryFeeMinor)} · '
                        'Tổng cộng: ${formatOrderMoneyMinor(serverOrder.totalMinor)}',
                        key: const ValueKey('highlighted_order_server_amounts'),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: RenderDesignTokens.deepGreenDark,
                          fontWeight: FontWeight.w600,
                          fontFeatures: RenderDesignTokens.tabularFigures,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Khung giờ giao máy chủ ghi nhận: '
                        '${formatOrderDeliverySlot(serverOrder.deliverySlot)}',
                        key: const ValueKey('highlighted_order_delivery_slot'),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: RenderDesignTokens.inkSecondary,
                          fontFeatures: RenderDesignTokens.tabularFigures,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        serverOrder.isBankTransfer &&
                                serverOrder.paymentReference != null
                            ? 'Phương thức: ${formatPaymentMethodLabel(serverOrder.paymentMethod)} · '
                                  'Mã đối soát: ${serverOrder.paymentReference}'
                            : 'Phương thức: ${formatPaymentMethodLabel(serverOrder.paymentMethod)}',
                        key: const ValueKey('highlighted_order_payment_method'),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: RenderDesignTokens.inkPrimary,
                          fontWeight: FontWeight.w600,
                          fontFeatures: RenderDesignTokens.tabularFigures,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                key: const ValueKey('open_highlighted_order_detail'),
                style: OutlinedButton.styleFrom(
                  backgroundColor: RenderDesignTokens.cardSurface,
                  foregroundColor: RenderDesignTokens.deepGreen,
                  side: const BorderSide(color: RenderDesignTokens.deepGreen),
                ),
                onPressed: () => unawaited(_openOrderDetailById(targetId)),
                icon: Icon(
                  serverOrder != null &&
                          serverOrder.isAwaitingBankTransferConfirmation
                      ? Icons.qr_code_2_outlined
                      : Icons.visibility_outlined,
                  size: 18,
                ),
                label: Text(
                  serverOrder != null &&
                          serverOrder.isAwaitingBankTransferConfirmation
                      ? 'Xem thông tin chuyển khoản & chi tiết đơn'
                      : 'Xem chi tiết đơn vừa đặt',
                ),
              ),
            ),
          ],
        ),
      ),
    );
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

  Widget _buildFooter(BuildContext context, int loadedCount) {
    final theme = Theme.of(context);
    if (_hasNext) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(0, 8, 0, 20),
        child: Column(
          children: [
            if (_moreError != null) ...[
              DecoratedBox(
                decoration: BoxDecoration(
                  color: RenderDesignTokens.errorSurface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: RenderDesignTokens.errorBorder),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.error_outline,
                        size: 18,
                        color: RenderDesignTokens.errorForeground,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _moreError!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: RenderDesignTokens.errorForeground,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (_loadingMore)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Column(
                  children: [
                    SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: RenderDesignTokens.deepGreen,
                      ),
                    ),
                    SizedBox(height: 8),
                    Text(
                      'Đang tải thêm đơn hàng…',
                      style: TextStyle(color: RenderDesignTokens.inkSecondary),
                    ),
                  ],
                ),
              )
            else
              OutlinedButton.icon(
                key: const ValueKey('customer_orders_load_more'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: RenderDesignTokens.deepGreen,
                  side: const BorderSide(color: RenderDesignTokens.deepGreen),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 12,
                  ),
                ),
                onPressed: _refreshing ? null : _loadMore,
                icon: const Icon(Icons.expand_more_rounded),
                label: Text(
                  _moreError == null ? 'Tải thêm đơn hàng' : 'Thử tải thêm',
                ),
              ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 8, 0, 24),
      child: Center(
        child: Text(
          'Bạn đã xem hết $loadedCount đơn',
          style: theme.textTheme.bodySmall?.copyWith(
            color: RenderDesignTokens.inkSecondary,
            fontFeatures: RenderDesignTokens.tabularFigures,
          ),
        ),
      ),
    );
  }

  Widget _buildOrderTabBar(BuildContext context) {
    final theme = Theme.of(context);
    final loaded = _orders;
    return Material(
      key: const ValueKey('customer_order_tabs'),
      color: RenderDesignTokens.cardSurface,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(
            bottom: BorderSide(color: RenderDesignTokens.hairlineDivider),
          ),
        ),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: SizedBox(
              width: double.infinity,
              child: SingleChildScrollView(
                controller: _tabScrollController,
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (
                      var i = 0;
                      i < CustomerOrderTab.values.length;
                      i++
                    ) ...[
                      if (i > 0) const SizedBox(width: 8),
                      Builder(
                        builder: (context) {
                          final tab = CustomerOrderTab.values[i];
                          final selected = _selectedTab == tab;
                          final count = loaded
                              ?.where((order) => orderMatchesTab(order, tab))
                              .length;
                          final text = count == null
                              ? tab.label
                              : '${tab.label} ($count)';
                          return Material(
                            color: selected
                                ? RenderDesignTokens.deepGreen
                                : RenderDesignTokens.softCreamTint,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                RenderDesignTokens.radiusPill,
                              ),
                              side: BorderSide(
                                color: selected
                                    ? RenderDesignTokens.deepGreen
                                    : RenderDesignTokens.cardBorder,
                              ),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              key: ValueKey('order_tab_${tab.name}'),
                              onTap: () {
                                if (!selected) {
                                  setState(() => _selectedTab = tab);
                                }
                              },
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minHeight: 40,
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 8,
                                  ),
                                  child: Center(
                                    child: Text(
                                      text,
                                      maxLines: 1,
                                      softWrap: false,
                                      style: theme.textTheme.labelMedium
                                          ?.copyWith(
                                            color: selected
                                                ? Colors.white
                                                : RenderDesignTokens.inkPrimary,
                                            fontWeight: selected
                                                ? FontWeight.w700
                                                : FontWeight.w600,
                                            fontFeatures: RenderDesignTokens
                                                .tabularFigures,
                                          ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildContent(BuildContext context) {
    if (_loading && _orders == null) {
      return SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        child: const RenderOrderListSkeleton(),
      );
    }

    if (_loadError != null && _orders == null) {
      return _buildScrollablePlaceholder(
        CustomerOrderStateView(
          icon: Icons.cloud_off_outlined,
          iconBackground: RenderDesignTokens.errorSurface,
          iconColor: RenderDesignTokens.errorForeground,
          title: 'Chưa tải được đơn hàng',
          message: _loadError!,
          action: FilledButton.icon(
            key: const ValueKey('customer_orders_retry'),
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

    final allOrders = _orders ?? const <ApiOrder>[];
    final highlightBanner = _buildHighlightedBanner(context, allOrders);
    if (allOrders.isEmpty) {
      return _buildScrollablePlaceholder(
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ?highlightBanner,
            CustomerOrderStateView(
              key: const ValueKey('orders_empty_state'),
              icon: Icons.receipt_long_outlined,
              iconBackground: RenderDesignTokens.softGreenSurface,
              iconColor: RenderDesignTokens.deepGreen,
              title: 'Chưa có đơn hàng nào',
              message: 'Đơn sẽ xuất hiện tại đây khi bạn đặt hàng.',
              action: OutlinedButton.icon(
                key: const ValueKey('customer_orders_empty_refresh'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: RenderDesignTokens.deepGreen,
                  side: const BorderSide(color: RenderDesignTokens.deepGreen),
                ),
                onPressed: _refreshing ? null : () => unawaited(_refresh()),
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Tải lại'),
              ),
            ),
          ],
        ),
      );
    }

    final orders = allOrders
        .where((order) => orderMatchesTab(order, _selectedTab))
        .toList();
    if (orders.isEmpty) {
      return _buildScrollablePlaceholder(
        CustomerOrderStateView(
          key: const ValueKey('orders_tab_empty_state'),
          icon: Icons.receipt_long_outlined,
          iconBackground: RenderDesignTokens.softGreenSurface,
          iconColor: RenderDesignTokens.deepGreen,
          title: 'Chưa có đơn ở mục "${_selectedTab.label}"',
          message: _hasNext
              ? 'Chưa có đơn phù hợp trong các trang đã tải. Bạn có thể xem tất cả hoặc tải thêm đơn cũ hơn.'
              : 'Hiện chưa có đơn hàng nào thuộc mục "${_selectedTab.label}".',
          action: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_moreError != null) ...[
                RenderInfoBanner(
                  icon: Icons.error_outline,
                  message: _moreError!,
                  backgroundColor: RenderDesignTokens.errorSurface,
                  borderColor: RenderDesignTokens.errorBorder,
                  iconColor: RenderDesignTokens.errorForeground,
                  textColor: RenderDesignTokens.errorForeground,
                ),
                const SizedBox(height: 10),
              ],
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  OutlinedButton(
                    key: const ValueKey('customer_orders_view_all'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: RenderDesignTokens.deepGreen,
                      side: const BorderSide(
                        color: RenderDesignTokens.deepGreen,
                      ),
                    ),
                    onPressed: () =>
                        setState(() => _selectedTab = CustomerOrderTab.all),
                    child: const Text('Xem tất cả'),
                  ),
                  if (_hasNext)
                    FilledButton.icon(
                      key: const ValueKey('customer_orders_load_more'),
                      onPressed: _refreshing || _loadingMore ? null : _loadMore,
                      icon: const Icon(Icons.expand_more_rounded),
                      label: Text(
                        _loadingMore
                            ? 'Đang tải thêm…'
                            : (_moreError == null
                                  ? 'Tải thêm đơn hàng'
                                  : 'Thử tải thêm'),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    final targetId = widget.highlightedOrderId?.trim().toLowerCase();
    final showHighlightOnTab =
        _selectedTab == CustomerOrderTab.all ||
        (targetId != null &&
            orders.any((order) => order.id.toLowerCase() == targetId));

    // Mục 0: banner đối chiếu (nếu có) + banner cập nhật; mục 1..n: thẻ đơn; mục cuối: phân trang/tóm tắt.
    return ListView.builder(
      key: const ValueKey('customer_order_list'),
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      itemCount: orders.length + 2,
      itemBuilder: (context, index) {
        if (index == 0) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (showHighlightOnTab && highlightBanner != null)
                highlightBanner,
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: CustomerOrderReadOnlyBanner(
                  message: 'Kéo xuống để cập nhật trạng thái đơn hàng.',
                  trailingLabel: _selectedTab == CustomerOrderTab.all
                      ? (_total > 0
                            ? '${orders.length} / $_total đơn'
                            : '${orders.length} đơn')
                      : '${orders.length} đơn · ${_selectedTab.label}',
                ),
              ),
            ],
          );
        }
        if (index == orders.length + 1) {
          return _buildFooter(context, orders.length);
        }
        final order = orders[index - 1];
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: CustomerOrderCard(
            order: order,
            highlighted: targetId != null && order.id.toLowerCase() == targetId,
            onTap: () => unawaited(_openOrderDetail(order)),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final content = SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildOrderTabBar(context),
          Expanded(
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
        ],
      ),
    );
    final page = widget.embedded
        ? ColoredBox(color: RenderDesignTokens.creamBackground, child: content)
        : Scaffold(
            backgroundColor: RenderDesignTokens.creamBackground,
            appBar: buildCustomerOrderAppBar('Đơn hàng của tôi'),
            body: content,
          );
    return CustomerOrderAccessBoundary(
      transport: widget.transport,
      blocked: _sessionBlocked,
      title: 'Đơn hàng của tôi',
      child: page,
    );
  }
}
