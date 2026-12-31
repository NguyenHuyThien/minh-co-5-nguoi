import 'dart:async';

import 'package:flutter/material.dart';

import '../models/stall_application.dart';
import '../services/catalog_http_client.dart';
import '../services/merchant_stall_application_service.dart';
import '../theme/app_theme.dart';
import '../widgets/customer_order_widgets.dart';
import '../widgets/render_skeletons.dart';
import '../widgets/render_ui_surfaces.dart';

OrderBadgeVisual resolveApplicationStatusVisual(String rawStatus) {
  switch (rawStatus.trim().toLowerCase()) {
    case 'pending':
      return const OrderBadgeVisual(
        label: 'Chờ duyệt',
        background: RenderDesignTokens.warningSurface,
        border: RenderDesignTokens.warningBorder,
        foreground: RenderDesignTokens.warningForeground,
        icon: Icons.hourglass_top_rounded,
      );
    case 'approved':
      return const OrderBadgeVisual(
        label: 'Đã duyệt',
        background: RenderDesignTokens.softGreenSurface,
        border: RenderDesignTokens.softGreenBorder,
        foreground: RenderDesignTokens.deepGreen,
        icon: Icons.check_circle_outline,
      );
    case 'rejected':
      return const OrderBadgeVisual(
        label: 'Bị từ chối',
        background: RenderDesignTokens.errorSurface,
        border: RenderDesignTokens.errorBorder,
        foreground: RenderDesignTokens.errorForeground,
        icon: Icons.cancel_outlined,
      );
    default:
      return OrderBadgeVisual(
        label: rawStatus.trim().isEmpty ? 'Chưa rõ' : rawStatus.trim(),
        background: RenderDesignTokens.softCreamTint,
        border: RenderDesignTokens.cardBorder,
        foreground: RenderDesignTokens.inkSecondary,
        icon: Icons.info_outline,
      );
  }
}

/// Chi tiết một hồ sơ mở sạp của tiểu thương (`GET /api/stall-applications/mine/:id`).
class MerchantApplicationDetailPage extends StatefulWidget {
  const MerchantApplicationDetailPage({
    super.key,
    required this.applicationId,
    required this.service,
    required this.transport,
  });

  final String applicationId;
  final MerchantStallApplicationService service;
  final CatalogHttpClient transport;

  @override
  State<MerchantApplicationDetailPage> createState() =>
      _MerchantApplicationDetailPageState();
}

class _MerchantApplicationDetailPageState
    extends State<MerchantApplicationDetailPage> {
  int _generation = 0;
  bool _loading = true;
  bool _sessionBlocked = false;
  Future<void>? _activeLoad;
  Future<void>? _activeRefresh;
  StallApplication? _application;
  String? _error;

  bool get _hasAccess => !_sessionBlocked && widget.transport.hasAccess;

  @override
  void initState() {
    super.initState();
    widget.transport.session.addListener(_onSessionChanged);
    if (_hasAccess) {
      _startInitialLoad();
    } else {
      _loading = false;
    }
  }

  @override
  void didUpdateWidget(covariant MerchantApplicationDetailPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.transport != widget.transport) {
      oldWidget.transport.session.removeListener(_onSessionChanged);
      widget.transport.session.addListener(_onSessionChanged);
    }
    if (oldWidget.applicationId != widget.applicationId ||
        oldWidget.service != widget.service ||
        oldWidget.transport != widget.transport) {
      _sessionBlocked = false;
      _activeRefresh = null;
      if (_hasAccess) {
        _startInitialLoad();
      } else {
        _clearOnAccessLoss();
      }
    }
  }

  @override
  void dispose() {
    _generation++;
    _activeLoad = null;
    _activeRefresh = null;
    widget.transport.session.removeListener(_onSessionChanged);
    _application = null;
    super.dispose();
  }

  void _onSessionChanged() {
    if (!mounted) return;
    if (!_sessionBlocked && !widget.transport.hasAccess) {
      _clearOnAccessLoss();
    }
  }

  void _clearOnAccessLoss() {
    _generation++;
    _activeLoad = null;
    _activeRefresh = null;
    if (!mounted) return;
    setState(() {
      _sessionBlocked = true;
      _loading = false;
      _application = null;
      _error = null;
    });
  }

  void _startInitialLoad() {
    final generation = ++_generation;
    _activeRefresh = null;
    _loading = true;
    _application = null;
    _error = null;
    final request = _fetchDetail(generation);
    _activeLoad = request;
    unawaited(request);
  }

  Future<void> _fetchDetail(int generation) async {
    try {
      final app = await widget.service.getMyApplicationDetail(
        widget.applicationId,
      );
      if (!mounted || generation != _generation || !_hasAccess) return;
      setState(() {
        _application = app;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted || generation != _generation) return;
      if (!_hasAccess || isOrderSessionFailure(error)) {
        _clearOnAccessLoss();
        return;
      }
      setState(() {
        _loading = false;
        _error = 'Không tải được chi tiết hồ sơ mở sạp. Vui lòng thử lại.';
      });
    } finally {
      if (mounted && generation == _generation) {
        _activeLoad = null;
      }
    }
  }

  void _retry() {
    if (!_hasAccess || _loading) return;
    setState(_startInitialLoad);
  }

  Future<void> _refresh() {
    if (!_hasAccess) return Future<void>.value();
    if (_activeRefresh != null) return _activeRefresh!;
    if (_loading && _activeLoad != null) return _activeLoad!;

    final generation = ++_generation;
    final request = _runRefresh(generation);
    _activeRefresh = request;
    return request;
  }

  Future<void> _runRefresh(int generation) async {
    try {
      final app = await widget.service.getMyApplicationDetail(
        widget.applicationId,
      );
      if (!mounted || generation != _generation || !_hasAccess) return;
      setState(() {
        _application = app;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted || generation != _generation) return;
      if (!_hasAccess || isOrderSessionFailure(error)) {
        _clearOnAccessLoss();
        return;
      }
      if (_application != null && canKeepOrderData(error)) {
        if (ModalRoute.of(context)?.isCurrent ?? true) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              const SnackBar(
                content: Text('Chưa thể cập nhật hồ sơ. Kéo xuống để thử lại.'),
              ),
            );
        }
      } else {
        setState(() {
          _loading = false;
          _application = null;
          _error = 'Không tải được chi tiết hồ sơ mở sạp. Vui lòng thử lại.';
        });
      }
    } finally {
      if (mounted && generation == _generation) {
        _activeRefresh = null;
      }
    }
  }

  Widget _buildScrollablePlaceholder(Widget child) => LayoutBuilder(
    builder: (context, constraints) => SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: constraints.maxHeight > 40
              ? constraints.maxHeight - 40
              : 0,
        ),
        child: Center(child: child),
      ),
    ),
  );

  Widget _buildContent(BuildContext context) {
    if (_loading && _application == null) {
      return const SingleChildScrollView(
        physics: AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(16, 16, 16, 24),
        child: RenderOrderDetailSkeleton(),
      );
    }

    if (_error != null && _application == null) {
      return _buildScrollablePlaceholder(
        CustomerOrderStateView(
          icon: Icons.cloud_off_outlined,
          iconBackground: RenderDesignTokens.errorSurface,
          iconColor: RenderDesignTokens.errorForeground,
          title: 'Chưa tải được chi tiết hồ sơ',
          message: _error!,
          action: FilledButton.icon(
            key: const ValueKey('merchant_app_detail_retry'),
            onPressed: _retry,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Thử lại'),
          ),
        ),
      );
    }

    final app = _application;
    if (app == null) return const SizedBox.shrink();
    final visual = resolveApplicationStatusVisual(app.status);
    final shortCode = formatShortOrderCode(app.id);
    final theme = Theme.of(context);

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: [
        RenderSurfaceCard(
          key: const ValueKey('merchant_app_summary_card'),
          padding: EdgeInsets.zero,
          borderRadius: RenderDesignTokens.radiusDialog,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DecoratedBox(
                decoration: const BoxDecoration(
                  color: RenderDesignTokens.softGreenSurface,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(17)),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'Hồ sơ $shortCode',
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: RenderDesignTokens.deepGreenDark,
                              fontWeight: FontWeight.w700,
                              fontFeatures: RenderDesignTokens.tabularFigures,
                            ),
                          ),
                          CustomerOrderPillBadge(visual: visual),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        app.requestedStallName,
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: RenderDesignTokens.inkPrimary,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    CustomerOrderInfoRow(
                      icon: Icons.storefront_outlined,
                      label: 'Chợ đăng ký',
                      value: app.marketName ?? app.marketId,
                    ),
                    CustomerOrderInfoRow(
                      icon: Icons.category_outlined,
                      label: 'Khu vực',
                      value: app.areaName ?? app.areaId,
                    ),
                    CustomerOrderInfoRow(
                      icon: Icons.place_outlined,
                      label: 'Vị trí sạp',
                      value: app.stallCode != null
                          ? 'Mã sạp ${app.stallCode}'
                          : 'Chưa gán vị trí sạp (Ban quản lý sẽ gán khi duyệt)',
                    ),
                    if (app.contactPhone != null)
                      CustomerOrderInfoRow(
                        icon: Icons.phone_outlined,
                        label: 'Số điện thoại liên hệ',
                        value: app.contactPhone!,
                        tabular: true,
                      ),
                    if (app.businessDescription != null)
                      CustomerOrderInfoRow(
                        icon: Icons.description_outlined,
                        label: 'Mô tả kinh doanh',
                        value: app.businessDescription!,
                      ),
                    CustomerOrderInfoRow(
                      icon: Icons.event_note_outlined,
                      label: 'Ngày gửi hồ sơ',
                      value: formatOrderDateTime(
                        app.createdAt,
                        showTimezone: true,
                      ),
                      tabular: true,
                    ),
                    if (app.reviewedAt != null)
                      CustomerOrderInfoRow(
                        icon: Icons.fact_check_outlined,
                        label: 'Thời điểm xét duyệt',
                        value: formatOrderDateTime(
                          app.reviewedAt!,
                          showTimezone: true,
                        ),
                        tabular: true,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (app.status == 'rejected' && app.adminNote != null) ...[
          const SizedBox(height: 12),
          RenderSurfaceCard(
            key: const ValueKey('merchant_app_rejection_reason'),
            backgroundColor: RenderDesignTokens.errorSurface,
            borderColor: RenderDesignTokens.errorBorder,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const RenderSectionHeader(
                  title: 'Lý do từ chối từ Ban quản lý',
                  icon: Icons.report_outlined,
                  showDivider: false,
                ),
                const SizedBox(height: 8),
                Text(
                  app.adminNote!,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: RenderDesignTokens.errorForeground,
                    fontWeight: FontWeight.w600,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ] else if (app.status == 'pending') ...[
          const SizedBox(height: 12),
          const RenderInfoBanner(
            icon: Icons.hourglass_bottom_rounded,
            backgroundColor: RenderDesignTokens.warningSurface,
            borderColor: RenderDesignTokens.warningBorder,
            iconColor: RenderDesignTokens.warningForeground,
            textColor: RenderDesignTokens.warningForeground,
            message:
                'Hồ sơ đang chờ Ban quản lý xem xét và gán vị trí sạp trống phù hợp. Kéo xuống để cập nhật kết quả mới nhất.',
          ),
        ] else if (app.status == 'approved') ...[
          const SizedBox(height: 12),
          RenderInfoBanner(
            icon: Icons.verified_outlined,
            message: app.stallCode != null
                ? 'Hồ sơ đã được duyệt với mã sạp ${app.stallCode}.'
                : 'Hồ sơ mở sạp của bạn đã được Ban quản lý phê duyệt.',
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return CustomerOrderAccessBoundary(
      transport: widget.transport,
      blocked: _sessionBlocked,
      title: 'Chi tiết hồ sơ mở sạp',
      child: Scaffold(
        backgroundColor: RenderDesignTokens.creamBackground,
        appBar: buildCustomerOrderAppBar(
          'Chi tiết hồ sơ mở sạp',
          actions: [
            IconButton(
              key: const ValueKey('merchant_app_detail_refresh'),
              tooltip: 'Tải lại',
              onPressed: _loading ? null : () => unawaited(_refresh()),
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: RefreshIndicator(
                color: RenderDesignTokens.deepGreen,
                backgroundColor: RenderDesignTokens.cardSurface,
                onRefresh: _refresh,
                child: _buildContent(context),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
