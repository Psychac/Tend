// Performance guard (tech spec 1 and 12, QS13). A smaller run of
// benchmark/today_bench.dart with budgets well above the measured times, so
// a slow CI machine does not fail it. The single long-lived item is the
// sharp check: it fails if evaluation goes back to scanning every entry for
// every period. Run the full benchmark with
// `dart run benchmark/today_bench.dart`.
@Tags(['perf'])
library;

import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

import '../benchmark/workload.dart';

/// The best of [runs] timings of [run], in milliseconds, after a warm-up.
double bestMs(void Function() run, {int runs = 3}) {
  run();
  var best = double.infinity;
  for (var i = 0; i < runs; i++) {
    final sw = Stopwatch()..start();
    run();
    final ms = sw.elapsedMicroseconds / 1000;
    if (ms < best) best = ms;
  }
  return best;
}

void main() {
  test('perf: Today for 100 items and 15,000 entries, every view rebuilt', () {
    final w = Workload.build(itemCount: 100, entryCount: 15000);
    final entries = [...w.entries, w.write(1)];
    final ms = bestMs(
      () => buildToday(
        w.items,
        entries: entries,
        today: w.today,
        includeDoneToday: true,
      ),
    );
    // About 85 ms on a laptop (about 290 ms before QS13). Catches only a
    // gross slowdown; the test below is the sharp one.
    expect(ms, lessThan(600), reason: 'buildToday took $ms ms');
  });

  test('perf: one daily item over five years with 10,000 entries', () {
    final w = Workload.build(itemCount: 1, entryCount: 10000, days: 1826);
    final ms = bestMs(
      () => buildItemView(w.items.first, entries: w.entries, today: w.today),
    );
    // About 13 ms on a laptop; scanning every entry for every period, as
    // before QS13, took about 350 ms.
    expect(ms, lessThan(150), reason: 'buildItemView took $ms ms');
  });

  test('perf: a daily list over five years, and what comes next', () {
    final w = Workload.build(itemCount: 1, entryCount: 10000, days: 1826);
    final plain = w.items.first;
    final v = plain.versions.single;
    final listed = plain.copyWith(
      versions: [
        v.copyWith(
          schedule: Schedule(
            v.schedule.rule,
            variations: Variations.list(const [
              VariationLine('a', 'A'),
              VariationLine('b', 'B'),
            ], start: ListStart(v.effectiveFrom, 'a')),
          ),
        ),
      ],
    );
    final ms = bestMs(
      () => comingUp(buildItemView(listed, entries: w.entries, today: w.today)),
    );
    // One forward pass (VR5), so close to the plain item above.
    expect(ms, lessThan(150), reason: 'a list took $ms ms');
  });

  test('perf: reminders for 100 items and 15,000 entries', () {
    final w = Workload.build(itemCount: 100, entryCount: 15000);
    final ms = bestMs(
      () => planReminders(
        items: w.items,
        entries: w.entries,
        reminders: w.reminders,
        now: w.now,
        zones: const UtcZones(),
      ),
    );
    // About 70 ms on a laptop (about 230 ms before QS13).
    expect(ms, lessThan(600), reason: 'planReminders took $ms ms');
  });
}
