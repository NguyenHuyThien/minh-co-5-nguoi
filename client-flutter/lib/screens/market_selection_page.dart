import '../utils/catalog_future.dart';
import '../services/catalog_services.dart';
import '../widgets/catalog_access_boundary.dart';
import '../widgets/catalog_refresh_list.dart';
import 'package:flutter/material.dart';

import '../models/market.dart';
import '../services/mock_market_service.dart';

class MarketSelectionPage extends StatefulWidget {
  const MarketSelectionPage({super.key, this.service, this.catalog});

  // Cho phép truyền service để kiểm thử mà không phụ thuộc thời gian thực.
  final MarketService? service;
  final CatalogServices? catalog;

  @override
  State<MarketSelectionPage> createState() => _MarketSelectionPageState();
}

class _MarketSelectionPageState extends State<MarketSelectionPage> {
  late MarketService _service;
  late Future<List<Market>> _markets;
  MockMarketScenario _scenario = MockMarketScenario.data;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? widget.catalog?.markets ?? MockMarketService();
    _markets = observeCatalogLoad(_service.getMarkets());
  }

  @override
  void didUpdateWidget(covariant MarketSelectionPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.service != widget.service ||
        oldWidget.catalog != widget.catalog) {
      _service =
          widget.service ?? widget.catalog?.markets ?? MockMarketService();
      _markets = observeCatalogLoad(_service.getMarkets());
    }
  }

  void _retry() {
    setState(() {
      _markets = observeCatalogLoad(_service.getMarkets());
    });
  }

  void _changeScenario(MockMarketScenario? scenario) {
    if (scenario == null) return;
    setState(() {
      _scenario = scenario;
      _service = MockMarketService(scenario: scenario);
      _markets = observeCatalogLoad(_service.getMarkets());
    });
  }

  Widget _message(String text, {bool retry = false}) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(text, textAlign: TextAlign.center),
            if (retry) ...[
              const SizedBox(height: 16),
              FilledButton.icon(
                key: const ValueKey('market_retry'),
                onPressed: _retry,
                icon: const Icon(Icons.refresh),
                label: const Text('Thử lại'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return CatalogAccessBoundary(
      transport: _service.transport,
      child: Scaffold(
        appBar: AppBar(
          title: Text(_service.isHttp ? 'Chọn chợ' : 'Chọn chợ · Demo'),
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
                          _service.isHttp
                              ? 'Danh mục chỉ đọc. Giỏ hàng và đơn demo được giữ riêng.'
                              : 'Dữ liệu mẫu để trải nghiệm giao diện. Tên và địa chỉ '
                                    'chợ là minh họa, chưa lấy từ Backend hoặc vị trí của bạn.',
                        ),
                        if (widget.service == null &&
                            widget.catalog == null) ...[
                          const SizedBox(height: 16),
                          DropdownButtonFormField<MockMarketScenario>(
                            key: const ValueKey('market_scenario'),
                            initialValue: _scenario,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Kịch bản dữ liệu mẫu',
                              border: OutlineInputBorder(),
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: MockMarketScenario.data,
                                child: Text('Có dữ liệu'),
                              ),
                              DropdownMenuItem(
                                value: MockMarketScenario.empty,
                                child: Text('Danh sách rỗng'),
                              ),
                              DropdownMenuItem(
                                value: MockMarketScenario.errorThenSuccess,
                                child: Text('Lỗi lần đầu, thử lại thành công'),
                              ),
                            ],
                            onChanged: _changeScenario,
                          ),
                        ],
                      ],
                    ),
                  ),
                  Expanded(
                    child: CatalogRefreshList<Market>(
                      enabled: _service.isHttp,
                      transport: _service.transport,
                      future: _markets,
                      onRefresh: _service.getMarkets,
                      builder: (context, snapshot) {
                        if (snapshot.connectionState != ConnectionState.done) {
                          return Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const CircularProgressIndicator(),
                                const SizedBox(height: 16),
                                Text(
                                  _service.isHttp
                                      ? 'Đang tải danh sách chợ...'
                                      : 'Đang tải danh sách chợ mẫu...',
                                ),
                              ],
                            ),
                          );
                        }
                        if (snapshot.hasError) {
                          return _message(
                            _service.isHttp
                                ? 'Không tải được danh sách chợ. Vui lòng thử lại.'
                                : 'Không tải được danh sách chợ mẫu. Vui lòng thử lại.',
                            retry: true,
                          );
                        }
                        final markets = snapshot.data ?? const <Market>[];
                        if (markets.isEmpty) {
                          return _message(
                            _service.isHttp
                                ? 'Chưa có chợ đang hoạt động.'
                                : 'Chưa có chợ trong dữ liệu mẫu.',
                          );
                        }
                        return ListView.builder(
                          key: const ValueKey('market_list'),
                          physics: _service.isHttp
                              ? const AlwaysScrollableScrollPhysics()
                              : null,
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                          itemCount: markets.length,
                          itemBuilder: (context, index) {
                            final market = markets[index];
                            return Card(
                              child: ListTile(
                                key: ValueKey('market_${market.id}'),
                                contentPadding: const EdgeInsets.all(16),
                                leading: Icon(
                                  Icons.storefront_outlined,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                                title: Text(market.name),
                                subtitle: Text(market.address),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: () =>
                                    Navigator.pop<Market>(context, market),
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
