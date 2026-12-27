import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../widgets/render_ui_surfaces.dart';
import 'cart_page.dart';
import 'demo_order_list_page.dart';
import 'demo_shopping_tab.dart';

// F6: một selectedIndex và IndexedStack, dữ liệu do các Scope ở root giữ.
class DemoHomePage extends StatefulWidget {
  const DemoHomePage({super.key});
  @override
  State<DemoHomePage> createState() => _DemoHomePageState();
}

class _DemoHomePageState extends State<DemoHomePage> {
  int _tab = 0;
  static const _titles = ['Đi chợ', 'Giỏ hàng', 'Đơn hàng'];

  void _select(int index) {
    if (_tab == index) return;
    FocusScope.of(context).unfocus();
    setState(() => _tab = index);
  }

  @override
  Widget build(BuildContext context) => PopScope<void>(
    canPop: _tab == 0,
    onPopInvokedWithResult: (didPop, result) {
      if (!didPop && _tab != 0) _select(0);
    },
    child: Scaffold(
      appBar: AppBar(
        title: Text('${_titles[_tab]} · Demo'),
        actions: [
          IconButton(
            key: const ValueKey('exit_demo_home'),
            tooltip: 'Thoát demo',
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.close),
          ),
        ],
      ),
      body: Column(
        children: [
          const DecoratedBox(
            decoration: BoxDecoration(
              color: RenderDesignTokens.softCreamTint,
              border: Border(
                bottom: BorderSide(color: RenderDesignTokens.hairlineDivider),
              ),
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: RenderDesignTokens.spaceMd,
                vertical: RenderDesignTokens.spaceSm,
              ),
              child: Center(
                child: RenderStatusPill(
                  key: ValueKey('demo_mode_badge'),
                  label: 'Demo · Dữ liệu mẫu',
                  icon: Icons.science_outlined,
                  backgroundColor: RenderDesignTokens.warningSurface,
                  borderColor: RenderDesignTokens.warningBorder,
                  foregroundColor: RenderDesignTokens.warningForeground,
                  compact: true,
                ),
              ),
            ),
          ),
          Expanded(
            child: IndexedStack(
              index: _tab,
              children: const [
                DemoShoppingTab(),
                CartPage(embedded: true),
                DemoOrderListPage(embedded: true),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(
            top: BorderSide(color: RenderDesignTokens.hairlineDivider),
          ),
        ),
        child: NavigationBar(
          key: const ValueKey('demo_navigation'),
          selectedIndex: _tab,
          onDestinationSelected: _select,
          destinations: const [
            NavigationDestination(
              key: ValueKey('demo_tab_shopping'),
              icon: Icon(Icons.storefront_outlined),
              label: 'Đi chợ',
            ),
            NavigationDestination(
              key: ValueKey('demo_tab_cart'),
              icon: Icon(Icons.shopping_cart_outlined),
              label: 'Giỏ hàng',
            ),
            NavigationDestination(
              key: ValueKey('demo_tab_orders'),
              icon: Icon(Icons.receipt_long_outlined),
              label: 'Đơn hàng',
            ),
          ],
        ),
      ),
    ),
  );
}
