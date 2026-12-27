import '../utils/catalog_future.dart';
import '../services/catalog_services.dart';
import '../widgets/catalog_access_boundary.dart';
import '../widgets/catalog_refresh_list.dart';
import 'package:flutter/material.dart';

import '../models/market.dart';
import '../models/market_area.dart';
import '../services/mock_market_directory_service.dart';
import '../services/mock_market_service.dart';
import '../state/cart_scope.dart';
import '../theme/app_theme.dart';
import '../widgets/demo_list_widgets.dart';
import '../widgets/cart_button.dart';
import '../widgets/render_skeletons.dart';
import '../widgets/render_ui_surfaces.dart';
import 'stall_list_page.dart';
import 'product_list_page.dart';

class MarketAreaPage extends StatefulWidget {
  const MarketAreaPage({
    super.key,
    required this.market,
    this.service,
    this.catalog,
  });

  final Market market;
  final MarketDirectoryService? service;
  final CatalogServices? catalog;

  @override
  State<MarketAreaPage> createState() => _MarketAreaPageState();
}

class _MarketAreaPageState extends State<MarketAreaPage> {
  late MarketDirectoryService _service;
  late Future<List<MarketArea>> _areas;
  MockMarketScenario _scenario = MockMarketScenario.data;

  @override
  void initState() {
    super.initState();
    _service =
        widget.service ??
        widget.catalog?.directory ??
        MockMarketDirectoryService();
    _areas = observeCatalogLoad(_loadAreas());
  }

  Future<List<MarketArea>> _loadAreas() async {
    final areas = await _service.getAreas(widget.market.id);
    // Kiểm tra thêm ở màn hình để không hiển thị sai chợ.
    return areas.where((area) => area.marketId == widget.market.id).toList();
  }

  @override
  void didUpdateWidget(covariant MarketAreaPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.market.id != widget.market.id ||
        oldWidget.service != widget.service ||
        oldWidget.catalog != widget.catalog) {
      _service =
          widget.service ??
          widget.catalog?.directory ??
          MockMarketDirectoryService();
      _areas = observeCatalogLoad(_loadAreas());
    }
  }

  void _retry() {
    setState(() {
      _areas = observeCatalogLoad(_loadAreas());
    });
  }

  void _changeScenario(MockMarketScenario? scenario) {
    if (scenario == null) return;
    setState(() {
      _scenario = scenario;
      _service = MockMarketDirectoryService(scenario: scenario);
      _areas = observeCatalogLoad(_loadAreas());
    });
  }

  void _openMarketProductSearch() {
    if (_service.isHttp && widget.catalog == null) return;
    Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (context) =>
            ProductListPage(market: widget.market, catalog: widget.catalog),
      ),
    );
  }

  Widget _buildRenderAreaCard(BuildContext context, MarketArea area) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: RenderSurfaceCard(
        inkWellKey: ValueKey('area_${area.id}'),
        onTap: () => Navigator.push<void>(
          context,
          MaterialPageRoute<void>(
            builder: (context) => StallListPage(
              market: widget.market,
              area: area,
              service: _service,
              catalog: widget.catalog,
            ),
          ),
        ),
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: RenderDesignTokens.softGreenSurface,
                borderRadius: BorderRadius.circular(
                  RenderDesignTokens.radiusControl,
                ),
              ),
              child: const SizedBox(
                width: 42,
                height: 42,
                child: Icon(
                  Icons.category_outlined,
                  size: 21,
                  color: RenderDesignTokens.deepGreen,
                ),
              ),
            ),
            const SizedBox(width: RenderDesignTokens.spaceMd),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    area.name,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: RenderDesignTokens.inkPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (area.description.trim().isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      area.description,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: RenderDesignTokens.inkSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: RenderDesignTokens.spaceSm),
            const Icon(
              Icons.chevron_right,
              color: RenderDesignTokens.inkSecondary,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRenderMarketHeader(BuildContext context) {
    final theme = Theme.of(context);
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
                  widget.market.name,
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: RenderDesignTokens.inkPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          if (widget.market.address.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              widget.market.address,
              style: theme.textTheme.bodySmall?.copyWith(
                color: RenderDesignTokens.inkSecondary,
              ),
            ),
          ],
          const SizedBox(height: 6),
          Text(
            'Chọn khu vực và gian hàng để xem sản phẩm và thêm vào giỏ phiên hiện tại.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: RenderDesignTokens.inkSecondary,
            ),
          ),
          if (widget.catalog != null) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                alignment: Alignment.centerLeft,
                backgroundColor: RenderDesignTokens.softCreamTint,
                foregroundColor: RenderDesignTokens.deepGreen,
                side: const BorderSide(color: RenderDesignTokens.cardBorder),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
              ),
              onPressed: _openMarketProductSearch,
              icon: const Icon(Icons.search),
              label: const Text('Tìm sản phẩm trong chợ'),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasApiCart =
        _service.isHttp &&
        CartScope.maybeOfTransport(context, _service.transport) != null;
    final renderUi = hasApiCart && AppTheme.isRenderTheme(context);
    return CatalogAccessBoundary(
      transport: _service.transport,
      child: Scaffold(
        appBar: AppBar(
          title: Text(_service.isHttp ? 'Khu vực' : 'Khu vực · Demo'),
          actions: [
            if (!_service.isHttp)
              const CartButton()
            else if (hasApiCart)
              CartButton(transport: _service.transport),
            IconButton(
              key: const ValueKey('open_market_product_search'),
              tooltip: 'Tìm sản phẩm trong chợ',
              onPressed: _service.isHttp && widget.catalog == null
                  ? null
                  : _openMarketProductSearch,
              icon: const Icon(Icons.search),
            ),
          ],
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!renderUi)
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            widget.market.name,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _service.isHttp
                                ? (hasApiCart
                                      ? 'Chọn khu vực và gian hàng để xem sản phẩm và thêm vào giỏ phiên hiện tại.'
                                      : 'Danh mục chỉ đọc. Giỏ hàng và đơn demo được giữ riêng.')
                                : 'Khu vực và gian hàng là dữ liệu mẫu, chưa kết nối Backend.',
                          ),
                          if (widget.service == null &&
                              widget.catalog == null) ...[
                            const SizedBox(height: 16),
                            DemoScenarioSelector(
                              scenario: _scenario,
                              onChanged: _changeScenario,
                            ),
                          ],
                        ],
                      ),
                    ),
                  Expanded(
                    child: CatalogRefreshList<MarketArea>(
                      enabled: _service.isHttp,
                      transport: _service.transport,
                      future: _areas,
                      onRefresh: _loadAreas,
                      builder: (context, snapshot) {
                        if (snapshot.connectionState != ConnectionState.done) {
                          if (renderUi) {
                            return SingleChildScrollView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.fromLTRB(
                                16,
                                12,
                                16,
                                24,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _buildRenderMarketHeader(context),
                                  const SizedBox(
                                    height: RenderDesignTokens.spaceMd,
                                  ),
                                  const RenderDirectoryListSkeleton(
                                    label: 'Đang tải khu vực của chợ',
                                  ),
                                ],
                              ),
                            );
                          }
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        }
                        if (snapshot.hasError) {
                          if (renderUi) {
                            return SingleChildScrollView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.fromLTRB(
                                16,
                                12,
                                16,
                                24,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _buildRenderMarketHeader(context),
                                  const SizedBox(
                                    height: RenderDesignTokens.spaceMd,
                                  ),
                                  RenderStatusStateView(
                                    icon: Icons.cloud_off_outlined,
                                    iconBackground:
                                        RenderDesignTokens.errorSurface,
                                    iconColor:
                                        RenderDesignTokens.errorForeground,
                                    title: 'Không tải được khu vực',
                                    message:
                                        'Không tải được khu vực. Vui lòng thử lại.',
                                    action: FilledButton.icon(
                                      onPressed: _retry,
                                      icon: const Icon(Icons.refresh),
                                      label: const Text('Thử lại'),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }
                          return DemoListMessage(
                            text: _service.isHttp
                                ? 'Không tải được khu vực. Vui lòng thử lại.'
                                : 'Không tải được khu vực mẫu. Vui lòng thử lại.',
                            onRetry: _retry,
                          );
                        }
                        final areas = snapshot.data ?? const <MarketArea>[];
                        if (areas.isEmpty) {
                          if (renderUi) {
                            return SingleChildScrollView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.fromLTRB(
                                16,
                                12,
                                16,
                                24,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _buildRenderMarketHeader(context),
                                  const SizedBox(
                                    height: RenderDesignTokens.spaceMd,
                                  ),
                                  const RenderStatusStateView(
                                    icon: Icons.category_outlined,
                                    iconBackground:
                                        RenderDesignTokens.softGreenSurface,
                                    iconColor: RenderDesignTokens.deepGreen,
                                    title: 'Chưa có khu vực',
                                    message: 'Chưa có khu vực trong chợ này.',
                                  ),
                                ],
                              ),
                            );
                          }
                          return DemoListMessage(
                            text: _service.isHttp
                                ? 'Chưa có khu vực trong chợ này.'
                                : 'Chưa có khu vực mẫu trong chợ này.',
                          );
                        }
                        return ListView.builder(
                          key: const ValueKey('area_list'),
                          physics: _service.isHttp
                              ? const AlwaysScrollableScrollPhysics()
                              : null,
                          padding: EdgeInsets.fromLTRB(
                            16,
                            renderUi ? 12 : 0,
                            16,
                            16,
                          ),
                          itemCount: areas.length + (renderUi ? 1 : 0),
                          itemBuilder: (context, index) {
                            if (renderUi && index == 0) {
                              return Padding(
                                padding: const EdgeInsets.only(
                                  bottom: RenderDesignTokens.spaceMd,
                                ),
                                child: _buildRenderMarketHeader(context),
                              );
                            }
                            final area = areas[renderUi ? index - 1 : index];
                            if (renderUi) {
                              return _buildRenderAreaCard(context, area);
                            }
                            return Card(
                              child: ListTile(
                                key: ValueKey('area_${area.id}'),
                                contentPadding: const EdgeInsets.all(16),
                                leading: const Icon(Icons.category_outlined),
                                title: Text(area.name),
                                subtitle: Text(area.description),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: () => Navigator.push<void>(
                                  context,
                                  MaterialPageRoute<void>(
                                    builder: (context) => StallListPage(
                                      market: widget.market,
                                      area: area,
                                      service: _service,
                                      catalog: widget.catalog,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
