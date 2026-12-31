import 'dart:async';

import '../utils/catalog_future.dart';
import 'package:flutter/material.dart';
import '../models/cart_item.dart';
import '../models/market.dart';
import '../models/product.dart';
import '../models/catalog_failure.dart';
import '../services/catalog_services.dart';
import '../state/cart_controller.dart';
import '../state/cart_scope.dart';
import '../state/recently_viewed_controller.dart';
import '../theme/app_theme.dart';
import '../utils/currency_formatter.dart';
import '../widgets/cart_button.dart';
import '../widgets/cart_item_delete_helper.dart';
import '../widgets/cart_note_dialog.dart';
import '../widgets/catalog_access_boundary.dart';
import '../widgets/catalog_product_image.dart';
import '../widgets/render_ui_surfaces.dart';

class CatalogProductDetailPage extends StatefulWidget {
  const CatalogProductDetailPage({
    super.key,
    required this.market,
    required this.productId,
    required this.service,
    this.stallId,
  });
  final Market market;
  final String productId;
  final String? stallId;
  final ProductService service;
  @override
  State<CatalogProductDetailPage> createState() =>
      _CatalogProductDetailPageState();
}

class _CatalogProductDetailPageState extends State<CatalogProductDetailPage> {
  final _noteController = TextEditingController();
  int _quantity = 1;
  late Future<Product> _product;
  Future<Product> _load() async {
    final product = await widget.service.getProduct(
      id: widget.productId,
      marketId: widget.market.id,
      stallId: widget.stallId,
    );
    _recordRecentlyViewed(product);
    return product;
  }

  void _recordRecentlyViewed(Product product) {
    final transport = widget.service.transport;
    if (!widget.service.isHttp ||
        transport == null ||
        product.marketId != widget.market.id) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !transport.hasAccess) return;
      RecentlyViewedScope.readOfTransport(context, transport)?.record(
        market: widget.market,
        product: product,
        stallId: widget.stallId,
      );
      final stock = product.stockQuantity;
      if (stock != null) {
        CartScope.maybeOfTransport(
          context,
          transport,
        )?.syncProductStockIfSameMarket(
          marketId: widget.market.id,
          productId: product.id,
          stockQuantity: product.inStock ? stock : 0,
        );
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _product = observeCatalogLoad(_load());
  }

  @override
  void didUpdateWidget(covariant CatalogProductDetailPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.market.id != widget.market.id ||
        oldWidget.productId != widget.productId ||
        oldWidget.stallId != widget.stallId ||
        oldWidget.service != widget.service) {
      _quantity = 1;
      _noteController.clear();
      _product = observeCatalogLoad(_load());
    }
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  void _addToCart(Product product) {
    final transport = widget.service.transport;
    final cart = CartScope.maybeOfTransport(context, transport);
    if (cart == null || transport == null || !transport.hasAccess) return;
    try {
      cart.add(
        market: widget.market,
        product: product,
        quantity: _quantity,
        note: _noteController.text,
      );
      FocusScope.of(context).unfocus();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Đã thêm ${product.name} vào giỏ.')),
        );
    } on CartException catch (error) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  Future<void> _editCartLineNote(CartController cart, CartItem item) async {
    final transport = widget.service.transport;
    if (transport == null || !transport.hasAccess) return;
    final note = await showDialog<String>(
      context: context,
      builder: (_) => CartNoteDialog(initialNote: item.note),
    );
    if (!mounted || note == null || !transport.hasAccess) return;
    try {
      cart.updateNote(item.id, note);
    } on CartException catch (error) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  void _increaseSelectedQuantity(CartController cart, Product product) {
    final transport = widget.service.transport;
    if (transport == null || !transport.hasAccess) return;
    final stockLimit = cart.effectiveStockLimit(product.id, product: product);
    if (stockLimit != null) {
      final inCart = cart.market?.id == widget.market.id
          ? cart.totalQuantityForProduct(product.id)
          : 0;
      final remaining = stockLimit - inCart;
      if (remaining <= 0) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                'Số lượng trong giỏ đã đạt tồn kho hiện có ($stockLimit ${product.unit}).',
              ),
            ),
          );
        return;
      }
      if (_quantity >= remaining) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                'Tổng số lượng vượt tồn kho hiện có ($stockLimit ${product.unit}). '
                'Chỉ có thể thêm tối đa $remaining ${product.unit}.',
              ),
            ),
          );
        return;
      }
    }
    if (_quantity < CartController.maxExactInteger) {
      setState(() => _quantity++);
    }
  }

  void _changeCartLineQuantity(
    CartController cart,
    CartItem item,
    Product product,
    int delta,
  ) {
    final transport = widget.service.transport;
    if (transport == null || !transport.hasAccess) return;
    if (delta < 0) {
      if (item.quantity > 1) {
        try {
          cart.setQuantity(item.id, item.quantity - 1);
        } on CartException catch (error) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(content: Text(error.message)));
        }
      } else {
        unawaited(
          confirmAndRemoveCartItem(
            context,
            cart: cart,
            item: item,
            transport: transport,
            allowSkipIfRemembered: true,
          ),
        );
      }
      return;
    }
    if (!product.inStock) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Sản phẩm đã hết hàng, không thể tăng số lượng.'),
          ),
        );
      return;
    }
    try {
      cart.setQuantity(item.id, item.quantity + delta);
    } on CartException catch (error) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  Widget _buildExistingCartLinesSection(
    BuildContext context,
    CartController cart,
    Product product,
  ) {
    final lines = cart.items
        .where(
          (item) =>
              item.product.id == product.id &&
              item.product.marketId == widget.market.id,
        )
        .toList();
    if (lines.isEmpty) return const SizedBox.shrink();
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: RenderSurfaceCard(
        key: const ValueKey('detail_existing_cart_lines'),
        padding: const EdgeInsets.all(RenderDesignTokens.spaceLg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            RenderSectionHeader(
              title: 'Dòng hàng này trong giỏ (${lines.length})',
              icon: Icons.shopping_cart_outlined,
              showDivider: false,
            ),
            const SizedBox(height: 10),
            for (var i = 0; i < lines.length; i++) ...[
              if (i > 0) const SizedBox(height: 8),
              Builder(
                builder: (context) {
                  final item = lines[i];
                  final hasNote = item.note.isNotEmpty;
                  return DecoratedBox(
                    key: ValueKey('detail_cart_line_${item.id}'),
                    decoration: BoxDecoration(
                      color: RenderDesignTokens.softCreamTint,
                      borderRadius: BorderRadius.circular(
                        RenderDesignTokens.radiusControl,
                      ),
                      border: Border.all(color: RenderDesignTokens.cardBorder),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Số lượng: ${item.quantity} ${item.product.unit}',
                            style: textTheme.titleSmall?.copyWith(
                              color: RenderDesignTokens.inkPrimary,
                              fontWeight: FontWeight.w700,
                              fontFeatures: RenderDesignTokens.tabularFigures,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Ghi chú: ${hasNote ? item.note : "Chưa có"}',
                            style: textTheme.bodySmall?.copyWith(
                              color: hasNote
                                  ? RenderDesignTokens.inkPrimary
                                  : RenderDesignTokens.inkSecondary,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  color: RenderDesignTokens.cardSurface,
                                  borderRadius: BorderRadius.circular(
                                    RenderDesignTokens.radiusControl,
                                  ),
                                  border: Border.all(
                                    color: RenderDesignTokens.cardBorder,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      key: ValueKey(
                                        'detail_decrease_${item.id}',
                                      ),
                                      tooltip: 'Giảm số lượng',
                                      style: IconButton.styleFrom(
                                        foregroundColor:
                                            RenderDesignTokens.deepGreen,
                                        minimumSize: const Size(
                                          RenderDesignTokens.minTouchTarget,
                                          RenderDesignTokens.minTouchTarget,
                                        ),
                                      ),
                                      onPressed: () => _changeCartLineQuantity(
                                        cart,
                                        item,
                                        product,
                                        -1,
                                      ),
                                      icon: const Icon(Icons.remove_rounded),
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                      ),
                                      child: Text(
                                        '${item.quantity}',
                                        style: textTheme.titleSmall?.copyWith(
                                          color: RenderDesignTokens.inkPrimary,
                                          fontWeight: FontWeight.w700,
                                          fontFeatures:
                                              RenderDesignTokens.tabularFigures,
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      key: ValueKey(
                                        'detail_increase_${item.id}',
                                      ),
                                      tooltip: 'Tăng số lượng',
                                      style: IconButton.styleFrom(
                                        foregroundColor:
                                            RenderDesignTokens.deepGreen,
                                        minimumSize: const Size(
                                          RenderDesignTokens.minTouchTarget,
                                          RenderDesignTokens.minTouchTarget,
                                        ),
                                      ),
                                      onPressed: product.inStock
                                          ? () => _changeCartLineQuantity(
                                              cart,
                                              item,
                                              product,
                                              1,
                                            )
                                          : null,
                                      icon: const Icon(Icons.add_rounded),
                                    ),
                                  ],
                                ),
                              ),
                              OutlinedButton.icon(
                                key: ValueKey('detail_edit_note_${item.id}'),
                                style: OutlinedButton.styleFrom(
                                  backgroundColor:
                                      RenderDesignTokens.cardSurface,
                                  minimumSize: const Size(
                                    RenderDesignTokens.minTouchTarget,
                                    RenderDesignTokens.minTouchTarget,
                                  ),
                                ),
                                onPressed: () => _editCartLineNote(cart, item),
                                icon: const Icon(Icons.edit_note, size: 19),
                                label: const Text('Sửa ghi chú'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildRenderDetail(
    BuildContext context,
    CartController cart,
    Product product,
    bool canAdd,
  ) {
    final textTheme = Theme.of(context).textTheme;
    final inStock = product.inStock;
    final inCartQty = cart.market?.id == widget.market.id
        ? cart.totalQuantityForProduct(product.id)
        : 0;
    return LayoutBuilder(
      builder: (context, constraints) {
        final heroHeight = constraints.maxWidth < 360 ? 196.0 : 228.0;
        return ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            CatalogProductImage(
              url: product.imageUrl,
              variant: CatalogProductImageVariant.hero,
              height: heroHeight,
            ),
            const SizedBox(height: 14),
            RenderSurfaceCard(
              padding: const EdgeInsets.all(RenderDesignTokens.spaceLg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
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
                      ),
                      if (inCartQty > 0)
                        RenderStatusPill(
                          key: const ValueKey('detail_cart_total_qty'),
                          label: 'Trong giỏ: $inCartQty ${product.unit}',
                          icon: Icons.shopping_cart_outlined,
                          backgroundColor: RenderDesignTokens.softCreamTint,
                          borderColor: RenderDesignTokens.softGreenBorder,
                          foregroundColor: RenderDesignTokens.deepGreenDark,
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    product.name,
                    style: textTheme.headlineSmall?.copyWith(
                      color: RenderDesignTokens.inkPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: RenderDesignTokens.softGreenSurface,
                      borderRadius: BorderRadius.circular(
                        RenderDesignTokens.radiusControl,
                      ),
                      border: Border.all(
                        color: RenderDesignTokens.softGreenBorder,
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.sell_outlined,
                            size: 18,
                            color: RenderDesignTokens.deepGreen,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Giá: ${formatVnd(product.priceVnd)} / ${product.unit}',
                              style: textTheme.titleMedium?.copyWith(
                                color: RenderDesignTokens.deepGreenDark,
                                fontWeight: FontWeight.w700,
                                fontFeatures: RenderDesignTokens.tabularFigures,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Divider(
                      height: 1,
                      color: RenderDesignTokens.hairlineDivider,
                    ),
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 2),
                        child: Icon(
                          Icons.location_on_outlined,
                          size: 16,
                          color: RenderDesignTokens.deepGreen,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Chợ: ${widget.market.name}',
                          style: textTheme.bodyMedium?.copyWith(
                            color: RenderDesignTokens.inkPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 2),
                        child: Icon(
                          Icons.storefront_outlined,
                          size: 16,
                          color: RenderDesignTokens.deepGreen,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Gian hàng: ${product.stallName}',
                          style: textTheme.bodyMedium?.copyWith(
                            color: RenderDesignTokens.inkSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (product.description.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: RenderDesignTokens.softCreamTint,
                        borderRadius: BorderRadius.circular(
                          RenderDesignTokens.radiusControl,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(
                          product.description,
                          style: textTheme.bodyMedium?.copyWith(
                            color: RenderDesignTokens.inkPrimary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            RenderSurfaceCard(
              padding: const EdgeInsets.all(RenderDesignTokens.spaceLg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const RenderSectionHeader(
                    title: 'Số lượng',
                    icon: Icons.shopping_basket_outlined,
                    showDivider: false,
                  ),
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: RenderDesignTokens.softCreamTint,
                        borderRadius: BorderRadius.circular(
                          RenderDesignTokens.radiusBanner,
                        ),
                        border: Border.all(
                          color: RenderDesignTokens.cardBorder,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 4,
                        ),
                        child: Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            IconButton(
                              key: const ValueKey('product_quantity_decrease'),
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
                              onPressed: canAdd && _quantity > 1
                                  ? () => setState(() => _quantity--)
                                  : null,
                              icon: const Icon(Icons.remove),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                              child: Text(
                                '$_quantity ${product.unit}',
                                key: const ValueKey('product_quantity'),
                                style: textTheme.titleMedium?.copyWith(
                                  color: RenderDesignTokens.inkPrimary,
                                  fontWeight: FontWeight.w700,
                                  fontFeatures:
                                      RenderDesignTokens.tabularFigures,
                                ),
                              ),
                            ),
                            IconButton(
                              key: const ValueKey('product_quantity_increase'),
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
                              onPressed:
                                  canAdd &&
                                      _quantity < CartController.maxExactInteger
                                  ? () =>
                                        _increaseSelectedQuantity(cart, product)
                                  : null,
                              icon: const Icon(Icons.add),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    key: const ValueKey('product_cart_note'),
                    controller: _noteController,
                    enabled: canAdd,
                    minLines: 1,
                    maxLines: 3,
                    decoration: InputDecoration(
                      labelText: 'Ghi chú cho dòng hàng',
                      hintText: 'Ví dụ: chọn rau không dập',
                      filled: true,
                      fillColor: RenderDesignTokens.softCreamTint,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(
                          RenderDesignTokens.radiusControl,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    key: const ValueKey('add_to_cart'),
                    style: FilledButton.styleFrom(
                      backgroundColor: RenderDesignTokens.deepGreen,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(
                        RenderDesignTokens.minTouchTarget,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(
                          RenderDesignTokens.radiusControl,
                        ),
                      ),
                    ),
                    onPressed: canAdd ? () => _addToCart(product) : null,
                    icon: const Icon(Icons.add_shopping_cart),
                    label: const Text('Thêm vào giỏ'),
                  ),
                  if (!product.inStock) ...[
                    const SizedBox(height: 10),
                    const RenderInfoBanner(
                      icon: Icons.block_outlined,
                      message:
                          'Sản phẩm hiện không còn bán hoặc đã hết hàng, không thể thêm vào giỏ.',
                      backgroundColor: RenderDesignTokens.errorSurface,
                      borderColor: RenderDesignTokens.errorBorder,
                      iconColor: RenderDesignTokens.errorForeground,
                      textColor: RenderDesignTokens.errorForeground,
                    ),
                  ],
                  const SizedBox(height: 12),
                  Text(
                    'Giỏ chỉ giữ tạm trong bộ nhớ cho phiên hiện tại và tự xóa khi đổi chợ, '
                    'đăng xuất hoặc đóng ứng dụng.',
                    style: textTheme.bodySmall?.copyWith(
                      color: RenderDesignTokens.inkSecondary,
                    ),
                  ),
                ],
              ),
            ),
            _buildExistingCartLinesSection(context, cart, product),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final transport = widget.service.transport;
    final apiCart = widget.service.isHttp
        ? CartScope.maybeOfTransport(context, transport)
        : null;
    final hasApiCart = apiCart != null;
    final useRenderSurface = hasApiCart && !AppTheme.isRenderTheme(context);
    return CatalogAccessBoundary(
      transport: transport,
      child: Scaffold(
        backgroundColor: useRenderSurface
            ? RenderDesignTokens.creamBackground
            : null,
        appBar: AppBar(
          backgroundColor: useRenderSurface
              ? RenderDesignTokens.creamBackground
              : null,
          surfaceTintColor: useRenderSurface ? Colors.transparent : null,
          foregroundColor: useRenderSurface
              ? RenderDesignTokens.inkPrimary
              : null,
          title: const Text('Chi tiết sản phẩm'),
          actions: [if (hasApiCart) CartButton(transport: transport)],
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: FutureBuilder<Product>(
                future: _product,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Center(
                      child: CircularProgressIndicator(
                        color: RenderDesignTokens.deepGreen,
                      ),
                    );
                  }
                  if (snapshot.hasError) {
                    final errorMessage = snapshot.error is CatalogFailure
                        ? (snapshot.error as CatalogFailure).message
                        : 'Không tải được chi tiết sản phẩm.';
                    if (hasApiCart) {
                      return Center(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(16),
                          child: RenderStatusStateView(
                            icon: Icons.cloud_off_outlined,
                            iconBackground: RenderDesignTokens.errorSurface,
                            iconColor: RenderDesignTokens.errorForeground,
                            title: 'Không tải được sản phẩm',
                            message: errorMessage,
                            action: FilledButton.icon(
                              onPressed: () => setState(() {
                                _product = observeCatalogLoad(_load());
                              }),
                              icon: const Icon(Icons.refresh),
                              label: const Text('Thử lại'),
                            ),
                          ),
                        ),
                      );
                    }
                    return SingleChildScrollView(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(errorMessage),
                          TextButton(
                            onPressed: () => setState(() {
                              _product = observeCatalogLoad(_load());
                            }),
                            child: const Text('Thử lại'),
                          ),
                        ],
                      ),
                    );
                  }
                  final product = snapshot.data!;
                  final canAdd =
                      hasApiCart &&
                      product.inStock &&
                      product.marketId == widget.market.id;
                  if (apiCart != null) {
                    return _buildRenderDetail(
                      context,
                      apiCart,
                      product,
                      canAdd,
                    );
                  }
                  return ListView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.all(24),
                    children: [
                      const Text(
                        'Danh mục chỉ đọc. Giỏ hàng và đơn demo được giữ riêng.',
                      ),
                      // Danh mục 15.2 chỉ đọc không tải ảnh mạng ngoài HTTP client.
                      if (widget.service.isHttp && product.imageUrl != null)
                        const Icon(Icons.inventory_2_outlined, size: 52)
                      else
                        CatalogProductImage(url: product.imageUrl),
                      Text(
                        product.name,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      Text(
                        'Giá: ${formatVnd(product.priceVnd)} / ${product.unit}',
                      ),
                      Text(product.inStock ? 'Còn hàng' : 'Hết hàng'),
                      Text('Chợ: ${widget.market.name}'),
                      Text('Gian hàng: ${product.stallName}'),
                      if (product.description.isNotEmpty)
                        Text(product.description),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
