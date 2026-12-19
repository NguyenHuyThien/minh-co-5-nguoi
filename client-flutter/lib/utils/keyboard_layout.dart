import 'package:flutter/material.dart';

// F2: nhường chỗ cho ô nhập khi bàn phím chiếm gần hết màn hình.
// Scaffold vẫn resize theo bàn phím; không trừ viewInsets lần thứ hai.
bool hasTightKeyboardSpace(BuildContext context) {
  final media = MediaQuery.of(context);
  return media.viewInsets.bottom > 0 &&
      media.size.height - media.viewInsets.bottom - media.padding.top < 180;
}
