import 'package:flutter/material.dart';

// F2: nhường chỗ cho ô nhập khi bàn phím chiếm gần hết màn hình.
// Scaffold vẫn resize theo bàn phím; không trừ viewInsets lần thứ hai.
bool hasTightKeyboardSpace(BuildContext context) {
  final media = MediaQuery.of(context);
  return media.viewInsets.bottom > 0 &&
      media.size.height - media.viewInsets.bottom - media.padding.top < 180;
}

// Khi xoay máy, bàn phím đã mở nên ô đang nhập có thể không nhận lại
// sự kiện focus. Chờ Scaffold bố trí xong trước khi cuộn tới ô đó.
mixin KeepFieldVisibleOnResize<T extends StatefulWidget> on State<T> {
  Size? _previousSize;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final size = MediaQuery.sizeOf(context);
    final resized = _previousSize != null && _previousSize != size;
    _previousSize = size;
    if (!resized || MediaQuery.viewInsetsOf(context).bottom == 0) return;
    final focus = FocusManager.instance.primaryFocus;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || focus == null || !focus.hasPrimaryFocus) return;
      final field = focus.context;
      if (field == null ||
          !field.mounted ||
          ModalRoute.of(field) != ModalRoute.of(context)) {
        return;
      }
      if (field.findAncestorWidgetOfExactType<TextField>() != null) {
        Scrollable.ensureVisible(field, alignment: 0.5);
      }
    });
  }
}
