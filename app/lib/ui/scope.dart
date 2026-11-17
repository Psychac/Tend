import 'package:flutter/widgets.dart';

import '../state/controller.dart';

/// Gives every screen the controller and rebuilds them when it changes.
class TendScope extends InheritedNotifier<TendController> {
  const TendScope({super.key, required TendController controller, required super.child})
    : super(notifier: controller);

  static TendController of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<TendScope>();
    assert(scope != null, 'No TendScope above this widget');
    return scope!.notifier!;
  }
}
