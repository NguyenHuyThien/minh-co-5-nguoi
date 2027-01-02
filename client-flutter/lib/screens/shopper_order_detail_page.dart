import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../models/api_order.dart';
import '../services/catalog_http_client.dart';
import '../services/shopper_order_service.dart';
import '../theme/app_theme.dart';
import '../widgets/customer_order_widgets.dart';
import '../widgets/render_skeletons.dart';
import '../widgets/render_ui_surfaces.dart';

/// Màn chi tiết đơn hàng được giao cho người đi chợ hộ:
/// xem thông tin người nhận, danh sách món theo sạp, lịch sử và cập nhật tuần tự
/// `Đang đi chợ` (`shopping`) → `Đang giao` (`delivering`) → `Đã giao` (`delivered`).
class ShopperOrderDetailPage extends StatefulWidget {
  const ShopperOrderDetailPage({
    super.key,
    required this.orderId,
    required this.service,
    required this.transport,
  });

  final String orderId;
  final ShopperOrderService service;
  final CatalogHttpClient transport;

  @override
  State<ShopperOrderDetailPage> createState() => _ShopperOrderDetailPageState();
}

class _ShopperOrderDetailPageState extends State<ShopperOrderDetailPage> {
  final _noteController = TextEditingController();
  int _generation = 0;
  bool _loading = true;
  bool _refreshing = false;
  bool _updating = false;
  bool _needsReloadAfterConflict = false;
  bool _confirmDialogOpen = false;
  bool _sessionBlocked = false;
  bool _hasUpdated = false;

  Future<void>? _activeLoad;
  Future<bool>? _activeRefresh;
  BuildContext? _confirmDialogContext;
  ModalRoute<dynamic>? _confirmDialogRoute;
  String? _confirmDialogExpectedStatus;
  String? _confirmDialogTargetStatus;

  OrderReadDetail? _detail;
  String? _error;
  String? _updateError;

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
  void didUpdateWidget(covariant ShopperOrderDetailPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.transport != widget.transport) {
      oldWidget.transport.session.removeListener(_onSessionChanged);
      widget.transport.session.addListener(_onSessionChanged);
    }
    if (oldWidget.orderId != widget.orderId ||
        oldWidget.service != widget.service ||
        oldWidget.transport != widget.transport) {
      _dismissConfirmDialog();
      _sessionBlocked = false;
      _activeRefresh = null;
      _refreshing = false;
      _updating = false;
      _needsReloadAfterConflict = false;
      _updateError = null;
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
    _confirmDialogOpen = false;
    _confirmDialogContext = null;
    _confirmDialogRoute = null;
    _confirmDialogExpectedStatus = null;
    _confirmDialogTargetStatus = null;
    _noteController.dispose();
    widget.transport.session.removeListener(_onSessionChanged);
    _detail = null;
    super.dispose();
  }

  void _dismissConfirmDialog() {
    final route = _confirmDialogRoute;
    final dialogContext = _confirmDialogContext;
    _confirmDialogRoute = null;
    _confirmDialogContext = null;
    _confirmDialogExpectedStatus = null;
    _confirmDialogTargetStatus = null;
    if (route == null || !route.isActive) return;
    void close() {
      if (!route.isActive) return;
      if (route.isCurrent && dialogContext != null && dialogContext.mounted) {
        Navigator.of(dialogContext).pop(false);
      } else if (route.navigator != null && route.navigator!.mounted) {
        route.navigator!.removeRoute(route);
      }
    }

    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) => close());
    } else {
      close();
    }
  }

  void _dismissConfirmDialogIfInvalid(ApiOrder order) {
    if (!_confirmDialogOpen) return;
    final currentStatus = order.status.trim().toLowerCase();
    final nextTarget = ShopperOrderService.nextTransitionFor(
      order.status,
    )?.targetStatus;
    if (order.manualReviewRequired ||
        currentStatus != _confirmDialogExpectedStatus ||
        nextTarget != _confirmDialogTargetStatus) {
      _dismissConfirmDialog();
    }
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
    _dismissConfirmDialog();
    if (!mounted) return;
    setState(() {
      _sessionBlocked = true;
      _loading = false;
      _refreshing = false;
      _updating = false;
      _needsReloadAfterConflict = false;
      _detail = null;
      _error = null;
      _updateError = null;
    });
  }

  void _startInitialLoad() {
    final generation = ++_generation;
    _activeRefresh = null;
    _loading = true;
    _refreshing = false;
    _needsReloadAfterConflict = false;
    _detail = null;
    _error = null;
    _updateError = null;
    final request = _fetchDetail(generation);
    _activeLoad = request;
    unawaited(request);
  }

  Future<void> _fetchDetail(int generation) async {
    try {
      final detail = await widget.service.getAssignedOrderDetail(
        widget.orderId,
      );
      if (!mounted || generation != _generation || !_hasAccess) return;
      setState(() {
        _detail = detail;
        _loading = false;
        _needsReloadAfterConflict = false;
        _error = null;
        _updateError = null;
      });
      _dismissConfirmDialogIfInvalid(detail.order);
    } catch (error) {
      if (!mounted || generation != _generation) return;
      if (!_hasAccess || isOrderSessionFailure(error)) {
        _clearOnAccessLoss();
        return;
      }
      setState(() {
        _loading = false;
        _error = customerOrderErrorMessage(error, isDetail: true);
      });
    } finally {
      if (mounted && generation == _generation) {
        _activeLoad = null;
      }
    }
  }

  void _retry() {
    if (!_hasAccess || _loading || _updating) return;
    setState(_startInitialLoad);
  }

  Future<void> _refresh() {
    if (!_hasAccess || _updating) return Future<void>.value();
    if (_activeRefresh != null) return _activeRefresh!;
    if (_loading && _activeLoad != null) return _activeLoad!;

    final generation = ++_generation;
    if (mounted) {
      setState(() => _refreshing = true);
    }
    final request = _runRefresh(generation);
    _activeRefresh = request;
    return request;
  }

  Future<bool> _runRefresh(int generation) async {
    try {
      final detail = await widget.service.getAssignedOrderDetail(
        widget.orderId,
      );
      if (!mounted || generation != _generation || !_hasAccess) return false;
      setState(() {
        _detail = detail;
        _loading = false;
        _needsReloadAfterConflict = false;
        _error = null;
        _updateError = null;
      });
      _dismissConfirmDialogIfInvalid(detail.order);
      return true;
    } catch (error) {
      if (!mounted || generation != _generation) return false;
      if (!_hasAccess || isOrderSessionFailure(error)) {
        _clearOnAccessLoss();
        return false;
      }
      if (_detail != null && canKeepOrderData(error)) {
        if (ModalRoute.of(context)?.isCurrent ?? true) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              const SnackBar(
                content: Text('Chưa thể cập nhật đơn. Kéo xuống để thử lại.'),
              ),
            );
        }
      } else {
        _dismissConfirmDialog();
        setState(() {
          _loading = false;
          _needsReloadAfterConflict = false;
          _detail = null;
          _error = customerOrderErrorMessage(error, isDetail: true);
        });
      }
      return false;
    } finally {
      if (mounted && generation == _generation) {
        _activeRefresh = null;
        setState(() => _refreshing = false);
      }
    }
  }

  Future<void> _confirmAndAdvance(ShopperStatusTransition transition) async {
    final currentDetail = _detail;
    if (_confirmDialogOpen ||
        _updating ||
        _loading ||
        _needsReloadAfterConflict ||
        !_hasAccess ||
        currentDetail == null ||
        currentDetail.order.manualReviewRequired) {
      return;
    }
    final expectedStatus = currentDetail.order.status.trim().toLowerCase();
    if (ShopperOrderService.nextTransitionFor(
          currentDetail.order.status,
        )?.targetStatus !=
        transition.targetStatus) {
      return;
    }

    final dialogOrderId = widget.orderId;
    final dialogService = widget.service;
    final dialogTransport = widget.transport;
    FocusScope.of(context).unfocus();
    _confirmDialogOpen = true;
    _confirmDialogExpectedStatus = expectedStatus;
    _confirmDialogTargetStatus = transition.targetStatus;

    var dialogDecided = false;
    bool? confirmed;
    try {
      confirmed = await showDialog<bool>(
        context: context,
        useRootNavigator: false,
        builder: (dialogContext) {
          _confirmDialogContext = dialogContext;
          _confirmDialogRoute = ModalRoute.of(dialogContext);
          return AlertDialog(
            title: Text(transition.confirmTitle),
            content: Text(transition.confirmMessage),
            actions: [
              TextButton(
                onPressed: () {
                  if (dialogDecided) return;
                  dialogDecided = true;
                  Navigator.pop(dialogContext, false);
                },
                child: const Text('Hủy'),
              ),
              FilledButton(
                key: const ValueKey('confirm_shopper_status_update'),
                onPressed: () {
                  if (dialogDecided) return;
                  dialogDecided = true;
                  Navigator.pop(dialogContext, true);
                },
                child: Text(transition.actionLabel),
              ),
            ],
          );
        },
      );
    } finally {
      _confirmDialogOpen = false;
      _confirmDialogContext = null;
      _confirmDialogRoute = null;
      _confirmDialogExpectedStatus = null;
      _confirmDialogTargetStatus = null;
    }

    if (!mounted ||
        confirmed != true ||
        !_hasAccess ||
        _updating ||
        _needsReloadAfterConflict ||
        widget.orderId != dialogOrderId ||
        widget.service != dialogService ||
        widget.transport != dialogTransport) {
      return;
    }

    // Nếu đang có GET tải lại chi tiết chờ phản hồi, đợi GET hoàn tất trước khi quyết định gửi PATCH.
    final pendingRefresh = _activeRefresh;
    if (pendingRefresh != null) {
      final preWaitGeneration = _generation;
      setState(() {
        _updating = true;
        _updateError = null;
      });
      final refreshSucceeded = await pendingRefresh;
      if (!mounted || preWaitGeneration != _generation) return;
      if (!_hasAccess) {
        _clearOnAccessLoss();
        return;
      }
      if (!refreshSucceeded ||
          widget.orderId != dialogOrderId ||
          widget.service != dialogService ||
          widget.transport != dialogTransport) {
        setState(() => _updating = false);
        return;
      }
    }

    final latestDetail = _detail;
    if (!mounted ||
        !_hasAccess ||
        _needsReloadAfterConflict ||
        widget.orderId != dialogOrderId ||
        widget.service != dialogService ||
        widget.transport != dialogTransport ||
        latestDetail == null ||
        latestDetail.order.manualReviewRequired ||
        latestDetail.order.status.trim().toLowerCase() != expectedStatus ||
        ShopperOrderService.nextTransitionFor(
              latestDetail.order.status,
            )?.targetStatus !=
            transition.targetStatus) {
      if (_updating && mounted) {
        setState(() => _updating = false);
      }
      return;
    }

    final generation = ++_generation;
    _activeRefresh = null;
    setState(() {
      _refreshing = false;
      _updating = true;
      _updateError = null;
    });
    try {
      final updated = await widget.service.updateOrderStatus(
        orderId: widget.orderId,
        status: transition.targetStatus,
        note: _noteController.text,
      );
      if (!mounted || generation != _generation || !_hasAccess) return;
      _noteController.clear();
      setState(() {
        _detail = updated;
        _updating = false;
        _needsReloadAfterConflict = false;
        _updateError = null;
        _hasUpdated = true;
      });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'Đã cập nhật trạng thái đơn: ${resolveOrderStatusVisual(updated.order.status).label}.',
            ),
          ),
        );
    } on ShopperOrderUpdateFailure catch (error) {
      if (!mounted || generation != _generation) return;
      if (!_hasAccess || error.isSessionFailure) {
        _clearOnAccessLoss();
        return;
      }
      if (error.kind == ShopperOrderUpdateFailureKind.conflict) {
        await _reloadDetailAfterConflict(generation, conflictError: error);
        return;
      }
      setState(() {
        _updating = false;
        _updateError = error.message;
      });
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _updating = false;
        _updateError =
            'Không thể cập nhật trạng thái đơn lúc này. Vui lòng thử lại.';
      });
    }
  }

  /// Đồng bộ lại chi tiết đơn bằng GET sau HTTP 409 mà không dò chuỗi lỗi,
  /// không giả định có mã `MANUAL_REVIEW_REQUIRED` và không tự gửi lại PATCH.
  Future<void> _reloadDetailAfterConflict(
    int generation, {
    required ShopperOrderUpdateFailure conflictError,
  }) async {
    try {
      final refreshed = await widget.service.getAssignedOrderDetail(
        widget.orderId,
      );
      if (!mounted || generation != _generation) return;
      if (!_hasAccess) {
        _clearOnAccessLoss();
        return;
      }
      final conflictMessage = refreshed.order.manualReviewRequired
          ? 'Đơn hàng đang chờ Ban quản lý rà soát thủ công. Dữ liệu đơn vừa được tải lại; cập nhật tiến độ tạm khóa cho đến khi BQL xử lý xong.'
          : (conflictError.backendCode != null
                ? conflictError.message
                : 'Không thể cập nhật trạng thái đơn ở thời điểm này. Dữ liệu đơn vừa được tải lại theo máy chủ.');
      setState(() {
        _detail = refreshed;
        _loading = false;
        _error = null;
        _updating = false;
        _needsReloadAfterConflict = false;
        _hasUpdated = true;
        _updateError = conflictMessage;
      });
    } catch (reloadError) {
      if (!mounted || generation != _generation) return;
      if (!_hasAccess || isOrderSessionFailure(reloadError)) {
        _clearOnAccessLoss();
        return;
      }
      if (_detail != null && canKeepOrderData(reloadError)) {
        setState(() {
          _updating = false;
          _needsReloadAfterConflict = true;
          _updateError =
              '${conflictError.message} Chưa tải lại được dữ liệu mới nhất; tạm khóa cập nhật tiến độ cho đến khi tải lại đơn thành công.';
        });
      } else {
        setState(() {
          _loading = false;
          _updating = false;
          _needsReloadAfterConflict = false;
          _detail = null;
          _updateError = null;
          _error = customerOrderErrorMessage(reloadError, isDetail: true);
        });
      }
    }
  }

  Widget _buildStepIndicator(BuildContext context, String status) {
    final normalized = status.trim().toLowerCase();
    final stepRank = switch (normalized) {
      'shopping' => 1,
      'delivering' => 2,
      'delivered' || 'completed' => 3,
      _ => 0,
    };
    const steps = <(int, String)>[
      (1, 'Đang đi chợ'),
      (2, 'Đang giao'),
      (3, 'Đã giao'),
    ];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (rank, label) in steps)
          RenderStatusPill(
            label: label,
            icon: stepRank >= rank
                ? Icons.check_circle_rounded
                : Icons.radio_button_unchecked_rounded,
            backgroundColor: stepRank >= rank
                ? RenderDesignTokens.softGreenSurface
                : RenderDesignTokens.softCreamTint,
            borderColor: stepRank >= rank
                ? RenderDesignTokens.deepGreen
                : RenderDesignTokens.cardBorder,
            foregroundColor: stepRank >= rank
                ? RenderDesignTokens.deepGreen
                : RenderDesignTokens.inkSecondary,
            compact: true,
          ),
      ],
    );
  }

  Widget _buildActionCard(BuildContext context, ApiOrder order) {
    final theme = Theme.of(context);
    final transition = ShopperOrderService.nextTransitionFor(order.status);
    final statusLabel = resolveOrderStatusVisual(order.status).label;
    final lockedByManualReview =
        order.manualReviewRequired && transition != null;
    final lockedUntilReload = _needsReloadAfterConflict && transition != null;
    final busyReload = _updating || _loading || _refreshing;

    return CustomerOrderSectionCard(
      key: const ValueKey('shopper_status_action_card'),
      title: 'Cập nhật tiến độ giao hàng',
      icon: Icons.local_shipping_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildStepIndicator(context, order.status),
          const SizedBox(height: 12),
          if (_updateError != null) ...[
            RenderSurfaceCard(
              key: const ValueKey('shopper_status_update_error'),
              backgroundColor: RenderDesignTokens.errorSurface,
              borderColor: RenderDesignTokens.errorBorder,
              borderRadius: RenderDesignTokens.radiusControl,
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 1),
                        child: Icon(
                          Icons.error_outline_rounded,
                          size: 18,
                          color: RenderDesignTokens.errorForeground,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _updateError!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: RenderDesignTokens.errorForeground,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (!lockedByManualReview) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        key: const ValueKey(
                          'shopper_status_reload_after_error',
                        ),
                        onPressed: busyReload
                            ? null
                            : () => unawaited(_refresh()),
                        icon: _refreshing
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.refresh_rounded, size: 18),
                        label: Text(
                          _refreshing ? 'Đang tải lại…' : 'Tải lại đơn',
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (!lockedUntilReload) const SizedBox(height: 12),
          ],
          if (lockedByManualReview) ...[
            RenderSurfaceCard(
              key: const ValueKey('shopper_manual_review_lock_notice'),
              backgroundColor: RenderDesignTokens.warningSurface,
              borderColor: RenderDesignTokens.warningBorder,
              borderRadius: RenderDesignTokens.radiusControl,
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 1),
                        child: Icon(
                          Icons.lock_clock_outlined,
                          size: 18,
                          color: RenderDesignTokens.warningForeground,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Đơn đang chờ Ban quản lý rà soát thủ công. Cập nhật tiến độ tạm khóa cho đến khi BQL xử lý xong và gỡ cờ rà soát.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: RenderDesignTokens.warningForeground,
                            fontWeight: FontWeight.w600,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      key: const ValueKey(
                        'shopper_manual_review_reload_button',
                      ),
                      onPressed: busyReload
                          ? null
                          : () => unawaited(_refresh()),
                      icon: _refreshing
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.refresh_rounded, size: 18),
                      label: Text(
                        _refreshing ? 'Đang tải lại…' : 'Tải lại đơn',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ] else if (lockedUntilReload) ...[
            const SizedBox.shrink(),
          ] else if (transition != null) ...[
            TextField(
              key: const ValueKey('shopper_status_note'),
              controller: _noteController,
              enabled: !_updating,
              maxLength: ShopperOrderService.maxNoteLength,
              maxLines: 2,
              textInputAction: TextInputAction.done,
              decoration: const InputDecoration(
                labelText: 'Ghi chú bước cập nhật (không bắt buộc)',
                hintText: 'Ví dụ: Đã mua đủ rau và thịt, đang trên đường giao',
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const ValueKey('shopper_advance_status_button'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
                onPressed: _updating
                    ? null
                    : () => unawaited(_confirmAndAdvance(transition)),
                icon: _updating
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.arrow_forward_rounded),
                label: Text(
                  _updating ? 'Đang cập nhật…' : transition.actionLabel,
                ),
              ),
            ),
          ] else ...[
            RenderInfoBanner(
              key: const ValueKey('shopper_status_info_banner'),
              icon: Icons.info_outline_rounded,
              backgroundColor: RenderDesignTokens.softCreamTint,
              borderColor: RenderDesignTokens.cardBorder,
              iconColor: RenderDesignTokens.deepGreen,
              textColor: RenderDesignTokens.inkPrimary,
              message: switch (order.status.trim().toLowerCase()) {
                'delivered' || 'completed' =>
                  'Đơn hàng đã ở trạng thái $statusLabel. Không còn bước cập nhật tiếp theo cho người đi chợ hộ.',
                'cancelled' =>
                  'Đơn hàng đã bị hủy nên không thể cập nhật trạng thái giao hàng.',
                _ =>
                  'Đơn hiện ở trạng thái $statusLabel. Bạn có thể bấm Bắt đầu đi chợ khi đơn chuyển sang Sẵn sàng lấy hàng.',
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSummaryCard(BuildContext context, ApiOrder order) {
    final theme = Theme.of(context);
    final statusVisual = resolveOrderStatusVisual(order.status);
    final paymentVisual = resolvePaymentStatusVisual(order.paymentStatus);
    final shortCode = formatShortOrderCode(order.id);
    final deliveryNote = order.deliveryNote?.trim();
    final cancelReason = order.cancellationReason?.trim();
    final customerName = order.customerName?.trim();
    final customerPhone = order.customerPhone?.trim();
    final customerText = customerName != null && customerName.isNotEmpty
        ? (customerPhone != null && customerPhone.isNotEmpty
              ? '$customerName · $customerPhone'
              : customerName)
        : (customerPhone != null && customerPhone.isNotEmpty
              ? customerPhone
              : null);

    return RenderSurfaceCard(
      key: const ValueKey('shopper_order_summary_card'),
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
                  SizedBox(
                    width: double.infinity,
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          'Đơn $shortCode',
                          style: theme.textTheme.titleLarge?.copyWith(
                            color: RenderDesignTokens.deepGreenDark,
                            fontWeight: FontWeight.w800,
                            fontFeatures: RenderDesignTokens.tabularFigures,
                          ),
                        ),
                        CustomerOrderPillBadge(visual: statusVisual),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  CustomerOrderPillBadge(visual: paymentVisual, compact: true),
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
                  label: 'Chợ lấy hàng',
                  value:
                      order.marketAddress != null &&
                          order.marketAddress!.trim().isNotEmpty
                      ? '${order.marketName} · ${order.marketAddress!.trim()}'
                      : order.marketName,
                ),
                if (customerText != null)
                  CustomerOrderInfoRow(
                    icon: Icons.person_outline_rounded,
                    label: 'Khách hàng',
                    value: customerText,
                  ),
                CustomerOrderInfoRow(
                  icon: Icons.location_on_outlined,
                  label: 'Địa chỉ giao hàng',
                  value: order.deliveryAddress,
                ),
                CustomerOrderInfoRow(
                  icon: Icons.schedule_outlined,
                  label: 'Khung giờ giao',
                  value: formatOrderDeliverySlot(order.deliverySlot),
                  tabular: order.deliverySlot != null,
                ),
                if (deliveryNote != null && deliveryNote.isNotEmpty)
                  CustomerOrderInfoRow(
                    icon: Icons.notes_rounded,
                    label: 'Ghi chú giao hàng',
                    value: deliveryNote,
                  ),
                if (cancelReason != null && cancelReason.isNotEmpty)
                  CustomerOrderInfoRow(
                    icon: Icons.cancel_outlined,
                    label: 'Lý do hủy',
                    value: cancelReason,
                  ),
                CustomerOrderInfoRow(
                  icon: Icons.event_note_outlined,
                  label: 'Thời gian đặt',
                  value: formatOrderDateTime(
                    order.createdAt,
                    showTimezone: true,
                  ),
                  tabular: true,
                ),
                CustomerOrderInfoRow(
                  icon: Icons.update_outlined,
                  label: 'Cập nhật gần nhất',
                  value: formatOrderDateTime(
                    order.updatedAt,
                    showTimezone: true,
                  ),
                  tabular: true,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildManualReviewBanner(BuildContext context, ApiOrder order) {
    final reason = order.manualReviewReason?.trim();
    final message = reason != null && reason.isNotEmpty
        ? 'Đơn đang chờ Ban quản lý rà soát thủ công do có gian hàng bị khóa trong quá trình đi chợ/giao hàng. '
              'Không tự hoàn hàng đã mua lại sạp; tạm dừng cập nhật tiến độ cho đến khi BQL xử lý xong rồi tải lại đơn để tiếp tục. Lý do: $reason'
        : 'Đơn đang chờ Ban quản lý rà soát thủ công do có gian hàng bị khóa trong quá trình đi chợ/giao hàng. '
              'Không tự hoàn hàng đã mua lại sạp; tạm dừng cập nhật tiến độ cho đến khi BQL xử lý xong rồi tải lại đơn để tiếp tục.';
    return RenderInfoBanner(
      key: const ValueKey('shopper_order_manual_review_banner'),
      icon: Icons.warning_amber_rounded,
      backgroundColor: RenderDesignTokens.warningSurface,
      borderColor: RenderDesignTokens.warningBorder,
      iconColor: RenderDesignTokens.warningForeground,
      textColor: RenderDesignTokens.warningForeground,
      message: message,
    );
  }

  Widget _buildItemTile(BuildContext context, ApiOrderItem item, bool isLast) {
    final theme = Theme.of(context);
    final note = item.note?.trim();
    final removed = item.isRemovedStallLocked;
    final pendingReview = item.isActivePendingManualReview;
    final removalReason = item.removalReason?.trim();
    final stallLockReason = item.stallLockReason?.trim();
    final stallParts = <String>[
      if (item.stallCode != null && item.stallCode!.isNotEmpty)
        'Mã ${item.stallCode}',
      item.stallName,
      if (item.areaName != null && item.areaName!.isNotEmpty) item.areaName!,
    ];

    return Column(
      key: ValueKey('shopper_order_item_${item.id}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              item.productName,
              style: theme.textTheme.titleSmall?.copyWith(
                color: removed
                    ? RenderDesignTokens.inkSecondary
                    : RenderDesignTokens.inkPrimary,
                fontWeight: FontWeight.w700,
                decoration: removed ? TextDecoration.lineThrough : null,
              ),
            ),
            if (removed)
              const RenderStatusPill(
                label: 'Không mua · Sạp bị khóa',
                icon: Icons.block_outlined,
                backgroundColor: RenderDesignTokens.errorSurface,
                borderColor: RenderDesignTokens.errorBorder,
                foregroundColor: RenderDesignTokens.errorForeground,
                compact: true,
              )
            else if (pendingReview)
              RenderStatusPill(
                key: ValueKey('shopper_order_item_pending_review_${item.id}'),
                label: 'Sạp khóa · Chờ BQL xử lý',
                icon: Icons.warning_amber_rounded,
                backgroundColor: RenderDesignTokens.warningSurface,
                borderColor: RenderDesignTokens.warningBorder,
                foregroundColor: RenderDesignTokens.warningForeground,
                compact: true,
              ),
          ],
        ),
        const SizedBox(height: 4),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(
                Icons.store_mall_directory_outlined,
                size: 15,
                color: removed
                    ? RenderDesignTokens.inkSecondary
                    : RenderDesignTokens.deepGreen,
              ),
            ),
            const SizedBox(width: 5),
            Expanded(
              child: Text(
                stallParts.join(' · '),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: RenderDesignTokens.inkSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '${item.quantity} ${item.unit} × ${formatOrderMoneyMinor(item.unitPriceMinor)}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: RenderDesignTokens.inkSecondary,
                  fontFeatures: RenderDesignTokens.tabularFigures,
                  decoration: removed ? TextDecoration.lineThrough : null,
                ),
              ),
              Text(
                formatOrderMoneyMinor(item.lineTotalMinor),
                style: theme.textTheme.titleSmall?.copyWith(
                  color: removed
                      ? RenderDesignTokens.inkSecondary
                      : RenderDesignTokens.deepGreen,
                  fontWeight: FontWeight.w700,
                  fontFeatures: RenderDesignTokens.tabularFigures,
                  decoration: removed ? TextDecoration.lineThrough : null,
                ),
              ),
            ],
          ),
        ),
        if (removed &&
            ((removalReason != null && removalReason.isNotEmpty) ||
                item.removedAt != null)) ...[
          const SizedBox(height: 8),
          DecoratedBox(
            decoration: BoxDecoration(
              color: RenderDesignTokens.errorSurface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: RenderDesignTokens.errorBorder),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (removalReason != null && removalReason.isNotEmpty)
                    Text(
                      'Lý do loại món: $removalReason',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: RenderDesignTokens.errorForeground,
                        height: 1.35,
                      ),
                    ),
                  if (item.removedAt != null) ...[
                    if (removalReason != null && removalReason.isNotEmpty)
                      const SizedBox(height: 4),
                    Text(
                      'Thời điểm loại: ${formatOrderDateTime(item.removedAt!, showTimezone: true)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: RenderDesignTokens.errorForeground,
                        fontFeatures: RenderDesignTokens.tabularFigures,
                        height: 1.35,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ] else if (pendingReview) ...[
          const SizedBox(height: 8),
          DecoratedBox(
            decoration: BoxDecoration(
              color: RenderDesignTokens.warningSurface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: RenderDesignTokens.warningBorder),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Text(
                stallLockReason != null && stallLockReason.isNotEmpty
                    ? 'Món vẫn đang thuộc đơn, chờ BQL rà soát trước khi tiếp tục. Lý do khóa sạp: $stallLockReason'
                    : 'Món vẫn đang thuộc đơn, chờ BQL rà soát do sạp bị khóa (chưa bị loại khỏi đơn).',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: RenderDesignTokens.warningForeground,
                  height: 1.35,
                ),
              ),
            ),
          ),
        ],
        if (note != null && note.isNotEmpty) ...[
          const SizedBox(height: 8),
          DecoratedBox(
            decoration: BoxDecoration(
              color: RenderDesignTokens.softCreamTint,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 1),
                    child: Icon(
                      Icons.sticky_note_2_outlined,
                      size: 15,
                      color: RenderDesignTokens.deepGreen,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Ghi chú: $note',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: RenderDesignTokens.inkPrimary,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
        if (!isLast)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Divider(
              height: 1,
              thickness: 1,
              color: RenderDesignTokens.hairlineDivider,
            ),
          ),
      ],
    );
  }

  Widget _buildItemsSections(BuildContext context, List<ApiOrderItem> items) {
    final activeItems = items
        .where((item) => !item.isRemovedStallLocked)
        .toList();
    final removedItems = items
        .where((item) => item.isRemovedStallLocked)
        .toList();

    if (removedItems.isEmpty) {
      return CustomerOrderSectionCard(
        title: 'Món cần đi chợ (${items.length})',
        icon: Icons.shopping_bag_outlined,
        child: items.isEmpty
            ? Text(
                'Đơn hàng chưa có thông tin món.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: RenderDesignTokens.inkSecondary,
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < items.length; i++)
                    _buildItemTile(context, items[i], i == items.length - 1),
                ],
              ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CustomerOrderSectionCard(
          key: const ValueKey('shopper_active_items_section'),
          title: 'Món cần đi chợ (${activeItems.length})',
          icon: Icons.shopping_bag_outlined,
          child: activeItems.isEmpty
              ? Text(
                  'Không còn món cần mua do toàn bộ gian hàng thuộc đơn đã bị khóa.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: RenderDesignTokens.inkSecondary,
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < activeItems.length; i++)
                      _buildItemTile(
                        context,
                        activeItems[i],
                        i == activeItems.length - 1,
                      ),
                  ],
                ),
        ),
        const SizedBox(height: 12),
        CustomerOrderSectionCard(
          key: const ValueKey('shopper_excluded_items_section'),
          title: 'Món đã loại do sạp khóa — Không mua (${removedItems.length})',
          icon: Icons.block_outlined,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < removedItems.length; i++)
                _buildItemTile(
                  context,
                  removedItems[i],
                  i == removedItems.length - 1,
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMoneySection(BuildContext context, ApiOrder order) {
    final paymentVisual = resolvePaymentStatusVisual(order.paymentStatus);
    final collectLabel = order.isBankTransfer
        ? (order.isPaid
              ? 'Cần thu tiền mặt khi giao'
              : 'Tổng đơn hàng (Chuyển khoản QR)')
        : 'Tổng cần thu / tổng đơn';
    final collectAmount = (order.isBankTransfer && order.isPaid)
        ? formatOrderMoneyMinor(0)
        : formatOrderMoneyMinor(order.totalMinor);

    return CustomerOrderSectionCard(
      title: 'Tổng tiền đơn hàng',
      icon: Icons.payments_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (order.hasAdjustedTotal) ...[
            KeyedSubtree(
              key: const ValueKey('shopper_order_original_total_row'),
              child: CustomerOrderMoneyRow(
                label: 'Tổng gốc trước điều chỉnh',
                amountText: formatOrderMoneyMinor(order.originalTotalMinor!),
              ),
            ),
            const SizedBox(height: 10),
          ],
          CustomerOrderMoneyRow(
            label: 'Tiền hàng',
            amountText: formatOrderMoneyMinor(order.subtotalMinor),
          ),
          const SizedBox(height: 10),
          CustomerOrderMoneyRow(
            label: 'Phí giao hàng',
            amountText: formatOrderMoneyMinor(order.deliveryFeeMinor),
          ),
          if (order.isBankTransfer && order.isPaid) ...[
            const SizedBox(height: 10),
            CustomerOrderMoneyRow(
              label: 'Tổng đơn hàng',
              amountText: formatOrderMoneyMinor(order.totalMinor),
            ),
          ],
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Divider(
              height: 1,
              thickness: 1,
              color: RenderDesignTokens.hairlineDivider,
            ),
          ),
          DecoratedBox(
            key: order.isBankTransfer && order.isPaid
                ? const ValueKey('shopper_collect_zero_qr_paid')
                : null,
            decoration: BoxDecoration(
              color: RenderDesignTokens.softCreamTint,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              child: CustomerOrderMoneyRow(
                label: collectLabel,
                amountText: collectAmount,
                emphasize: true,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Phương thức thanh toán',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: RenderDesignTokens.inkSecondary,
                ),
              ),
              Text(
                formatPaymentMethodLabel(order.paymentMethod),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: RenderDesignTokens.inkPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Trạng thái thanh toán',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: RenderDesignTokens.inkSecondary,
                ),
              ),
              CustomerOrderPillBadge(visual: paymentVisual, compact: true),
            ],
          ),
          if (order.isBankTransfer && order.isPaid) ...[
            const SizedBox(height: 10),
            const RenderInfoBanner(
              icon: Icons.verified_outlined,
              message:
                  'Đơn đã được BQL xác nhận thanh toán chuyển khoản QR. Không thu tiền mặt của khách.',
            ),
          ] else if (order.isBankTransfer && !order.isPaid) ...[
            const SizedBox(height: 10),
            const RenderInfoBanner(
              key: ValueKey('shopper_qr_unpaid_warning'),
              icon: Icons.warning_amber_outlined,
              message:
                  'Đơn chuyển khoản QR chưa được BQL xác nhận đã nhận tiền.',
            ),
          ],
          if (order.refundSummary != null && order.refundSummary!.hasAny) ...[
            const SizedBox(height: 10),
            RenderInfoBanner(
              key: const ValueKey('shopper_order_refund_info'),
              icon: Icons.currency_exchange_outlined,
              message:
                  'Khoản hoàn tiền chuyển khoản (${formatOrderMoneyMinor(order.refundSummary!.pendingAmountMinor + order.refundSummary!.completedAmountMinor)}) '
                  'do BQL xử lý thủ công với khách; người đi chợ không tự hoàn tiền mặt.',
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildHistorySection(
    BuildContext context,
    List<ApiOrderStatusChange> history,
  ) {
    final theme = Theme.of(context);
    return CustomerOrderSectionCard(
      key: const ValueKey('shopper_order_history_card'),
      title: 'Lịch sử trạng thái (${history.length})',
      icon: Icons.timeline_rounded,
      child: history.isEmpty
          ? Text(
              'Chưa có lịch sử cập nhật trạng thái.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: RenderDesignTokens.inkSecondary,
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < history.length; i++)
                  _buildHistoryEntry(
                    context,
                    history[i],
                    isLatest: i == history.length - 1,
                    showConnector: i < history.length - 1,
                  ),
              ],
            ),
    );
  }

  Widget _buildHistoryEntry(
    BuildContext context,
    ApiOrderStatusChange change, {
    required bool isLatest,
    required bool showConnector,
  }) {
    final theme = Theme.of(context);
    final newVisual = resolveOrderStatusVisual(change.newStatus);
    final oldStatus = change.oldStatus?.trim();
    final note = change.note?.trim();

    return IntrinsicHeight(
      key: ValueKey('shopper_order_history_${change.id}'),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 22,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isLatest
                          ? newVisual.foreground
                          : newVisual.background,
                      border: Border.all(
                        color: newVisual.foreground,
                        width: 1.6,
                      ),
                    ),
                    child: Icon(
                      newVisual.icon,
                      size: 11,
                      color: isLatest ? Colors.white : newVisual.foreground,
                    ),
                  ),
                ),
                if (showConnector)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      color: RenderDesignTokens.softGreenBorder,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: showConnector ? 16 : 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        newVisual.label,
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: isLatest
                              ? RenderDesignTokens.deepGreenDark
                              : RenderDesignTokens.inkPrimary,
                          fontWeight: isLatest
                              ? FontWeight.w700
                              : FontWeight.w600,
                        ),
                      ),
                      if (isLatest)
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: RenderDesignTokens.softGreenSurface,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            child: Text(
                              'Hiện tại',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: RenderDesignTokens.deepGreen,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  if (oldStatus != null && oldStatus.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      'Từ ${resolveOrderStatusVisual(oldStatus).label} → ${newVisual.label}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: RenderDesignTokens.inkSecondary,
                      ),
                    ),
                  ],
                  const SizedBox(height: 3),
                  Text(
                    formatOrderDateTime(change.createdAt, showTimezone: true),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: RenderDesignTokens.inkSecondary,
                      fontFeatures: RenderDesignTokens.tabularFigures,
                    ),
                  ),
                  if (note != null && note.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: RenderDesignTokens.softCreamTint,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        child: Text(
                          note,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: RenderDesignTokens.inkPrimary,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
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

  Widget _buildContent(BuildContext context) {
    if (_loading && _detail == null) {
      return const SingleChildScrollView(
        physics: AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(16, 16, 16, 24),
        child: RenderOrderDetailSkeleton(),
      );
    }

    if (_error != null && _detail == null) {
      return _buildScrollablePlaceholder(
        CustomerOrderStateView(
          icon: Icons.cloud_off_outlined,
          iconBackground: RenderDesignTokens.errorSurface,
          iconColor: RenderDesignTokens.errorForeground,
          title: 'Chưa tải được chi tiết đơn',
          message: _error!,
          action: FilledButton.icon(
            key: const ValueKey('shopper_order_detail_retry'),
            onPressed: _retry,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Thử lại'),
          ),
        ),
      );
    }

    final detail = _detail;
    if (detail == null) return const SizedBox.shrink();

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: [
        _buildActionCard(context, detail.order),
        if (detail.order.manualReviewRequired) ...[
          const SizedBox(height: 12),
          _buildManualReviewBanner(context, detail.order),
        ],
        const SizedBox(height: 12),
        _buildSummaryCard(context, detail.order),
        const SizedBox(height: 12),
        _buildItemsSections(context, detail.items),
        const SizedBox(height: 12),
        _buildMoneySection(context, detail.order),
        const SizedBox(height: 12),
        _buildHistorySection(context, detail.statusHistory),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<bool>(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        Navigator.pop(context, _hasUpdated);
      },
      child: CustomerOrderAccessBoundary(
        transport: widget.transport,
        blocked: _sessionBlocked,
        title: 'Chi tiết đơn được gán',
        child: Scaffold(
          backgroundColor: RenderDesignTokens.creamBackground,
          appBar: buildCustomerOrderAppBar(
            'Chi tiết đơn được gán',
            actions: [
              IconButton(
                key: const ValueKey('shopper_order_detail_refresh'),
                tooltip: 'Tải lại',
                onPressed: _updating || _loading || _refreshing
                    ? null
                    : () => unawaited(_refresh()),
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
      ),
    );
  }
}
