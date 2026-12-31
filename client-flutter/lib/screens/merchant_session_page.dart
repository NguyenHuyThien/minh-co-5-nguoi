import 'package:flutter/material.dart';

import '../services/catalog_http_client.dart';
import '../services/catalog_services.dart';
import '../services/merchant_stall_application_service.dart';
import '../state/session_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/customer_order_widgets.dart';
import 'merchant_application_list_page.dart';
import 'render_profile_tab.dart';

/// Host phiên riêng cho vai trò tiểu thương (`merchant`).
/// Cô lập ngăn xếp Navigator và HTTP client theo `(session, sessionRevision)`.
class MerchantSessionPage extends StatefulWidget {
  const MerchantSessionPage({
    super.key,
    required this.session,
    required this.catalogClientFactory,
  });

  final SessionController session;
  final CatalogHttpClient Function(SessionController session)
  catalogClientFactory;

  @override
  State<MerchantSessionPage> createState() => _MerchantSessionPageState();
}

class _MerchantSessionPageState extends State<MerchantSessionPage> {
  final _navigatorKey = GlobalKey<NavigatorState>();
  final _tabIndex = ValueNotifier<int>(0);
  late final CatalogHttpClient _client;
  late final MerchantStallApplicationService _applications;
  late final HttpMarketService _markets;
  late final HttpMarketDirectoryService _directory;
  late final _MerchantNestedPopObserver _observer;
  bool _canPopNested = false;
  bool _syncScheduled = false;

  @override
  void initState() {
    super.initState();
    _client = widget.catalogClientFactory(widget.session);
    _applications = MerchantStallApplicationService(_client);
    _markets = HttpMarketService(_client);
    _directory = HttpMarketDirectoryService(_client);
    _observer = _MerchantNestedPopObserver(_scheduleNestedPopSync);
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
                builder: (_) => _MerchantHomeScaffold(
                  session: widget.session,
                  transport: _client,
                  applications: _applications,
                  markets: _markets,
                  directory: _directory,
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

class _MerchantHomeScaffold extends StatelessWidget {
  const _MerchantHomeScaffold({
    required this.session,
    required this.transport,
    required this.applications,
    required this.markets,
    required this.directory,
    required this.tabIndex,
    required this.onSelectTab,
  });

  final SessionController session;
  final CatalogHttpClient transport;
  final MerchantStallApplicationService applications;
  final HttpMarketService markets;
  final HttpMarketDirectoryService directory;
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
            selectedIndex == 0 ? 'Hồ sơ của tôi' : 'Cá nhân',
          ),
          body: IndexedStack(
            index: selectedIndex,
            children: [
              MerchantApplicationListPage(
                service: applications,
                markets: markets,
                directory: directory,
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
              key: const ValueKey('merchant_navigation'),
              selectedIndex: selectedIndex,
              onDestinationSelected: onSelectTab,
              destinations: const [
                NavigationDestination(
                  key: ValueKey('merchant_tab_applications'),
                  icon: Icon(Icons.storefront_outlined),
                  selectedIcon: Icon(Icons.storefront_rounded),
                  label: 'Hồ sơ sạp',
                ),
                NavigationDestination(
                  key: ValueKey('merchant_tab_profile'),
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

class _MerchantNestedPopObserver extends NavigatorObserver {
  _MerchantNestedPopObserver(this.onChanged);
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
