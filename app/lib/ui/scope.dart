import 'package:flutter/widgets.dart';

import '../platform/device_settings.dart';
import '../platform/files.dart';
import '../platform/look.dart';
import '../state/controller.dart';

/// Gives every screen the controller and rebuilds them when it changes.
class TendScope extends InheritedNotifier<TendController> {
  const TendScope({
    super.key,
    required TendController controller,
    this.files = const PickerFiles(),
    this.device = const PlatformDeviceSettings(),
    this.look,
    required super.child,
  }) : super(notifier: controller);

  /// Saving and opening export files.
  final TendFiles files;

  /// The phone's settings pages, for the reminder checklist.
  final DeviceSettings device;

  /// Light or dark, for Settings.
  final LookSetting? look;

  static TendController of(BuildContext context) => _scope(context).notifier!;

  /// The controller without rebuilding on its changes: for callbacks and
  /// initState.
  static TendController read(BuildContext context) => _find(context).notifier!;

  /// Saving and opening files. Read without depending, as it is only used
  /// from taps.
  static TendFiles filesOf(BuildContext context) => _find(context).files;

  /// The phone's settings pages. Read without depending, like [filesOf]:
  /// a test swaps it before the screen is built, never after.
  static DeviceSettings deviceOf(BuildContext context) => _find(context).device;

  static LookSetting? lookOf(BuildContext context) => _find(context).look;

  static TendScope _scope(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<TendScope>();
    assert(scope != null, 'No TendScope above this widget');
    return scope!;
  }

  static TendScope _find(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<TendScope>();
    assert(scope != null, 'No TendScope above this widget');
    return scope!;
  }

  @override
  bool updateShouldNotify(TendScope oldWidget) =>
      super.updateShouldNotify(oldWidget) ||
      files != oldWidget.files ||
      device != oldWidget.device ||
      look != oldWidget.look;
}

/// The person's clock choice, for wording times (QS12).
extension ClockOf on BuildContext {
  /// Whether times show on the 24-hour clock. Depends on the scope, so a
  /// widget that words a time rebuilds when the choice changes; call it in
  /// build, not in a callback.
  bool get clock24 => TendScope.of(this).settings.clock24;
}
