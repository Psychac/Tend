import 'dart:async';

import 'package:tend_data/tend_data.dart';

/// When sync runs while the app is open (tech spec 9.6): it turns the
/// app's events into rounds of [SyncEngine.sync], one at a time.
///
/// - **Now:** the app starting or coming back, and the network coming back.
/// - **[writeDelay] after the last local write**, so a run of taps is one
///   round; and straight away when the app goes to the background with a
///   write still waiting, so it is not left behind.
/// - **[every] after the last round, while open**, a backstop for a lost
///   nudge from the server.
/// - **After a failure, when the engine says** (TX85: 2 s doubling to
///   5 min). Until then writes and the backstop wait; the events above do
///   not, since they are good reasons to try again.
///
/// A trigger during a round runs one more round after it. Signed out, the
/// engine does nothing (TX70), and nothing is retried.
class SyncScheduler {
  SyncScheduler({
    required this.sync,
    this.onRound,
    this.writeDelay = const Duration(seconds: 2),
    this.every = const Duration(minutes: 2),
    this.otherIsolate = const Duration(seconds: 15),
    this.trace,
  });

  /// One call of [SyncEngine.sync].
  final Future<SyncResult> Function() sync;

  /// After each round, with its result and whether rows may have changed
  /// underneath the app: pulled here, or by another isolate that held the
  /// lease (TX84), whose pull this isolate never hears of.
  final void Function(SyncResult result, {required bool changed})? onRound;

  final Duration writeDelay;
  final Duration every;

  /// How long to wait after another isolate held the lease: its round has
  /// likely ended by then.
  final Duration otherIsolate;

  /// Short lines with no content, for `adb logcat -s flutter`.
  final void Function(String line)? trace;

  bool _foreground = false;
  Completer<SyncResult>? _current;
  bool _again = false;
  bool _writeWaiting = false;
  bool _otherHeldLease = false;
  bool _disposed = false;
  Timer? _write;
  Timer? _retry;
  Timer? _backstop;

  /// A failed round said to wait: writes and the backstop hold off.
  bool get _backingOff => _retry != null;

  /// The app started.
  void start() {
    _foreground = true;
    _startBackstop();
    _now('start');
  }

  /// The app came back to the foreground.
  void resumed() {
    _foreground = true;
    _startBackstop();
    _now('resume');
  }

  /// The app went to the background: the backstop stops, and a write still
  /// waiting goes now.
  void paused() {
    _foreground = false;
    _backstop?.cancel();
    _backstop = null;
    if (_writeWaiting) {
      _write?.cancel();
      _now('paused with a write waiting');
    }
  }

  /// A round for a call that needs one now, such as an invite (9.10): it
  /// waits for a round under way, so two never run at once in this isolate,
  /// then runs its own and returns what it did.
  Future<SyncResult> roundNow(String why) async {
    for (var c = _current; c != null; c = _current) {
      await c.future;
    }
    _write?.cancel();
    _write = null;
    _retry?.cancel();
    _retry = null;
    return _round(why);
  }

  /// The phone has a network again.
  void online() => _now('network back');

  /// Something was written locally: a round after [writeDelay] of quiet.
  void wrote() {
    _writeWaiting = true;
    if (_backingOff) return;
    _write?.cancel();
    _write = Timer(writeDelay, () => _now('after a write'));
  }

  void dispose() {
    _disposed = true;
    _write?.cancel();
    _retry?.cancel();
    _backstop?.cancel();
  }

  void _startBackstop() {
    _backstop?.cancel();
    _backstop = Timer(every, () {
      if (!_backingOff) _now('backstop');
    });
  }

  void _now(String why) {
    if (_disposed) return;
    _write?.cancel();
    _write = null;
    _retry?.cancel();
    _retry = null;
    if (_current != null) {
      _again = true;
      return;
    }
    unawaited(_round(why));
  }

  Future<SyncResult> _round(String why) async {
    final current = _current = Completer<SyncResult>();
    _writeWaiting = false;
    trace?.call('round: $why');
    final SyncResult result;
    try {
      result = await sync();
    } catch (e, st) {
      // The engine never throws; if it did, waiters hear of it too.
      _current = null;
      current.future.ignore();
      current.completeError(e, st);
      rethrow;
    }
    _current = null;
    current.complete(result);
    if (_disposed) return result;
    if (_foreground) _startBackstop();
    final s = result.status;
    trace?.call(
      result.skipped
          ? 'another isolate holds the lease'
          : '${s.state.name}, pushed ${result.pushed}, pulled ${result.pulled}, '
                'pending ${s.pending}, quarantined ${s.quarantined}',
    );
    final changed = result.pulled > 0 || (_otherHeldLease && !result.skipped);
    if (!result.skipped) _otherHeldLease = false;
    onRound?.call(result, changed: changed);

    if (result.skipped) {
      _otherHeldLease = true;
      _retry = Timer(otherIsolate, () => _now('after another isolate'));
    } else if (result.retryAfter case final wait?) {
      _again = false;
      _retry = Timer(wait, () => _now('retry'));
    } else if (_again) {
      _again = false;
      _now('asked during the round');
    }
    return result;
  }
}
