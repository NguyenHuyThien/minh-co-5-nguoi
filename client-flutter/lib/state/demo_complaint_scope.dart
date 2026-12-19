import 'package:flutter/widgets.dart';
import 'demo_complaint_controller.dart';

class DemoComplaintScope extends InheritedNotifier<DemoComplaintController> {
  const DemoComplaintScope({
    super.key,
    required DemoComplaintController controller,
    required super.child,
  }) : super(notifier: controller);
  static DemoComplaintController? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<DemoComplaintScope>()
      ?.notifier;
}
