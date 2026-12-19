import 'package:flutter/material.dart';
import '../state/cart_scope.dart';
import '../widgets/demo_market_picker.dart';
import 'market_area_page.dart';
import 'product_list_page.dart';

class DemoShoppingTab extends StatefulWidget {
  const DemoShoppingTab({super.key});
  @override
  State<DemoShoppingTab> createState() => _DemoShoppingTabState();
}

class _DemoShoppingTabState extends State<DemoShoppingTab> {
  final _scroll = ScrollController();
  bool _choosing = false;

  Future<void> _choose() async {
    if (_choosing) return;
    setState(() => _choosing = true);
    try {
      await chooseDemoMarket(context);
    } finally {
      if (mounted) setState(() => _choosing = false);
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final market = CartScope.maybeOf(context)?.market;
    return SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            key: const PageStorageKey('demo_shopping_list'),
            controller: _scroll,
            padding: const EdgeInsets.all(16),
            children: [
              const Icon(Icons.storefront_outlined, size: 64),
              const SizedBox(height: 16),
              Text(
                market?.name ?? 'Chưa chọn chợ mẫu',
                key: const ValueKey('demo_home_market'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              if (market != null) ...[
                const SizedBox(height: 8),
                Text(market.address),
              ],
              const SizedBox(height: 16),
              FilledButton.icon(
                key: const ValueKey('demo_choose_market'),
                onPressed: _choosing ? null : _choose,
                icon: const Icon(Icons.storefront_outlined),
                label: Text(market == null ? 'Chọn chợ mẫu' : 'Đổi chợ mẫu'),
              ),
              OutlinedButton.icon(
                key: const ValueKey('demo_open_directory'),
                onPressed: market == null || _choosing
                    ? null
                    : () => Navigator.push<void>(
                        context,
                        MaterialPageRoute(
                          builder: (_) => MarketAreaPage(market: market),
                        ),
                      ),
                icon: const Icon(Icons.category_outlined),
                label: const Text('Xem khu vực và gian hàng'),
              ),
              OutlinedButton.icon(
                key: const ValueKey('demo_search_products'),
                onPressed: market == null || _choosing
                    ? null
                    : () => Navigator.push<void>(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ProductListPage(market: market),
                        ),
                      ),
                icon: const Icon(Icons.search),
                label: const Text('Tìm sản phẩm trong chợ'),
              ),
              const SizedBox(height: 16),
              const Text(
                'Chọn hàng từ nhiều gian hàng trong cùng chợ, xem giỏ và tạo đơn mẫu. Dữ liệu chỉ giữ trong phiên, chưa gửi Backend hoặc thanh toán thật.',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
