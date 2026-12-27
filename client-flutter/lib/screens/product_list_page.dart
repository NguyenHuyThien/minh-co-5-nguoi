import '../models/product_page.dart';
import '../utils/catalog_future.dart';
import '../utils/keyboard_layout.dart';
import 'package:flutter/material.dart';
import '../models/market.dart';
import '../models/product.dart';
import '../models/stall.dart';
import '../models/catalog_failure.dart';
import '../services/catalog_services.dart';
import '../services/mock_market_service.dart';
import '../services/mock_product_service.dart';
import '../state/cart_scope.dart';
import '../theme/app_theme.dart';
import '../utils/currency_formatter.dart';
import '../widgets/demo_list_widgets.dart';
import '../widgets/cart_button.dart';
import '../widgets/catalog_access_boundary.dart';
import '../widgets/catalog_refresh_list.dart';
import '../widgets/render_product_card.dart';
import '../widgets/render_skeletons.dart';
import '../widgets/render_ui_surfaces.dart';
import 'product_detail_page.dart';
import 'catalog_product_detail_page.dart';

class ProductListPage extends StatefulWidget {
  const ProductListPage({
    super.key,
    required this.market,
    this.stall,
    this.service,
    this.catalog,
  });
  final Market market;
  final Stall? stall;
  final ProductService? service;
  final CatalogServices? catalog;
  @override
  State<ProductListPage> createState() => _ProductListPageState();
}

class _ProductListPageState extends State<ProductListPage> {
  final _searchController = TextEditingController();
  late ProductService _service;
  late Future<List<Product>> _products;
  MockMarketScenario _scenario = MockMarketScenario.data;
  int _generation = 0;
  int _page = 0;
  bool _hasNext = false, _loadingMore = false, _refreshing = false;
  String? _moreError;
  ProductPagination? _pagination;
  List<Product> _visible = [];

  String _query = '';
  String _submittedQuery = '';
  @override
  void initState() {
    super.initState();
    _setService();
    _products = observeCatalogLoad(_loadProducts());
  }

  void _setService() {
    _service =
        widget.service ?? widget.catalog?.products ?? MockProductService();
  }

  @override
  void didUpdateWidget(covariant ProductListPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.market.id != widget.market.id ||
        oldWidget.stall?.id != widget.stall?.id ||
        oldWidget.service != widget.service ||
        oldWidget.catalog != widget.catalog) {
      _setService();
      _query = '';
      _submittedQuery = '';
      _searchController.clear();
      _products = observeCatalogLoad(_loadProducts());
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<List<Product>> _loadProducts() async {
    final generation = ++_generation;
    _page = 0;
    _hasNext = false;
    _loadingMore = false;
    _refreshing = false;
    _moreError = null;
    _pagination = null;
    final marketId = widget.market.id;
    final stallId = widget.stall?.id;
    if (widget.stall != null && widget.stall!.marketId != marketId) {
      return const [];
    }
    final List<Product> products;
    if (_service.isHttp) {
      final result = await _service.getPage(
        marketId: marketId,
        stallId: stallId,
        query: _submittedQuery,
      );
      products = result.items;
      if (mounted && generation == _generation) {
        _page = result.pagination.page;
        _hasNext = result.pagination.hasNext;
        _pagination = result.pagination;
      }
    } else {
      products = await _service.getProducts(
        marketId: marketId,
        stallId: stallId,
      );
    }
    final visible = products
        .where(
          (p) =>
              p.marketId == marketId &&
              (stallId == null || p.stallId == stallId),
        )
        .toList();
    if (mounted && generation == _generation) _visible = visible;
    return visible;
  }

  Future<List<Product>> _refreshProducts() async {
    final generation = ++_generation;
    final service = _service;
    final marketId = widget.market.id;
    final stallId = widget.stall?.id;
    final query = _submittedQuery;
    final limit = _pagination?.limit ?? 20;
    setState(() {
      _refreshing = true;
      _loadingMore =
          false; // Response tải thêm trước đó bị vô hiệu theo generation.
    });
    try {
      final result = await service.getPage(
        marketId: marketId,
        stallId: stallId,
        query: query,
        limit: limit,
      );
      if (!mounted || generation != _generation) throw CatalogFailure.stale;
      service.transport?.ensureAccess();
      setState(() {
        _visible = result.items;
        _pagination = result.pagination;
        _page = result.pagination.page;
        _hasNext = result.pagination.hasNext;
        _moreError = null;
      });
      return result.items;
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _refreshing = false);
      }
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _refreshing || !_hasNext || !_service.isHttp) return;
    final generation = _generation;
    final pagination = _pagination!;
    setState(() {
      _loadingMore = true;
      _moreError = null;
    });
    try {
      final result = await _service.getPage(
        marketId: widget.market.id,
        stallId: widget.stall?.id,
        query: _submittedQuery,
        page: _page + 1,
        limit: pagination.limit,
      );
      if (!mounted || generation != _generation) return;
      if (result.pagination.total != pagination.total ||
          result.pagination.limit != pagination.limit ||
          result.items.any((p) => _visible.any((old) => old.id == p.id))) {
        throw CatalogFailure.invalid;
      }
      setState(() {
        _visible = [..._visible, ...result.items];
        _page = result.pagination.page;
        _hasNext = result.pagination.hasNext;
        _pagination = result.pagination;
        _products = Future.value(_visible);
      });
    } catch (_) {
      if (mounted && generation == _generation) {
        setState(
          () => _moreError =
              'Không tải được trang tiếp theo. Thử lại hoặc tìm kiếm lại để làm mới danh sách.',
        );
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loadingMore = false);
      }
    }
  }

  Widget _moreFooter(bool hasApiCart) => Padding(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: hasApiCart
          ? CrossAxisAlignment.stretch
          : CrossAxisAlignment.center,
      children: [
        if (_moreError != null) ...[
          if (hasApiCart)
            RenderInfoBanner(
              icon: Icons.error_outline,
              message: _moreError!,
              backgroundColor: RenderDesignTokens.errorSurface,
              borderColor: RenderDesignTokens.errorBorder,
              iconColor: RenderDesignTokens.errorForeground,
              textColor: RenderDesignTokens.errorForeground,
            )
          else
            Text(_moreError!),
          if (hasApiCart) const SizedBox(height: 10),
        ],
        if (_loadingMore)
          const Center(child: CircularProgressIndicator())
        else if (hasApiCart)
          OutlinedButton.icon(
            key: const ValueKey('load_more_products'),
            onPressed: _refreshing ? null : _loadMore,
            icon: const Icon(Icons.expand_more_rounded),
            label: Text(_moreError == null ? 'Tải thêm' : 'Thử tải thêm'),
          )
        else
          TextButton(
            key: const ValueKey('load_more_products'),
            onPressed: _refreshing ? null : _loadMore,
            child: Text(_moreError == null ? 'Tải thêm' : 'Thử tải thêm'),
          ),
      ],
    ),
  );

  void _retry() => setState(() {
    _products = observeCatalogLoad(_loadProducts());
  });
  void _submitSearch() {
    FocusScope.of(context).unfocus();
    if (_service.isHttp) {
      setState(() {
        _submittedQuery = _searchController.text.trim();
        _products = observeCatalogLoad(_loadProducts());
      });
    }
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() {
      _query = '';
      _submittedQuery = '';
      if (_service.isHttp) _products = observeCatalogLoad(_loadProducts());
    });
  }

  void _changeScenario(MockMarketScenario? scenario) {
    if (scenario == null) return;
    setState(() {
      _scenario = scenario;
      _service = MockProductService(scenario: scenario);
      _products = observeCatalogLoad(_loadProducts());
    });
  }

  Widget _header(bool hasApiCart) {
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final theme = Theme.of(context);

    final headerBody = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!keyboardOpen) ...[
          if (hasApiCart) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const Icon(
                  Icons.location_on_outlined,
                  size: 16,
                  color: RenderDesignTokens.deepGreen,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    widget.market.name,
                    style: widget.stall == null
                        ? theme.textTheme.titleLarge?.copyWith(
                            color: RenderDesignTokens.inkPrimary,
                            fontWeight: FontWeight.w700,
                          )
                        : theme.textTheme.labelLarge?.copyWith(
                            color: RenderDesignTokens.deepGreen,
                          ),
                  ),
                ),
              ],
            ),
            if (widget.stall != null) ...[
              const SizedBox(height: 6),
              Text(
                widget.stall!.name,
                style: theme.textTheme.titleLarge?.copyWith(
                  color: RenderDesignTokens.inkPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
            const SizedBox(height: 6),
            Text(
              'Bấm + hoặc − để chỉnh nhanh số lượng, mở chi tiết để thêm ghi chú.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: RenderDesignTokens.inkSecondary,
              ),
            ),
            const SizedBox(height: 12),
          ] else ...[
            Text(widget.market.name, style: theme.textTheme.titleLarge),
            if (widget.stall != null) ...[
              const SizedBox(height: 8),
              Text(widget.stall!.name),
            ],
            const SizedBox(height: 8),
            Text(
              _service.isHttp
                  ? 'Danh mục chỉ đọc. Giỏ hàng và đơn demo được giữ riêng.'
                  : 'Dữ liệu mẫu · Giá minh họa, không phải giá thực tế từ chợ.',
            ),
            const SizedBox(height: 16),
          ],
        ],
        if (keyboardOpen)
          Padding(
            padding: EdgeInsets.only(bottom: hasApiCart ? 6 : 0),
            child: Text(
              _service.isHttp
                  ? (hasApiCart ? 'Tìm sản phẩm' : 'Danh mục chỉ đọc')
                  : 'Demo · Dữ liệu mẫu',
              style: hasApiCart
                  ? theme.textTheme.labelMedium?.copyWith(
                      color: RenderDesignTokens.deepGreen,
                    )
                  : null,
            ),
          ),
        TextField(
          key: const ValueKey('product_search'),
          controller: _searchController,
          textInputAction: TextInputAction.search,
          onChanged: (value) => setState(() => _query = value),
          onSubmitted: (_) => _submitSearch(),
          decoration: InputDecoration(
            labelText: widget.stall == null
                ? 'Tìm tên sản phẩm trong chợ này'
                : 'Tìm tên sản phẩm trong gian hàng này',
            prefixIcon: Icon(
              Icons.search,
              color: hasApiCart ? RenderDesignTokens.deepGreen : null,
            ),
            filled: hasApiCart,
            fillColor: hasApiCart ? RenderDesignTokens.cardSurface : null,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(
                hasApiCart ? RenderDesignTokens.radiusBanner : 4,
              ),
            ),
            enabledBorder: hasApiCart
                ? OutlineInputBorder(
                    borderRadius: BorderRadius.circular(
                      RenderDesignTokens.radiusBanner,
                    ),
                    borderSide: const BorderSide(
                      color: RenderDesignTokens.cardBorder,
                    ),
                  )
                : null,
            suffixIcon: _query.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Xóa tìm kiếm',
                    onPressed: _clearSearch,
                    icon: const Icon(Icons.clear),
                  ),
          ),
        ),
        if (_service.isHttp) ...[
          if (hasApiCart) const SizedBox(height: 8),
          FilledButton.icon(
            key: const ValueKey('submit_product_search'),
            style: hasApiCart
                ? FilledButton.styleFrom(
                    backgroundColor: RenderDesignTokens.deepGreen,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(
                        RenderDesignTokens.radiusControl,
                      ),
                    ),
                  )
                : null,
            onPressed: _submitSearch,
            icon: const Icon(Icons.search),
            label: const Text('Tìm kiếm'),
          ),
          if (_submittedQuery.isNotEmpty) ...[
            const SizedBox(height: 8),
            if (hasApiCart)
              DecoratedBox(
                decoration: BoxDecoration(
                  color: RenderDesignTokens.softGreenSurface,
                  borderRadius: BorderRadius.circular(
                    RenderDesignTokens.radiusControl,
                  ),
                  border: Border.all(color: RenderDesignTokens.softGreenBorder),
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
              )
            else
              Text('Kết quả cho: $_submittedQuery'),
          ],
        ],
        if (widget.stall != null && !keyboardOpen) ...[
          const SizedBox(height: 8),
          if (hasApiCart)
            OutlinedButton.icon(
              key: const ValueKey('search_whole_market'),
              onPressed: () {
                FocusScope.of(context).unfocus();
                Navigator.push<void>(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => ProductListPage(
                      market: widget.market,
                      catalog: widget.catalog,
                      service: _service.isHttp ? _service : null,
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.manage_search),
              label: const Text('Tìm sản phẩm trong toàn chợ'),
            )
          else
            TextButton.icon(
              key: const ValueKey('search_whole_market'),
              onPressed: () {
                FocusScope.of(context).unfocus();
                Navigator.push<void>(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => ProductListPage(
                      market: widget.market,
                      catalog: widget.catalog,
                      service: _service.isHttp ? _service : null,
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.manage_search),
              label: const Text('Tìm sản phẩm trong toàn chợ'),
            ),
        ],
        if (widget.service == null &&
            widget.catalog == null &&
            !keyboardOpen) ...[
          const SizedBox(height: 16),
          DemoScenarioSelector(scenario: _scenario, onChanged: _changeScenario),
        ],
      ],
    );

    if (hasApiCart) {
      return Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          keyboardOpen ? 8 : 12,
          16,
          keyboardOpen ? 8 : 10,
        ),
        child: RenderSurfaceCard(
          borderColor: RenderDesignTokens.softGreenBorder,
          padding: EdgeInsets.all(keyboardOpen ? 10 : 14),
          child: headerBody,
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.all(keyboardOpen ? 8 : 16),
      child: headerBody,
    );
  }

  void _openProductDetail(Product product) {
    FocusScope.of(context).unfocus();
    Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => _service.isHttp
            ? CatalogProductDetailPage(
                market: widget.market,
                productId: product.id,
                stallId: widget.stall?.id,
                service: _service,
              )
            : ProductDetailPage(market: widget.market, product: product),
      ),
    );
  }

  Widget _buildRenderProductCard(BuildContext context, Product product) =>
      RenderProductCard(
        market: widget.market,
        product: product,
        transport: _service.transport,
        onTap: () => _openProductDetail(product),
      );

  @override
  Widget build(BuildContext context) {
    final hasApiCart =
        _service.isHttp &&
        CartScope.maybeOfTransport(context, _service.transport) != null;
    final useRenderSurface = hasApiCart && !AppTheme.isRenderTheme(context);
    return CatalogAccessBoundary(
      transport: _service.transport,
      child: Scaffold(
        backgroundColor: useRenderSurface
            ? RenderDesignTokens.creamBackground
            : null,
        appBar: hasTightKeyboardSpace(context)
            ? null
            : AppBar(
                backgroundColor: useRenderSurface
                    ? RenderDesignTokens.creamBackground
                    : null,
                surfaceTintColor: useRenderSurface ? Colors.transparent : null,
                foregroundColor: useRenderSurface
                    ? RenderDesignTokens.inkPrimary
                    : null,
                actions: !_service.isHttp
                    ? const [CartButton()]
                    : (hasApiCart
                          ? [CartButton(transport: _service.transport)]
                          : []),
                title: Text(
                  _service.isHttp
                      ? (widget.stall == null ? 'Tìm sản phẩm' : 'Sản phẩm')
                      : (widget.stall == null
                            ? 'Tìm sản phẩm · Demo'
                            : 'Sản phẩm · Demo'),
                ),
              ),
        body: widget.stall != null && widget.stall!.marketId != widget.market.id
            ? const DemoListMessage(
                text: 'Gian hàng không thuộc chợ đã chọn. Vui lòng quay lại.',
              )
            : SafeArea(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: CatalogRefreshList<Product>(
                      enabled: _service.isHttp,
                      transport: _service.transport,
                      listIncludesStatus: true,
                      future: _products,
                      onRefresh: _refreshProducts,
                      builder: (context, snapshot) {
                        final loading =
                            snapshot.connectionState != ConnectionState.done;
                        final query =
                            (_service.isHttp ? _submittedQuery : _query)
                                .trim()
                                .toLowerCase();
                        final products = (snapshot.data ?? const <Product>[])
                            .where(
                              (p) =>
                                  _service.isHttp ||
                                  p.name.toLowerCase().contains(query),
                            )
                            .toList();
                        return ListView.builder(
                          key: const ValueKey('product_list'),
                          physics: _service.isHttp
                              ? const AlwaysScrollableScrollPhysics()
                              : null,
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior.onDrag,
                          itemCount: loading || snapshot.hasError
                              ? 2
                              : (products.isEmpty ? 2 : products.length + 1) +
                                    (_service.isHttp && _hasNext ? 1 : 0),
                          itemBuilder: (context, index) {
                            if (index == 0) return _header(hasApiCart);
                            if (!loading &&
                                !snapshot.hasError &&
                                _service.isHttp &&
                                _hasNext &&
                                index ==
                                    (products.isEmpty
                                        ? 2
                                        : products.length + 1)) {
                              return _moreFooter(hasApiCart);
                            }
                            if (loading) {
                              if (hasApiCart) {
                                return const Padding(
                                  padding: EdgeInsets.only(bottom: 24),
                                  child: RenderProductListSkeleton(),
                                );
                              }
                              return const Padding(
                                padding: EdgeInsets.all(32),
                                child: Center(
                                  child: CircularProgressIndicator(),
                                ),
                              );
                            }
                            if (snapshot.hasError) {
                              final errorText = _service.isHttp
                                  ? (snapshot.error is CatalogFailure
                                        ? (snapshot.error as CatalogFailure)
                                              .message
                                        : 'Không tải được sản phẩm.')
                                  : 'Không tải được sản phẩm mẫu. Vui lòng thử lại.';
                              if (hasApiCart) {
                                return Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    16,
                                    8,
                                    16,
                                    24,
                                  ),
                                  child: RenderStatusStateView(
                                    icon: Icons.cloud_off_outlined,
                                    iconBackground:
                                        RenderDesignTokens.errorSurface,
                                    iconColor:
                                        RenderDesignTokens.errorForeground,
                                    title: 'Không tải được sản phẩm',
                                    message: errorText,
                                    action: FilledButton.icon(
                                      onPressed: _retry,
                                      icon: const Icon(Icons.refresh),
                                      label: const Text('Thử lại'),
                                    ),
                                  ),
                                );
                              }
                              return DemoListMessage(
                                text: errorText,
                                onRetry: _retry,
                              );
                            }
                            if (products.isEmpty) {
                              final emptyText = _service.isHttp
                                  ? (query.isEmpty
                                        ? 'Chưa có sản phẩm trong phạm vi đã chọn.'
                                        : 'Không tìm thấy sản phẩm phù hợp.')
                                  : (query.isEmpty
                                        ? 'Chưa có sản phẩm mẫu trong phạm vi đã chọn.'
                                        : 'Không tìm thấy sản phẩm mẫu phù hợp.');
                              if (hasApiCart) {
                                return Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    16,
                                    8,
                                    16,
                                    24,
                                  ),
                                  child: RenderStatusStateView(
                                    key: ValueKey(
                                      query.isEmpty
                                          ? 'product_catalog_empty_state'
                                          : 'product_search_empty_state',
                                    ),
                                    icon: query.isEmpty
                                        ? Icons.inventory_2_outlined
                                        : Icons.search_off_rounded,
                                    iconBackground:
                                        RenderDesignTokens.softGreenSurface,
                                    iconColor: RenderDesignTokens.deepGreen,
                                    title: query.isEmpty
                                        ? 'Chưa có sản phẩm'
                                        : 'Không thấy kết quả',
                                    message: emptyText,
                                    action: query.isNotEmpty
                                        ? OutlinedButton.icon(
                                            onPressed: _clearSearch,
                                            icon: const Icon(Icons.clear),
                                            label: const Text('Xóa tìm kiếm'),
                                          )
                                        : null,
                                  ),
                                );
                              }
                              return DemoListMessage(text: emptyText);
                            }
                            final product = products[index - 1];
                            if (hasApiCart) {
                              return _buildRenderProductCard(context, product);
                            }
                            return Card(
                              margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                              child: ListTile(
                                key: ValueKey('product_${product.id}'),
                                contentPadding: const EdgeInsets.all(16),
                                leading: Icon(
                                  Icons.inventory_2_outlined,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                                title: Text(product.name),
                                subtitle: Text(
                                  '${_service.isHttp ? "Giá" : "Giá mẫu"}: ${formatVnd(product.priceVnd)} / ${product.unit}\nGian hàng: ${product.stallName}\n'
                                  '${_service.isHttp ? (product.inStock ? "Còn hàng" : "Hết hàng") : (product.inStock ? "Còn hàng (mẫu)" : "Hết hàng (mẫu)")}',
                                ),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: () => _openProductDetail(product),
                              ),
                            );
                          },
                        );
                      },
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
