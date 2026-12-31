import 'dart:async';

import 'package:flutter/material.dart';

import '../models/cart_item.dart';
import '../services/cart_stall_check_service.dart';
import '../services/catalog_http_client.dart';
import 'checkout_page.dart';
import 'render_order_confirm_page.dart';
import '../state/cart_controller.dart';
import '../state/cart_scope.dart';
import '../state/render_order_flow_scope.dart';
import '../theme/app_theme.dart';
import '../utils/currency_formatter.dart';
import '../widgets/cart_item_delete_helper.dart';
import '../widgets/cart_note_dialog.dart';
import '../widgets/cart_quantity_dialog.dart';
import '../widgets/catalog_access_boundary.dart';
import '../widgets/catalog_product_image.dart';
import '../widgets/customer_order_widgets.dart';
import '../widgets/render_ui_surfaces.dart';

class CartPage extends StatefulWidget {
  const CartPage({super.key, this.embedded = false, this.transport});
  final bool embedded;
  final CatalogHttpClient? transport;

  @override
  State<CartPage> createState() => _CartPageState();
}

class _CartPageState extends State<CartPage> {
  final _scroll = ScrollController();
  final Set<String> _selectedIds = <String>{};
  bool _initialVerificationScheduled = false;

  bool get _isApiSession => widget.transport != null;
  bool get _hasAccess =>
      widget.transport == null || widget.transport!.hasAccess;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialVerificationScheduled || !_isApiSession) return;
    final orderFlow = RenderOrderFlowScope.maybeOf(context, widget.transport);
    final cart = CartScope.maybeOfTransport(context, widget.transport);
    if (orderFlow == null || cart == null || cart.items.isEmpty) return;
    _initialVerificationScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_hasAccess) return;
      unawaited(orderFlow.stallCheck.verifyCart(force: true));
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _message(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _changeQuantity(
    CartController cart,
    CartItem item,
    int quantity, {
    CartStockIssue? stockIssue,
  }) {
    if (!_hasAccess) return;
    if (_isApiSession &&
        quantity > item.quantity &&
        stockIssue?.kind == CartStockIssueKind.hiddenOrUnavailable) {
      _message('Sản phẩm hiện đang tạm ẩn hoặc không còn bán.');
      return;
    }
    try {
      cart.setQuantity(item.id, quantity);
    } on CartException catch (error) {
      _message(error.message);
    }
  }

  Future<void> _editQuantity(
    CartController cart,
    CartItem item, {
    CartStockIssue? stockIssue,
  }) async {
    if (!_hasAccess) return;
    final bounds = cart.lineQuantityBounds(item.id);
    if (bounds == null) return;
    final nextQty = await showDialog<int>(
      context: context,
      builder: (_) => CartQuantityDialog(item: item, bounds: bounds),
    );
    if (!mounted || nextQty == null || !_hasAccess) return;
    if (cart.itemById(item.id) == null) return;
    if (_isApiSession &&
        nextQty > item.quantity &&
        stockIssue?.kind == CartStockIssueKind.hiddenOrUnavailable) {
      _message('Sản phẩm hiện đang tạm ẩn hoặc không còn bán.');
      return;
    }
    try {
      cart.setQuantity(item.id, nextQty);
    } on CartException catch (error) {
      _message(error.message);
    }
  }

  void _toggleSelectItem(String id) {
    setState(() {
      if (!_selectedIds.remove(id)) {
        _selectedIds.add(id);
      }
    });
  }

  void _toggleSelectAll(List<CartItem> ordered, bool selectAll) {
    setState(() {
      _selectedIds.clear();
      if (selectAll) {
        for (final item in ordered) {
          _selectedIds.add(item.id);
        }
      }
    });
  }

  Future<void> _deleteSelected(
    CartController cart,
    Set<String> selectedIds,
  ) async {
    if (!_hasAccess || selectedIds.isEmpty) return;
    final count = selectedIds.length;
    // Xóa hàng loạt luôn yêu cầu xác nhận rõ ràng, kể cả khi đã bật "Không hỏi lại".
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Row(
          children: [
            DecoratedBox(
              decoration: const BoxDecoration(
                color: RenderDesignTokens.errorSurface,
                shape: BoxShape.circle,
              ),
              child: const Padding(
                padding: EdgeInsets.all(8),
                child: Icon(
                  Icons.delete_sweep_outlined,
                  size: 20,
                  color: RenderDesignTokens.errorForeground,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(child: Text('Xóa $count dòng đã chọn?')),
          ],
        ),
        content: Text(
          'Bạn có chắc muốn xóa $count dòng hàng đã chọn khỏi giỏ hàng?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            key: const ValueKey('confirm_cart_bulk_delete'),
            style: FilledButton.styleFrom(
              backgroundColor: RenderDesignTokens.errorForeground,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text('Xóa $count dòng'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || !_hasAccess) return;
    final removed = cart.removeAll(selectedIds);
    setState(() => _selectedIds.removeAll(selectedIds));
    if (removed > 0) {
      _message('Đã xóa $removed dòng hàng khỏi giỏ.');
    }
  }

  Future<void> _delete(
    CartController cart,
    CartItem item, {
    bool fromDecrease = false,
  }) async {
    if (!_hasAccess) return;
    if (_isApiSession) {
      final removed = await confirmAndRemoveCartItem(
        context,
        cart: cart,
        item: item,
        transport: widget.transport,
        allowSkipIfRemembered: fromDecrease,
      );
      if (removed && mounted) {
        setState(() => _selectedIds.remove(item.id));
      }
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Xóa dòng hàng?'),
        content: Text('Xóa "${item.product.name}" khỏi giỏ hàng mẫu?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            key: const ValueKey('confirm_cart_delete'),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || !_hasAccess) return;
    final removal = cart.remove(item.id);
    if (removal == null) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Đã xóa ${item.product.name}'),
          action: SnackBarAction(
            label: 'Hoàn tác',
            onPressed: () {
              try {
                if (!cart.restore(removal) && mounted) {
                  _message(
                    'Không thể hoàn tác dòng hàng trong phiên chợ hiện tại.',
                  );
                }
              } on CartException catch (error) {
                if (mounted) _message(error.message);
              }
            },
          ),
        ),
      );
  }

  Future<void> _editNote(CartController cart, CartItem item) async {
    if (!_hasAccess) return;
    final note = await showDialog<String>(
      context: context,
      builder: (_) => CartNoteDialog(initialNote: item.note),
    );
    if (!mounted || note == null || !_hasAccess) return;
    try {
      cart.updateNote(item.id, note);
    } on CartException catch (error) {
      _message(error.message);
    }
  }

  Widget _buildCartStallBanner(
    BuildContext context,
    CartStallCheckResult result,
    RenderOrderFlowScope orderFlow, {
    required bool renderUi,
  }) {
    final isLocked = result.hasLockedStalls;
    final key = isLocked
        ? const ValueKey('cart_locked_stalls_banner')
        : (result.hasNonApprovedStalls
              ? const ValueKey('cart_non_approved_stalls_banner')
              : const ValueKey('cart_missing_stalls_banner'));
    final title = isLocked
        ? 'Có gian hàng trong giỏ đang bị khóa'
        : (result.hasNonApprovedStalls
              ? 'Có gian hàng chưa được duyệt hoạt động'
              : 'Không tìm thấy thông tin gian hàng trên máy chủ');
    final description = isLocked
        ? 'Vui lòng tự xóa các món thuộc gian hàng bị khóa khỏi giỏ trước khi đặt đơn. '
              'Các món hợp lệ còn lại vẫn được giữ nguyên.'
        : (result.hasNonApprovedStalls
              ? 'Gian hàng chưa được duyệt kinh doanh (không phải trạng thái bị khóa). Vui lòng tự xóa các món sau trước khi đặt đơn.'
              : 'Chưa đủ căn cứ kết luận gian hàng bị khóa. Vui lòng kiểm tra lại trạng thái hoặc tự xóa các món chưa xác minh được.');
    final titleColor = isLocked
        ? RenderDesignTokens.errorForeground
        : (renderUi
              ? RenderDesignTokens.warningForeground
              : CustomerOrderPalette.inkPrimary);
    final bgColor = isLocked
        ? RenderDesignTokens.errorSurface
        : (renderUi
              ? RenderDesignTokens.warningSurface
              : CustomerOrderPalette.softCreamTint);
    final borderColor = isLocked
        ? RenderDesignTokens.errorBorder
        : (renderUi
              ? RenderDesignTokens.warningBorder
              : CustomerOrderPalette.cardBorder);

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (renderUi) ...[
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(
                  isLocked ? Icons.lock_outline : Icons.info_outline,
                  size: 19,
                  color: titleColor,
                ),
              ),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  color: titleColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          description,
          style: renderUi
              ? Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: RenderDesignTokens.inkPrimary,
                )
              : null,
        ),
        const SizedBox(height: 6),
        for (final issue in result.issues) ...[
          Text(
            '• Gian hàng: ${issue.stallName}',
            style: TextStyle(color: titleColor, fontWeight: FontWeight.w600),
          ),
          for (final item in issue.affectedItems)
            Padding(
              padding: const EdgeInsets.only(left: 12, top: 2),
              child: Text(
                '– ${item.product.name} (×${item.quantity} ${item.product.unit})',
                style: renderUi
                    ? Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: RenderDesignTokens.inkPrimary,
                        fontFeatures: RenderDesignTokens.tabularFigures,
                      )
                    : null,
              ),
            ),
        ],
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            key: const ValueKey('cart_retry_stall_status_check'),
            style: renderUi
                ? OutlinedButton.styleFrom(
                    backgroundColor: RenderDesignTokens.cardSurface,
                    foregroundColor: titleColor,
                    side: BorderSide(color: borderColor),
                  )
                : null,
            onPressed: () =>
                unawaited(orderFlow.stallCheck.verifyCart(force: true)),
            icon: const Icon(Icons.refresh, size: 18),
            label: const Text('Kiểm tra lại trạng thái'),
          ),
        ),
      ],
    );

    if (renderUi) {
      return Padding(
        padding: const EdgeInsets.only(top: RenderDesignTokens.spaceMd),
        child: RenderSurfaceCard(
          key: key,
          backgroundColor: bgColor,
          borderColor: borderColor,
          borderRadius: RenderDesignTokens.radiusBanner,
          padding: const EdgeInsets.all(14),
          child: content,
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: DecoratedBox(
        key: key,
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: borderColor),
        ),
        child: Padding(padding: const EdgeInsets.all(12), child: content),
      ),
    );
  }

  Widget _buildCartStockBanner(
    BuildContext context,
    CartStallCheckResult result,
    RenderOrderFlowScope orderFlow,
  ) {
    final theme = Theme.of(context);
    final issues = result.blockingStockIssues;
    final hasOutOrHidden =
        result.outOfStockIssues.isNotEmpty ||
        result.hiddenOrUnavailableIssues.isNotEmpty;
    final titleColor = hasOutOrHidden
        ? RenderDesignTokens.errorForeground
        : RenderDesignTokens.warningForeground;
    final bgColor = hasOutOrHidden
        ? RenderDesignTokens.errorSurface
        : RenderDesignTokens.warningSurface;
    final borderColor = hasOutOrHidden
        ? RenderDesignTokens.errorBorder
        : RenderDesignTokens.warningBorder;
    return Padding(
      padding: const EdgeInsets.only(top: RenderDesignTokens.spaceMd),
      child: RenderSurfaceCard(
        key: const ValueKey('cart_stock_issues_banner'),
        backgroundColor: bgColor,
        borderColor: borderColor,
        borderRadius: RenderDesignTokens.radiusBanner,
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Icon(
                    Icons.inventory_2_outlined,
                    size: 19,
                    color: titleColor,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Tồn kho hoặc trạng thái sản phẩm trong giỏ đã thay đổi',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: titleColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Giỏ hàng vẫn được giữ nguyên. Vui lòng điều chỉnh số lượng phù hợp '
              'hoặc bỏ món hết hàng / tạm ẩn trước khi tiếp tục đặt đơn.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: RenderDesignTokens.inkPrimary,
              ),
            ),
            const SizedBox(height: 6),
            for (final issue in issues)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(
                  switch (issue.kind) {
                    CartStockIssueKind.insufficientStock =>
                      '• ${issue.productName}: trong giỏ ${issue.requestedQuantity} ${issue.unit}, '
                          'tồn kho hiện có ${issue.availableStock} ${issue.unit}.',
                    CartStockIssueKind.outOfStock =>
                      '• ${issue.productName}: hiện đã hết hàng (tồn kho: 0 ${issue.unit}).',
                    CartStockIssueKind.hiddenOrUnavailable =>
                      '• ${issue.productName}: sản phẩm đang tạm ẩn hoặc không còn bán.',
                    CartStockIssueKind.unverified =>
                      '• ${issue.productName}: chưa xác minh được tồn kho.',
                  },
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: titleColor,
                    fontWeight: FontWeight.w600,
                    fontFeatures: RenderDesignTokens.tabularFigures,
                  ),
                ),
              ),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                key: const ValueKey('cart_retry_stock_check'),
                style: OutlinedButton.styleFrom(
                  backgroundColor: RenderDesignTokens.cardSurface,
                  foregroundColor: titleColor,
                  side: BorderSide(color: borderColor),
                ),
                onPressed: () =>
                    unawaited(orderFlow.stallCheck.verifyCart(force: true)),
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Kiểm tra lại tồn kho'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCartCheckErrorBanner(
    BuildContext context,
    CartStallCheckResult result,
    RenderOrderFlowScope orderFlow,
  ) {
    final theme = Theme.of(context);
    final isStallError = result.isStallCheckError;
    return Padding(
      padding: const EdgeInsets.only(top: RenderDesignTokens.spaceMd),
      child: RenderSurfaceCard(
        key: const ValueKey('cart_stock_check_error'),
        backgroundColor: RenderDesignTokens.warningSurface,
        borderColor: RenderDesignTokens.warningBorder,
        borderRadius: RenderDesignTokens.radiusBanner,
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 1),
                  child: Icon(
                    Icons.wifi_off_outlined,
                    size: 19,
                    color: RenderDesignTokens.warningForeground,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isStallError
                        ? (result.failure?.message ??
                              'Chưa kiểm tra được trạng thái gian hàng.')
                        : (result.failure?.message ??
                              'Chưa xác minh được tồn kho sản phẩm trong giỏ.'),
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: RenderDesignTokens.warningForeground,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Giỏ hàng vẫn được giữ nguyên và tạm khóa gửi đơn cho tới khi xác minh xong. '
              'Vui lòng thử kiểm tra lại.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: RenderDesignTokens.inkPrimary,
              ),
            ),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                key: const ValueKey('cart_retry_check_error'),
                style: OutlinedButton.styleFrom(
                  backgroundColor: RenderDesignTokens.cardSurface,
                  foregroundColor: RenderDesignTokens.warningForeground,
                  side: const BorderSide(
                    color: RenderDesignTokens.warningBorder,
                  ),
                ),
                onPressed: () =>
                    unawaited(orderFlow.stallCheck.verifyCart(force: true)),
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Thử kiểm tra lại'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRenderStockBadge(CartStockIssue issue) {
    final isError =
        issue.kind == CartStockIssueKind.outOfStock ||
        issue.kind == CartStockIssueKind.hiddenOrUnavailable;
    final label = switch (issue.kind) {
      CartStockIssueKind.insufficientStock =>
        'Vượt tồn kho (còn ${issue.availableStock} ${issue.unit})',
      CartStockIssueKind.outOfStock => 'Hết hàng (tồn kho: 0)',
      CartStockIssueKind.hiddenOrUnavailable => 'Tạm ẩn / không còn bán',
      CartStockIssueKind.unverified => 'Chưa xác minh tồn kho',
    };
    return RenderStatusPill(
      key: ValueKey('cart_stock_status_badge_${issue.productId}'),
      label: label,
      icon: isError ? Icons.block_outlined : Icons.inventory_2_outlined,
      backgroundColor: isError
          ? RenderDesignTokens.errorSurface
          : RenderDesignTokens.warningSurface,
      borderColor: isError
          ? RenderDesignTokens.errorBorder
          : RenderDesignTokens.warningBorder,
      foregroundColor: isError
          ? RenderDesignTokens.errorForeground
          : RenderDesignTokens.warningForeground,
      compact: true,
    );
  }

  Widget _buildRenderStallBadge(CartStallIssue stallIssue) {
    final isLocked = stallIssue.kind == CartStallIssueKind.locked;
    final label = switch (stallIssue.kind) {
      CartStallIssueKind.locked => 'Gian hàng bị khóa',
      CartStallIssueKind.notApproved =>
        stallIssue.serverStatus == 'rejected'
            ? 'Gian hàng bị từ chối'
            : 'Gian hàng chưa duyệt',
      CartStallIssueKind.missing => 'Chưa xác minh được sạp',
    };
    return RenderStatusPill(
      key: ValueKey('cart_stall_status_badge_${stallIssue.stallId}'),
      label: label,
      icon: isLocked ? Icons.lock_outline : Icons.info_outline,
      backgroundColor: isLocked
          ? RenderDesignTokens.errorSurface
          : RenderDesignTokens.warningSurface,
      borderColor: isLocked
          ? RenderDesignTokens.errorBorder
          : RenderDesignTokens.warningBorder,
      foregroundColor: isLocked
          ? RenderDesignTokens.errorForeground
          : RenderDesignTokens.warningForeground,
      compact: true,
    );
  }

  Widget _buildBulkSelectionBar(
    BuildContext context, {
    required CartController cart,
    required List<CartItem> ordered,
    required Set<String> selectedIds,
  }) {
    final theme = Theme.of(context);
    final selectedCount = selectedIds.length;
    final allSelected = ordered.isNotEmpty && selectedCount == ordered.length;
    final checkboxValue = selectedCount == 0
        ? false
        : (allSelected ? true : null);
    return Padding(
      padding: const EdgeInsets.only(top: RenderDesignTokens.spaceMd),
      child: RenderSurfaceCard(
        key: const ValueKey('cart_bulk_bar'),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: SizedBox(
          width: double.infinity,
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(
                  RenderDesignTokens.radiusSm,
                ),
                onTap: () => _toggleSelectAll(ordered, !allSelected),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Checkbox(
                      key: const ValueKey('cart_select_all'),
                      tristate: true,
                      value: checkboxValue,
                      onChanged: (_) => _toggleSelectAll(ordered, !allSelected),
                    ),
                    Flexible(
                      child: Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Chọn tất cả',
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: RenderDesignTokens.inkPrimary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              'Đã chọn $selectedCount/${ordered.length} dòng',
                              key: const ValueKey('cart_selected_count'),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: RenderDesignTokens.inkSecondary,
                                fontFeatures: RenderDesignTokens.tabularFigures,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              OutlinedButton(
                key: const ValueKey('cart_bulk_delete'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: RenderDesignTokens.errorForeground,
                  backgroundColor: selectedCount > 0
                      ? RenderDesignTokens.errorSurface
                      : RenderDesignTokens.softCreamTint,
                  side: BorderSide(
                    color: selectedCount > 0
                        ? RenderDesignTokens.errorBorder
                        : RenderDesignTokens.cardBorder,
                  ),
                  minimumSize: const Size(
                    RenderDesignTokens.minTouchTarget,
                    RenderDesignTokens.minTouchTarget,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                ),
                onPressed: selectedCount == 0
                    ? null
                    : () => unawaited(_deleteSelected(cart, selectedIds)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.delete_sweep_outlined, size: 19),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'Xóa đã chọn ($selectedCount)',
                        softWrap: true,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRenderCartItemCard(
    BuildContext context, {
    required CartController? cart,
    required CartItem item,
    required CartStallIssue? stallIssue,
    required CartStockIssue? stockIssue,
    required bool isSelected,
  }) {
    final theme = Theme.of(context);
    final isLocked = stallIssue?.kind == CartStallIssueKind.locked;
    final isStockError =
        stockIssue?.kind == CartStockIssueKind.outOfStock ||
        stockIssue?.kind == CartStockIssueKind.hiddenOrUnavailable;
    final hasIssue = stallIssue != null || stockIssue != null;
    final hasNote = item.note.isNotEmpty;
    final stallName = stallIssue?.stallName ?? item.product.stallName;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: RenderSurfaceCard(
        key: ValueKey('cart_item_${item.id}'),
        backgroundColor: isLocked || isStockError
            ? const Color(0xFFFFFBF9)
            : RenderDesignTokens.cardSurface,
        borderColor: isLocked || isStockError
            ? RenderDesignTokens.errorBorder
            : (hasIssue
                  ? RenderDesignTokens.warningBorder
                  : (isSelected
                        ? RenderDesignTokens.deepGreen
                        : RenderDesignTokens.cardBorder)),
        borderWidth: isLocked || isStockError || isSelected ? 1.3 : 1,
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Checkbox(
                  key: ValueKey('cart_select_${item.id}'),
                  value: isSelected,
                  onChanged: cart == null
                      ? null
                      : (_) => _toggleSelectItem(item.id),
                ),
                CatalogProductImage(
                  url: item.product.imageUrl,
                  variant: CatalogProductImageVariant.thumbnail,
                  width: 64,
                  height: 64,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.product.name,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: RenderDesignTokens.inkPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(top: 2),
                            child: Icon(
                              Icons.storefront_outlined,
                              size: 14,
                              color: RenderDesignTokens.inkSecondary,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              stallName,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: RenderDesignTokens.inkSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Giá: ${formatVnd(item.product.priceVnd)} / ${item.product.unit}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: RenderDesignTokens.inkSecondary,
                          fontFeatures: RenderDesignTokens.tabularFigures,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Thành tiền: ${formatVnd(item.subtotalVnd)}',
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: RenderDesignTokens.deepGreenDark,
                          fontWeight: FontWeight.w700,
                          fontFeatures: RenderDesignTokens.tabularFigures,
                        ),
                      ),
                      if (stockIssue != null) ...[
                        const SizedBox(height: 6),
                        _buildRenderStockBadge(stockIssue),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            if (hasNote) ...[
              const SizedBox(height: 8),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: RenderDesignTokens.softCreamTint,
                  borderRadius: BorderRadius.circular(
                    RenderDesignTokens.radiusSm,
                  ),
                  border: Border.all(color: RenderDesignTokens.hairlineDivider),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.sticky_note_2_outlined,
                        size: 15,
                        color: RenderDesignTokens.deepGreen,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Ghi chú: ${item.note}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: RenderDesignTokens.inkPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: RenderDesignTokens.softCreamTint,
                    borderRadius: BorderRadius.circular(
                      RenderDesignTokens.radiusBanner,
                    ),
                    border: Border.all(color: RenderDesignTokens.cardBorder),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        IconButton(
                          key: ValueKey('cart_decrease_${item.id}'),
                          tooltip: 'Giảm số lượng',
                          style: IconButton.styleFrom(
                            backgroundColor: RenderDesignTokens.cardSurface,
                            foregroundColor: RenderDesignTokens.deepGreen,
                            minimumSize: const Size(
                              RenderDesignTokens.minTouchTarget,
                              RenderDesignTokens.minTouchTarget,
                            ),
                            side: const BorderSide(
                              color: RenderDesignTokens.cardBorder,
                            ),
                          ),
                          onPressed: cart == null
                              ? null
                              : () {
                                  if (item.quantity == 1) {
                                    _delete(cart, item, fromDecrease: true);
                                  } else {
                                    _changeQuantity(
                                      cart,
                                      item,
                                      item.quantity - 1,
                                      stockIssue: stockIssue,
                                    );
                                  }
                                },
                          icon: const Icon(Icons.remove),
                        ),
                        Tooltip(
                          message: 'Nhập số lượng trực tiếp',
                          child: Material(
                            color: RenderDesignTokens.cardSurface,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                RenderDesignTokens.radiusControl,
                              ),
                              side: const BorderSide(
                                color: RenderDesignTokens.softGreenBorder,
                              ),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              key: ValueKey('cart_quantity_${item.id}'),
                              onTap: cart == null
                                  ? null
                                  : () => unawaited(
                                      _editQuantity(
                                        cart,
                                        item,
                                        stockIssue: stockIssue,
                                      ),
                                    ),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minHeight: RenderDesignTokens.minTouchTarget,
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 8,
                                  ),
                                  child: Wrap(
                                    spacing: 4,
                                    runSpacing: 2,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        'Số lượng: ${item.quantity} ${item.product.unit}',
                                        style: theme.textTheme.labelLarge
                                            ?.copyWith(
                                              color:
                                                  RenderDesignTokens.inkPrimary,
                                              fontWeight: FontWeight.w700,
                                              fontFeatures: RenderDesignTokens
                                                  .tabularFigures,
                                            ),
                                      ),
                                      const Icon(
                                        Icons.edit_outlined,
                                        size: 16,
                                        color: RenderDesignTokens.deepGreen,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        IconButton(
                          key: ValueKey('cart_increase_${item.id}'),
                          tooltip: 'Tăng số lượng',
                          style: IconButton.styleFrom(
                            backgroundColor: RenderDesignTokens.cardSurface,
                            foregroundColor: RenderDesignTokens.deepGreen,
                            minimumSize: const Size(
                              RenderDesignTokens.minTouchTarget,
                              RenderDesignTokens.minTouchTarget,
                            ),
                            side: const BorderSide(
                              color: RenderDesignTokens.cardBorder,
                            ),
                          ),
                          onPressed: cart == null
                              ? null
                              : () => _changeQuantity(
                                  cart,
                                  item,
                                  item.quantity + 1,
                                  stockIssue: stockIssue,
                                ),
                          icon: const Icon(Icons.add),
                        ),
                      ],
                    ),
                  ),
                ),
                OutlinedButton.icon(
                  key: ValueKey('cart_note_${item.id}'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(
                      RenderDesignTokens.minTouchTarget,
                      RenderDesignTokens.minTouchTarget,
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  onPressed: cart == null ? null : () => _editNote(cart, item),
                  icon: const Icon(Icons.edit_note, size: 19),
                  label: const Text('Sửa ghi chú'),
                ),
                IconButton(
                  key: ValueKey('cart_delete_${item.id}'),
                  tooltip: 'Xóa dòng hàng',
                  style: IconButton.styleFrom(
                    backgroundColor: RenderDesignTokens.errorSurface,
                    foregroundColor: RenderDesignTokens.errorForeground,
                    minimumSize: const Size(
                      RenderDesignTokens.minTouchTarget,
                      RenderDesignTokens.minTouchTarget,
                    ),
                    side: const BorderSide(
                      color: RenderDesignTokens.errorBorder,
                    ),
                  ),
                  onPressed: cart == null ? null : () => _delete(cart, item),
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRenderPinnedBottomBar(
    BuildContext context, {
    required CartController? cart,
    required RenderOrderFlowScope? orderFlow,
    required List<CartItem> ordered,
    required bool blockedInCart,
  }) {
    final theme = Theme.of(context);
    return Material(
      key: const ValueKey('cart_pinned_bottom_bar'),
      color: RenderDesignTokens.cardSurface,
      elevation: 0,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: RenderDesignTokens.cardBorder)),
        ),
        child: SafeArea(
          top: false,
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: RenderDesignTokens.maxContentWidth,
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Tạm tính tiền hàng: ${formatVnd(cart?.totalVnd ?? 0)}',
                      key: const ValueKey('cart_total'),
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: RenderDesignTokens.deepGreenDark,
                        fontWeight: FontWeight.w800,
                        fontFeatures: RenderDesignTokens.tabularFigures,
                      ),
                    ),
                    if (orderFlow != null) ...[
                      const SizedBox(height: 10),
                      FilledButton(
                        key: const ValueKey('open_api_order_confirm'),
                        style: FilledButton.styleFrom(
                          backgroundColor: RenderDesignTokens.deepGreen,
                          foregroundColor: Colors.white,
                          minimumSize: const Size.fromHeight(
                            RenderDesignTokens.minTouchTarget,
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 10,
                          ),
                        ),
                        onPressed:
                            ordered.isEmpty || cart == null || blockedInCart
                            ? null
                            : () {
                                if (!_hasAccess) return;
                                ScaffoldMessenger.maybeOf(
                                  context,
                                )?.hideCurrentSnackBar();
                                Navigator.push<void>(
                                  context,
                                  MaterialPageRoute<void>(
                                    builder: (_) => RenderOrderConfirmPage(
                                      transport: widget.transport!,
                                    ),
                                  ),
                                );
                              },
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              blockedInCart
                                  ? Icons.lock_outline
                                  : Icons.fact_check_outlined,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            const Flexible(
                              child: Text(
                                'Tiếp tục xác nhận đặt đơn',
                                textAlign: TextAlign.center,
                                softWrap: true,
                              ),
                            ),
                          ],
                        ),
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

  Widget _buildCartBody(
    BuildContext context, {
    required CartController? cart,
    required RenderOrderFlowScope? orderFlow,
    required CartStallCheckResult? stallCheck,
    required List<CartItem> ordered,
    required Map<String, List<CartItem>> groups,
    required Set<String> selectedIds,
    required bool blockedInCart,
  }) {
    final renderUi = _isApiSession;
    final theme = Theme.of(context);
    return SafeArea(
      bottom: !renderUi,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView.builder(
            key: PageStorageKey(
              _isApiSession ? 'api_cart_list' : 'demo_cart_list',
            ),
            controller: _scroll,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.fromLTRB(
              16,
              renderUi ? 12 : 16,
              16,
              renderUi ? 24 : 16,
            ),
            itemCount: ordered.length + 2,
            itemBuilder: (context, index) {
              if (index == 0) {
                if (renderUi) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      RenderSurfaceCard(
                        borderColor: cart?.market != null
                            ? RenderDesignTokens.softGreenBorder
                            : RenderDesignTokens.cardBorder,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Padding(
                                  padding: EdgeInsets.only(top: 2),
                                  child: Icon(
                                    Icons.storefront_rounded,
                                    size: 19,
                                    color: RenderDesignTokens.deepGreen,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    cart?.market?.name ?? 'Chưa chọn chợ',
                                    style: theme.textTheme.titleLarge?.copyWith(
                                      color: RenderDesignTokens.inkPrimary,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (ordered.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Align(
                                alignment: Alignment.centerLeft,
                                child: RenderStatusPill(
                                  label:
                                      '${ordered.length} món · ${groups.length} sạp',
                                  icon: Icons.shopping_bag_outlined,
                                  backgroundColor:
                                      RenderDesignTokens.softGreenSurface,
                                  borderColor:
                                      RenderDesignTokens.softGreenBorder,
                                  foregroundColor:
                                      RenderDesignTokens.deepGreenDark,
                                  compact: true,
                                ),
                              ),
                            ],
                            const SizedBox(height: 4),
                            Text(
                              'Giỏ hàng chỉ giữ tạm trong bộ nhớ cho phiên hiện tại và '
                              'sẽ xóa khi đổi chợ, đăng xuất hoặc đóng ứng dụng.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: RenderDesignTokens.inkSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (orderFlow != null &&
                          ordered.isNotEmpty &&
                          (stallCheck == null || stallCheck.isChecking))
                        Padding(
                          padding: const EdgeInsets.only(
                            top: RenderDesignTokens.spaceMd,
                          ),
                          child: RenderSurfaceCard(
                            key: const ValueKey('cart_verification_loading'),
                            backgroundColor: RenderDesignTokens.softCreamTint,
                            borderColor: RenderDesignTokens.cardBorder,
                            borderRadius: RenderDesignTokens.radiusBanner,
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              children: [
                                if (stallCheck?.isChecking ?? false) ...[
                                  const Icon(
                                    Icons.sync_rounded,
                                    size: 18,
                                    color: RenderDesignTokens.deepGreen,
                                  ),
                                  const SizedBox(width: 10),
                                  const Expanded(
                                    child: Text(
                                      'Đang làm mới trạng thái gian hàng và tồn kho…',
                                    ),
                                  ),
                                ] else ...[
                                  const Icon(
                                    Icons.info_outline,
                                    size: 18,
                                    color: RenderDesignTokens.inkSecondary,
                                  ),
                                  const SizedBox(width: 8),
                                  const Expanded(
                                    child: Text(
                                      'Chưa xác minh tồn kho cho giỏ hàng hiện tại.',
                                    ),
                                  ),
                                  TextButton(
                                    key: const ValueKey(
                                      'cart_retry_unverified_snapshot',
                                    ),
                                    onPressed: () => unawaited(
                                      orderFlow.stallCheck.verifyCart(
                                        force: true,
                                      ),
                                    ),
                                    child: const Text('Kiểm tra'),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      if (orderFlow != null &&
                          stallCheck != null &&
                          stallCheck.hasStallIssues)
                        _buildCartStallBanner(
                          context,
                          stallCheck,
                          orderFlow,
                          renderUi: true,
                        ),
                      if (orderFlow != null &&
                          stallCheck != null &&
                          stallCheck.hasBlockingStockIssues)
                        _buildCartStockBanner(context, stallCheck, orderFlow),
                      if (orderFlow != null &&
                          stallCheck != null &&
                          (stallCheck.isError || stallCheck.hasUnverifiedStock))
                        _buildCartCheckErrorBanner(
                          context,
                          stallCheck,
                          orderFlow,
                        ),
                      if (ordered.isNotEmpty && cart != null)
                        _buildBulkSelectionBar(
                          context,
                          cart: cart,
                          ordered: ordered,
                          selectedIds: selectedIds,
                        ),
                      if (ordered.isEmpty) ...[
                        const SizedBox(height: RenderDesignTokens.spaceLg),
                        const RenderStatusStateView(
                          key: ValueKey('cart_empty_state'),
                          icon: Icons.shopping_basket_outlined,
                          iconBackground: RenderDesignTokens.softGreenSurface,
                          iconColor: RenderDesignTokens.deepGreen,
                          title: 'Giỏ hàng đang trống.',
                          message:
                              'Chọn chợ, duyệt gian hàng và thêm sản phẩm còn hàng để chuẩn bị đặt đơn.',
                        ),
                      ],
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      cart?.market?.name ?? 'Chưa chọn chợ',
                      style: theme.textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Giỏ hàng và giá đều là dữ liệu mẫu. Giỏ chỉ giữ trong bộ nhớ, '
                      'sẽ mất khi khởi động lại ứng dụng.',
                    ),
                    if (ordered.isEmpty) ...[
                      const SizedBox(height: 24),
                      const Text('Giỏ hàng đang trống.'),
                    ],
                  ],
                );
              }
              if (index == ordered.length + 1) {
                if (renderUi) {
                  return Padding(
                    padding: const EdgeInsets.only(top: 8, bottom: 8),
                    child: RenderSurfaceCard(
                      borderColor: RenderDesignTokens.cardBorder,
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Chưa gồm phí dịch vụ. Giá, tồn kho và trạng thái gian hàng '
                            'sẽ được hệ thống kiểm tra lại trước khi đặt đơn.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: RenderDesignTokens.inkSecondary,
                            ),
                          ),
                          if (blockedInCart) ...[
                            const SizedBox(height: 10),
                            RenderInfoBanner(
                              icon: Icons.lock_outline,
                              message:
                                  (stallCheck != null &&
                                      stallCheck.hasStallIssues)
                                  ? 'Cần tự bỏ các món thuộc gian hàng bị khóa hoặc chưa xác minh trước khi tiếp tục xác nhận đặt đơn.'
                                  : (stallCheck != null &&
                                        stallCheck.hasBlockingStockIssues)
                                  ? 'Cần điều chỉnh số lượng theo tồn kho hiện có hoặc bỏ món hết hàng / tạm ẩn trước khi tiếp tục xác nhận đặt đơn.'
                                  : (stallCheck != null &&
                                        (stallCheck.isError ||
                                            stallCheck.hasUnverifiedStock))
                                  ? 'Chưa xác minh được trạng thái giỏ hàng do lỗi kết nối. Vui lòng thử kiểm tra lại trước khi đặt đơn.'
                                  : 'Đang kiểm tra trạng thái gian hàng và tồn kho…',
                              backgroundColor: RenderDesignTokens.errorSurface,
                              borderColor: RenderDesignTokens.errorBorder,
                              iconColor: RenderDesignTokens.errorForeground,
                              textColor: RenderDesignTokens.errorForeground,
                            ),
                          ],
                          if (orderFlow == null ||
                              !orderFlow.allowOrderCreation)
                            Padding(
                              padding: const EdgeInsets.only(top: 10),
                              child: RenderSurfaceCard(
                                backgroundColor:
                                    RenderDesignTokens.softCreamTint,
                                borderColor: RenderDesignTokens.cardBorder,
                                borderRadius: RenderDesignTokens.radiusControl,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Padding(
                                      padding: EdgeInsets.only(top: 1),
                                      child: Icon(
                                        Icons.shield_outlined,
                                        size: 17,
                                        color: RenderDesignTokens.inkSecondary,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'Chức năng gửi đơn hiện tạm khóa; bạn vẫn có thể mở màn xác nhận với phí giao hàng dự kiến 15.000 ₫.',
                                        key: const ValueKey(
                                          'api_cart_checkout_disabled_note',
                                        ),
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: RenderDesignTokens
                                                  .inkSecondary,
                                            ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                }
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Tạm tính tiền hàng: ${formatVnd(cart?.totalVnd ?? 0)}',
                        key: const ValueKey('cart_total'),
                        style: theme.textTheme.titleLarge,
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Chưa gồm phí dịch vụ. Không phải số tiền thanh toán chính thức; '
                        'Backend cần kiểm tra lại giá và trạng thái trước khi đặt đơn.',
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        key: const ValueKey('open_checkout'),
                        onPressed: ordered.isEmpty
                            ? null
                            : () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const CheckoutPage(),
                                ),
                              ),
                        child: const Text('Tiếp tục checkout · Demo'),
                      ),
                    ],
                  ),
                );
              }
              final item = ordered[index - 1];
              final startGroup =
                  index == 1 ||
                  ordered[index - 2].product.stallId != item.product.stallId;
              final stallIssue = _isApiSession
                  ? stallCheck?.issueForStall(item.product.stallId)
                  : null;
              final stockIssue = _isApiSession
                  ? stallCheck?.stockIssueForProduct(item.product.id)
                  : null;
              if (renderUi) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (startGroup)
                      Padding(
                        padding: EdgeInsets.only(
                          top: index == 1 ? 10 : 8,
                          bottom: 6,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Icon(
                                    Icons.storefront_outlined,
                                    size: 18,
                                    color:
                                        stallIssue?.kind ==
                                            CartStallIssueKind.locked
                                        ? RenderDesignTokens.errorForeground
                                        : RenderDesignTokens.deepGreen,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    'Gian hàng: ${stallIssue?.stallName ?? item.product.stallName}',
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(
                                          color: RenderDesignTokens.inkPrimary,
                                          fontWeight: FontWeight.w700,
                                        ),
                                  ),
                                ),
                              ],
                            ),
                            if (stallIssue != null) ...[
                              const SizedBox(height: 6),
                              _buildRenderStallBadge(stallIssue),
                            ],
                          ],
                        ),
                      ),
                    _buildRenderCartItemCard(
                      context,
                      cart: cart,
                      item: item,
                      stallIssue: stallIssue,
                      stockIssue: stockIssue,
                      isSelected: selectedIds.contains(item.id),
                    ),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (startGroup)
                    Padding(
                      padding: const EdgeInsets.only(top: 24, bottom: 8),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'Gian hàng: ${stallIssue?.stallName ?? item.product.stallName}',
                            style: theme.textTheme.titleMedium,
                          ),
                          if (stallIssue != null)
                            DecoratedBox(
                              key: ValueKey(
                                'cart_stall_status_badge_${stallIssue.stallId}',
                              ),
                              decoration: BoxDecoration(
                                color:
                                    stallIssue.kind == CartStallIssueKind.locked
                                    ? CustomerOrderPalette.errorSurface
                                    : CustomerOrderPalette.softCreamTint,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color:
                                      stallIssue.kind ==
                                          CartStallIssueKind.locked
                                      ? CustomerOrderPalette.errorBorder
                                      : CustomerOrderPalette.cardBorder,
                                ),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 3,
                                ),
                                child: Text(
                                  switch (stallIssue.kind) {
                                    CartStallIssueKind.locked =>
                                      'Gian hàng bị khóa',
                                    CartStallIssueKind.notApproved =>
                                      stallIssue.serverStatus == 'rejected'
                                          ? 'Gian hàng bị từ chối'
                                          : 'Gian hàng chưa duyệt',
                                    CartStallIssueKind.missing =>
                                      'Chưa xác minh được sạp',
                                  },
                                  style: TextStyle(
                                    color:
                                        stallIssue.kind ==
                                            CartStallIssueKind.locked
                                        ? CustomerOrderPalette.errorForeground
                                        : CustomerOrderPalette.inkSecondary,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  Card(
                    key: ValueKey('cart_item_${item.id}'),
                    shape: stallIssue != null
                        ? RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(
                              color:
                                  stallIssue.kind == CartStallIssueKind.locked
                                  ? CustomerOrderPalette.errorBorder
                                  : CustomerOrderPalette.cardBorder,
                            ),
                          )
                        : null,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            item.product.name,
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '${_isApiSession ? "Giá" : "Giá mẫu"}: ${formatVnd(item.product.priceVnd)} / ${item.product.unit}',
                          ),
                          Text(
                            'Ghi chú: ${item.note.isEmpty ? "Chưa có" : item.note}',
                          ),
                          Text(
                            '${_isApiSession ? "Thành tiền" : "Thành tiền mẫu"}: ${formatVnd(item.subtotalVnd)}',
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              IconButton(
                                key: ValueKey('cart_decrease_${item.id}'),
                                tooltip: 'Giảm số lượng',
                                onPressed: cart == null
                                    ? null
                                    : () {
                                        if (item.quantity == 1) {
                                          _delete(cart, item);
                                        } else {
                                          _changeQuantity(
                                            cart,
                                            item,
                                            item.quantity - 1,
                                          );
                                        }
                                      },
                                icon: const Icon(Icons.remove),
                              ),
                              OutlinedButton.icon(
                                key: ValueKey('cart_quantity_${item.id}'),
                                onPressed: cart == null
                                    ? null
                                    : () =>
                                          unawaited(_editQuantity(cart, item)),
                                icon: const Icon(Icons.edit_outlined, size: 18),
                                label: Text(
                                  'Số lượng: ${item.quantity} ${item.product.unit}',
                                ),
                              ),
                              IconButton(
                                key: ValueKey('cart_increase_${item.id}'),
                                tooltip: 'Tăng số lượng',
                                onPressed: cart == null
                                    ? null
                                    : () => _changeQuantity(
                                        cart,
                                        item,
                                        item.quantity + 1,
                                      ),
                                icon: const Icon(Icons.add),
                              ),
                              TextButton.icon(
                                key: ValueKey('cart_note_${item.id}'),
                                onPressed: cart == null
                                    ? null
                                    : () => _editNote(cart, item),
                                icon: const Icon(Icons.edit_note),
                                label: const Text('Sửa ghi chú'),
                              ),
                              IconButton(
                                key: ValueKey('cart_delete_${item.id}'),
                                tooltip: 'Xóa dòng hàng',
                                onPressed: cart == null
                                    ? null
                                    : () => _delete(cart, item),
                                icon: const Icon(Icons.delete_outline),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildCartPageContent(
    BuildContext context, {
    required CartController? cart,
    required RenderOrderFlowScope? orderFlow,
    required CartStallCheckResult? stallCheck,
  }) {
    final groups = <String, List<CartItem>>{};
    for (final item in cart?.items ?? <CartItem>[]) {
      groups.putIfAbsent(item.product.stallId, () => []).add(item);
    }
    final ordered = groups.values.expand((items) => items).toList();
    final validIds = {for (final item in ordered) item.id};
    final selectedIds = _selectedIds.where(validIds.contains).toSet();
    final blockedInCart =
        orderFlow != null &&
        ordered.isNotEmpty &&
        (stallCheck == null || !stallCheck.canSubmitOrder);

    final listBody = _buildCartBody(
      context,
      cart: cart,
      orderFlow: orderFlow,
      stallCheck: stallCheck,
      ordered: ordered,
      groups: groups,
      selectedIds: selectedIds,
      blockedInCart: blockedInCart,
    );
    final pinnedBar = _isApiSession
        ? _buildRenderPinnedBottomBar(
            context,
            cart: cart,
            orderFlow: orderFlow,
            ordered: ordered,
            blockedInCart: blockedInCart,
          )
        : null;

    if (widget.embedded) {
      if (pinnedBar == null) return listBody;
      return Column(
        children: [
          Expanded(child: listBody),
          pinnedBar,
        ],
      );
    }
    final useFallbackSurface =
        _isApiSession && !AppTheme.isRenderTheme(context);
    return Scaffold(
      backgroundColor: useFallbackSurface
          ? RenderDesignTokens.creamBackground
          : null,
      appBar: _isApiSession
          ? buildCustomerOrderAppBar('Giỏ hàng')
          : AppBar(title: const Text('Giỏ hàng · Demo')),
      body: listBody,
      bottomNavigationBar: pinnedBar,
    );
  }

  @override
  Widget build(BuildContext context) {
    final cart = CartScope.maybeOfTransport(context, widget.transport);
    final orderFlow = _isApiSession
        ? RenderOrderFlowScope.maybeOf(context, widget.transport)
        : null;
    final page = (orderFlow != null && cart != null)
        ? ListenableBuilder(
            listenable: orderFlow.stallCheck,
            builder: (context, _) => _buildCartPageContent(
              context,
              cart: cart,
              orderFlow: orderFlow,
              stallCheck: orderFlow.stallCheck.resultForCart(cart),
            ),
          )
        : _buildCartPageContent(
            context,
            cart: cart,
            orderFlow: orderFlow,
            stallCheck: null,
          );
    return CatalogAccessBoundary(transport: widget.transport, child: page);
  }
}
