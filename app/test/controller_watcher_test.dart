// QS82: one watcher keeps the reminders and the widget in step. On fake
// time, so a busy PC cannot make a wait end before the run it waits for.

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tend/state/controller_watcher.dart';

import 'support/fixtures.dart';

void main() {
  const quiet = Duration(milliseconds: 20);
  const justUnder = Duration(milliseconds: 19);
  const rest = Duration(milliseconds: 1);

  /// What [work] gives, once the microtasks it needs have run.
  T done<T>(FakeAsync async, Future<T> work) {
    late T result;
    var finished = false;
    work.then((r) {
      result = r;
      finished = true;
    });
    async.flushMicrotasks();
    expect(finished, isTrue, reason: 'the work needs more than microtasks');
    return result;
  }

  test('QS82 runs at start, once per burst of changes, and not after stop', () {
    fakeAsync((async) {
      final c = done(async, make());
      var runs = 0;
      final w = ControllerWatcher(c, () async => runs++, quiet: quiet)..start();
      async.flushMicrotasks();
      expect(runs, 1);

      final walk = done(async, c.addFromPreset(preset('walk')));
      async.elapse(justUnder);
      done(async, c.markDone(c.reads.viewFor(walk)));
      async.elapse(justUnder);
      expect(runs, 1); // the second change started the quiet time again
      async.elapse(rest);
      expect(runs, 2); // two changes close together: one run

      c.notifyListeners(); // nothing changed
      async.elapse(quiet * 4);
      expect(runs, 2);

      done(async, c.addFromPreset(preset('water')));
      w.stop(); // with a run waiting
      done(async, c.addFromPreset(preset('walk')));
      async.elapse(quiet * 4);
      expect(runs, 2);
    });
  });

  test('QS82 a new day starts a run only when asked to watch it', () {
    fakeAsync((async) {
      var now = t0;
      final c = done(async, make(clock: () => now));
      var data = 0;
      var day = 0;
      ControllerWatcher(c, () async => data++, quiet: quiet).start();
      ControllerWatcher(
        c,
        () async => day++,
        quiet: quiet,
        alsoOnNewDay: true,
      ).start();
      async.flushMicrotasks();
      now = now.add(const Duration(days: 1));
      c.refresh();
      async.elapse(quiet);
      expect(data, 1);
      expect(day, 2);
    });
  });

  test('QS82 a failing run is dropped and the next change runs again', () {
    fakeAsync((async) {
      final c = done(async, make());
      var runs = 0;
      ControllerWatcher(c, () async {
        runs++;
        throw StateError('no OS today');
      }, quiet: quiet).start();
      async.flushMicrotasks();
      expect(runs, 1);
      done(async, c.addFromPreset(preset('walk')));
      async.elapse(quiet);
      expect(runs, 2);
    });
  });
}
