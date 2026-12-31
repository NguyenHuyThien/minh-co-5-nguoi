import 'dart:async';

import 'package:flutter/material.dart';

import '../models/api_order.dart';
import '../models/catalog_failure.dart';
import '../services/catalog_http_client.dart';
import '../services/shopper_order_service.dart';
import '../theme/app_theme.dart';
import '../widgets/customer_order_widgets.dart';
import '../widgets/render_skeletons.dart';
import '../widgets/render_ui_surfaces.dart';
import 'shopper_order_detail_page.dart';

enum _ShopperOrderFilter {
  all('Tất cả', null),
  ready('Sẵn sàng', 'ready'),
  shopping('Đang đi chợ', 'shopping'),
  delivering('Đang giao', 'delivering'),
  delivered('Đã giao', 'delivered');

  const _ShopperOrderFilter(this.label, this.statusQuery);

  final String label;
  final String? statusQuery;
}

/// Danh sách đơn hàng được Ban quản lý phân công cho người đi chợ hộ.
class ShopperOrderListPage extends StatefulWidget {
  const ShopperOrderListPage({
    super.key,
    required this.service,
    required this.transport,
    this.pageSize = 20,
    this.embedded = false,
  });

  final ShopperOrderService service;
  final CatalogHttpClient transport;
  final int pageSize;
  final bool embedded;

  @override
  State<ShopperOrderListPage> createState() => _ShopperOrderListPageState();
}

class _ShopperOrderListPageState extends State<ShopperOrderListPage> {
  final _tabScrollController = ScrollController(keepScrollOffset: false);
  int _generation = 0;
  bool _loading = true;
  bool _refreshing = false;
  bool _loadingMore = false;
  bool _openingDetail = false;
  bool _sessionBlocked = false;

  Future<void>? _activeLoad;
  Future<void>? _activeRefresh;

  _ShopperOrderFilter _filter = _ShopperOrderFilter.all;
  List<ApiOrder>? _orders;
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
  void didUpdateWidget(covariant ShopperOrderListPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.transport != widget.transport) {
      oldWidget.transport.session.removeListener(_onSessionChanged);
      widget.transport.session.addListener(_onSessionChanged);
    }
    if (oldWidget.service != widget.service ||
        oldWidget.transport != widget.transport ||
        oldWidget.pageSize != widget.pageSize) {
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
    final request = _fetchFirstPage(generation, _filter.statusQuery);
    _activeLoad = request;
    unawaited(request);
  }

  void _selectFilter(_ShopperOrderFilter next) {
    if (next == _filter || !_hasAccess) return;
    setState(() {
      _filter = next;
      _startInitialLoad();
    });
  }

  Future<void> _fetchFirstPage(int generation, String? status) async {
    try {
      final result = await widget.service.getAssignedOrders(
        page: 1,
        limit: widget.pageSize,
        status: status,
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
    final request = _runRefresh(generation, _filter.statusQuery);
    _activeRefresh = request;
    return request;
  }

  Future<void> _runRefresh(int generation, String? status) async {
    try {
      final result = await widget.service.getAssignedOrders(
        page: 1,
        limit: widget.pageSize,
        status: status,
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
    final status = _filter.statusQuery;

    setState(() {
      _loadingMore = true;
      _moreError = null;
    });

    try {
      final result = await widget.service.getAssignedOrders(
        page: nextPage,
        limit: expectedLimit,
        status: status,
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

  Future<void> _openDetail(ApiOrder order) async {
    if (_openingDetail || !_hasAccess) return;
    _openingDetail = true;
    try {
      final changed = await Navigator.push<bool>(
        context,
        MaterialPageRoute<bool>(
          builder: (_) => ShopperOrderDetailPage(
            orderId: order.id,
            service: widget.service,
            transport: widget.transport,
          ),
        ),
      );
      if (mounted && changed == true && _hasAccess) {
        unawaited(_refresh());
      }
    } finally {
      _openingDetail = false;
    }
  }

  Widget _buildFilterBar(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      key: const ValueKey('shopper_order_tabs'),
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
                      i < _ShopperOrderFilter.values.length;
                      i++
                    ) ...[
                      if (i > 0) const SizedBox(width: 8),
                      Builder(
                        builder: (context) {
                          final filter = _ShopperOrderFilter.values[i];
                          final selected = _filter == filter;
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
                              key: ValueKey('shopper_filter_${filter.name}'),
                              onTap: () => _selectFilter(filter),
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
                                      filter.label,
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

  Widget _buildOrderCard(BuildContext context, ApiOrder order) {
    final theme = Theme.of(context);
    final statusVisual = resolveOrderStatusVisual(order.status);
    final paymentVisual = resolvePaymentStatusVisual(order.paymentStatus);
    final nextTransition = ShopperOrderService.nextTransitionFor(order.status);
    final shortCode = formatShortOrderCode(order.id);
    final customerName = order.customerName?.trim();
    final customerPhone = order.customerPhone?.trim();
    final customerSummary = customerName != null && customerName.isNotEmpty
        ? (customerPhone != null && customerPhone.isNotEmpty
              ? '$customerName · $customerPhone'
              : customerName)
        : customerPhone;

    return RenderSurfaceCard(
      onTap: () => unawaited(_openDetail(order)),
      inkWellKey: ValueKey('shopper_order_${order.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: RenderDesignTokens.softCreamTint,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: RenderDesignTokens.cardBorder),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  child: Text(
                    shortCode,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: RenderDesignTokens.deepGreenDark,
                      fontWeight: FontWeight.w700,
                      fontFeatures: RenderDesignTokens.tabularFigures,
                    ),
                  ),
                ),
              ),
              CustomerOrderPillBadge(visual: statusVisual),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: Icon(
                  Icons.storefront_outlined,
                  size: 18,
                  color: RenderDesignTokens.deepGreen,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  order.marketName,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: RenderDesignTokens.inkPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          if (customerSummary != null && customerSummary.isNotEmpty) ...[
            const SizedBox(height: 6),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 1),
                  child: Icon(
                    Icons.person_outline_rounded,
                    size: 15,
                    color: RenderDesignTokens.inkSecondary,
                  ),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    customerSummary,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: RenderDesignTokens.inkPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 1),
                child: Icon(
                  Icons.location_on_outlined,
                  size: 15,
                  color: RenderDesignTokens.inkSecondary,
                ),
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  order.deliveryAddress,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: RenderDesignTokens.inkSecondary,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (order.itemCount != null)
                Text(
                  '${order.itemCount} món',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: RenderDesignTokens.inkSecondary,
                    fontWeight: FontWeight.w600,
                    fontFeatures: RenderDesignTokens.tabularFigures,
                  ),
                ),
              CustomerOrderPillBadge(visual: paymentVisual, compact: true),
              if (nextTransition != null)
                RenderStatusPill(
                  label: 'Bước kế tiếp: ${nextTransition.stepTitle}',
                  icon: Icons.play_arrow_rounded,
                  backgroundColor: RenderDesignTokens.softGreenSurface,
                  borderColor: RenderDesignTokens.softGreenBorder,
                  foregroundColor: RenderDesignTokens.deepGreen,
                  compact: true,
                ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Divider(
              height: 1,
              thickness: 1,
              color: RenderDesignTokens.hairlineDivider,
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                formatOrderDateTime(order.createdAt),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: RenderDesignTokens.inkSecondary,
                  fontFeatures: RenderDesignTokens.tabularFigures,
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    formatOrderMoneyMinor(order.totalMinor),
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: RenderDesignTokens.deepGreen,
                      fontWeight: FontWeight.w800,
                      fontFeatures: RenderDesignTokens.tabularFigures,
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: RenderDesignTokens.deepGreen,
                  ),
                ],
              ),
            ],
          ),
        ],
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
            if (_loadingMore)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: RenderDesignTokens.deepGreen,
                ),
              )
            else
              OutlinedButton.icon(
                key: const ValueKey('shopper_orders_load_more'),
                onPressed: _refreshing ? null : _loadMore,
                icon: const Icon(Icons.expand_more_rounded),
                label: Text(
                  _moreError == null ? 'Tải thêm đơn được gán' : 'Thử tải thêm',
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
          'Bạn đã xem hết $loadedCount đơn được gán',
          style: theme.textTheme.bodySmall?.copyWith(
            color: RenderDesignTokens.inkSecondary,
            fontFeatures: RenderDesignTokens.tabularFigures,
          ),
        ),
      ),
    );
  }

  Widget _buildContent(BuildContext context) {
    if (_loading && _orders == null) {
      return const SingleChildScrollView(
        physics: AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(16, 16, 16, 24),
        child: RenderOrderListSkeleton(),
      );
    }

    if (_loadError != null && _orders == null) {
      return _buildScrollablePlaceholder(
        CustomerOrderStateView(
          icon: Icons.cloud_off_outlined,
          iconBackground: RenderDesignTokens.errorSurface,
          iconColor: RenderDesignTokens.errorForeground,
          title: 'Chưa tải được đơn được gán',
          message: _loadError!,
          action: FilledButton.icon(
            key: const ValueKey('shopper_orders_retry'),
            onPressed: _retry,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Thử lại'),
          ),
        ),
      );
    }

    final orders = _orders ?? const <ApiOrder>[];
    if (orders.isEmpty) {
      return _buildScrollablePlaceholder(
        CustomerOrderStateView(
          key: const ValueKey('shopper_orders_empty_state'),
          icon: Icons.assignment_outlined,
          iconBackground: RenderDesignTokens.softGreenSurface,
          iconColor: RenderDesignTokens.deepGreen,
          title: _filter == _ShopperOrderFilter.all
              ? 'Chưa có đơn hàng nào được gán'
              : 'Chưa có đơn ở mục "${_filter.label}"',
          message: _filter == _ShopperOrderFilter.all
              ? 'Khi Ban quản lý phân công đơn hàng, đơn sẽ hiển thị tại đây.'
              : 'Bạn có thể kéo xuống để làm mới hoặc chuyển về mục Tất cả.',
          action: Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              if (_filter != _ShopperOrderFilter.all)
                OutlinedButton(
                  key: const ValueKey('shopper_orders_view_all'),
                  onPressed: () => _selectFilter(_ShopperOrderFilter.all),
                  child: const Text('Xem tất cả'),
                ),
              OutlinedButton.icon(
                key: const ValueKey('shopper_orders_empty_refresh'),
                onPressed: _refreshing ? null : () => unawaited(_refresh()),
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Tải lại'),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      key: const ValueKey('shopper_order_list'),
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      itemCount: orders.length + 1,
      itemBuilder: (context, index) {
        if (index == orders.length) {
          return _buildFooter(context, orders.length);
        }
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: _buildOrderCard(context, orders[index]),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final content = Column(
      children: [
        _buildFilterBar(context),
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: RefreshIndicator(
                color: RenderDesignTokens.deepGreen,
                backgroundColor: RenderDesignTokens.cardSurface,
                onRefresh: _refresh,
                child: _buildContent(context),
              ),
            ),
          ),
        ),
      ],
    );

    if (widget.embedded) {
      return ListenableBuilder(
        listenable: widget.transport.session,
        builder: (context, _) {
          if (_sessionBlocked || !widget.transport.hasAccess) {
            return const SizedBox.shrink();
          }
          return ColoredBox(
            color: RenderDesignTokens.creamBackground,
            child: SafeArea(top: false, child: content),
          );
        },
      );
    }

    return CustomerOrderAccessBoundary(
      transport: widget.transport,
      blocked: _sessionBlocked,
      title: 'Đơn được gán',
      child: Scaffold(
        backgroundColor: RenderDesignTokens.creamBackground,
        appBar: buildCustomerOrderAppBar('Đơn được gán'),
        body: SafeArea(child: content),
      ),
    );
  }
}
