import 'package:flutter/material.dart';

import '../models/cart_item.dart';
import '../state/cart_controller.dart';
import '../theme/app_theme.dart';
import 'render_ui_surfaces.dart';

enum CartQuantityValidationFailure {
  empty,
  zero,
  negative,
  decimal,
  invalidFormat,
  exceedsTechnicalLimit,
  exceedsSubtotalLimit,
  exceedsStock,
}

class CartQuantityValidationResult {
  const CartQuantityValidationResult.valid(this.quantity)
    : failure = null,
      errorMessage = null,
      canOfferApplyMax = false,
      maxApplyQuantity = null;

  const CartQuantityValidationResult.invalid({
    required this.failure,
    required this.errorMessage,
    this.canOfferApplyMax = false,
    this.maxApplyQuantity,
  }) : quantity = null;

  final int? quantity;
  final CartQuantityValidationFailure? failure;
  final String? errorMessage;
  final bool canOfferApplyMax;
  final int? maxApplyQuantity;

  bool get isValid => quantity != null && failure == null;
}

/// Kiểm tra chuỗi số lượng nhập trực tiếp cho một dòng giỏ hàng:
/// - Chỉ chấp nhận số nguyên dương (> 0), từ chối rõ rỗng, 0, âm, lẻ, ký tự rác và số vượt giới hạn.
/// - Kiểm tra giới hạn kỹ thuật bằng [BigInt] trước mọi phép nhân.
/// - Với sản phẩm có tồn kho (`bounds.stockLimit != null`), tính tổng mới theo `productId`:
///   `tổng mới = tổng hiện tại - số cũ của dòng + số mới`.
///   Không cho vượt tồn kho; cho phép giảm (`newQty < oldQty`) để tự xử lý giỏ đang vượt tồn.
CartQuantityValidationResult validateCartQuantityInput({
  required String rawInput,
  required String unit,
  required CartLineQuantityBounds bounds,
}) {
  final trimmed = rawInput.trim();
  if (trimmed.isEmpty) {
    return const CartQuantityValidationResult.invalid(
      failure: CartQuantityValidationFailure.empty,
      errorMessage: 'Vui lòng nhập số lượng.',
    );
  }
  if (RegExp(r'^-\d+(?:[.,]\d*)?$').hasMatch(trimmed) ||
      RegExp(r'^-[.,]\d+$').hasMatch(trimmed)) {
    return const CartQuantityValidationResult.invalid(
      failure: CartQuantityValidationFailure.negative,
      errorMessage: 'Số lượng phải là số nguyên dương, không nhập số âm.',
    );
  }
  if (RegExp(r'^\d+[.,]\d*$').hasMatch(trimmed) ||
      RegExp(r'^[.,]\d+$').hasMatch(trimmed)) {
    return const CartQuantityValidationResult.invalid(
      failure: CartQuantityValidationFailure.decimal,
      errorMessage: 'Số lượng phải là số nguyên dương, không nhập số lẻ.',
    );
  }
  if (!RegExp(r'^\d+$').hasMatch(trimmed)) {
    return const CartQuantityValidationResult.invalid(
      failure: CartQuantityValidationFailure.invalidFormat,
      errorMessage: 'Chỉ nhập chữ số nguyên dương (ví dụ: 1, 2, 5).',
    );
  }

  final parsed = BigInt.parse(trimmed);
  if (parsed == BigInt.zero) {
    return const CartQuantityValidationResult.invalid(
      failure: CartQuantityValidationFailure.zero,
      errorMessage: 'Số lượng phải lớn hơn 0. Để bỏ món, hãy dùng nút Xóa.',
    );
  }

  final maxExact = BigInt.from(CartController.maxExactInteger);
  if (parsed > maxExact) {
    return const CartQuantityValidationResult.invalid(
      failure: CartQuantityValidationFailure.exceedsTechnicalLimit,
      errorMessage: 'Số lượng vượt giới hạn số nguyên chính xác cho phép.',
    );
  }

  if (parsed > BigInt.from(bounds.maxTechnicalQuantity)) {
    return const CartQuantityValidationResult.invalid(
      failure: CartQuantityValidationFailure.exceedsSubtotalLimit,
      errorMessage: 'Tạm tính vượt giới hạn số nguyên chính xác cho phép.',
    );
  }

  final intQuantity = parsed.toInt();
  final stockLimit = bounds.stockLimit;
  if (stockLimit != null) {
    final newTotal = BigInt.from(bounds.otherLinesQuantity) + parsed;
    if (newTotal > BigInt.from(stockLimit)) {
      // Cho phép giảm số lượng của dòng đang vượt tồn để người dùng xử lý giỏ đã vượt.
      if (intQuantity < bounds.currentLineQuantity) {
        return CartQuantityValidationResult.valid(intQuantity);
      }
      final maxApply = bounds.maxApplyQuantity;
      final String message;
      if (stockLimit <= 0) {
        message =
            'Sản phẩm hiện đã hết tồn kho (0 $unit). Hãy giảm số lượng hoặc dùng nút Xóa.';
      } else if (maxApply == null || maxApply <= 0) {
        message =
            'Các dòng ghi chú khác đã dùng ${bounds.otherLinesQuantity}/$stockLimit $unit tồn kho. '
            'Hãy giảm dòng khác hoặc dùng nút Xóa.';
      } else if (bounds.otherLinesQuantity > 0) {
        message =
            'Tổng sản phẩm sẽ là $newTotal $unit (vượt tồn kho $stockLimit $unit; '
            'các dòng khác: ${bounds.otherLinesQuantity} $unit). '
            'Mức tối đa cho dòng này là $maxApply $unit.';
      } else {
        message =
            'Số lượng $intQuantity $unit vượt tồn kho hiện có ($stockLimit $unit). '
            'Mức tối đa cho dòng này là $maxApply $unit.';
      }
      return CartQuantityValidationResult.invalid(
        failure: CartQuantityValidationFailure.exceedsStock,
        errorMessage: message,
        canOfferApplyMax: maxApply != null && maxApply > 0,
        maxApplyQuantity: maxApply,
      );
    }
  }

  return CartQuantityValidationResult.valid(intQuantity);
}

/// Hộp thoại nhập trực tiếp số lượng cho một dòng hàng (dùng chung cho Render và Demo).
/// - Giữ nguyên số cũ khi Hủy / Back.
/// - Không gộp thao tác Xóa vào hộp thoại này.
/// - Khi vượt tồn kho và có mức tối đa dương hợp lệ, hiển thị lựa chọn áp mức tối đa kèm xác nhận.
class CartQuantityDialog extends StatefulWidget {
  const CartQuantityDialog({
    super.key,
    required this.item,
    required this.bounds,
  });

  final CartItem item;
  final CartLineQuantityBounds bounds;

  @override
  State<CartQuantityDialog> createState() => _CartQuantityDialogState();
}

class _CartQuantityDialogState extends State<CartQuantityDialog> {
  late final TextEditingController _controller;
  String? _inlineError;
  int? _applyMaxSuggestion;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: widget.bounds.currentLineQuantity.toString(),
    );
    if (widget.bounds.isCurrentlyOverStock) {
      _applyMaxSuggestion = widget.bounds.maxApplyQuantity;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    final result = validateCartQuantityInput(
      rawInput: value,
      unit: widget.item.product.unit,
      bounds: widget.bounds,
    );
    setState(() {
      if (result.isValid) {
        _inlineError = null;
        _applyMaxSuggestion = widget.bounds.isCurrentlyOverStock
            ? widget.bounds.maxApplyQuantity
            : null;
      } else {
        _inlineError = result.errorMessage;
        _applyMaxSuggestion = result.canOfferApplyMax
            ? result.maxApplyQuantity
            : (widget.bounds.isCurrentlyOverStock
                  ? widget.bounds.maxApplyQuantity
                  : null);
      }
    });
  }

  void _submit() {
    final result = validateCartQuantityInput(
      rawInput: _controller.text,
      unit: widget.item.product.unit,
      bounds: widget.bounds,
    );
    if (!result.isValid) {
      setState(() {
        _inlineError = result.errorMessage;
        _applyMaxSuggestion = result.canOfferApplyMax
            ? result.maxApplyQuantity
            : (widget.bounds.isCurrentlyOverStock
                  ? widget.bounds.maxApplyQuantity
                  : null);
      });
      return;
    }
    Navigator.pop(context, result.quantity);
  }

  Future<void> _confirmApplyMax(int maxQty) async {
    FocusScope.of(context).unfocus();
    final unit = widget.item.product.unit;
    final stockLimit = widget.bounds.stockLimit;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: const Text('Xác nhận áp mức tối đa?'),
        content: Text(
          stockLimit != null && widget.bounds.otherLinesQuantity > 0
              ? 'Đặt số lượng dòng "${widget.item.product.name}" thành $maxQty $unit '
                    '(tổng toàn sản phẩm trong giỏ: ${widget.bounds.otherLinesQuantity + maxQty}/$stockLimit $unit)?'
              : 'Đặt số lượng "${widget.item.product.name}" thành mức tối đa $maxQty $unit?',
        ),
        actions: [
          TextButton(
            key: const ValueKey('cancel_apply_max_quantity'),
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            key: const ValueKey('confirm_apply_max_quantity'),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Áp mức tối đa'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    Navigator.pop(context, maxQty);
  }

  @override
  Widget build(BuildContext context) {
    final renderTheme = AppTheme.isRenderTheme(context);
    final theme = Theme.of(context);
    final media = MediaQuery.of(context);
    final compactKeyboard =
        media.viewInsets.bottom > 0 &&
        media.size.height - media.viewInsets.bottom < 340;
    final unit = widget.item.product.unit;
    final stockLimit = widget.bounds.stockLimit;
    final applyMax = _applyMaxSuggestion;

    return AlertDialog(
      scrollable: true,
      insetPadding: EdgeInsets.symmetric(
        horizontal: RenderDesignTokens.spaceXl,
        vertical: compactKeyboard
            ? RenderDesignTokens.spaceSm
            : RenderDesignTokens.spaceXxl,
      ),
      titlePadding: EdgeInsets.fromLTRB(
        RenderDesignTokens.spaceXl,
        compactKeyboard
            ? RenderDesignTokens.spaceMd
            : RenderDesignTokens.spaceXl,
        RenderDesignTokens.spaceXl,
        compactKeyboard
            ? RenderDesignTokens.spaceXs
            : RenderDesignTokens.spaceMd,
      ),
      contentPadding: EdgeInsets.fromLTRB(
        RenderDesignTokens.spaceXl,
        compactKeyboard
            ? RenderDesignTokens.spaceXs
            : RenderDesignTokens.spaceSm,
        RenderDesignTokens.spaceXl,
        compactKeyboard
            ? RenderDesignTokens.spaceSm
            : RenderDesignTokens.spaceLg,
      ),
      actionsPadding: EdgeInsets.fromLTRB(
        RenderDesignTokens.spaceLg,
        0,
        RenderDesignTokens.spaceLg,
        compactKeyboard
            ? RenderDesignTokens.spaceSm
            : RenderDesignTokens.spaceMd,
      ),
      title: renderTheme
          ? const RenderSectionHeader(
              title: 'Nhập số lượng',
              icon: Icons.edit_outlined,
              showDivider: false,
            )
          : const Text('Nhập số lượng'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!compactKeyboard) ...[
            Text(
              widget.item.product.name,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            if (widget.item.note.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                'Ghi chú: ${widget.item.note}',
                style: theme.textTheme.bodySmall,
              ),
            ],
            if (stockLimit != null) ...[
              const SizedBox(height: 4),
              Text(
                widget.bounds.otherLinesQuantity > 0
                    ? 'Tồn kho hiện có: $stockLimit $unit · Dòng khác: ${widget.bounds.otherLinesQuantity} $unit'
                    : 'Tồn kho hiện có: $stockLimit $unit',
                key: const ValueKey('cart_quantity_stock_hint'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: widget.bounds.isCurrentlyOverStock
                      ? RenderDesignTokens.errorForeground
                      : RenderDesignTokens.inkSecondary,
                ),
              ),
            ],
            const SizedBox(height: 10),
          ],
          TextField(
            key: const ValueKey('edit_cart_quantity'),
            controller: _controller,
            autofocus: true,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            onChanged: _onChanged,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: 'Số lượng ($unit)',
              hintText: 'Nhập số nguyên dương',
              border: const OutlineInputBorder(),
              errorMaxLines: 4,
            ),
          ),
          if (_inlineError != null) ...[
            const SizedBox(height: 8),
            Text(
              _inlineError!,
              key: const ValueKey('cart_quantity_inline_error'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          if (applyMax != null && applyMax > 0) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                key: const ValueKey('apply_max_cart_quantity'),
                onPressed: () => _confirmApplyMax(applyMax),
                icon: const Icon(Icons.vertical_align_top_rounded, size: 18),
                label: Text('Áp mức tối đa ($applyMax $unit)'),
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('cancel_cart_quantity'),
          onPressed: () => Navigator.pop(context),
          child: const Text('Hủy'),
        ),
        FilledButton(
          key: const ValueKey('save_cart_quantity'),
          onPressed: _submit,
          child: const Text('Lưu'),
        ),
      ],
    );
  }
}
