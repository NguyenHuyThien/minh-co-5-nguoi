import 'package:flutter/material.dart';

import '../screens/cart_page.dart';
import '../services/catalog_http_client.dart';
import '../state/cart_scope.dart';
import '../theme/app_theme.dart';

class CartButton extends StatelessWidget {
  const CartButton({super.key, this.transport, this.onOpen});

  final CatalogHttpClient? transport;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final cart = CartScope.maybeOfTransport(context, transport);
    final isApiSession = transport != null;
    final count = cart?.items.length ?? 0;
    final renderTheme = isApiSession && AppTheme.isRenderTheme(context);

    final badge = renderTheme
        ? Badge(
            backgroundColor: count > 0
                ? RenderDesignTokens.deepGreen
                : RenderDesignTokens.softCreamTint,
            textColor: count > 0
                ? Colors.white
                : RenderDesignTokens.inkSecondary,
            textStyle: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              fontFeatures: RenderDesignTokens.tabularFigures,
            ),
            label: Text('$count'),
            child: Icon(
              count > 0
                  ? Icons.shopping_cart_rounded
                  : Icons.shopping_cart_outlined,
              color: RenderDesignTokens.deepGreenDark,
            ),
          )
        : Badge(
            label: Text('$count'),
            child: const Icon(Icons.shopping_cart_outlined),
          );

    return IconButton(
      key: const ValueKey('open_cart'),
      tooltip: isApiSession ? 'Giỏ hàng' : 'Giỏ hàng mẫu',
      constraints: const BoxConstraints(
        minWidth: RenderDesignTokens.minTouchTarget,
        minHeight: RenderDesignTokens.minTouchTarget,
      ),
      onPressed: cart == null
          ? null
          : () {
              if (transport != null && !transport!.hasAccess) return;
              FocusScope.of(context).unfocus();
              if (isApiSession) {
                ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();
              }
              if (onOpen != null) {
                onOpen!();
                return;
              }
              Navigator.push<void>(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => CartPage(transport: transport),
                ),
              );
            },
      icon: badge,
    );
  }
}
