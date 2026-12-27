import '../utils/catalog_future.dart';
import '../services/catalog_services.dart';
import '../widgets/catalog_access_boundary.dart';
import '../widgets/catalog_refresh_list.dart';
import 'package:flutter/material.dart';

import '../models/market.dart';
import '../models/market_area.dart';
import '../models/stall.dart';
import '../services/mock_market_directory_service.dart';
import '../services/mock_market_service.dart';
import '../state/cart_scope.dart';
import '../theme/app_theme.dart';
import '../widgets/demo_list_widgets.dart';
import '../widgets/cart_button.dart';
import '../widgets/render_skeletons.dart';
import '../widgets/render_ui_surfaces.dart';
import 'product_list_page.dart';

class StallListPage extends StatefulWidget {
  const StallListPage({
    super.key,
    required this.market,
    required this.area,
    this.service,
    this.catalog,
  });

  final Market market;
  final MarketArea area;
  final MarketDirectoryService? service;
  final CatalogServices? catalog;

  @override
  State<StallListPage> createState() => _StallListPageState();
}

class _StallListPageState extends State<StallListPage> {
  late MarketDirectoryService _service;
  late Future<List<Stall>> _stalls;
  MockMarketScenario _scenario = MockMarketScenario.data;

  @override
  void initState() {
    super.initState();
    _service =
        widget.service ??
        widget.catalog?.directory ??
        MockMarketDirectoryService();
    _stalls = observeCatalogLoad(_loadStalls());
  }

  Future<List<Stall>> _loadStalls() async {
    if (widget.area.marketId != widget.market.id) return const [];
    final stalls = await _service.getStalls(widget.market.id, widget.area.id);
    return stalls
        .where(
          (stall) =>
              stall.marketId == widget.market.id &&
              stall.areaId == widget.area.id,
        )
        .toList();
  }

  @override
  void didUpdateWidget(covariant StallListPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.market.id != widget.market.id ||
        oldWidget.area.id != widget.area.id ||
        oldWidget.service != widget.service ||
        oldWidget.catalog != widget.catalog) {
      _service =
          widget.service ??
          widget.catalog?.directory ??
          MockMarketDirectoryService();
      _stalls = observeCatalogLoad(_loadStalls());
    }
  }

  void _retry() {
    setState(() {
      _stalls = observeCatalogLoad(_loadStalls());
    });
  }

  void _changeScenario(MockMarketScenario? scenario) {
    if (scenario == null) return;
    setState(() {
      _scenario = scenario;
      _service = MockMarketDirectoryService(scenario: scenario);
      _stalls = observeCatalogLoad(_loadStalls());
    });
  }

  Widget _buildRenderStallCard(BuildContext context, Stall stall) {
    final theme = Theme.of(context);
    final code = stall.code?.trim();
    final hasCode = code != null && code.isNotEmpty;
    final canOpen = !(_service.isHttp && widget.catalog == null);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: RenderSurfaceCard(
        inkWellKey: ValueKey('stall_${stall.id}'),
        onTap: !canOpen
            ? null
            : () => Navigator.push<void>(
                context,
                MaterialPageRoute<void>(
                  builder: (context) => ProductListPage(
                    market: widget.market,
                    stall: stall,
                    catalog: widget.catalog,
                  ),
                ),
              ),
        padding: const EdgeInsets.all(14),
        child: Row(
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
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 46, minHeight: 46),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Center(
                    child: hasCode
                        ? Text(
                            code,
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: RenderDesignTokens.deepGreenDark,
                              fontWeight: FontWeight.w700,
                              fontFeatures: RenderDesignTokens.tabularFigures,
                            ),
                          )
                        : const Icon(
                            Icons.storefront_outlined,
                            size: 21,
                            color: RenderDesignTokens.deepGreen,
                          ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: RenderDesignTokens.spaceMd),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    stall.name,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: RenderDesignTokens.inkPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Khu vực: ${widget.area.name}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: RenderDesignTokens.inkSecondary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (hasCode)
                        RenderStatusPill(
                          label: 'Mã sạp: $code',
                          icon: Icons.tag_rounded,
                          backgroundColor: RenderDesignTokens.softCreamTint,
                          borderColor: RenderDesignTokens.cardBorder,
                          foregroundColor: RenderDesignTokens.inkPrimary,
                          compact: true,
                        ),
                      const RenderStatusPill(
                        label: 'Đang hoạt động',
                        icon: Icons.verified_outlined,
                        backgroundColor: RenderDesignTokens.softGreenSurface,
                        borderColor: RenderDesignTokens.softGreenBorder,
                        foregroundColor: RenderDesignTokens.deepGreen,
                        compact: true,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: RenderDesignTokens.spaceSm),
            const Padding(
              padding: EdgeInsets.only(top: 10),
              child: Icon(
                Icons.chevron_right,
                color: RenderDesignTokens.inkSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRenderAreaHeader(BuildContext context) {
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
                Icons.storefront_outlined,
                size: 16,
                color: RenderDesignTokens.deepGreen,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  widget.market.name,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: RenderDesignTokens.deepGreen,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            widget.area.name,
            style: theme.textTheme.titleLarge?.copyWith(
              color: RenderDesignTokens.inkPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Chọn gian hàng để xem sản phẩm và thêm vào giỏ phiên hiện tại.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: RenderDesignTokens.inkSecondary,
            ),
          ),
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
    if (widget.area.marketId != widget.market.id) {
      return CatalogAccessBoundary(
        transport: _service.transport,
        child: Scaffold(
          appBar: AppBar(
            title: Text(_service.isHttp ? 'Gian hàng' : 'Gian hàng · Demo'),
            actions: _service.isHttp ? [] : const [CartButton()],
          ),
          body: renderUi
              ? const Center(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.all(16),
                    child: RenderStatusStateView(
                      icon: Icons.error_outline,
                      iconBackground: RenderDesignTokens.errorSurface,
                      iconColor: RenderDesignTokens.errorForeground,
                      title: 'Khu vực không khớp chợ',
                      message:
                          'Khu vực không thuộc chợ đã chọn. Vui lòng quay lại.',
                    ),
                  ),
                )
              : const DemoListMessage(
                  text: 'Khu vực không thuộc chợ đã chọn. Vui lòng quay lại.',
                ),
        ),
      );
    }
    return CatalogAccessBoundary(
      transport: _service.transport,
      child: Scaffold(
        appBar: AppBar(
          title: Text(_service.isHttp ? 'Gian hàng' : 'Gian hàng · Demo'),
          actions: !_service.isHttp
              ? const [CartButton()]
              : (hasApiCart ? [CartButton(transport: _service.transport)] : []),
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
                            widget.area.name,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 8),
                          Text(widget.market.name),
                          const SizedBox(height: 8),
                          Text(
                            _service.isHttp
                                ? (hasApiCart
                                      ? 'Chọn gian hàng để xem sản phẩm và thêm vào giỏ phiên hiện tại.'
                                      : 'Danh mục chỉ đọc. Giỏ hàng và đơn demo được giữ riêng.')
                                : 'Thông tin gian hàng và vị trí sạp là dữ liệu mẫu. '
                                      'Có thể xem sản phẩm và giỏ mẫu; chưa đặt đơn thật.',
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
                    child: CatalogRefreshList<Stall>(
                      enabled: _service.isHttp,
                      transport: _service.transport,
                      future: _stalls,
                      onRefresh: _loadStalls,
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
                                  _buildRenderAreaHeader(context),
                                  const SizedBox(
                                    height: RenderDesignTokens.spaceMd,
                                  ),
                                  const RenderDirectoryListSkeleton(
                                    label: 'Đang tải gian hàng',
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
                                  _buildRenderAreaHeader(context),
                                  const SizedBox(
                                    height: RenderDesignTokens.spaceMd,
                                  ),
                                  RenderStatusStateView(
                                    icon: Icons.cloud_off_outlined,
                                    iconBackground:
                                        RenderDesignTokens.errorSurface,
                                    iconColor:
                                        RenderDesignTokens.errorForeground,
                                    title: 'Không tải được gian hàng',
                                    message:
                                        'Không tải được gian hàng. Vui lòng thử lại.',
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
                                ? 'Không tải được gian hàng. Vui lòng thử lại.'
                                : 'Không tải được gian hàng mẫu. Vui lòng thử lại.',
                            onRetry: _retry,
                          );
                        }
                        final stalls = snapshot.data ?? const <Stall>[];
                        if (stalls.isEmpty) {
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
                                  _buildRenderAreaHeader(context),
                                  const SizedBox(
                                    height: RenderDesignTokens.spaceMd,
                                  ),
                                  const RenderStatusStateView(
                                    icon: Icons.storefront_outlined,
                                    iconBackground:
                                        RenderDesignTokens.softGreenSurface,
                                    iconColor: RenderDesignTokens.deepGreen,
                                    title: 'Chưa có gian hàng',
                                    message:
                                        'Chưa có gian hàng trong khu vực này.',
                                  ),
                                ],
                              ),
                            );
                          }
                          return DemoListMessage(
                            text: _service.isHttp
                                ? 'Chưa có gian hàng trong khu vực này.'
                                : 'Chưa có gian hàng mẫu trong khu vực này.',
                          );
                        }
                        return ListView.builder(
                          key: const ValueKey('stall_list'),
                          physics: _service.isHttp
                              ? const AlwaysScrollableScrollPhysics()
                              : null,
                          padding: EdgeInsets.fromLTRB(
                            16,
                            renderUi ? 12 : 0,
                            16,
                            16,
                          ),
                          itemCount: stalls.length + (renderUi ? 1 : 0),
                          itemBuilder: (context, index) {
                            if (renderUi && index == 0) {
                              return Padding(
                                padding: const EdgeInsets.only(
                                  bottom: RenderDesignTokens.spaceMd,
                                ),
                                child: _buildRenderAreaHeader(context),
                              );
                            }
                            final stall = stalls[renderUi ? index - 1 : index];
                            if (renderUi) {
                              return _buildRenderStallCard(context, stall);
                            }
                            return Card(
                              child: ListTile(
                                key: ValueKey('stall_${stall.id}'),
                                contentPadding: const EdgeInsets.all(16),
                                leading: const Icon(Icons.storefront_outlined),
                                title: Text(stall.name),
                                subtitle: Text(
                                  'Khu vực: ${widget.area.name}\n${_service.isHttp ? (stall.code?.isNotEmpty == true ? "Mã sạp: ${stall.code}" : "") : stall.location}',
                                ),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: _service.isHttp && widget.catalog == null
                                    ? null
                                    : () => Navigator.push<void>(
                                        context,
                                        MaterialPageRoute<void>(
                                          builder: (context) => ProductListPage(
                                            market: widget.market,
                                            stall: stall,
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
