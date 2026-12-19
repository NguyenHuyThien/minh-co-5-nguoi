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
import '../widgets/demo_list_widgets.dart';
import '../widgets/cart_button.dart';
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

  @override
  Widget build(BuildContext context) {
    if (widget.area.marketId != widget.market.id) {
      return CatalogAccessBoundary(
        transport: _service.transport,
        child: Scaffold(
          appBar: AppBar(
            title: Text(_service.isHttp ? 'Gian hàng' : 'Gian hàng · Demo'),
            actions: _service.isHttp ? [] : const [CartButton()],
          ),
          body: const DemoListMessage(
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
          actions: _service.isHttp ? [] : const [CartButton()],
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
                          widget.area.name,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 8),
                        Text(widget.market.name),
                        const SizedBox(height: 8),
                        Text(
                          _service.isHttp
                              ? 'Danh mục chỉ đọc. Giỏ hàng và đơn demo được giữ riêng.'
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
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        }
                        if (snapshot.hasError) {
                          return DemoListMessage(
                            text: _service.isHttp
                                ? 'Không tải được gian hàng. Vui lòng thử lại.'
                                : 'Không tải được gian hàng mẫu. Vui lòng thử lại.',
                            onRetry: _retry,
                          );
                        }
                        final stalls = snapshot.data ?? const <Stall>[];
                        if (stalls.isEmpty) {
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
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                          itemCount: stalls.length,
                          itemBuilder: (context, index) {
                            final stall = stalls[index];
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
