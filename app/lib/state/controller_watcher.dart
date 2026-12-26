import 'dart:async';

import 'package:tend_domain/tend_domain.dart';

import 'controller.dart';

/// Runs [onChange] whenever the controller's data changes (and the day too,
/// with [alsoOnNewDay]), once things have been quiet for [quiet], one run at
/// a time (QS82). Listeners also fire for the clock and for screens; only
/// what is watched starts a run. A failure is dropped, never thrown: the
/// next change runs again from scratch.
///
/// Keeps the OS's reminders (TX42) and the home-screen widget in step.
class ControllerWatcher {
  ControllerWatcher(
    this.controller,
    this.onChange, {
    this.alsoOnNewDay = false,
    this.quiet = const Duration(milliseconds: 400),
  });

  final TendController controller;
  final Future<void> Function() onChange;
  final bool alsoOnNewDay;
  final Duration quiet;

  TendBackup? _seen;
  LocalDate? _day;
  Timer? _timer;
  Future<void> _running = Future.value();

  /// Runs now, and again after every change.
  void start() {
    controller.addListener(_changed);
    unawaited(run());
  }

  void stop() {
    controller.removeListener(_changed);
    _timer?.cancel();
  }

  void _changed() {
    final sameDay = !alsoOnNewDay || controller.today == _day;
    if (identical(controller.data, _seen) && sameDay) return;
    _timer?.cancel();
    _timer = Timer(quiet, () => unawaited(run()));
  }

  /// Runs once, after any run already under way.
  Future<void> run() => _running = _running.then((_) async {
    if (!controller.canWrite) return;
    _seen = controller.data;
    _day = controller.today;
    try {
      await onChange();
    } catch (_) {
      // Run again at the next change or the next time the app opens.
    }
  });
}
