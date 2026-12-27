import 'dart:async';

import 'package:flutter/material.dart';

import '../models/catalog_failure.dart';
import '../models/market.dart';
import '../models/market_area.dart';
import '../services/catalog_http_client.dart';
import '../services/catalog_services.dart';
import '../state/cart_scope.dart';
import '../theme/app_theme.dart';
import '../widgets/render_skeletons.dart';
import '../widgets/render_ui_surfaces.dart';
import 'stall_list_page.dart';

/// Tab Danh mục: hiển thị lưới khu vực thực tế của chợ đang chọn và điều hướng
/// theo luồng Chợ -> Khu vực -> Gian hàng -> Sản phẩm.
class RenderCategoryTab extends StatefulWidget {
  const RenderCategoryTab({
    super.key,
    required this.market,
    required this.catalog,
    required this.transport,
    required this.isActive,
    required this.busy,
    required this.onChooseMarket,
  });

  final Market? market;
  final CatalogServices catalog;
  final CatalogHttpClient transport;
  final bool isActive;
  final bool busy;
  final VoidCallback onChooseMarket;

  @override
  State<RenderCategoryTab> createState() => _RenderCategoryTabState();
}

class _RenderCategoryTabState extends State<RenderCategoryTab> {
  int _requestToken = 0;
  String? _loadedMarketId;
  bool _loading = false;
  bool _refreshing = false;
  bool _openingStalls = false;
  Future<void>? _activeRefresh;

  List<MarketArea>? _areas;
  String? _error;

  @override
  void initState() {
    super.initState();
    widget.transport.session.addListener(_onSessionChanged);
    if (widget.isActive &&
        widget.market != null &&
        widget.transport.hasAccess) {
      _startLoad();
    }
  }

  @override
  void didUpdateWidget(covariant RenderCategoryTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.transport != widget.transport) {
      oldWidget.transport.session.removeListener(_onSessionChanged);
      widget.transport.session.addListener(_onSessionChanged);
    }
    final marketChanged = oldWidget.market?.id != widget.market?.id;
    final servicesChanged =
        oldWidget.catalog != widget.catalog ||
        oldWidget.transport != widget.transport;
    if (marketChanged || servicesChanged) {
      _resetState();
      if (widget.isActive &&
          widget.market != null &&
          widget.transport.hasAccess) {
        _startLoad();
      }
      return;
    }
    if (!oldWidget.isActive &&
        widget.isActive &&
        widget.market != null &&
        widget.transport.hasAccess &&
        _loadedMarketId != widget.market!.id &&
        !_loading) {
      _startLoad();
    }
  }

  @override
  void dispose() {
    _requestToken++;
    _activeRefresh = null;
    widget.transport.session.removeListener(_onSessionChanged);
    super.dispose();
  }

  void _onSessionChanged() {
    if (!mounted || widget.transport.hasAccess) return;
    _requestToken++;
    _activeRefresh = null;
    setState(() {
      _loadedMarketId = null;
      _loading = false;
      _refreshing = false;
      _areas = null;
      _error = null;
    });
  }

  void _resetState() {
    _requestToken++;
    _activeRefresh = null;
    _loadedMarketId = null;
    _loading = false;
    _refreshing = false;
    _areas = null;
    _error = null;
  }

  bool _isCurrent(int token, String marketId) =>
      mounted &&
      token == _requestToken &&
      widget.market?.id == marketId &&
      widget.transport.hasAccess;

  void _startLoad() {
    final market = widget.market;
    if (market == null || !widget.transport.hasAccess) return;
    final token = ++_requestToken;
    _activeRefresh = null;
    _loading = true;
    _refreshing = false;
    _areas = null;
    _error = null;
    unawaited(_fetchAreas(token, market.id));
  }

  Future<void> _fetchAreas(int token, String marketId) async {
    try {
      final result = await widget.catalog.directory.getAreas(marketId);
      if (!_isCurrent(token, marketId)) return;
      final scoped = result.where((area) => area.marketId == marketId).toList();
      setState(() {
        _areas = scoped;
        _loadedMarketId = marketId;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted || !_isCurrent(token, marketId)) return;
      setState(() {
        _loading = false;
        _areas = null;
        _error = error is CatalogFailure
            ? error.message
            : 'Không tải được khu vực của chợ. Vui lòng thử lại.';
      });
    }
  }

  void _retry() {
    if (widget.market == null || _loading || !widget.transport.hasAccess) {
      return;
    }
    setState(_startLoad);
  }

  Future<void> _refresh() {
    final market = widget.market;
    if (market == null || !widget.transport.hasAccess) {
      return Future<void>.value();
    }
    if (_activeRefresh != null) return _activeRefresh!;
    final token = ++_requestToken;
    final marketId = market.id;
    setState(() => _refreshing = true);
    final future = _runRefresh(token, marketId);
    _activeRefresh = future;
    return future;
  }

  Future<void> _runRefresh(int token, String marketId) async {
    try {
      final result = await widget.catalog.directory.getAreas(marketId);
      if (!_isCurrent(token, marketId)) return;
      final scoped = result.where((area) => area.marketId == marketId).toList();
      setState(() {
        _areas = scoped;
        _loadedMarketId = marketId;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted || !_isCurrent(token, marketId)) return;
      final keepExisting =
          _areas != null &&
          !(error is CatalogFailure &&
              (error.kind == CatalogFailureKind.unauthorized ||
                  error.kind == CatalogFailureKind.staleSession));
      if (keepExisting) {
        if (ModalRoute.of(context)?.isCurrent ?? true) {
          showRenderRefreshErrorSnackBar(
            context,
            'Không làm mới được khu vực. Dữ liệu cũ được giữ lại.',
          );
        }
      } else {
        setState(() {
          _loading = false;
          _areas = null;
          _error = error is CatalogFailure
              ? error.message
              : 'Không tải được khu vực của chợ. Vui lòng thử lại.';
        });
      }
    } finally {
      if (mounted && token == _requestToken) {
        setState(() => _refreshing = false);
        _activeRefresh = null;
      }
    }
  }

  Future<void> _openArea(Market market, MarketArea area) async {
    if (_openingStalls || widget.busy || !widget.transport.hasAccess) return;
    _openingStalls = true;
    try {
      await Navigator.push<void>(
        context,
        MaterialPageRoute<void>(
          builder: (_) => StallListPage(
            market: market,
            area: area,
            catalog: widget.catalog,
          ),
        ),
      );
    } finally {
      _openingStalls = false;
    }
  }

  Widget _buildMarketHeader(BuildContext context, Market market) {
    final theme = Theme.of(context);
    final cart = CartScope.maybeOfTransport(context, widget.transport);
    final hasMarketItems =
        cart != null && cart.market?.id == market.id && cart.items.isNotEmpty;
    final totalUnits = hasMarketItems
        ? cart.items.fold<int>(0, (sum, item) => sum + item.quantity)
        : 0;
    return RenderSurfaceCard(
      borderColor: RenderDesignTokens.softGreenBorder,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.storefront_rounded,
                size: 18,
                color: RenderDesignTokens.deepGreen,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  market.name,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: RenderDesignTokens.deepGreenDark,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          if (market.address.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              market.address,
              style: theme.textTheme.bodySmall?.copyWith(
                color: RenderDesignTokens.inkSecondary,
              ),
            ),
          ],
          const SizedBox(height: 6),
          Text(
            'Chọn một khu vực trong chợ để xem gian hàng và sản phẩm.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: RenderDesignTokens.inkSecondary,
            ),
          ),
          if (hasMarketItems) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: RenderStatusPill(
                key: const ValueKey('category_cart_sync_badge'),
                label:
                    'Giỏ hiện có $totalUnits sản phẩm (${cart.items.length} dòng)',
                icon: Icons.shopping_cart_outlined,
                backgroundColor: RenderDesignTokens.softGreenSurface,
                borderColor: RenderDesignTokens.softGreenBorder,
                foregroundColor: RenderDesignTokens.deepGreenDark,
                compact: true,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: widget.busy ? null : widget.onChooseMarket,
              icon: const Icon(Icons.swap_horiz_rounded, size: 18),
              label: const Text('Đổi chợ'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAreaTile(BuildContext context, Market market, MarketArea area) {
    final theme = Theme.of(context);
    final hasDescription = area.description.trim().isNotEmpty;
    return RenderSurfaceCard(
      inkWellKey: ValueKey('area_${area.id}'),
      onTap: () => unawaited(_openArea(market, area)),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: RenderDesignTokens.softGreenSurface,
                  borderRadius: BorderRadius.circular(
                    RenderDesignTokens.radiusControl,
                  ),
                  border: Border.all(color: RenderDesignTokens.softGreenBorder),
                ),
                child: const SizedBox(
                  width: 40,
                  height: 40,
                  child: Icon(
                    Icons.grid_view_rounded,
                    size: 20,
                    color: RenderDesignTokens.deepGreen,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                area.name,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: RenderDesignTokens.inkPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (hasDescription) ...[
                const SizedBox(height: 4),
                Text(
                  area.description,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: RenderDesignTokens.inkSecondary,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Xem gian hàng',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: RenderDesignTokens.deepGreen,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: RenderDesignTokens.deepGreen,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAreaGrid(
    BuildContext context,
    Market market,
    List<MarketArea> areas,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 560 ? 3 : 2;
        final rowCount = (areas.length + columns - 1) ~/ columns;
        return Column(
          key: const ValueKey('category_area_grid'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var row = 0; row < rowCount; row++) ...[
              if (row > 0) const SizedBox(height: 10),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var col = 0; col < columns; col++) ...[
                      if (col > 0) const SizedBox(width: 10),
                      Expanded(
                        child: row * columns + col < areas.length
                            ? _buildAreaTile(
                                context,
                                market,
                                areas[row * columns + col],
                              )
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final market = widget.market;
    if (market == null) {
      return SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: RenderDesignTokens.maxContentWidth,
            ),
            child: SingleChildScrollView(
              key: const PageStorageKey('render_category_tab_scroll'),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              child: RenderStatusStateView(
                icon: Icons.grid_view_outlined,
                iconBackground: RenderDesignTokens.softGreenSurface,
                iconColor: RenderDesignTokens.deepGreen,
                title: 'Chưa chọn chợ',
                message:
                    'Hãy chọn một chợ đang hoạt động để xem các khu vực và gian hàng.',
                action: FilledButton.icon(
                  onPressed: widget.busy ? null : widget.onChooseMarket,
                  icon: const Icon(Icons.storefront_outlined),
                  label: const Text('Chọn chợ'),
                ),
              ),
            ),
          ),
        ),
      );
    }

    final areas = _areas;
    return SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: RenderDesignTokens.maxContentWidth,
          ),
          child: RefreshIndicator(
            color: RenderDesignTokens.deepGreen,
            backgroundColor: RenderDesignTokens.cardSurface,
            onRefresh: _refresh,
            child: ListView(
              key: const PageStorageKey('render_category_tab_scroll'),
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                _buildMarketHeader(context, market),
                const SizedBox(height: RenderDesignTokens.spaceMd),
                if (_loading && areas == null)
                  const RenderCategoryGridSkeleton()
                else if (_error != null && areas == null)
                  RenderStatusStateView(
                    icon: Icons.cloud_off_outlined,
                    iconBackground: RenderDesignTokens.errorSurface,
                    iconColor: RenderDesignTokens.errorForeground,
                    title: 'Không tải được khu vực',
                    message: _error!,
                    action: FilledButton.icon(
                      key: const ValueKey('category_areas_retry'),
                      onPressed: _retry,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Thử lại'),
                    ),
                  )
                else if (areas == null || areas.isEmpty)
                  RenderStatusStateView(
                    icon: Icons.category_outlined,
                    iconBackground: RenderDesignTokens.softGreenSurface,
                    iconColor: RenderDesignTokens.deepGreen,
                    title: 'Chưa có khu vực',
                    message: 'Chưa có khu vực trong chợ này.',
                    action: OutlinedButton.icon(
                      onPressed: _refreshing
                          ? null
                          : () => unawaited(_refresh()),
                      icon: const Icon(Icons.refresh),
                      label: const Text('Tải lại'),
                    ),
                  )
                else ...[
                  RenderSectionHeader(
                    title: 'Khu vực trong chợ',
                    icon: Icons.category_outlined,
                    showDivider: false,
                    trailing: Text(
                      '${areas.length} khu vực',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: RenderDesignTokens.inkSecondary,
                        fontFeatures: RenderDesignTokens.tabularFigures,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  _buildAreaGrid(context, market, areas),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
