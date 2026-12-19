import 'package:flutter/widgets.dart';
import 'demo_order_controller.dart';

class DemoOrderScope extends InheritedNotifier<DemoOrderController> {
  const DemoOrderScope({
    super.key,
    required DemoOrderController controller,
    required super.child,
  }) : super(notifier: controller);
  static DemoOrderController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DemoOrderScope>()?.notifier;
}
