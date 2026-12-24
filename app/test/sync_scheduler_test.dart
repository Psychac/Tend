import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tend/state/store.dart';
import 'package:tend/sync/app_sync.dart';
import 'package:tend/sync/sync_scheduler.dart';
import 'package:tend_data/tend_data.dart';
import 'package:tend_domain/tend_domain.dart';

/// When sync runs (tech spec 9.6), on fake time: [Rig] counts the rounds
/// and answers each with the next scripted result.

const _ok = SyncResult(SyncStatus(SyncState.upToDate));
SyncResult _offline(int seconds) => SyncResult(
  const SyncStatus(SyncState.offline),
  retryAfter: Duration(seconds: seconds),
);
const _skipped = SyncResult(SyncStatus(SyncState.syncing), skipped: true);

class Rig {
  Rig(this.async, {this.roundTakes = Duration.zero}) {
    scheduler = SyncScheduler(
      sync: _sync,
      onRound: (r, {required changed}) => reloads.add(changed),
    );
  }

  final FakeAsync async;
  final Duration roundTakes;
  late final SyncScheduler scheduler;

  /// When each round started, in seconds since the start.
  final rounds = <int>[];
  final reloads = <bool>[];
  final script = <SyncResult>[];
  int _t = 0;

  Future<SyncResult> _sync() async {
    rounds.add(async.elapsed.inSeconds);
    if (roundTakes > Duration.zero) await Future<void>.delayed(roundTakes);
    return script.isEmpty ? _ok : script.removeAt(0);
  }

  /// Moves time on by [seconds].
  void wait(int seconds) {
    _t += seconds;
    async.elapse(Duration(seconds: seconds));
  }

  int get now => _t;
}

void main() {
  test('9.6 the app starting runs a round at once', () {
    fakeAsync((async) {
      final r = Rig(async)..scheduler.start();
      r.wait(0);
      expect(r.rounds, [0]);
      r.scheduler.dispose();
    });
  });

  test('9.6 a round goes 2 s after the last of a run of writes', () {
    fakeAsync((async) {
      final r = Rig(async)..scheduler.start();
      r.wait(10);
      r.scheduler.wrote();
      r.wait(1);
      r.scheduler.wrote();
      r.wait(1);
      r.scheduler.wrote();
      r.wait(1);
      expect(r.rounds, [0]);
      r.wait(1);
      expect(r.rounds, [0, 14]);
      r.wait(10);
      expect(r.rounds, [0, 14]);
      r.scheduler.dispose();
    });
  });

  test(
    '9.6 2 minutes after the last round while open, not in the background',
    () {
      fakeAsync((async) {
        final r = Rig(async)..scheduler.start();
        r.wait(360);
        expect(r.rounds, [0, 120, 240, 360]);
        r.scheduler.paused();
        r.wait(600);
        expect(r.rounds, hasLength(4));
        r.scheduler.resumed();
        r.wait(0);
        expect(r.rounds.last, 960);
        r.wait(120);
        expect(r.rounds.last, 1080);
        r.scheduler.dispose();
      });
    },
  );

  test('9.6 going to the background sends a waiting write at once', () {
    fakeAsync((async) {
      final r = Rig(async)..scheduler.start();
      r.wait(5);
      r.scheduler.wrote();
      r.wait(1);
      r.scheduler.paused();
      r.wait(0);
      expect(r.rounds, [0, 6]);
      r.wait(10);
      expect(r.rounds, [0, 6]); // not again when the timer would have fired
      r.scheduler.dispose();
    });
  });

  test('9.6 the network coming back runs a round at once', () {
    fakeAsync((async) {
      final r = Rig(async)..scheduler.start();
      r.wait(30);
      r.scheduler.online();
      r.wait(0);
      expect(r.rounds, [0, 30]);
      r.scheduler.dispose();
    });
  });

  test('TX85 offline: retried when the engine says, and writes wait', () {
    fakeAsync((async) {
      final r = Rig(async);
      r.script.addAll([_offline(2), _offline(4), _offline(8)]);
      r.scheduler.start();
      r.wait(1);
      r.scheduler.wrote(); // during the backoff: waits for the retry
      r.wait(5);
      expect(r.rounds, [0, 2, 6]);
      r.wait(8);
      expect(r.rounds, [0, 2, 6, 14]);
      // Up to date now: back to the usual triggers.
      r.wait(30);
      expect(r.rounds, [0, 2, 6, 14]);
      r.scheduler.dispose();
    });
  });

  test('TX85 the network coming back does not wait for the backoff', () {
    fakeAsync((async) {
      final r = Rig(async);
      r.script.add(_offline(300));
      r.scheduler.start();
      r.wait(20);
      r.scheduler.online();
      r.wait(0);
      expect(r.rounds, [0, 20]);
      r.wait(300); // the old retry is gone
      expect(r.rounds, [0, 20, 140, 260]);
      r.scheduler.dispose();
    });
  });

  test('TX84 a trigger during a round runs one more round after it', () {
    fakeAsync((async) {
      final r = Rig(async, roundTakes: const Duration(seconds: 3))
        ..scheduler.start();
      r.wait(1);
      r.scheduler.online();
      r.scheduler.resumed();
      r.wait(10);
      expect(r.rounds, [0, 3]); // two triggers, one more round
      r.scheduler.dispose();
    });
  });

  test('TX84 a write during a round still waits its 2 s', () {
    fakeAsync((async) {
      final r = Rig(async, roundTakes: const Duration(seconds: 5))
        ..scheduler.start();
      r.wait(1);
      r.scheduler.wrote();
      r.wait(10);
      // Its timer fired mid-round (at 3 s), so it runs when the round ends.
      expect(r.rounds, [0, 5]);
      r.scheduler.dispose();
    });
  });

  test('TX84 another isolate holding the lease: try later, then reload', () {
    fakeAsync((async) {
      final r = Rig(async);
      r.script.add(_skipped);
      r.scheduler.start();
      r.wait(15);
      expect(r.rounds, [0, 15]);
      // The other isolate pulled what this one never heard of.
      expect(r.reloads, [false, true]);
      r.scheduler.dispose();
    });
  });

  test('TX83 the app reloads only when a round pulled something', () {
    fakeAsync((async) {
      final r = Rig(async);
      r.script.addAll([
        const SyncResult(SyncStatus(SyncState.upToDate), pushed: 1),
        const SyncResult(SyncStatus(SyncState.upToDate), pulled: 3),
      ]);
      r.scheduler.start();
      r.wait(0);
      r.scheduler.online();
      r.wait(0);
      expect(r.reloads, [false, true]);
      r.scheduler.dispose();
    });
  });

  test('TX70 signed out: one round finds nothing to do, no retries', () {
    fakeAsync((async) {
      final r = Rig(async);
      r.script.add(const SyncResult(SyncStatus(SyncState.off)));
      r.scheduler.start();
      r.wait(60);
      expect(r.rounds, [0]);
      r.scheduler.dispose();
    });
  });

  test('TX84 a round asked for now waits for the one under way', () {
    fakeAsync((async) {
      final r = Rig(async, roundTakes: const Duration(seconds: 4));
      r.script.addAll([
        _ok,
        const SyncResult(SyncStatus(SyncState.upToDate), pushed: 2),
      ]);
      r.scheduler.start();
      r.wait(1);
      SyncResult? got;
      r.scheduler.roundNow('invite').then((x) => got = x);
      r.wait(2);
      expect(r.rounds, [0]); // not alongside the first
      r.wait(2);
      expect(r.rounds, [0, 4]);
      expect(got, isNull);
      r.wait(4);
      expect(got?.pushed, 2); // its own round's result
      r.wait(30);
      expect(r.rounds, [0, 4]);
      r.scheduler.dispose();
    });
  });

  test('a disposed scheduler runs nothing more', () {
    fakeAsync((async) {
      final r = Rig(async)..scheduler.start();
      r.wait(0);
      r.scheduler.wrote();
      r.scheduler.dispose();
      r.scheduler.online();
      r.wait(600);
      expect(r.rounds, [0]);
    });
  });

  test('9.6 the store says when it wrote, and only when it did', () async {
    final watched = WriteWatchingStore(MemoryStore());
    var writes = 0;
    watched.onWrite = () => writes++;
    await watched.load();
    await watched.scheduled();
    expect(writes, 0);
    await watched.save(const TendBackup());
    await watched.appendEntries(const <Entry>[], const TendBackup());
    expect(writes, 2);

    final failing = WriteWatchingStore(_FailingStore())
      ..onWrite = () => writes++;
    await expectLater(failing.save(const TendBackup()), throwsStateError);
    expect(writes, 2);
  });
}

class _FailingStore extends MemoryStore {
  @override
  Future<void> save(TendBackup data, {TendBackup? base}) =>
      Future.error(StateError('refused'));
}
