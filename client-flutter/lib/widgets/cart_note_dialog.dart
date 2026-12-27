import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'render_ui_surfaces.dart';

class CartNoteDialog extends StatefulWidget {
  const CartNoteDialog({super.key, required this.initialNote});

  final String initialNote;

  @override
  State<CartNoteDialog> createState() => _CartNoteDialogState();
}

class _CartNoteDialogState extends State<CartNoteDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialNote);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final renderTheme = AppTheme.isRenderTheme(context);
    final media = MediaQuery.of(context);
    final compactKeyboard =
        media.viewInsets.bottom > 0 &&
        media.size.height - media.viewInsets.bottom < 340;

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
              title: 'Ghi chú dòng hàng',
              icon: Icons.edit_note_rounded,
              showDivider: false,
            )
          : const Text('Ghi chú dòng hàng'),
      content: TextField(
        key: const ValueKey('edit_cart_note'),
        controller: _controller,
        autofocus: true,
        minLines: 1,
        maxLines: 3,
        keyboardType: TextInputType.multiline,
        decoration: InputDecoration(
          labelText: 'Ghi chú',
          hintText: renderTheme
              ? 'Ví dụ: chọn rau không dập (có thể để trống)'
              : 'Có thể để trống',
          border: const OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Hủy'),
        ),
        FilledButton(
          key: const ValueKey('save_cart_note'),
          onPressed: () => Navigator.pop(context, _controller.text.trim()),
          child: const Text('Lưu'),
        ),
      ],
    );
  }
}
