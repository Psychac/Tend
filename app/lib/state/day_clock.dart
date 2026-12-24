import 'dart:async';

import 'package:tend_domain/tend_domain.dart';

/// Notices when the tracking date changes while the app stays open (TX10):
/// a timer fires at the next day start in the device zone, and is set again
/// after each turn and whenever the zone or settings change.
class DayClock {
  DayClock({
    required this.now,
    required this.today,
    required this.nextTurn,
    required this.onNewDay,
  });

  /// The current instant, in UTC.
  final DateTime Function() now;

  /// Today's tracking date (T1).
  final LocalDate Function() today;

  /// When the day after [now] starts.
  final DateTime Function(DateTime now) nextTurn;

  /// Called when [check] finds the date has changed.
  final void Function() onNewDay;

  Timer? _ticker;
  bool _started = false;
  LocalDate? _lastToday;

  /// Takes the current date as seen, so [check] reports only a later change.
  void markSeen() => _lastToday = today();

  /// Starts the rollover timer.
  void start() {
    _started = true;
    reschedule();
  }

  /// Aims the timer at the next day start, if [start] was called.
  void reschedule() {
    if (!_started) return;
    _ticker?.cancel();
    final now = this.now();
    final turn = nextTurn(now);
    // A second late, so the clock reads the new day when it fires.
    _ticker = Timer(
      turn.difference(now) + const Duration(seconds: 1),
      check, // which sets the timer for the turn after
    );
  }

  /// Picks up a new day (the rollover timer, or the app coming back).
  void check() {
    final t = today();
    if (t != _lastToday) {
      _lastToday = t;
      onNewDay();
    }
    // After a sleep the timer may be stale; aim it at the next turn again.
    reschedule();
  }

  void dispose() {
    _started = false;
    _ticker?.cancel();
  }
}
