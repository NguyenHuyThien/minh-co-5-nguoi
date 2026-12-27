import '../utils/catalog_future.dart';
import '../utils/market_distance.dart';
import '../services/catalog_services.dart';
import '../services/market_location_service.dart';
import '../widgets/catalog_access_boundary.dart';
import '../widgets/catalog_refresh_list.dart';
import 'package:flutter/material.dart';

import '../models/market.dart';
import '../services/mock_market_service.dart';
import '../state/cart_scope.dart';
import '../theme/app_theme.dart';
import '../widgets/render_ui_surfaces.dart';

class MarketSelectionPage extends StatefulWidget {
  const MarketSelectionPage({
    super.key,
    this.service,
    this.catalog,
    this.locationService,
  });

  // Cho phép truyền service để kiểm thử mà không phụ thuộc thời gian thực.
  final MarketService? service;
  final CatalogServices? catalog;
  // Chỉ bản Render UI hoặc test truyền vào để gợi ý chợ gần nhất.
  final MarketLocationService? locationService;

  @override
  State<MarketSelectionPage> createState() => _MarketSelectionPageState();
}

class _MarketSelectionPageState extends State<MarketSelectionPage> {
  late MarketService _service;
  late Future<List<Market>> _markets;
  MockMarketScenario _scenario = MockMarketScenario.data;
  GeoPoint? _locationOrigin;
  MarketLocationStatus? _locationStatus;
  bool _locating = false;
  int _locationRequestId = 0;

  bool get _hasNearestSuggestion =>
      _service.isHttp && widget.locationService != null;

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
        oldWidget.catalog != widget.catalog ||
        oldWidget.locationService != widget.locationService) {
      _service =
          widget.service ?? widget.catalog?.markets ?? MockMarketService();
      _markets = observeCatalogLoad(_service.getMarkets());
      _locationRequestId++;
      _locationOrigin = null;
      _locationStatus = null;
      _locating = false;
    }
  }

  @override
  void dispose() {
    _locationRequestId++;
    _locationOrigin = null;
    _locationStatus = null;
    super.dispose();
  }

  Future<void> _findNearestMarkets() async {
    final locationService = widget.locationService;
    if (!_hasNearestSuggestion || locationService == null || _locating) {
      return;
    }
    final requestId = ++_locationRequestId;
    setState(() {
      _locating = true;
      if (_locationStatus != MarketLocationStatus.ok) {
        _locationStatus = null;
      }
    });
    try {
      final result = await locationService.getApproximateLocation();
      if (!mounted ||
          requestId != _locationRequestId ||
          !(_service.transport?.hasAccess ?? true)) {
        return;
      }
      setState(() {
        _locationStatus = result.status;
        _locationOrigin = result.isSuccess ? result.point : null;
      });
    } catch (_) {
      if (!mounted ||
          requestId != _locationRequestId ||
          !(_service.transport?.hasAccess ?? true)) {
        return;
      }
      setState(() {
        _locationStatus = MarketLocationStatus.unavailable;
        _locationOrigin = null;
      });
    } finally {
      if (mounted && requestId == _locationRequestId) {
        setState(() => _locating = false);
      }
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

  Widget _message(String text, {bool retry = false, bool renderUi = false}) {
    if (renderUi) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(RenderDesignTokens.spaceLg),
          child: RenderStatusStateView(
            icon: retry ? Icons.cloud_off_outlined : Icons.storefront_outlined,
            iconBackground: retry
                ? RenderDesignTokens.errorSurface
                : RenderDesignTokens.softGreenSurface,
            iconColor: retry
                ? RenderDesignTokens.errorForeground
                : RenderDesignTokens.deepGreen,
            title: retry ? 'Không tải được chợ' : 'Chưa có chợ',
            message: text,
            action: retry
                ? FilledButton.icon(
                    key: const ValueKey('market_retry'),
                    onPressed: _retry,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Thử lại'),
                  )
                : null,
          ),
        ),
      );
    }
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

  Widget _buildNearestPanel(
    BuildContext context,
    List<RankedMarket> rankedMarkets, {
    required bool renderUi,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hasAnyDistance = rankedMarkets.any((e) => e.distanceMeters != null);
    final hasMissingCoords = rankedMarkets.any((e) => e.distanceMeters == null);

    String? statusText;
    Color statusColor = scheme.onSurfaceVariant;
    Color statusBg = RenderDesignTokens.softCreamTint;
    Color statusBorder = RenderDesignTokens.cardBorder;
    IconData? statusIcon;

    if (_locationStatus != null) {
      switch (_locationStatus!) {
        case MarketLocationStatus.ok:
          if (hasAnyDistance) {
            statusText = hasMissingCoords
                ? 'Đã sắp xếp theo khoảng cách đường chim bay ước tính. Chợ chưa có tọa độ ở cuối danh sách và vẫn chọn được.'
                : 'Đã sắp xếp theo khoảng cách đường chim bay ước tính. Bấm vào chợ để chọn.';
            statusColor = renderUi
                ? RenderDesignTokens.deepGreenDark
                : scheme.primary;
            statusBg = RenderDesignTokens.softGreenSurface;
            statusBorder = RenderDesignTokens.softGreenBorder;
            statusIcon = Icons.check_circle_outline;
          } else {
            statusText =
                'Các chợ hiện chưa có tọa độ để ước tính khoảng cách. Vui lòng chọn chợ thủ công bên dưới.';
            statusColor = renderUi
                ? RenderDesignTokens.inkSecondary
                : scheme.onSurfaceVariant;
            statusBg = RenderDesignTokens.softCreamTint;
            statusBorder = RenderDesignTokens.cardBorder;
            statusIcon = Icons.info_outline;
          }
        case MarketLocationStatus.serviceDisabled:
          statusText =
              'Dịch vụ vị trí đang tắt trên thiết bị. Hãy bật vị trí hoặc chọn chợ thủ công bên dưới.';
          statusColor = renderUi
              ? RenderDesignTokens.errorForeground
              : scheme.error;
          statusBg = RenderDesignTokens.errorSurface;
          statusBorder = RenderDesignTokens.errorBorder;
          statusIcon = Icons.location_off_outlined;
        case MarketLocationStatus.permissionDenied:
          statusText =
              'Bạn chưa cấp quyền vị trí. Vui lòng chọn chợ thủ công bên dưới.';
          statusColor = renderUi
              ? RenderDesignTokens.errorForeground
              : scheme.error;
          statusBg = RenderDesignTokens.errorSurface;
          statusBorder = RenderDesignTokens.errorBorder;
          statusIcon = Icons.location_disabled_outlined;
        case MarketLocationStatus.permissionDeniedForever:
          statusText =
              'Quyền vị trí đang bị chặn trong cài đặt thiết bị. Vui lòng chọn chợ thủ công bên dưới.';
          statusColor = renderUi
              ? RenderDesignTokens.errorForeground
              : scheme.error;
          statusBg = RenderDesignTokens.errorSurface;
          statusBorder = RenderDesignTokens.errorBorder;
          statusIcon = Icons.location_disabled_outlined;
        case MarketLocationStatus.timeout:
          statusText =
              'Lấy vị trí quá thời gian chờ. Bạn có thể thử lại hoặc chọn chợ thủ công bên dưới.';
          statusColor = renderUi
              ? RenderDesignTokens.errorForeground
              : scheme.error;
          statusBg = RenderDesignTokens.errorSurface;
          statusBorder = RenderDesignTokens.errorBorder;
          statusIcon = Icons.schedule_outlined;
        case MarketLocationStatus.unavailable:
          statusText =
              'Chưa lấy được vị trí gần đúng lúc này. Vui lòng chọn chợ thủ công bên dưới.';
          statusColor = renderUi
              ? RenderDesignTokens.errorForeground
              : scheme.error;
          statusBg = RenderDesignTokens.errorSurface;
          statusBorder = RenderDesignTokens.errorBorder;
          statusIcon = Icons.error_outline;
      }
    }

    if (renderUi) {
      return Padding(
        padding: const EdgeInsets.only(bottom: RenderDesignTokens.spaceMd),
        child: RenderSurfaceCard(
          key: const ValueKey('nearest_market_panel'),
          backgroundColor: RenderDesignTokens.cardSurface,
          borderColor: RenderDesignTokens.softGreenBorder,
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const RenderSectionHeader(
                title: 'Gợi ý chợ gần bạn',
                icon: Icons.near_me_outlined,
                showDivider: false,
              ),
              const SizedBox(height: 6),
              Text(
                'Dùng vị trí một lần để tính khoảng cách đường chim bay trên máy; không gửi hay lưu tọa độ.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: RenderDesignTokens.inkSecondary,
                ),
              ),
              const SizedBox(height: RenderDesignTokens.spaceMd),
              FilledButton.tonalIcon(
                key: const ValueKey('find_nearest_market'),
                style: FilledButton.styleFrom(
                  backgroundColor: RenderDesignTokens.softGreenSurface,
                  foregroundColor: RenderDesignTokens.deepGreen,
                  side: const BorderSide(
                    color: RenderDesignTokens.softGreenBorder,
                  ),
                ),
                onPressed: _locating ? null : _findNearestMarkets,
                icon: _locating
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: RenderDesignTokens.deepGreen,
                        ),
                      )
                    : const Icon(Icons.my_location_outlined),
                label: Text(_locating ? 'Đang lấy vị trí…' : 'Tìm chợ gần tôi'),
              ),
              if (statusText != null) ...[
                const SizedBox(height: 10),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: statusBg,
                    borderRadius: BorderRadius.circular(
                      RenderDesignTokens.radiusControl,
                    ),
                    border: Border.all(color: statusBorder),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (statusIcon != null) ...[
                          Padding(
                            padding: const EdgeInsets.only(top: 1),
                            child: Icon(
                              statusIcon,
                              size: 17,
                              color: statusColor,
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Expanded(
                          child: Text(
                            statusText,
                            key: const ValueKey('nearest_market_status'),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: statusColor,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DecoratedBox(
        key: const ValueKey('nearest_market_panel'),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.near_me_outlined, size: 20, color: scheme.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Gợi ý chợ gần bạn',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Dùng vị trí một lần để tính khoảng cách đường chim bay trên máy; không gửi hay lưu tọa độ.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.tonalIcon(
                key: const ValueKey('find_nearest_market'),
                onPressed: _locating ? null : _findNearestMarkets,
                icon: _locating
                    ? SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: scheme.onSecondaryContainer,
                        ),
                      )
                    : const Icon(Icons.my_location_outlined),
                label: Text(_locating ? 'Đang lấy vị trí…' : 'Tìm chợ gần tôi'),
              ),
              if (statusText != null) ...[
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (statusIcon != null) ...[
                      Icon(statusIcon, size: 18, color: statusColor),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: Text(
                        statusText,
                        key: const ValueKey('nearest_market_status'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: statusColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMarketCard(
    BuildContext context,
    RankedMarket ranked, {
    required bool renderUi,
  }) {
    final market = ranked.market;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final showDistanceInfo = _hasNearestSuggestion && _locationOrigin != null;
    final isNearest = showDistanceInfo && ranked.isNearest;

    if (renderUi) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: RenderSurfaceCard(
          inkWellKey: ValueKey('market_${market.id}'),
          onTap: () => Navigator.pop<Market>(context, market),
          borderColor: isNearest
              ? RenderDesignTokens.deepGreen
              : RenderDesignTokens.cardBorder,
          borderWidth: isNearest ? 1.5 : 1,
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: isNearest
                      ? RenderDesignTokens.deepGreen
                      : RenderDesignTokens.softGreenSurface,
                  borderRadius: BorderRadius.circular(
                    RenderDesignTokens.radiusControl,
                  ),
                ),
                child: SizedBox(
                  width: 42,
                  height: 42,
                  child: Icon(
                    isNearest ? Icons.near_me : Icons.storefront_outlined,
                    size: 21,
                    color: isNearest
                        ? Colors.white
                        : RenderDesignTokens.deepGreen,
                  ),
                ),
              ),
              const SizedBox(width: RenderDesignTokens.spaceMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      market.name,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: RenderDesignTokens.inkPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 2),
                          child: Icon(
                            Icons.location_on_outlined,
                            size: 14,
                            color: RenderDesignTokens.inkSecondary,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            market.address,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: RenderDesignTokens.inkSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (showDistanceInfo) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (isNearest)
                            const RenderStatusPill(
                              key: ValueKey('nearest_market_badge'),
                              label: 'Gần nhất',
                              icon: Icons.near_me,
                              backgroundColor:
                                  RenderDesignTokens.softGreenSurface,
                              borderColor: RenderDesignTokens.softGreenBorder,
                              foregroundColor: RenderDesignTokens.deepGreenDark,
                              compact: true,
                            ),
                          DecoratedBox(
                            decoration: BoxDecoration(
                              color: ranked.distanceMeters != null
                                  ? RenderDesignTokens.softCreamTint
                                  : RenderDesignTokens.cardSurface,
                              borderRadius: BorderRadius.circular(
                                RenderDesignTokens.radiusPill,
                              ),
                              border: Border.all(
                                color: RenderDesignTokens.cardBorder,
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 3,
                              ),
                              child: Text(
                                ranked.distanceMeters != null
                                    ? '${formatApproxDistance(ranked.distanceMeters!)} (đường chim bay)'
                                    : 'Chưa có tọa độ · vẫn chọn được',
                                key: ValueKey('market_distance_${market.id}'),
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: ranked.distanceMeters != null
                                      ? RenderDesignTokens.deepGreenDark
                                      : RenderDesignTokens.inkSecondary,
                                  fontWeight: FontWeight.w600,
                                  fontFeatures:
                                      RenderDesignTokens.tabularFigures,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: RenderDesignTokens.spaceSm),
              const Padding(
                padding: EdgeInsets.only(top: 8),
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

    return Card(
      elevation: isNearest ? 1 : null,
      shape: isNearest
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: scheme.primary, width: 1.5),
            )
          : null,
      child: ListTile(
        key: ValueKey('market_${market.id}'),
        contentPadding: const EdgeInsets.all(16),
        leading: Icon(
          isNearest ? Icons.near_me : Icons.storefront_outlined,
          color: scheme.primary,
        ),
        title: Text(market.name),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(market.address),
            if (showDistanceInfo) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (isNearest)
                    DecoratedBox(
                      key: const ValueKey('nearest_market_badge'),
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 3,
                        ),
                        child: Text(
                          'Gần nhất',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.onPrimaryContainer,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  Text(
                    ranked.distanceMeters != null
                        ? '${formatApproxDistance(ranked.distanceMeters!)} (đường chim bay)'
                        : 'Chưa có tọa độ · vẫn chọn được',
                    key: ValueKey('market_distance_${market.id}'),
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: ranked.distanceMeters != null
                          ? scheme.primary
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.pop<Market>(context, market),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final renderUi = _service.isHttp && AppTheme.isRenderTheme(context);
    final hasApiCart =
        _service.isHttp &&
        CartScope.maybeOfTransport(context, _service.transport) != null;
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
                  if (!renderUi)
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
                                  child: Text(
                                    'Lỗi lần đầu, thử lại thành công',
                                  ),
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
                            renderUi: renderUi,
                          );
                        }
                        final markets = snapshot.data ?? const <Market>[];
                        if (markets.isEmpty) {
                          return _message(
                            _service.isHttp
                                ? 'Chưa có chợ đang hoạt động.'
                                : 'Chưa có chợ trong dữ liệu mẫu.',
                            renderUi: renderUi,
                          );
                        }
                        final ranked =
                            _hasNearestSuggestion && _locationOrigin != null
                            ? rankMarketsByDistance(markets, _locationOrigin!)
                            : [
                                for (final market in markets)
                                  RankedMarket(market: market),
                              ];
                        final showPanel = _hasNearestSuggestion;
                        final leadingCount =
                            (renderUi ? 1 : 0) + (showPanel ? 1 : 0);
                        return ListView.builder(
                          key: const ValueKey('market_list'),
                          physics: _service.isHttp
                              ? const AlwaysScrollableScrollPhysics()
                              : null,
                          padding: EdgeInsets.fromLTRB(
                            16,
                            renderUi ? 12 : 0,
                            16,
                            16,
                          ),
                          itemCount: ranked.length + leadingCount,
                          itemBuilder: (context, index) {
                            if (renderUi && index == 0) {
                              return Padding(
                                padding: const EdgeInsets.only(
                                  bottom: RenderDesignTokens.spaceMd,
                                ),
                                child: RenderInfoBanner(
                                  icon: Icons.storefront_outlined,
                                  message: hasApiCart
                                      ? 'Chọn chợ đang hoạt động để xem khu vực, gian hàng và đặt mua trong phiên hiện tại.'
                                      : 'Danh mục chỉ đọc. Giỏ hàng và đơn demo được giữ riêng.',
                                ),
                              );
                            }
                            final panelIndex = renderUi ? 1 : 0;
                            if (showPanel && index == panelIndex) {
                              return _buildNearestPanel(
                                context,
                                ranked,
                                renderUi: renderUi,
                              );
                            }
                            final entry = ranked[index - leadingCount];
                            return _buildMarketCard(
                              context,
                              entry,
                              renderUi: renderUi,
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
