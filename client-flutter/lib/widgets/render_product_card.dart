import 'dart:async';

import 'package:flutter/material.dart';

import '../models/cart_item.dart';
import '../models/market.dart';
import '../models/product.dart';
import '../services/catalog_http_client.dart';
import '../state/cart_controller.dart';
import '../state/cart_scope.dart';
import '../theme/app_theme.dart';
import '../utils/currency_formatter.dart';
import 'cart_item_delete_helper.dart';
import 'catalog_product_image.dart';
import 'render_ui_surfaces.dart';

/// Thẻ sản phẩm chuẩn hóa cho bản khách hàng: ảnh có dự phòng, tên, giá/đơn vị,
/// tên gian hàng, trạng thái còn hàng và bộ điều khiển đồng bộ số lượng với giỏ
/// dùng chung (hiện nút + khi số lượng dòng không ghi chú bằng 0, hiện − / số / +
/// khi đã có trong giỏ và giữ nguyên các dòng có ghi chú).
class RenderProductCard extends StatelessWidget {
  const RenderProductCard({
    super.key,
    required this.market,
    required this.product,
    required this.transport,
    required this.onTap,
    this.padding = const EdgeInsets.fromLTRB(16, 5, 16, 5),
  });

  final Market market;
  final Product product;
  final CatalogHttpClient? transport;
  final VoidCallback onTap;
  final EdgeInsetsGeometry padding;

  void _quickAdd(BuildContext context, {bool showFeedback = true}) {
    final activeTransport = transport;
    final cart = CartScope.maybeOfTransport(context, activeTransport);
    if (cart == null || activeTransport == null || !activeTransport.hasAccess) {
      return;
    }
    if (product.marketId != market.id ||
        (cart.market != null && cart.market!.id != market.id)) {
      _showSnackBar(
        context,
        'Sản phẩm không thuộc chợ đang mua. Hãy chọn lại chợ.',
      );
      return;
    }
    if (!product.inStock) {
      _showSnackBar(context, 'Sản phẩm đã hết hàng, không thể thêm vào giỏ.');
      return;
    }
    final stockLimit = product.stockQuantity;
    if (stockLimit != null) {
      final inCartQty = cart.totalQuantityForProduct(product.id);
      if (inCartQty >= stockLimit) {
        _showSnackBar(
          context,
          'Số lượng trong giỏ đã đạt tồn kho hiện có ($stockLimit ${product.unit}).',
        );
        return;
      }
    }
    try {
      // Nút + luôn cộng 1 đơn vị vào dòng không ghi chú, giữ nguyên các dòng có ghi chú.
      cart.add(market: market, product: product, quantity: 1);
      FocusScope.of(context).unfocus();
      if (showFeedback) {
        _showSnackBar(
          context,
          'Đã thêm 1 ${product.unit} ${product.name} vào giỏ.',
        );
      }
    } on CartException catch (error) {
      _showSnackBar(context, error.message);
    }
  }

  void _quickDecrease(
    BuildContext context,
    CartController cart,
    CartItem noNoteItem,
  ) {
    final activeTransport = transport;
    if (activeTransport == null || !activeTransport.hasAccess) return;
    FocusScope.of(context).unfocus();
    if (noNoteItem.quantity > 1) {
      try {
        cart.setQuantity(noNoteItem.id, noNoteItem.quantity - 1);
      } on CartException catch (error) {
        _showSnackBar(context, error.message);
      }
      return;
    }
    unawaited(
      confirmAndRemoveCartItem(
        context,
        cart: cart,
        item: noNoteItem,
        transport: activeTransport,
        allowSkipIfRemembered: true,
      ),
    );
  }

  void _showSnackBar(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Widget _buildAddButton(BuildContext context, {required bool canQuickAdd}) {
    final inStock = product.inStock;
    return IconButton(
      key: ValueKey('quick_add_product_${product.id}'),
      tooltip: inStock
          ? 'Thêm 1 ${product.unit} vào giỏ'
          : 'Sản phẩm đã hết hàng',
      style: IconButton.styleFrom(
        backgroundColor: canQuickAdd
            ? RenderDesignTokens.deepGreen
            : RenderDesignTokens.softCreamTint,
        foregroundColor: canQuickAdd
            ? Colors.white
            : RenderDesignTokens.inkSecondary,
        disabledBackgroundColor: RenderDesignTokens.softCreamTint,
        disabledForegroundColor: RenderDesignTokens.inkSecondary,
        minimumSize: const Size(
          RenderDesignTokens.minTouchTarget,
          RenderDesignTokens.minTouchTarget,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(RenderDesignTokens.radiusControl),
          side: BorderSide(
            color: canQuickAdd
                ? RenderDesignTokens.deepGreen
                : RenderDesignTokens.cardBorder,
          ),
        ),
      ),
      onPressed: canQuickAdd ? () => _quickAdd(context) : null,
      icon: const Icon(Icons.add_rounded),
    );
  }

  Widget _buildStepper(
    BuildContext context, {
    required CartController cart,
    required CartItem noNoteItem,
    required bool canQuickAdd,
  }) {
    final textTheme = Theme.of(context).textTheme;
    return DecoratedBox(
      key: ValueKey('quick_stepper_product_${product.id}'),
      decoration: BoxDecoration(
        color: RenderDesignTokens.softGreenSurface,
        borderRadius: BorderRadius.circular(RenderDesignTokens.radiusControl),
        border: Border.all(color: RenderDesignTokens.softGreenBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            key: ValueKey('quick_decrease_product_${product.id}'),
            tooltip: 'Giảm số lượng ${product.name}',
            style: IconButton.styleFrom(
              foregroundColor: RenderDesignTokens.deepGreenDark,
              minimumSize: const Size(
                RenderDesignTokens.minTouchTarget,
                RenderDesignTokens.minTouchTarget,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(
                  RenderDesignTokens.radiusControl,
                ),
              ),
            ),
            onPressed: () => _quickDecrease(context, cart, noNoteItem),
            icon: const Icon(Icons.remove_rounded),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 26),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                '${noNoteItem.quantity}',
                key: ValueKey('quick_qty_product_${product.id}'),
                textAlign: TextAlign.center,
                style: textTheme.titleSmall?.copyWith(
                  color: RenderDesignTokens.deepGreenDark,
                  fontWeight: FontWeight.w700,
                  fontFeatures: RenderDesignTokens.tabularFigures,
                ),
              ),
            ),
          ),
          IconButton(
            key: ValueKey('quick_add_product_${product.id}'),
            tooltip: 'Tăng số lượng ${product.name}',
            style: IconButton.styleFrom(
              backgroundColor: canQuickAdd
                  ? RenderDesignTokens.deepGreen
                  : RenderDesignTokens.softCreamTint,
              foregroundColor: canQuickAdd
                  ? Colors.white
                  : RenderDesignTokens.inkSecondary,
              minimumSize: const Size(
                RenderDesignTokens.minTouchTarget,
                RenderDesignTokens.minTouchTarget,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(
                  RenderDesignTokens.radiusControl,
                ),
              ),
            ),
            onPressed: canQuickAdd
                ? () => _quickAdd(context, showFeedback: false)
                : null,
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final cart = CartScope.maybeOfTransport(context, transport);
    final hasAccess = transport?.hasAccess ?? false;
    final sameMarket =
        product.marketId == market.id &&
        (cart?.market == null || cart!.market!.id == market.id);
    final inStock = product.inStock;
    final canQuickAdd = cart != null && hasAccess && sameMarket && inStock;
    final noNoteItem = (cart != null && hasAccess && sameMarket)
        ? cart.noNoteItemForProduct(product.id)
        : null;
    final notedCount = (cart != null && hasAccess && sameMarket)
        ? cart.notedLineCountForProduct(product.id)
        : 0;
    final totalQty = (cart != null && hasAccess && sameMarket)
        ? cart.totalQuantityForProduct(product.id)
        : 0;

    return Padding(
      padding: padding,
      child: RenderSurfaceCard(
        inkWellKey: ValueKey('product_${product.id}'),
        onTap: onTap,
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CatalogProductImage(
              url: product.imageUrl,
              variant: CatalogProductImageVariant.thumbnail,
              width: 84,
              height: 84,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    product.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleMedium?.copyWith(
                      color: RenderDesignTokens.inkPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${formatVnd(product.priceVnd)} / ${product.unit}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleSmall?.copyWith(
                      color: RenderDesignTokens.deepGreenDark,
                      fontWeight: FontWeight.w700,
                      fontFeatures: RenderDesignTokens.tabularFigures,
                    ),
                  ),
                  const SizedBox(height: 6),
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
                          product.stallName,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodySmall?.copyWith(
                            color: RenderDesignTokens.inkSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (notedCount > 0) ...[
                    const SizedBox(height: 6),
                    RenderStatusPill(
                      label:
                          'Trong giỏ: $totalQty ($notedCount dòng có ghi chú)',
                      icon: Icons.sticky_note_2_outlined,
                      backgroundColor: RenderDesignTokens.softCreamTint,
                      borderColor: RenderDesignTokens.cardBorder,
                      foregroundColor: RenderDesignTokens.inkPrimary,
                      compact: true,
                    ),
                  ],
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        RenderStatusPill(
                          label: inStock ? 'Còn hàng' : 'Hết hàng',
                          icon: inStock
                              ? Icons.check_circle_outline
                              : Icons.block_outlined,
                          backgroundColor: inStock
                              ? RenderDesignTokens.softGreenSurface
                              : RenderDesignTokens.errorSurface,
                          borderColor: inStock
                              ? RenderDesignTokens.softGreenBorder
                              : RenderDesignTokens.errorBorder,
                          foregroundColor: inStock
                              ? RenderDesignTokens.deepGreen
                              : RenderDesignTokens.errorForeground,
                          compact: true,
                        ),
                        if (noNoteItem != null && cart != null)
                          _buildStepper(
                            context,
                            cart: cart,
                            noNoteItem: noNoteItem,
                            canQuickAdd: canQuickAdd,
                          )
                        else
                          _buildAddButton(context, canQuickAdd: canQuickAdd),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
