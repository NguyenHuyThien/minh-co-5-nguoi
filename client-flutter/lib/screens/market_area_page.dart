import '../utils/catalog_future.dart';
import '../services/catalog_services.dart';
import '../widgets/catalog_access_boundary.dart';
import '../widgets/catalog_refresh_list.dart';
import 'package:flutter/material.dart';

import '../models/market.dart';
import '../models/market_area.dart';
import '../services/mock_market_directory_service.dart';
import '../services/mock_market_service.dart';
import '../widgets/demo_list_widgets.dart';
import '../widgets/cart_button.dart';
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

  @override
  Widget build(BuildContext context) {
    return CatalogAccessBoundary(
      transport: _service.transport,
      child: Scaffold(
        appBar: AppBar(
          title: Text(_service.isHttp ? 'Khu vực' : 'Khu vực · Demo'),
          actions: [
            if (!_service.isHttp) const CartButton(),
            IconButton(
              key: const ValueKey('open_market_product_search'),
              tooltip: 'Tìm sản phẩm trong chợ',
              onPressed: _service.isHttp && widget.catalog == null
                  ? null
                  : () => Navigator.push<void>(
                      context,
                      MaterialPageRoute<void>(
                        builder: (context) => ProductListPage(
                          market: widget.market,
                          catalog: widget.catalog,
                        ),
                      ),
                    ),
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
                              ? 'Danh mục chỉ đọc. Giỏ hàng và đơn demo được giữ riêng.'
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
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        }
                        if (snapshot.hasError) {
                          return DemoListMessage(
                            text: _service.isHttp
                                ? 'Không tải được khu vực. Vui lòng thử lại.'
                                : 'Không tải được khu vực mẫu. Vui lòng thử lại.',
                            onRetry: _retry,
                          );
                        }
                        final areas = snapshot.data ?? const <MarketArea>[];
                        if (areas.isEmpty) {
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
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                          itemCount: areas.length,
                          itemBuilder: (context, index) {
                            final area = areas[index];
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
