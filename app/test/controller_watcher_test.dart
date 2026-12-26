// QS82: one watcher keeps the reminders and the widget in step.

import 'package:flutter_test/flutter_test.dart';
import 'package:tend/state/controller_watcher.dart';

import 'support/fixtures.dart';

void main() {
  const quiet = Duration(milliseconds: 20);
  Future<void> settle() => Future<void>.delayed(quiet * 4);

  test(
    'QS82 runs at start, once per burst of changes, and not after stop',
    () async {
      final c = await make();
      var runs = 0;
      final w = ControllerWatcher(c, () async => runs++, quiet: quiet)..start();
      await settle();
      expect(runs, 1);

      final walk = await c.addFromPreset(preset('walk'));
      await c.markDone(c.reads.viewFor(walk));
      await settle();
      expect(runs, 2); // two changes close together: one run

      c.notifyListeners(); // nothing changed
      await settle();
      expect(runs, 2);

      w.stop();
      await c.addFromPreset(preset('water'));
      await settle();
      expect(runs, 2);
    },
  );

  test('QS82 a new day starts a run only when asked to watch it', () async {
    var now = t0;
    final c = await make(clock: () => now);
    var data = 0;
    var day = 0;
    ControllerWatcher(c, () async => data++, quiet: quiet).start();
    ControllerWatcher(
      c,
      () async => day++,
      quiet: quiet,
      alsoOnNewDay: true,
    ).start();
    await settle();
    now = now.add(const Duration(days: 1));
    c.refresh();
    await settle();
    expect(data, 1);
    expect(day, 2);
  });

  test(
    'QS82 a failing run is dropped and the next change runs again',
    () async {
      final c = await make();
      var runs = 0;
      ControllerWatcher(c, () async {
        runs++;
        throw StateError('no OS today');
      }, quiet: quiet).start();
      await settle();
      await c.addFromPreset(preset('walk'));
      await settle();
      expect(runs, 2);
    },
  );
}
