import 'package:flutter/material.dart';

import '../models/cart_item.dart';
import '../services/catalog_http_client.dart';
import '../state/cart_controller.dart';
import '../theme/app_theme.dart';

/// Quy trình xóa từng dòng hàng thống nhất cho bản khách hàng:
/// - Mặc định hỏi xác nhận khi giảm từ 1 về 0 hoặc xóa từng món.
/// - Chỉ ghi nhớ "Không hỏi lại" trong bộ nhớ phiên hiện tại sau khi bấm "Xóa".
/// - "Hủy" hoặc Back giữ nguyên số lượng và giữ nguyên tùy chọn hiện có.
/// - Sau khi ghi nhớ, lần giảm từ 1 về 0 (`allowSkipIfRemembered: true`) xóa trực tiếp.
/// - Cả xóa qua xác nhận lẫn xóa trực tiếp đều hiện Hoàn tác để khôi phục đúng dòng,
///   số lượng và ghi chú theo quy tắc giỏ hiện hành.
Future<bool> confirmAndRemoveCartItem(
  BuildContext context, {
  required CartController cart,
  required CartItem item,
  required CatalogHttpClient? transport,
  bool allowSkipIfRemembered = true,
  bool showRememberOption = true,
}) async {
  if (transport != null && !transport.hasAccess) return false;
  final messenger = ScaffoldMessenger.maybeOf(context);
  final shouldSkip = allowSkipIfRemembered && cart.skipSingleDeleteConfirm;

  if (!shouldSkip) {
    final result = await showDialog<({bool confirmed, bool remember})>(
      context: context,
      builder: (dialogContext) => _SingleItemDeleteDialog(
        item: item,
        showRememberOption: showRememberOption && !cart.skipSingleDeleteConfirm,
      ),
    );
    if (result == null || !result.confirmed) return false;
    if (transport != null && !transport.hasAccess) return false;
    if (cart.itemById(item.id) == null) return false;
    if (result.remember) {
      cart.rememberSkipSingleDeleteConfirm();
    }
  }

  final removal = cart.remove(item.id);
  if (removal == null) return false;

  messenger
    ?..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text('Đã xóa ${item.product.name}'),
        action: SnackBarAction(
          label: 'Hoàn tác',
          onPressed: () {
            if (transport != null && !transport.hasAccess) return;
            try {
              if (!cart.restore(removal)) {
                messenger
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Không thể hoàn tác dòng hàng trong phiên chợ hiện tại.',
                      ),
                    ),
                  );
              }
            } on CartException catch (error) {
              messenger
                ..hideCurrentSnackBar()
                ..showSnackBar(SnackBar(content: Text(error.message)));
            }
          },
        ),
      ),
    );
  return true;
}

class _SingleItemDeleteDialog extends StatefulWidget {
  const _SingleItemDeleteDialog({
    required this.item,
    required this.showRememberOption,
  });

  final CartItem item;
  final bool showRememberOption;

  @override
  State<_SingleItemDeleteDialog> createState() =>
      _SingleItemDeleteDialogState();
}

class _SingleItemDeleteDialogState extends State<_SingleItemDeleteDialog> {
  bool _dontAskAgain = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasNote = widget.item.note.isNotEmpty;
    return AlertDialog(
      scrollable: true,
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
                Icons.delete_outline,
                size: 20,
                color: RenderDesignTokens.errorForeground,
              ),
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(child: Text('Xóa dòng hàng?')),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Xóa "${widget.item.product.name}" khỏi giỏ hàng?'),
          if (hasNote) ...[
            const SizedBox(height: 6),
            Text(
              'Ghi chú: ${widget.item.note}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: RenderDesignTokens.inkSecondary,
              ),
            ),
          ],
          if (widget.showRememberOption) ...[
            const SizedBox(height: 12),
            CheckboxListTile(
              key: const ValueKey('cart_delete_dont_ask_again'),
              value: _dontAskAgain,
              onChanged: (value) =>
                  setState(() => _dontAskAgain = value ?? false),
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(
                'Không hỏi lại trong phiên này',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: RenderDesignTokens.inkPrimary,
                ),
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('cancel_cart_delete'),
          onPressed: () =>
              Navigator.pop(context, (confirmed: false, remember: false)),
          child: const Text('Hủy'),
        ),
        FilledButton(
          key: const ValueKey('confirm_cart_delete'),
          style: FilledButton.styleFrom(
            backgroundColor: RenderDesignTokens.errorForeground,
            foregroundColor: Colors.white,
          ),
          onPressed: () => Navigator.pop(context, (
            confirmed: true,
            remember: widget.showRememberOption && _dontAskAgain,
          )),
          child: const Text('Xóa'),
        ),
      ],
    );
  }
}
