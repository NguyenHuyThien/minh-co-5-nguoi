import 'dart:async';

import 'package:flutter/material.dart';

import '../models/catalog_failure.dart';
import '../models/market.dart';
import '../models/product.dart';
import '../services/catalog_http_client.dart';
import '../services/catalog_services.dart';
import '../state/recently_viewed_controller.dart';
import '../theme/app_theme.dart';
import '../utils/currency_formatter.dart';
import '../utils/keyboard_layout.dart';
import '../widgets/catalog_product_image.dart';
import '../widgets/render_product_card.dart';
import '../widgets/render_skeletons.dart';
import '../widgets/render_ui_surfaces.dart';
import 'catalog_product_detail_page.dart';

/// Tab Trang chủ của khách hàng: chọn/đổi chợ, lời nhắc nhập địa chỉ khi xác nhận đơn,
/// tìm kiếm theo tên và danh sách sản phẩm có phân trang ngay sau khi chọn chợ.
class RenderHomeTab extends StatefulWidget {
  const RenderHomeTab({
    super.key,
    required this.market,
    required this.catalog,
    required this.transport,
    required this.busy,
    required this.onChooseMarket,
  });

  final Market? market;
  final CatalogServices catalog;
  final CatalogHttpClient transport;
  final bool busy;
  final VoidCallback onChooseMarket;

  @override
  State<RenderHomeTab> createState() => _RenderHomeTabState();
}

class _RenderHomeTabState extends State<RenderHomeTab>
    with KeepFieldVisibleOnResize<RenderHomeTab> {
  static const int _pageSize = 20;

  final _searchController = TextEditingController();
  int _requestToken = 0;
  bool _loading = false;
  bool _refreshing = false;
  bool _loadingMore = false;
  Future<void>? _activeRefresh;

  List<Product>? _products;
  int _page = 0;
  int _limit = _pageSize;
  int _total = 0;
  bool _hasNext = false;
  String? _loadError;
  String? _moreError;
  String _query = '';
  String _submittedQuery = '';

  @override
  void initState() {
    super.initState();
    widget.transport.session.addListener(_onSessionChanged);
    if (widget.market != null && widget.transport.hasAccess) {
      _startInitialLoad();
    }
  }

  @override
  void didUpdateWidget(covariant RenderHomeTab oldWidget) {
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
      _resetForMarketChange();
      if (widget.market != null && widget.transport.hasAccess) {
        _startInitialLoad();
      }
    }
  }

  @override
  void dispose() {
    _requestToken++;
    _activeRefresh = null;
    widget.transport.session.removeListener(_onSessionChanged);
    _searchController.dispose();
    super.dispose();
  }

  void _onSessionChanged() {
    if (!mounted || widget.transport.hasAccess) return;
    _requestToken++;
    _activeRefresh = null;
    setState(() {
      _loading = false;
      _refreshing = false;
      _loadingMore = false;
      _products = null;
      _page = 0;
      _total = 0;
      _hasNext = false;
      _loadError = null;
      _moreError = null;
    });
  }

  void _resetForMarketChange() {
    _requestToken++;
    _activeRefresh = null;
    _searchController.clear();
    _query = '';
    _submittedQuery = '';
    _loading = false;
    _refreshing = false;
    _loadingMore = false;
    _products = null;
    _page = 0;
    _limit = _pageSize;
    _total = 0;
    _hasNext = false;
    _loadError = null;
    _moreError = null;
  }

  bool _isCurrent(int token, String marketId) =>
      mounted &&
      token == _requestToken &&
      widget.market?.id == marketId &&
      widget.transport.hasAccess;

  void _startInitialLoad() {
    final market = widget.market;
    if (market == null || !widget.transport.hasAccess) return;
    final token = ++_requestToken;
    _activeRefresh = null;
    _loading = true;
    _refreshing = false;
    _loadingMore = false;
    _products = null;
    _page = 0;
    _limit = _pageSize;
    _total = 0;
    _hasNext = false;
    _loadError = null;
    _moreError = null;
    unawaited(_fetchFirstPage(token, market.id, _submittedQuery));
  }

  Future<void> _fetchFirstPage(int token, String marketId, String query) async {
    try {
      final result = await widget.catalog.products.getPage(
        marketId: marketId,
        query: query,
        page: 1,
        limit: _pageSize,
      );
      if (!_isCurrent(token, marketId)) return;
      final items = result.items
          .where((item) => item.marketId == marketId)
          .toList();
      setState(() {
        _products = items;
        _page = result.pagination.page;
        _limit = result.pagination.limit;
        _total = result.pagination.total;
        _hasNext = result.pagination.hasNext;
        _loading = false;
        _loadError = null;
        _moreError = null;
      });
    } catch (error) {
      if (!mounted || !_isCurrent(token, marketId)) return;
      final message = error is CatalogFailure
          ? error.message
          : 'Không tải được danh sách sản phẩm. Vui lòng thử lại.';
      setState(() {
        _loading = false;
        _products = null;
        _loadError = message;
      });
    }
  }

  void _retry() {
    if (widget.market == null || _loading || !widget.transport.hasAccess) {
      return;
    }
    setState(_startInitialLoad);
  }

  Future<void> _refresh() {
    final market = widget.market;
    if (market == null || !widget.transport.hasAccess) {
      return Future<void>.value();
    }
    if (_activeRefresh != null) return _activeRefresh!;
    final token = ++_requestToken;
    final marketId = market.id;
    final query = _submittedQuery;
    final limit = _limit;
    setState(() {
      _refreshing = true;
      _loadingMore = false;
    });
    final future = _runRefresh(token, marketId, query, limit);
    _activeRefresh = future;
    return future;
  }

  Future<void> _runRefresh(
    int token,
    String marketId,
    String query,
    int limit,
  ) async {
    try {
      final result = await widget.catalog.products.getPage(
        marketId: marketId,
        query: query,
        page: 1,
        limit: limit,
      );
      if (!_isCurrent(token, marketId)) return;
      final items = result.items
          .where((item) => item.marketId == marketId)
          .toList();
      setState(() {
        _products = items;
        _page = result.pagination.page;
        _limit = result.pagination.limit;
        _total = result.pagination.total;
        _hasNext = result.pagination.hasNext;
        _loading = false;
        _loadError = null;
        _moreError = null;
      });
    } catch (error) {
      if (!mounted || !_isCurrent(token, marketId)) return;
      final keepExisting =
          _products != null &&
          !(error is CatalogFailure &&
              (error.kind == CatalogFailureKind.unauthorized ||
                  error.kind == CatalogFailureKind.staleSession));
      if (keepExisting) {
        if (ModalRoute.of(context)?.isCurrent ?? true) {
          showRenderRefreshErrorSnackBar(
            context,
            'Không làm mới được sản phẩm. Dữ liệu cũ được giữ lại.',
          );
        }
      } else {
        setState(() {
          _loading = false;
          _products = null;
          _loadError = error is CatalogFailure
              ? error.message
              : 'Không tải được danh sách sản phẩm. Vui lòng thử lại.';
        });
      }
    } finally {
      if (mounted && token == _requestToken) {
        setState(() => _refreshing = false);
        _activeRefresh = null;
      }
    }
  }

  Future<void> _loadMore() async {
    final market = widget.market;
    if (market == null ||
        _loading ||
        _refreshing ||
        _loadingMore ||
        !_hasNext ||
        _products == null ||
        !widget.transport.hasAccess) {
      return;
    }
    final token = _requestToken;
    final marketId = market.id;
    final query = _submittedQuery;
    final existing = _products!;
    final expectedTotal = _total;
    final expectedLimit = _limit;
    final nextPage = _page + 1;

    setState(() {
      _loadingMore = true;
      _moreError = null;
    });
    try {
      final result = await widget.catalog.products.getPage(
        marketId: marketId,
        query: query,
        page: nextPage,
        limit: expectedLimit,
      );
      if (!_isCurrent(token, marketId)) return;
      final existingIds = {for (final item in existing) item.id};
      final items = result.items
          .where((item) => item.marketId == marketId)
          .toList();
      if (result.pagination.total != expectedTotal ||
          result.pagination.limit != expectedLimit ||
          items.any((item) => existingIds.contains(item.id))) {
        throw CatalogFailure.invalid;
      }
      setState(() {
        _products = [...existing, ...items];
        _page = result.pagination.page;
        _limit = result.pagination.limit;
        _total = result.pagination.total;
        _hasNext = result.pagination.hasNext;
        _moreError = null;
      });
    } catch (_) {
      if (_isCurrent(token, marketId)) {
        setState(() {
          _moreError =
              'Không tải được trang tiếp theo. Kéo xuống để làm mới hoặc thử tải thêm.';
        });
      }
    } finally {
      if (mounted && token == _requestToken) {
        setState(() => _loadingMore = false);
      }
    }
  }

  void _submitSearch() {
    FocusScope.of(context).unfocus();
    if (widget.market == null || !widget.transport.hasAccess) return;
    setState(() {
      _submittedQuery = _searchController.text.trim();
      _startInitialLoad();
    });
  }

  void _clearSearch() {
    _searchController.clear();
    if (widget.market == null) {
      setState(() {
        _query = '';
        _submittedQuery = '';
      });
      return;
    }
    final shouldReload = _submittedQuery.isNotEmpty;
    setState(() {
      _query = '';
      _submittedQuery = '';
      if (shouldReload && widget.transport.hasAccess) {
        _startInitialLoad();
      }
    });
  }

  void _openProductDetail(Market market, Product product, {String? stallId}) {
    if (!widget.transport.hasAccess) return;
    FocusScope.of(context).unfocus();
    Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => CatalogProductDetailPage(
          market: market,
          productId: product.id,
          stallId: stallId,
          service: widget.catalog.products,
        ),
      ),
    );
  }

  Widget _buildRecentlyViewedSection(BuildContext context, Market market) {
    final controller = RecentlyViewedScope.maybeOfTransport(
      context,
      widget.transport,
    );
    if (controller == null) return const SizedBox.shrink();
    final entries = controller.itemsForMarket(market.id);
    if (entries.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Padding(
      key: const ValueKey('recently_viewed_section'),
      padding: const EdgeInsets.only(top: RenderDesignTokens.spaceMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RenderSectionHeader(
            title: 'Đã xem gần đây',
            icon: Icons.history_rounded,
            showDivider: false,
            trailing: TextButton(
              key: const ValueKey('clear_recently_viewed'),
              onPressed: () => controller.clearForMarket(market.id),
              child: const Text('Xóa'),
            ),
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            key: const PageStorageKey('render_recently_viewed_scroll'),
            scrollDirection: Axis.horizontal,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < entries.length; i++) ...[
                  if (i > 0) const SizedBox(width: 10),
                  SizedBox(
                    width: 172,
                    child: RenderSurfaceCard(
                      inkWellKey: ValueKey(
                        'recently_viewed_${entries[i].product.id}',
                      ),
                      onTap: () => _openProductDetail(
                        market,
                        entries[i].product,
                        stallId: entries[i].stallId,
                      ),
                      padding: const EdgeInsets.all(10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CatalogProductImage(
                            url: entries[i].product.imageUrl,
                            variant: CatalogProductImageVariant.thumbnail,
                            width: 152,
                            height: 90,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            entries[i].product.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: RenderDesignTokens.inkPrimary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${formatVnd(entries[i].product.priceVnd)} / ${entries[i].product.unit}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: RenderDesignTokens.deepGreenDark,
                              fontWeight: FontWeight.w700,
                              fontFeatures: RenderDesignTokens.tabularFigures,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            entries[i].product.stallName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: RenderDesignTokens.inkSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context, Market? market) {
    final theme = Theme.of(context);
    final hasMarket = market != null;
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final items = _products;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        keyboardOpen ? 8 : 12,
        16,
        keyboardOpen ? 8 : 10,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!keyboardOpen) ...[
            const RenderInfoBanner(
              key: ValueKey('home_address_reminder'),
              icon: Icons.location_on_outlined,
              message: 'Nhập địa chỉ khi xác nhận đơn',
              backgroundColor: RenderDesignTokens.softGreenSurface,
              borderColor: RenderDesignTokens.softGreenBorder,
              iconColor: RenderDesignTokens.deepGreen,
              textColor: RenderDesignTokens.deepGreenDark,
            ),
            const SizedBox(height: RenderDesignTokens.spaceMd),
            RenderSurfaceCard(
              borderColor: hasMarket
                  ? RenderDesignTokens.softGreenBorder
                  : RenderDesignTokens.cardBorder,
              borderWidth: hasMarket ? 1.2 : 1,
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  RenderSectionHeader(
                    title: hasMarket ? 'Chợ đang mua' : 'Chọn chợ mua sắm',
                    icon: Icons.storefront_rounded,
                    showDivider: false,
                    trailing: RenderStatusPill(
                      label: hasMarket ? 'Đang chọn' : 'Chưa chọn',
                      icon: hasMarket
                          ? Icons.check_circle_outline
                          : Icons.near_me_outlined,
                      backgroundColor: hasMarket
                          ? RenderDesignTokens.softGreenSurface
                          : RenderDesignTokens.warningSurface,
                      borderColor: hasMarket
                          ? RenderDesignTokens.softGreenBorder
                          : RenderDesignTokens.warningBorder,
                      foregroundColor: hasMarket
                          ? RenderDesignTokens.deepGreen
                          : RenderDesignTokens.warningForeground,
                      compact: true,
                    ),
                  ),
                  const SizedBox(height: RenderDesignTokens.spaceSm),
                  Text(
                    market?.name ?? 'Chưa chọn chợ',
                    key: const ValueKey('api_selected_market'),
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: hasMarket
                          ? RenderDesignTokens.deepGreenDark
                          : RenderDesignTokens.inkPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (hasMarket && market.address.trim().isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 2),
                          child: Icon(
                            Icons.place_outlined,
                            size: 15,
                            color: RenderDesignTokens.inkSecondary,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            market.address,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: RenderDesignTokens.inkSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ] else if (!hasMarket) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Chọn một chợ đang hoạt động để xem ngay danh sách sản phẩm, tìm theo tên và thêm vào giỏ.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: RenderDesignTokens.inkSecondary,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  hasMarket
                      ? OutlinedButton.icon(
                          key: const ValueKey('api_choose_market'),
                          onPressed: widget.busy ? null : widget.onChooseMarket,
                          icon: const Icon(Icons.swap_horiz_rounded),
                          label: const Text('Đổi chợ'),
                        )
                      : FilledButton.icon(
                          key: const ValueKey('api_choose_market'),
                          onPressed: widget.busy ? null : widget.onChooseMarket,
                          icon: const Icon(Icons.storefront_outlined),
                          label: const Text('Chọn chợ'),
                        ),
                ],
              ),
            ),
          ],
          if (hasMarket) ...[
            SizedBox(height: keyboardOpen ? 0 : RenderDesignTokens.spaceMd),
            RenderSurfaceCard(
              borderColor: RenderDesignTokens.cardBorder,
              padding: EdgeInsets.all(keyboardOpen ? 10 : 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    key: const ValueKey('home_product_search'),
                    controller: _searchController,
                    textInputAction: TextInputAction.search,
                    onChanged: (value) => setState(() => _query = value),
                    onSubmitted: (_) => _submitSearch(),
                    decoration: InputDecoration(
                      labelText: 'Tìm sản phẩm theo tên',
                      hintText: 'Ví dụ: rau cải, thịt heo…',
                      prefixIcon: const Icon(
                        Icons.search,
                        color: RenderDesignTokens.deepGreen,
                      ),
                      filled: true,
                      fillColor: RenderDesignTokens.softCreamTint,
                      suffixIcon: _query.isEmpty
                          ? null
                          : IconButton(
                              key: const ValueKey('home_clear_product_search'),
                              tooltip: 'Xóa tìm kiếm',
                              onPressed: _clearSearch,
                              icon: const Icon(Icons.clear),
                            ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    key: const ValueKey('home_submit_product_search'),
                    onPressed: _submitSearch,
                    icon: const Icon(Icons.search),
                    label: const Text('Tìm kiếm'),
                  ),
                  if (_submittedQuery.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: RenderDesignTokens.softGreenSurface,
                        borderRadius: BorderRadius.circular(
                          RenderDesignTokens.radiusControl,
                        ),
                        border: Border.all(
                          color: RenderDesignTokens.softGreenBorder,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.filter_alt_outlined,
                              size: 16,
                              color: RenderDesignTokens.deepGreen,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'Kết quả cho: $_submittedQuery',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: RenderDesignTokens.deepGreenDark,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (!keyboardOpen && _submittedQuery.isEmpty)
              _buildRecentlyViewedSection(context, market),
            if (!_loading &&
                _loadError == null &&
                items != null &&
                items.isNotEmpty) ...[
              const SizedBox(height: RenderDesignTokens.spaceMd),
              RenderSectionHeader(
                title: _submittedQuery.isEmpty
                    ? 'Sản phẩm trong chợ'
                    : 'Sản phẩm tìm thấy',
                icon: Icons.shopping_basket_outlined,
                showDivider: false,
                trailing: Text(
                  _total > 0
                      ? '${items.length} / $_total món'
                      : '${items.length} món',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: RenderDesignTokens.inkSecondary,
                    fontFeatures: RenderDesignTokens.tabularFigures,
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildMoreFooter(BuildContext context, int loadedCount) {
    final theme = Theme.of(context);
    if (_hasNext) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
        child: Column(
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
            if (_loadingMore)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Center(child: CircularProgressIndicator()),
              )
            else
              OutlinedButton.icon(
                key: const ValueKey('home_load_more_products'),
                onPressed: _refreshing ? null : _loadMore,
                icon: const Icon(Icons.expand_more_rounded),
                label: Text(_moreError == null ? 'Tải thêm' : 'Thử tải thêm'),
              ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      child: Center(
        child: Text(
          'Đã hiển thị $loadedCount sản phẩm',
          style: theme.textTheme.bodySmall?.copyWith(
            color: RenderDesignTokens.inkSecondary,
            fontFeatures: RenderDesignTokens.tabularFigures,
          ),
        ),
      ),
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
            child: ListView(
              key: const PageStorageKey('render_home_tab_scroll'),
              padding: const EdgeInsets.only(bottom: 24),
              children: [_buildHeader(context, null)],
            ),
          ),
        ),
      );
    }

    final products = _products ?? const <Product>[];
    final showStatusItem = _loading || _loadError != null || products.isEmpty;
    final showFooter =
        !_loading && _loadError == null && (products.isNotEmpty || _hasNext);
    final itemCount =
        1 + (showStatusItem ? 1 : products.length) + (showFooter ? 1 : 0);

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
            child: ListView.builder(
              key: const PageStorageKey('render_home_tab_scroll'),
              physics: const AlwaysScrollableScrollPhysics(),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              itemCount: itemCount,
              itemBuilder: (context, index) {
                if (index == 0) return _buildHeader(context, market);
                if (showFooter && index == itemCount - 1) {
                  return _buildMoreFooter(context, products.length);
                }
                if (_loading && _products == null) {
                  return const Padding(
                    padding: EdgeInsets.only(bottom: 24),
                    child: RenderProductListSkeleton(),
                  );
                }
                if (_loadError != null && _products == null) {
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    child: RenderStatusStateView(
                      icon: Icons.cloud_off_outlined,
                      iconBackground: RenderDesignTokens.errorSurface,
                      iconColor: RenderDesignTokens.errorForeground,
                      title: 'Không tải được sản phẩm',
                      message: _loadError!,
                      action: FilledButton.icon(
                        key: const ValueKey('home_products_retry'),
                        onPressed: _retry,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Thử lại'),
                      ),
                    ),
                  );
                }
                if (products.isEmpty) {
                  final hasQuery = _submittedQuery.isNotEmpty;
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    child: RenderStatusStateView(
                      key: ValueKey(
                        hasQuery
                            ? 'home_search_empty_state'
                            : 'home_catalog_empty_state',
                      ),
                      icon: hasQuery
                          ? Icons.search_off_rounded
                          : Icons.inventory_2_outlined,
                      iconBackground: RenderDesignTokens.softGreenSurface,
                      iconColor: RenderDesignTokens.deepGreen,
                      title: hasQuery
                          ? 'Không tìm thấy sản phẩm'
                          : 'Chưa có sản phẩm',
                      message: hasQuery
                          ? 'Không có sản phẩm nào khớp với "$_submittedQuery" trong ${market.name}.'
                          : 'Chợ ${market.name} hiện chưa có sản phẩm đang bán.',
                      action: hasQuery
                          ? OutlinedButton.icon(
                              onPressed: _clearSearch,
                              icon: const Icon(Icons.clear),
                              label: const Text('Xóa tìm kiếm'),
                            )
                          : OutlinedButton.icon(
                              onPressed: _refreshing
                                  ? null
                                  : () => unawaited(_refresh()),
                              icon: const Icon(Icons.refresh),
                              label: const Text('Tải lại'),
                            ),
                    ),
                  );
                }
                final product = products[index - 1];
                return RenderProductCard(
                  market: market,
                  product: product,
                  transport: widget.transport,
                  onTap: () => _openProductDetail(market, product),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
