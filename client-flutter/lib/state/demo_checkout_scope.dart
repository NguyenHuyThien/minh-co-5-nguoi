import 'package:flutter/widgets.dart';
import 'demo_checkout_controller.dart';

class DemoCheckoutScope extends InheritedNotifier<DemoCheckoutController> {
  const DemoCheckoutScope({
    super.key,
    required DemoCheckoutController controller,
    required super.child,
  }) : super(notifier: controller);
  static DemoCheckoutController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DemoCheckoutScope>()?.notifier;
}
