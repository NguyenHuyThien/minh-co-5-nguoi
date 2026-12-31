import 'package:flutter/material.dart';

import '../services/catalog_http_client.dart';
import '../services/shopper_order_service.dart';
import '../state/session_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/customer_order_widgets.dart';
import 'render_profile_tab.dart';
import 'shopper_order_list_page.dart';

/// Host phiên riêng cho vai trò người đi chợ hộ (`shopper`).
/// Cô lập ngăn xếp Navigator và HTTP client theo `(session, sessionRevision)`.
class ShopperSessionPage extends StatefulWidget {
  const ShopperSessionPage({
    super.key,
    required this.session,
    required this.catalogClientFactory,
  });

  final SessionController session;
  final CatalogHttpClient Function(SessionController session)
  catalogClientFactory;

  @override
  State<ShopperSessionPage> createState() => _ShopperSessionPageState();
}

class _ShopperSessionPageState extends State<ShopperSessionPage> {
  final _navigatorKey = GlobalKey<NavigatorState>();
  final _tabIndex = ValueNotifier<int>(0);
  late final CatalogHttpClient _client;
  late final ShopperOrderService _orders;
  late final _ShopperNestedPopObserver _observer;
  bool _canPopNested = false;
  bool _syncScheduled = false;

  @override
  void initState() {
    super.initState();
    _client = widget.catalogClientFactory(widget.session);
    _orders = ShopperOrderService(_client);
    _observer = _ShopperNestedPopObserver(_scheduleNestedPopSync);
  }

  void _scheduleNestedPopSync() {
    if (!mounted || _syncScheduled) return;
    _syncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncScheduled = false;
      if (!mounted) return;
      final canPop = _navigatorKey.currentState?.canPop() ?? false;
      if (canPop != _canPopNested) {
        setState(() => _canPopNested = canPop);
      }
    });
  }

  void _selectTab(int index) {
    if (index < 0 || index > 1 || index == _tabIndex.value) return;
    FocusScope.of(context).unfocus();
    _tabIndex.value = index;
  }

  @override
  void dispose() {
    _client.close();
    _tabIndex.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: _tabIndex,
      builder: (context, selectedIndex, child) => PopScope<void>(
        canPop: !_canPopNested && selectedIndex == 0,
        onPopInvokedWithResult: (didPop, result) {
          if (didPop) return;
          if (_navigatorKey.currentState?.canPop() ?? false) {
            _navigatorKey.currentState?.maybePop();
          } else if (_tabIndex.value != 0) {
            FocusScope.of(context).unfocus();
            _tabIndex.value = 0;
          }
        },
        child: child!,
      ),
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        body: ScaffoldMessenger(
          child: NotificationListener<NavigationNotification>(
            onNotification: (_) => true,
            child: Navigator(
              key: _navigatorKey,
              observers: [_observer],
              onGenerateRoute: (_) => MaterialPageRoute<void>(
                builder: (_) => _ShopperHomeScaffold(
                  session: widget.session,
                  transport: _client,
                  orders: _orders,
                  tabIndex: _tabIndex,
                  onSelectTab: _selectTab,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ShopperHomeScaffold extends StatelessWidget {
  const _ShopperHomeScaffold({
    required this.session,
    required this.transport,
    required this.orders,
    required this.tabIndex,
    required this.onSelectTab,
  });

  final SessionController session;
  final CatalogHttpClient transport;
  final ShopperOrderService orders;
  final ValueNotifier<int> tabIndex;
  final ValueChanged<int> onSelectTab;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([session, tabIndex]),
      builder: (context, _) {
        final user = session.user;
        if (user == null) return const SizedBox.shrink();
        final selectedIndex = tabIndex.value;
        return Scaffold(
          backgroundColor: RenderDesignTokens.creamBackground,
          appBar: buildCustomerOrderAppBar(
            selectedIndex == 0 ? 'Đơn được gán' : 'Cá nhân',
          ),
          body: IndexedStack(
            index: selectedIndex,
            children: [
              ShopperOrderListPage(
                service: orders,
                transport: transport,
                embedded: true,
              ),
              RenderProfileTab(
                user: user,
                session: session,
                transport: transport,
                busy: session.busy,
                onOpenOrders: () => onSelectTab(0),
              ),
            ],
          ),
          bottomNavigationBar: DecoratedBox(
            decoration: const BoxDecoration(
              color: RenderDesignTokens.cardSurface,
              border: Border(
                top: BorderSide(color: RenderDesignTokens.cardBorder),
              ),
            ),
            child: NavigationBar(
              key: const ValueKey('shopper_navigation'),
              selectedIndex: selectedIndex,
              onDestinationSelected: onSelectTab,
              destinations: const [
                NavigationDestination(
                  key: ValueKey('shopper_tab_orders'),
                  icon: Icon(Icons.assignment_outlined),
                  selectedIcon: Icon(Icons.assignment_rounded),
                  label: 'Đơn được gán',
                ),
                NavigationDestination(
                  key: ValueKey('shopper_tab_profile'),
                  icon: Icon(Icons.person_outline_rounded),
                  selectedIcon: Icon(Icons.person_rounded),
                  label: 'Cá nhân',
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ShopperNestedPopObserver extends NavigatorObserver {
  _ShopperNestedPopObserver(this.onChanged);
  final VoidCallback onChanged;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      onChanged();

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      onChanged();

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      onChanged();

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) =>
      onChanged();
}
