import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../models/api_order.dart';
import '../models/market.dart';
import '../services/cart_stall_check_service.dart';
import '../services/catalog_http_client.dart';
import '../services/catalog_services.dart';
import '../services/market_location_service.dart';
import '../services/order_create_service.dart';
import '../services/order_read_service.dart';
import '../state/cart_controller.dart';
import '../state/cart_scope.dart';
import '../state/order_submit_guard.dart';
import '../state/recently_viewed_controller.dart';
import '../state/render_order_flow_scope.dart';
import '../state/session_controller.dart';
import '../theme/app_theme.dart';
import '../utils/keyboard_layout.dart';
import '../widgets/cart_button.dart';
import '../widgets/customer_order_widgets.dart';
import 'cart_page.dart';
import 'customer_order_list_page.dart';
import 'market_area_page.dart';
import 'market_selection_page.dart';
import 'product_list_page.dart';
import 'render_category_tab.dart';
import 'render_home_tab.dart';
import 'render_profile_tab.dart';

// Host riêng cho mỗi (session, sessionRevision) khi signedIn.
// Cô lập ngăn xếp Navigator và ScaffoldMessenger danh mục khỏi luồng demo/login.
class ApiSessionPage extends StatefulWidget {
  const ApiSessionPage({
    super.key,
    required this.session,
    required this.catalogClientFactory,
    this.locationService,
    this.enableCart = false,
    this.allowOrderCreation = false,
    this.now,
  });

  final SessionController session;
  final CatalogHttpClient Function(SessionController session)
  catalogClientFactory;
  final MarketLocationService? locationService;
  final bool enableCart;
  final bool allowOrderCreation;
  final DateTime Function()? now;

  @override
  State<ApiSessionPage> createState() => _ApiSessionPageState();
}

class _ApiSessionPageState extends State<ApiSessionPage> {
  final _navigatorKey = GlobalKey<NavigatorState>();
  late final CatalogHttpClient _client;
  late final CatalogServices _catalog;
  late final OrderReadService _orders;
  late final OrderCreateService _orderCreate;
  CartController? _cart;
  RecentlyViewedController? _recentlyViewed;
  OrderSubmitGuard? _submitGuard;
  CartStallCheckController? _stallCheck;
  _RenderNavigationState? _navigation;
  late final _NestedPopObserver _observer;
  bool _canPopNested = false;
  bool _syncScheduled = false;

  @override
  void initState() {
    super.initState();
    _client = widget.catalogClientFactory(widget.session);
    _catalog = CatalogServices.http(_client);
    _orders = OrderReadService(_client);
    _orderCreate = OrderCreateService(_client);
    if (widget.enableCart) {
      _cart = CartController();
      _recentlyViewed = RecentlyViewedController();
      _submitGuard = OrderSubmitGuard();
      _stallCheck = CartStallCheckController(
        transport: _client,
        service: CartStallCheckService(HttpMarketDirectoryService(_client)),
        cart: _cart!,
      );
      _navigation = _RenderNavigationState();
    }
    _observer = _NestedPopObserver(_scheduleNestedPopSync);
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

  @override
  void dispose() {
    _client.close();
    _navigation?.dispose();
    _stallCheck?.dispose();
    _submitGuard?.dispose();
    _recentlyViewed?.dispose();
    _cart?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final navigation = _navigation;
    Widget body = ScaffoldMessenger(
      // Chặn NavigationNotification từ Navigator lồng nhau nổi lên WidgetsApp:
      // khi pop màn con về tab không phải Đi chợ (ví dụ Đơn hàng), nested Navigator
      // phát canHandlePop=false sẽ ghi đè SystemNavigator.setFrameworkHandlesBack
      // của PopScope gốc trên Android 14–17 (predictive back).
      child: NotificationListener<NavigationNotification>(
        onNotification: (_) => true,
        child: Navigator(
          key: _navigatorKey,
          observers: [_observer],
          onGenerateRoute: (_) => MaterialPageRoute<void>(
            builder: (_) => _ApiAccountHomePage(
              session: widget.session,
              catalog: _catalog,
              orders: _orders,
              transport: _client,
              cart: _cart,
              navigation: navigation,
              locationService: widget.locationService,
            ),
          ),
        ),
      ),
    );
    if (_cart != null &&
        _recentlyViewed != null &&
        _submitGuard != null &&
        _stallCheck != null) {
      body = CartScope(
        controller: _cart!,
        transport: _client,
        child: RecentlyViewedScope(
          controller: _recentlyViewed!,
          transport: _client,
          child: RenderOrderFlowScope(
            transport: _client,
            createService: _orderCreate,
            readService: _orders,
            submitGuard: _submitGuard!,
            stallCheck: _stallCheck!,
            allowOrderCreation: widget.allowOrderCreation,
            now: widget.now ?? DateTime.now,
            openOrdersTab: navigation?.openOrders,
            child: body,
          ),
        ),
      );
    }

    Widget buildRoot(BuildContext context) {
      final hasNonHomeTab = navigation != null && navigation.selectedIndex != 0;
      return PopScope<void>(
        canPop: !_canPopNested && !hasNonHomeTab,
        onPopInvokedWithResult: (didPop, result) {
          if (didPop) return;
          if (_navigatorKey.currentState?.canPop() ?? false) {
            _navigatorKey.currentState?.maybePop();
          } else if (navigation != null && navigation.selectedIndex != 0) {
            FocusScope.of(context).unfocus();
            navigation.selectTab(0);
          }
        },
        // Messenger gốc vẫn có nơi hiện thông báo ứng dụng (ví dụ ảnh demo thất lạc).
        // Bàn phím do Scaffold của từng màn con xử lý để không co nội dung hai lần.
        child: Scaffold(resizeToAvoidBottomInset: false, body: body),
      );
    }

    if (navigation != null) {
      return ListenableBuilder(
        listenable: navigation,
        builder: (context, _) => buildRoot(context),
      );
    }
    return buildRoot(context);
  }
}

/// Trạng thái bốn tab (Trang chủ / Danh mục / Đơn hàng / Cá nhân) gắn với đúng một phiên.
class _RenderNavigationState extends ChangeNotifier {
  int _selectedIndex = 0;
  bool _ordersActivated = false;
  String? _highlightedOrderId;
  ApiOrder? _createdOrder;
  int _ordersReloadToken = 0;

  int get selectedIndex => _selectedIndex;
  bool get ordersActivated => _ordersActivated;
  String? get highlightedOrderId => _highlightedOrderId;
  ApiOrder? get createdOrder => _createdOrder;
  int get ordersReloadToken => _ordersReloadToken;

  void selectTab(int index) {
    if (index < 0 || index > 3) return;
    final activatedNow = index == 2 && !_ordersActivated;
    if (_selectedIndex == index && !activatedNow) return;
    _selectedIndex = index;
    if (index == 2) _ordersActivated = true;
    notifyListeners();
  }

  void openOrders({String? highlightedOrderId, ApiOrder? createdOrder}) {
    _selectedIndex = 2;
    _ordersActivated = true;
    _highlightedOrderId = highlightedOrderId;
    _createdOrder = createdOrder;
    _ordersReloadToken++;
    notifyListeners();
  }
}

class _NestedPopObserver extends NavigatorObserver {
  _NestedPopObserver(this.onChanged);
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

// Trang chủ route '/' trong Navigator cục bộ; giữ chợ API và giỏ phiên riêng, tách khỏi giỏ demo.
class _ApiAccountHomePage extends StatefulWidget {
  const _ApiAccountHomePage({
    required this.session,
    required this.catalog,
    required this.orders,
    required this.transport,
    this.cart,
    this.navigation,
    this.locationService,
  });

  final SessionController session;
  final CatalogServices catalog;
  final OrderReadService orders;
  final CatalogHttpClient transport;
  final CartController? cart;
  final _RenderNavigationState? navigation;
  final MarketLocationService? locationService;

  @override
  State<_ApiAccountHomePage> createState() => _ApiAccountHomePageState();
}

class _ApiAccountHomePageState extends State<_ApiAccountHomePage> {
  Market? _selectedMarket;
  bool _pickingMarket = false;
  bool _openingOrders = false;
  bool _openingCart = false;

  Future<void> _chooseMarket() async {
    if (_pickingMarket ||
        _openingOrders ||
        _openingCart ||
        widget.session.busy ||
        !widget.transport.hasAccess) {
      return;
    }
    final revision = widget.session.sessionRevision;
    setState(() => _pickingMarket = true);
    try {
      final market = await Navigator.push<Market>(
        context,
        MaterialPageRoute<Market>(
          builder: (_) => MarketSelectionPage(
            catalog: widget.catalog,
            locationService: widget.locationService,
          ),
        ),
      );
      if (!mounted ||
          market == null ||
          widget.session.sessionRevision != revision ||
          !widget.transport.hasAccess) {
        return;
      }
      final cart = widget.cart;
      if (cart != null) {
        if (cart.needsMarketChangeConfirmation(market)) {
          final renderTheme = AppTheme.isRenderTheme(context);
          final confirmed = await showDialog<bool>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              title: renderTheme
                  ? Row(
                      children: [
                        DecoratedBox(
                          decoration: const BoxDecoration(
                            color: RenderDesignTokens.warningSurface,
                            shape: BoxShape.circle,
                          ),
                          child: const Padding(
                            padding: EdgeInsets.all(8),
                            child: Icon(
                              Icons.swap_horiz_rounded,
                              size: 20,
                              color: RenderDesignTokens.warningForeground,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Expanded(child: Text('Đổi chợ đang mua?')),
                      ],
                    )
                  : const Text('Đổi chợ đang mua?'),
              content: Text(
                'Giỏ của ${cart.market!.name} đang có hàng. Đổi sang ${market.name} sẽ xóa toàn bộ giỏ cũ.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: const Text('Hủy'),
                ),
                FilledButton(
                  key: const ValueKey('confirm_market_change'),
                  style: renderTheme
                      ? FilledButton.styleFrom(
                          backgroundColor: RenderDesignTokens.errorForeground,
                          foregroundColor: Colors.white,
                        )
                      : null,
                  onPressed: () => Navigator.pop(dialogContext, true),
                  child: const Text('Đổi chợ và xóa giỏ'),
                ),
              ],
            ),
          );
          if (!mounted ||
              confirmed != true ||
              widget.session.sessionRevision != revision ||
              !widget.transport.hasAccess) {
            return;
          }
          cart.selectMarket(market, clearExisting: true);
          ScaffoldMessenger.of(context).hideCurrentSnackBar();
        } else {
          final changedMarket =
              cart.market != null && cart.market!.id != market.id;
          cart.selectMarket(market);
          if (changedMarket) {
            ScaffoldMessenger.of(context).hideCurrentSnackBar();
          }
        }
      }
      setState(() => _selectedMarket = market);
    } finally {
      if (mounted) setState(() => _pickingMarket = false);
    }
  }

  void _openDirectory() {
    final market = _selectedMarket;
    if (market == null ||
        _pickingMarket ||
        _openingOrders ||
        widget.session.busy ||
        !widget.transport.hasAccess) {
      return;
    }
    Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => MarketAreaPage(market: market, catalog: widget.catalog),
      ),
    );
  }

  void _openProductSearch() {
    final market = _selectedMarket;
    if (market == null ||
        _pickingMarket ||
        _openingOrders ||
        widget.session.busy ||
        !widget.transport.hasAccess) {
      return;
    }
    Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) =>
            ProductListPage(market: market, catalog: widget.catalog),
      ),
    );
  }

  void _selectTab(int index) {
    final navigation = widget.navigation;
    if (navigation == null ||
        _pickingMarket ||
        _openingOrders ||
        _openingCart ||
        widget.session.busy ||
        !widget.transport.hasAccess) {
      return;
    }
    if (navigation.selectedIndex == index) return;
    FocusScope.of(context).unfocus();
    navigation.selectTab(index);
  }

  Future<void> _openCart() async {
    if (_openingCart ||
        _pickingMarket ||
        _openingOrders ||
        widget.session.busy ||
        !widget.transport.hasAccess) {
      return;
    }
    setState(() => _openingCart = true);
    try {
      await Navigator.push<void>(
        context,
        MaterialPageRoute<void>(
          builder: (_) => CartPage(transport: widget.transport),
        ),
      );
    } finally {
      if (mounted) setState(() => _openingCart = false);
    }
  }

  Future<void> _openMyOrders() async {
    if (_openingOrders ||
        _pickingMarket ||
        _openingCart ||
        widget.session.busy ||
        !widget.transport.hasAccess) {
      return;
    }
    if (widget.navigation != null) {
      _selectTab(2);
      return;
    }
    setState(() => _openingOrders = true);
    try {
      await Navigator.push<void>(
        context,
        MaterialPageRoute<void>(
          builder: (_) => CustomerOrderListPage(
            service: widget.orders,
            transport: widget.transport,
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _openingOrders = false);
    }
  }

  Widget _buildReadOnlyAccountPage({
    required BuildContext context,
    required String fullName,
    required String email,
    required String? phone,
    required bool busy,
    required Market? market,
  }) {
    return SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: SingleChildScrollView(
            key: const PageStorageKey('render_shopping_tab_scroll'),
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  fullName,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                Text(email),
                if (phone != null) Text(phone),
                const SizedBox(height: 16),
                Text(
                  market?.name ?? 'Chưa chọn chợ',
                  key: const ValueKey('api_selected_market'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                if (market != null) ...[
                  const SizedBox(height: 4),
                  Text(market.address),
                ],
                const SizedBox(height: 12),
                FilledButton.icon(
                  key: const ValueKey('api_choose_market'),
                  onPressed: busy ? null : _chooseMarket,
                  icon: const Icon(Icons.storefront_outlined),
                  label: Text(market == null ? 'Chọn chợ' : 'Đổi chợ'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  key: const ValueKey('api_open_directory'),
                  onPressed: busy || market == null ? null : _openDirectory,
                  icon: const Icon(Icons.category_outlined),
                  label: const Text('Xem khu vực và gian hàng'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  key: const ValueKey('api_search_products'),
                  onPressed: busy || market == null ? null : _openProductSearch,
                  icon: const Icon(Icons.search),
                  label: const Text('Tìm sản phẩm trong chợ'),
                ),
                const SizedBox(height: 12),
                FilledButton.tonalIcon(
                  key: const ValueKey('api_my_orders'),
                  style: FilledButton.styleFrom(
                    backgroundColor: CustomerOrderPalette.softGreenSurface,
                    foregroundColor: CustomerOrderPalette.deepGreen,
                    side: const BorderSide(
                      color: CustomerOrderPalette.softGreenBorder,
                    ),
                  ),
                  onPressed: busy || !widget.transport.hasAccess
                      ? null
                      : _openMyOrders,
                  icon: const Icon(Icons.receipt_long_outlined),
                  label: const Text('Đơn hàng của tôi'),
                ),
                const SizedBox(height: 16),
                const Divider(),
                const SizedBox(height: 8),
                OutlinedButton(
                  key: const ValueKey('session_recheck'),
                  onPressed: busy ? null : widget.session.restoreSession,
                  child: const Text('Kiểm tra lại phiên'),
                ),
                const SizedBox(height: 8),
                FilledButton(
                  key: const ValueKey('session_logout'),
                  onPressed: busy ? null : widget.session.logout,
                  child: const Text('Đăng xuất local'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  PreferredSizeWidget? _buildAppBar({
    required BuildContext context,
    required int tabIndex,
  }) {
    if (widget.navigation == null || widget.cart == null) {
      return AppBar(title: const Text('Tài khoản khách hàng'));
    }
    if (tabIndex == 0 && hasTightKeyboardSpace(context)) {
      return null;
    }
    final cartAction = CartButton(
      transport: widget.transport,
      onOpen: _openCart,
    );
    switch (tabIndex) {
      case 0:
        return buildCustomerOrderAppBar('Đi Chợ Hộ', actions: [cartAction]);
      case 1:
        return buildCustomerOrderAppBar('Danh mục', actions: [cartAction]);
      case 2:
        return buildCustomerOrderAppBar('Đơn hàng của tôi');
      case 3:
        return buildCustomerOrderAppBar('Cá nhân');
      default:
        return buildCustomerOrderAppBar('Đi Chợ Hộ', actions: [cartAction]);
    }
  }

  static const _renderNavSpecs = <_RenderNavSpec>[
    _RenderNavSpec(
      key: ValueKey('render_tab_shopping'),
      iconKey: ValueKey('render_tab_icon_shopping'),
      icon: Icons.home_outlined,
      selectedIcon: Icons.home_rounded,
      label: 'Trang chủ',
    ),
    _RenderNavSpec(
      key: ValueKey('render_tab_categories'),
      iconKey: ValueKey('render_tab_icon_categories'),
      icon: Icons.grid_view_outlined,
      selectedIcon: Icons.grid_view_rounded,
      label: 'Danh mục',
    ),
    _RenderNavSpec(
      key: ValueKey('render_tab_orders'),
      iconKey: ValueKey('render_tab_icon_orders'),
      icon: Icons.receipt_long_outlined,
      selectedIcon: Icons.receipt_long,
      label: 'Đơn hàng',
    ),
    _RenderNavSpec(
      key: ValueKey('render_tab_profile'),
      iconKey: ValueKey('render_tab_icon_profile'),
      icon: Icons.person_outline_rounded,
      selectedIcon: Icons.person_rounded,
      label: 'Cá nhân',
    ),
  ];

  Widget _buildNavigationBar(BuildContext context, int tabIndex) {
    final renderTheme = AppTheme.isRenderTheme(context);
    final theme = Theme.of(context);
    final navTheme = NavigationBarTheme.of(context);
    final defaultTextStyle = DefaultTextStyle.of(context).style;
    final selectedLabelStyle = defaultTextStyle.merge(
      navTheme.labelTextStyle?.resolve(const {WidgetState.selected}) ??
          theme.textTheme.labelMedium?.copyWith(
            color: renderTheme
                ? RenderDesignTokens.deepGreen
                : theme.colorScheme.onSurface,
            fontWeight: FontWeight.w700,
          ),
    );
    final unselectedLabelStyle = defaultTextStyle.merge(
      navTheme.labelTextStyle?.resolve(const <WidgetState>{}) ??
          theme.textTheme.labelMedium?.copyWith(
            color: renderTheme
                ? RenderDesignTokens.inkSecondary
                : theme.colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w500,
          ),
    );
    final selectedIconTheme = navTheme.iconTheme?.resolve(const {
      WidgetState.selected,
    });
    final unselectedIconTheme = navTheme.iconTheme?.resolve(
      const <WidgetState>{},
    );
    final indicatorColor =
        navTheme.indicatorColor ??
        (renderTheme
            ? RenderDesignTokens.softGreenSurface
            : theme.colorScheme.secondaryContainer);
    final selectedIconColor =
        selectedIconTheme?.color ??
        (renderTheme
            ? RenderDesignTokens.deepGreen
            : theme.colorScheme.onSecondaryContainer);
    final unselectedIconColor =
        unselectedIconTheme?.color ??
        (renderTheme
            ? RenderDesignTokens.inkSecondary
            : theme.colorScheme.onSurfaceVariant);
    final iconSize =
        selectedIconTheme?.size ?? unselectedIconTheme?.size ?? 24.0;
    final textScaler = MediaQuery.textScalerOf(context);
    final textDirection = Directionality.of(context);
    final locale = Localizations.maybeLocaleOf(context);
    final textHeightBehavior = DefaultTextHeightBehavior.maybeOf(context);
    final horizontalSafePadding = MediaQuery.paddingOf(context).horizontal;

    final bar = LayoutBuilder(
      builder: (context, constraints) {
        final usableWidth = math.max(
          0.0,
          constraints.maxWidth - horizontalSafePadding,
        );
        final slotWidth = usableWidth / _renderNavSpecs.length;
        final labelMaxWidth = math.max(40.0, slotWidth - 8.0);
        final pillWidth = math.min(64.0, math.max(40.0, slotWidth - 8.0));

        var maxLabelHeight = 0.0;
        for (final spec in _renderNavSpecs) {
          for (final style in [selectedLabelStyle, unselectedLabelStyle]) {
            final painter = TextPainter(
              text: TextSpan(text: spec.label, style: style),
              textAlign: TextAlign.center,
              textDirection: textDirection,
              textScaler: textScaler,
              locale: locale,
              textHeightBehavior: textHeightBehavior,
            )..layout(maxWidth: labelMaxWidth);
            if (painter.height > maxLabelHeight) {
              maxLabelHeight = painter.height;
            }
            painter.dispose();
          }
        }

        const indicatorHeight = 32.0;
        const iconLabelGap = 4.0;
        const minBarHeight = 80.0;
        const minVerticalPadding = 10.0;
        const maxTopPadding = 14.0;
        final contentHeight = indicatorHeight + iconLabelGap + maxLabelHeight;
        final effectiveHeight = math.max(
          minBarHeight,
          (contentHeight + minVerticalPadding * 2 + 2.0).ceilToDouble(),
        );
        final topPadding = ((effectiveHeight - contentHeight) / 2).clamp(
          minVerticalPadding,
          maxTopPadding,
        );

        return NavigationBar(
          key: const ValueKey('render_navigation'),
          selectedIndex: tabIndex,
          onDestinationSelected: _selectTab,
          height: effectiveHeight,
          destinations: [
            for (var i = 0; i < _renderNavSpecs.length; i++)
              _RenderNavDestination(
                key: _renderNavSpecs[i].key,
                spec: _renderNavSpecs[i],
                index: i,
                totalCount: _renderNavSpecs.length,
                selected: i == tabIndex,
                topPadding: topPadding,
                pillWidth: pillWidth,
                indicatorHeight: indicatorHeight,
                iconLabelGap: iconLabelGap,
                iconSize: iconSize,
                indicatorColor: indicatorColor,
                iconColor: i == tabIndex
                    ? selectedIconColor
                    : unselectedIconColor,
                labelStyle: i == tabIndex
                    ? selectedLabelStyle
                    : unselectedLabelStyle,
                onTap: () => _selectTab(i),
              ),
          ],
        );
      },
    );
    if (!renderTheme) return bar;
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: RenderDesignTokens.cardSurface,
        border: Border(top: BorderSide(color: RenderDesignTokens.cardBorder)),
      ),
      child: bar,
    );
  }

  @override
  Widget build(BuildContext context) {
    final navigation = widget.navigation;
    final listenable = navigation == null
        ? widget.session
        : Listenable.merge([widget.session, navigation]);
    return ListenableBuilder(
      listenable: listenable,
      builder: (context, _) {
        final user = widget.session.user;
        if (user == null) return const SizedBox.shrink();
        final busy =
            widget.session.busy ||
            _pickingMarket ||
            _openingOrders ||
            _openingCart;
        final market = _selectedMarket;
        if (navigation == null || widget.cart == null) {
          return Scaffold(
            appBar: _buildAppBar(context: context, tabIndex: 0),
            body: _buildReadOnlyAccountPage(
              context: context,
              fullName: user.fullName,
              email: user.email,
              phone: user.phone,
              busy: busy,
              market: market,
            ),
          );
        }
        final tabIndex = navigation.selectedIndex;
        final useFallbackSurface = !AppTheme.isRenderTheme(context);
        return Scaffold(
          backgroundColor: useFallbackSurface
              ? RenderDesignTokens.creamBackground
              : null,
          appBar: _buildAppBar(context: context, tabIndex: tabIndex),
          body: IndexedStack(
            index: tabIndex,
            children: [
              RenderHomeTab(
                market: market,
                catalog: widget.catalog,
                transport: widget.transport,
                busy: busy,
                onChooseMarket: _chooseMarket,
              ),
              RenderCategoryTab(
                market: market,
                catalog: widget.catalog,
                transport: widget.transport,
                isActive: tabIndex == 1,
                busy: busy,
                onChooseMarket: _chooseMarket,
              ),
              if (navigation.ordersActivated)
                CustomerOrderListPage(
                  service: widget.orders,
                  transport: widget.transport,
                  highlightedOrderId: navigation.highlightedOrderId,
                  createdOrder: navigation.createdOrder,
                  embedded: true,
                  reloadToken: navigation.ordersReloadToken,
                )
              else
                const SizedBox.shrink(),
              RenderProfileTab(
                user: user,
                session: widget.session,
                transport: widget.transport,
                busy: busy,
                onOpenOrders: () => _selectTab(2),
              ),
            ],
          ),
          bottomNavigationBar: _buildNavigationBar(context, tabIndex),
        );
      },
    );
  }
}

class _RenderNavSpec {
  const _RenderNavSpec({
    required this.key,
    required this.iconKey,
    required this.icon,
    required this.selectedIcon,
    required this.label,
  });

  final ValueKey<String> key;
  final ValueKey<String> iconKey;
  final IconData icon;
  final IconData selectedIcon;
  final String label;
}

class _RenderNavDestination extends StatelessWidget {
  const _RenderNavDestination({
    super.key,
    required this.spec,
    required this.index,
    required this.totalCount,
    required this.selected,
    required this.topPadding,
    required this.pillWidth,
    required this.indicatorHeight,
    required this.iconLabelGap,
    required this.iconSize,
    required this.indicatorColor,
    required this.iconColor,
    required this.labelStyle,
    required this.onTap,
  });

  final _RenderNavSpec spec;
  final int index;
  final int totalCount;
  final bool selected;
  final double topPadding;
  final double pillWidth;
  final double indicatorHeight;
  final double iconLabelGap;
  final double iconSize;
  final Color indicatorColor;
  final Color iconColor;
  final TextStyle labelStyle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final localizations = MaterialLocalizations.of(context);
    return Semantics(
      enabled: true,
      button: true,
      child: Stack(
        fit: StackFit.expand,
        alignment: Alignment.center,
        children: [
          Tooltip(
            message: spec.label,
            excludeFromSemantics: true,
            preferBelow: false,
            child: InkWell(
              onTap: onTap,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.start,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  SizedBox(height: topPadding),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOutCubic,
                    width: pillWidth,
                    height: indicatorHeight,
                    decoration: ShapeDecoration(
                      color: selected ? indicatorColor : Colors.transparent,
                      shape: const StadiumBorder(),
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      selected ? spec.selectedIcon : spec.icon,
                      key: spec.iconKey,
                      size: iconSize,
                      color: iconColor,
                    ),
                  ),
                  SizedBox(height: iconLabelGap),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      spec.label,
                      textAlign: TextAlign.center,
                      softWrap: true,
                      style: labelStyle,
                    ),
                  ),
                ],
              ),
            ),
          ),
          IgnorePointer(
            child: Semantics(
              label: localizations.tabLabel(
                tabIndex: index + 1,
                tabCount: totalCount,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
