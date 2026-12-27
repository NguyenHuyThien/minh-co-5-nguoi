import 'package:flutter/material.dart';
import '../models/demo_order.dart';
import '../services/mock_order_service.dart';
import '../state/demo_order_controller.dart';
import '../state/demo_order_scope.dart';
import '../utils/currency_formatter.dart';
import 'demo_order_detail_page.dart';

class DemoOrderListPage extends StatefulWidget {
  const DemoOrderListPage({super.key, this.service, this.embedded = false});
  final MockOrderService? service;
  final bool embedded;
  @override
  State<DemoOrderListPage> createState() => _DemoOrderListPageState();
}

class _DemoOrderListPageState extends State<DemoOrderListPage> {
  final _scroll = ScrollController();
  DemoOrderController? _controller;
  List<DemoOrder>? _lastOrders;
  late MockOrderService _service;
  Future<List<DemoOrder>>? _future;
  bool _failLoad = false;
  @override
  void initState() {
    super.initState();
    _service = widget.service ?? MockOrderService();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _controller = DemoOrderScope.maybeOf(context);
    final current = _controller?.orders ?? <DemoOrder>[];
    if (_lastOrders == null ||
        current.length != _lastOrders!.length ||
        List.generate(
          current.length,
          (i) => identical(current[i], _lastOrders![i]),
        ).any((same) => !same)) {
      _lastOrders = current;
      _future = _service.loadOrders(current);
    }
  }

  void _retry() {
    setState(() {
      _future = _service.loadOrders(_controller?.orders ?? []);
    });
  }

  Widget _buildHeader() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Padding(
        padding: EdgeInsets.all(16),
        child: Text(
          'Các đơn của phiên demo, gồm mọi chợ. Không phải lịch sử tài khoản thật; mất khi khởi động lại ứng dụng.',
        ),
      ),
      if (widget.service == null)
        SwitchListTile(
          title: const Text('Mô phỏng lỗi tải danh sách'),
          value: _failLoad,
          onChanged: (value) {
            _failLoad = value;
            _service = MockOrderService(failLoad: value);
            _retry();
          },
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final body = SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: FutureBuilder<List<DemoOrder>>(
            future: _future,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return ListView(
                  children: [
                    _buildHeader(),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  ],
                );
              }
              if (snapshot.hasError) {
                return ListView(
                  children: [
                    _buildHeader(),
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text('Không tải được danh sách đơn mẫu.'),
                          TextButton(
                            onPressed: _retry,
                            child: const Text('Thử lại'),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              }
              final orders = snapshot.data ?? [];
              if (orders.isEmpty) {
                return ListView(
                  children: [
                    _buildHeader(),
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(
                        child: Text('Chưa có đơn mẫu trong phiên này.'),
                      ),
                    ),
                  ],
                );
              }
              return ListView.builder(
                key: const PageStorageKey('demo_order_list'),
                controller: _scroll,
                padding: const EdgeInsets.only(bottom: 16),
                itemCount: orders.length + 1,
                itemBuilder: (context, index) {
                  if (index == 0) return _buildHeader();
                  final order = orders[index - 1];
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Card(
                      child: ListTile(
                        key: ValueKey('order_${order.id}'),
                        title: Text('${order.id} · ${order.marketName}'),
                        subtitle: Text(
                          '${order.status.label}\nTổng mẫu: ${formatVnd(order.totalVnd)}\n${formatDemoTime(order.createdAt)}',
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                DemoOrderDetailPage(orderId: order.id),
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
      ),
    );
    return widget.embedded
        ? body
        : Scaffold(
            appBar: AppBar(title: const Text('Đơn hàng · Demo')),
            body: body,
          );
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }
}
