import 'package:flutter/material.dart';
import '../models/market.dart';
import '../screens/market_selection_page.dart';
import '../state/cart_scope.dart';

// Dùng chung quy tắc đổi chợ đã duyệt cho cả lối demo cũ và khung F6.
Future<void> chooseDemoMarket(BuildContext context) async {
  FocusScope.of(context).unfocus();
  final market = await Navigator.push<Market>(
    context,
    MaterialPageRoute<Market>(builder: (_) => const MarketSelectionPage()),
  );
  if (!context.mounted || market == null) return;
  final cart = CartScope.maybeOf(context);
  if (cart == null) return;
  if (cart.needsMarketChangeConfirmation(market)) {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Đổi chợ đang mua?'),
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
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Đổi chợ và xóa giỏ'),
          ),
        ],
      ),
    );
    if (!context.mounted || confirmed != true) return;
    cart.selectMarket(market, clearExisting: true);
  } else {
    cart.selectMarket(market);
  }
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text('Đã chọn chợ mẫu: ${market.name}')));
}
