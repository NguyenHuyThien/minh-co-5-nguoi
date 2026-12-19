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
import '../utils/currency_formatter.dart';
import '../widgets/demo_list_widgets.dart';
import '../widgets/cart_button.dart';
import '../widgets/catalog_access_boundary.dart';
import '../widgets/catalog_refresh_list.dart';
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

  Widget _moreFooter() => Padding(
    padding: const EdgeInsets.all(16),
    child: Column(
      children: [
        if (_moreError != null) Text(_moreError!),
        if (_loadingMore)
          const CircularProgressIndicator()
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

  Widget _header() => Padding(
    padding: EdgeInsets.all(
      MediaQuery.viewInsetsOf(context).bottom > 0 ? 8 : 16,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (MediaQuery.viewInsetsOf(context).bottom == 0) ...[
          Text(
            widget.market.name,
            style: Theme.of(context).textTheme.titleLarge,
          ),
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
        if (MediaQuery.viewInsetsOf(context).bottom > 0)
          Text(_service.isHttp ? 'Danh mục chỉ đọc' : 'Demo · Dữ liệu mẫu'),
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
            prefixIcon: const Icon(Icons.search),
            border: const OutlineInputBorder(),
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
          FilledButton.icon(
            key: const ValueKey('submit_product_search'),
            onPressed: _submitSearch,
            icon: const Icon(Icons.search),
            label: const Text('Tìm kiếm'),
          ),
          if (_submittedQuery.isNotEmpty) Text('Kết quả cho: $_submittedQuery'),
        ],
        if (widget.stall != null &&
            MediaQuery.viewInsetsOf(context).bottom == 0) ...[
          const SizedBox(height: 8),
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
            MediaQuery.viewInsetsOf(context).bottom == 0) ...[
          const SizedBox(height: 16),
          DemoScenarioSelector(scenario: _scenario, onChanged: _changeScenario),
        ],
      ],
    ),
  );
  @override
  Widget build(BuildContext context) => CatalogAccessBoundary(
    transport: _service.transport,
    child: Scaffold(
      appBar: hasTightKeyboardSpace(context)
          ? null
          : AppBar(
              actions: _service.isHttp ? [] : const [CartButton()],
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
                      final query = (_service.isHttp ? _submittedQuery : _query)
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
                          if (index == 0) return _header();
                          if (!loading &&
                              !snapshot.hasError &&
                              _service.isHttp &&
                              _hasNext &&
                              index ==
                                  (products.isEmpty
                                      ? 2
                                      : products.length + 1)) {
                            return _moreFooter();
                          }
                          if (loading) {
                            return const Padding(
                              padding: EdgeInsets.all(32),
                              child: Center(child: CircularProgressIndicator()),
                            );
                          }
                          if (snapshot.hasError) {
                            return DemoListMessage(
                              text: _service.isHttp
                                  ? (snapshot.error is CatalogFailure
                                        ? (snapshot.error as CatalogFailure)
                                              .message
                                        : 'Không tải được sản phẩm.')
                                  : 'Không tải được sản phẩm mẫu. Vui lòng thử lại.',
                              onRetry: _retry,
                            );
                          }
                          if (products.isEmpty) {
                            return DemoListMessage(
                              text: _service.isHttp
                                  ? (query.isEmpty
                                        ? 'Chưa có sản phẩm trong phạm vi đã chọn.'
                                        : 'Không tìm thấy sản phẩm phù hợp.')
                                  : (query.isEmpty
                                        ? 'Chưa có sản phẩm mẫu trong phạm vi đã chọn.'
                                        : 'Không tìm thấy sản phẩm mẫu phù hợp.'),
                            );
                          }
                          final product = products[index - 1];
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
                              onTap: () {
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
                                        : ProductDetailPage(
                                            market: widget.market,
                                            product: product,
                                          ),
                                  ),
                                );
                              },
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
