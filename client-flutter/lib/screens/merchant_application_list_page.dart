import 'dart:async';

import 'package:flutter/material.dart';

import '../models/catalog_failure.dart';
import '../models/stall_application.dart';
import '../services/catalog_http_client.dart';
import '../services/catalog_services.dart';
import '../services/merchant_stall_application_service.dart';
import '../theme/app_theme.dart';
import '../widgets/customer_order_widgets.dart';
import '../widgets/render_skeletons.dart';
import '../widgets/render_ui_surfaces.dart';
import 'merchant_application_detail_page.dart';
import 'merchant_application_form_page.dart';

enum _MerchantApplicationFilter {
  all('Tất cả', null),
  pending('Chờ duyệt', 'pending'),
  approved('Đã duyệt', 'approved'),
  rejected('Từ chối', 'rejected');

  const _MerchantApplicationFilter(this.label, this.statusQuery);

  final String label;
  final String? statusQuery;
}

/// Danh sách hồ sơ mở sạp của tiểu thương và lối mở form gửi hồ sơ mới.
class MerchantApplicationListPage extends StatefulWidget {
  const MerchantApplicationListPage({
    super.key,
    required this.service,
    required this.markets,
    required this.directory,
    required this.transport,
    this.pageSize = 20,
    this.embedded = false,
  });

  final MerchantStallApplicationService service;
  final HttpMarketService markets;
  final HttpMarketDirectoryService directory;
  final CatalogHttpClient transport;
  final int pageSize;
  final bool embedded;

  @override
  State<MerchantApplicationListPage> createState() =>
      _MerchantApplicationListPageState();
}

class _MerchantApplicationListPageState
    extends State<MerchantApplicationListPage> {
  final _tabScrollController = ScrollController(keepScrollOffset: false);
  int _generation = 0;
  bool _loading = true;
  bool _refreshing = false;
  bool _loadingMore = false;
  bool _openingSubPage = false;
  bool _sessionBlocked = false;

  Future<void>? _activeLoad;
  Future<void>? _activeRefresh;

  _MerchantApplicationFilter _filter = _MerchantApplicationFilter.all;
  List<StallApplication>? _applications;
  int _page = 0;
  int _limit = 20;
  int _total = 0;
  int _totalPages = 0;
  String? _loadError;
  String? _moreError;

  bool get _hasAccess => !_sessionBlocked && widget.transport.hasAccess;

  bool get _hasNext =>
      _applications != null && _totalPages > 0 && _page < _totalPages;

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
  void didUpdateWidget(covariant MerchantApplicationListPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.transport != widget.transport) {
      oldWidget.transport.session.removeListener(_onSessionChanged);
      widget.transport.session.addListener(_onSessionChanged);
    }
    if (oldWidget.service != widget.service ||
        oldWidget.transport != widget.transport ||
        oldWidget.pageSize != widget.pageSize) {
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
    _tabScrollController.dispose();
    widget.transport.session.removeListener(_onSessionChanged);
    _applications = null;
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
      _refreshing = false;
      _loadingMore = false;
      _applications = null;
      _page = 0;
      _total = 0;
      _totalPages = 0;
      _loadError = null;
      _moreError = null;
    });
  }

  void _startInitialLoad() {
    final generation = ++_generation;
    _activeRefresh = null;
    _loading = true;
    _refreshing = false;
    _loadingMore = false;
    _applications = null;
    _page = 0;
    _limit = widget.pageSize;
    _total = 0;
    _totalPages = 0;
    _loadError = null;
    _moreError = null;
    final request = _fetchFirstPage(generation, _filter.statusQuery);
    _activeLoad = request;
    unawaited(request);
  }

  void _selectFilter(_MerchantApplicationFilter next) {
    if (next == _filter || !_hasAccess) return;
    setState(() {
      _filter = next;
      _startInitialLoad();
    });
  }

  Future<void> _fetchFirstPage(int generation, String? status) async {
    try {
      final result = await widget.service.getMyApplications(
        page: 1,
        limit: widget.pageSize,
        status: status,
      );
      if (!mounted || generation != _generation || !_hasAccess) return;
      setState(() {
        _applications = result.items;
        _page = result.page;
        _limit = result.limit;
        _total = result.total;
        _totalPages = result.totalPages;
        _loading = false;
        _loadError = null;
        _moreError = null;
      });
    } catch (error) {
      if (!mounted || generation != _generation) return;
      if (!_hasAccess || isOrderSessionFailure(error)) {
        _clearOnAccessLoss();
        return;
      }
      setState(() {
        _loading = false;
        _loadError = 'Không tải được danh sách hồ sơ mở sạp. Vui lòng thử lại.';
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
    setState(() {
      _refreshing = true;
      _loadingMore = false;
    });
    final request = _runRefresh(generation, _filter.statusQuery);
    _activeRefresh = request;
    return request;
  }

  Future<void> _runRefresh(int generation, String? status) async {
    try {
      final result = await widget.service.getMyApplications(
        page: 1,
        limit: widget.pageSize,
        status: status,
      );
      if (!mounted || generation != _generation || !_hasAccess) return;
      setState(() {
        _applications = result.items;
        _page = result.page;
        _limit = result.limit;
        _total = result.total;
        _totalPages = result.totalPages;
        _loading = false;
        _loadError = null;
        _moreError = null;
      });
    } catch (error) {
      if (!mounted || generation != _generation) return;
      if (!_hasAccess || isOrderSessionFailure(error)) {
        _clearOnAccessLoss();
        return;
      }
      if (_applications != null && canKeepOrderData(error)) {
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
          _applications = null;
          _loadError =
              'Không tải được danh sách hồ sơ mở sạp. Vui lòng thử lại.';
        });
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _refreshing = false);
        _activeRefresh = null;
      }
    }
  }

  Future<void> _loadMore() async {
    if (_loading ||
        _refreshing ||
        _loadingMore ||
        !_hasNext ||
        !_hasAccess ||
        _applications == null) {
      return;
    }
    final generation = _generation;
    final existing = _applications!;
    final nextPage = _page + 1;
    final expectedTotal = _total;
    final expectedLimit = _limit;
    final status = _filter.statusQuery;

    setState(() {
      _loadingMore = true;
      _moreError = null;
    });

    try {
      final result = await widget.service.getMyApplications(
        page: nextPage,
        limit: expectedLimit,
        status: status,
      );
      if (!mounted || generation != _generation || !_hasAccess) return;

      final existingIds = {for (final app in existing) app.id};
      if (result.total != expectedTotal ||
          result.limit != expectedLimit ||
          result.items.isEmpty ||
          result.items.any((app) => existingIds.contains(app.id))) {
        throw CatalogFailure.invalid;
      }

      setState(() {
        _applications = [...existing, ...result.items];
        _page = result.page;
        _limit = result.limit;
        _total = result.total;
        _totalPages = result.totalPages;
        _moreError = null;
      });
    } catch (error) {
      if (!mounted || generation != _generation) return;
      if (!_hasAccess || isOrderSessionFailure(error)) {
        _clearOnAccessLoss();
        return;
      }
      setState(() {
        _moreError =
            'Không tải được trang tiếp theo. Kéo để làm mới hoặc thử tải thêm.';
      });
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loadingMore = false);
      }
    }
  }

  Future<void> _openNewApplication() async {
    if (_openingSubPage || !_hasAccess) return;
    _openingSubPage = true;
    try {
      final created = await Navigator.push<StallApplication>(
        context,
        MaterialPageRoute<StallApplication>(
          builder: (_) => MerchantApplicationFormPage(
            service: widget.service,
            markets: widget.markets,
            directory: widget.directory,
            transport: widget.transport,
          ),
        ),
      );
      if (!mounted || created == null || !_hasAccess) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'Đã gửi hồ sơ "${created.requestedStallName}". Ban quản lý sẽ xem xét và gán vị trí sạp.',
            ),
          ),
        );
      if (_filter != _MerchantApplicationFilter.all &&
          _filter != _MerchantApplicationFilter.pending) {
        setState(() {
          _filter = _MerchantApplicationFilter.all;
          _startInitialLoad();
        });
      } else {
        unawaited(_refresh());
      }
    } finally {
      _openingSubPage = false;
    }
  }

  Future<void> _openDetail(StallApplication app) async {
    if (_openingSubPage || !_hasAccess) return;
    _openingSubPage = true;
    try {
      await Navigator.push<void>(
        context,
        MaterialPageRoute<void>(
          builder: (_) => MerchantApplicationDetailPage(
            applicationId: app.id,
            service: widget.service,
            transport: widget.transport,
          ),
        ),
      );
    } finally {
      _openingSubPage = false;
    }
  }

  Widget _buildFilterBar(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      key: const ValueKey('merchant_app_tabs'),
      color: RenderDesignTokens.cardSurface,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(
            bottom: BorderSide(color: RenderDesignTokens.hairlineDivider),
          ),
        ),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: SizedBox(
              width: double.infinity,
              child: SingleChildScrollView(
                controller: _tabScrollController,
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (
                      var i = 0;
                      i < _MerchantApplicationFilter.values.length;
                      i++
                    ) ...[
                      if (i > 0) const SizedBox(width: 8),
                      Builder(
                        builder: (context) {
                          final filter = _MerchantApplicationFilter.values[i];
                          final selected = _filter == filter;
                          return Material(
                            color: selected
                                ? RenderDesignTokens.deepGreen
                                : RenderDesignTokens.softCreamTint,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                RenderDesignTokens.radiusPill,
                              ),
                              side: BorderSide(
                                color: selected
                                    ? RenderDesignTokens.deepGreen
                                    : RenderDesignTokens.cardBorder,
                              ),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              key: ValueKey('merchant_filter_${filter.name}'),
                              onTap: () => _selectFilter(filter),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minHeight: 40,
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 8,
                                  ),
                                  child: Center(
                                    child: Text(
                                      filter.label,
                                      maxLines: 1,
                                      softWrap: false,
                                      style: theme.textTheme.labelMedium
                                          ?.copyWith(
                                            color: selected
                                                ? Colors.white
                                                : RenderDesignTokens.inkPrimary,
                                            fontWeight: selected
                                                ? FontWeight.w700
                                                : FontWeight.w600,
                                          ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCreateBanner(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: RenderSurfaceCard(
        borderColor: RenderDesignTokens.softGreenBorder,
        backgroundColor: RenderDesignTokens.softGreenSurface,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Đăng ký mở gian hàng mới',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                color: RenderDesignTokens.deepGreenDark,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Gửi hồ sơ chưa gán vị trí sạp. Ban quản lý sẽ xem xét và gán ô sạp trống khi duyệt.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: RenderDesignTokens.inkSecondary,
              ),
            ),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                key: const ValueKey('merchant_open_new_application'),
                onPressed: _hasAccess
                    ? () => unawaited(_openNewApplication())
                    : null,
                icon: const Icon(Icons.add_business_outlined, size: 18),
                label: const Text('Gửi hồ sơ mở sạp'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildApplicationCard(BuildContext context, StallApplication app) {
    final theme = Theme.of(context);
    final visual = resolveApplicationStatusVisual(app.status);
    final shortCode = formatShortOrderCode(app.id);

    return RenderSurfaceCard(
      onTap: () => unawaited(_openDetail(app)),
      inkWellKey: ValueKey('merchant_app_${app.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: RenderDesignTokens.softCreamTint,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: RenderDesignTokens.cardBorder),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  child: Text(
                    shortCode,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: RenderDesignTokens.deepGreenDark,
                      fontWeight: FontWeight.w700,
                      fontFeatures: RenderDesignTokens.tabularFigures,
                    ),
                  ),
                ),
              ),
              CustomerOrderPillBadge(visual: visual),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            app.requestedStallName,
            style: theme.textTheme.titleMedium?.copyWith(
              color: RenderDesignTokens.inkPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 1),
                child: Icon(
                  Icons.storefront_outlined,
                  size: 16,
                  color: RenderDesignTokens.deepGreen,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  [
                    app.marketName ?? app.marketId,
                    if (app.areaName != null) app.areaName!,
                  ].join(' · '),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: RenderDesignTokens.inkSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            app.stallCode != null
                ? 'Vị trí sạp đã gán: ${app.stallCode}'
                : 'Chưa gán vị trí sạp',
            style: theme.textTheme.bodySmall?.copyWith(
              color: app.stallCode != null
                  ? RenderDesignTokens.deepGreen
                  : RenderDesignTokens.inkSecondary,
              fontWeight: app.stallCode != null
                  ? FontWeight.w600
                  : FontWeight.w400,
            ),
          ),
          if (app.status == 'rejected' && app.adminNote != null) ...[
            const SizedBox(height: 8),
            DecoratedBox(
              decoration: BoxDecoration(
                color: RenderDesignTokens.errorSurface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: RenderDesignTokens.errorBorder),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                child: Text(
                  'Lý do từ chối: ${app.adminNote!}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: RenderDesignTokens.errorForeground,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Divider(
              height: 1,
              thickness: 1,
              color: RenderDesignTokens.hairlineDivider,
            ),
          ),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Gửi lúc: ${formatOrderDateTime(app.createdAt)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: RenderDesignTokens.inkSecondary,
                    fontFeatures: RenderDesignTokens.tabularFigures,
                  ),
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: RenderDesignTokens.deepGreen,
              ),
            ],
          ),
        ],
      ),
    );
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

  Widget _buildFooter(BuildContext context, int loadedCount) {
    final theme = Theme.of(context);
    if (_hasNext) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(0, 8, 0, 20),
        child: Column(
          children: [
            if (_moreError != null) ...[
              RenderInfoBanner(
                icon: Icons.error_outline,
                message: _moreError!,
                backgroundColor: RenderDesignTokens.errorSurface,
                borderColor: RenderDesignTokens.errorBorder,
                iconColor: RenderDesignTokens.errorForeground,
                textColor: RenderDesignTokens.errorForeground,
              ),
              const SizedBox(height: 10),
            ],
            if (_loadingMore)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: RenderDesignTokens.deepGreen,
                ),
              )
            else
              OutlinedButton.icon(
                key: const ValueKey('merchant_apps_load_more'),
                onPressed: _refreshing ? null : _loadMore,
                icon: const Icon(Icons.expand_more_rounded),
                label: Text(
                  _moreError == null ? 'Tải thêm hồ sơ' : 'Thử tải thêm',
                ),
              ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 8, 0, 24),
      child: Center(
        child: Text(
          'Bạn đã xem hết $loadedCount hồ sơ',
          style: theme.textTheme.bodySmall?.copyWith(
            color: RenderDesignTokens.inkSecondary,
            fontFeatures: RenderDesignTokens.tabularFigures,
          ),
        ),
      ),
    );
  }

  Widget _buildContent(BuildContext context) {
    if (_loading && _applications == null) {
      return const SingleChildScrollView(
        physics: AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(16, 16, 16, 24),
        child: RenderOrderListSkeleton(),
      );
    }

    if (_loadError != null && _applications == null) {
      return _buildScrollablePlaceholder(
        CustomerOrderStateView(
          icon: Icons.cloud_off_outlined,
          iconBackground: RenderDesignTokens.errorSurface,
          iconColor: RenderDesignTokens.errorForeground,
          title: 'Chưa tải được hồ sơ mở sạp',
          message: _loadError!,
          action: FilledButton.icon(
            key: const ValueKey('merchant_apps_retry'),
            onPressed: _retry,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Thử lại'),
          ),
        ),
      );
    }

    final apps = _applications ?? const <StallApplication>[];
    if (apps.isEmpty) {
      return _buildScrollablePlaceholder(
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildCreateBanner(context),
            CustomerOrderStateView(
              key: const ValueKey('merchant_apps_empty_state'),
              icon: Icons.assignment_outlined,
              iconBackground: RenderDesignTokens.softGreenSurface,
              iconColor: RenderDesignTokens.deepGreen,
              title: _filter == _MerchantApplicationFilter.all
                  ? 'Bạn chưa có hồ sơ mở sạp nào'
                  : 'Chưa có hồ sơ ở mục "${_filter.label}"',
              message: _filter == _MerchantApplicationFilter.all
                  ? 'Nhấn Gửi hồ sơ mở sạp để đăng ký kinh doanh tại chợ.'
                  : 'Bạn có thể kéo xuống để làm mới hoặc chuyển về mục Tất cả.',
              action: Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  if (_filter != _MerchantApplicationFilter.all)
                    OutlinedButton(
                      key: const ValueKey('merchant_apps_view_all'),
                      onPressed: () =>
                          _selectFilter(_MerchantApplicationFilter.all),
                      child: const Text('Xem tất cả'),
                    ),
                  OutlinedButton.icon(
                    key: const ValueKey('merchant_apps_empty_refresh'),
                    onPressed: _refreshing ? null : () => unawaited(_refresh()),
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Tải lại'),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      key: const ValueKey('merchant_app_list'),
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      itemCount: apps.length + 2,
      itemBuilder: (context, index) {
        if (index == 0) return _buildCreateBanner(context);
        if (index == apps.length + 1) return _buildFooter(context, apps.length);
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: _buildApplicationCard(context, apps[index - 1]),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final content = Column(
      children: [
        _buildFilterBar(context),
        Expanded(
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
      ],
    );

    if (widget.embedded) {
      return ListenableBuilder(
        listenable: widget.transport.session,
        builder: (context, _) {
          if (_sessionBlocked || !widget.transport.hasAccess) {
            return const SizedBox.shrink();
          }
          return ColoredBox(
            color: RenderDesignTokens.creamBackground,
            child: SafeArea(top: false, child: content),
          );
        },
      );
    }

    return CustomerOrderAccessBoundary(
      transport: widget.transport,
      blocked: _sessionBlocked,
      title: 'Hồ sơ mở sạp',
      child: Scaffold(
        backgroundColor: RenderDesignTokens.creamBackground,
        appBar: buildCustomerOrderAppBar('Hồ sơ mở sạp'),
        body: SafeArea(child: content),
      ),
    );
  }
}
