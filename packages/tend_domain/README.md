# tend_domain

The Tend domain, as code: pure Dart with no Flutter, no system clock, no time
zone database and no I/O. Time arrives as a `Clock` and a `ZoneResolver`, so the
same inputs give the same results on any device.

It implements [docs/tend-domain-spec.md](../../docs/tend-domain-spec.md). Every
test name carries the rule ID it checks.

| Area | What it holds |
| ---- | ------------- |
| Model | `Item`, `ItemVersion`, `Schedule`, `Track`, `Target`, `Policy`, `Entry`, `Pause`, `OccurrenceOverride`, `Reminder`, `UserSettings` and their row codecs |
| Validate | `validateEntry`, `validateVersion` |
| Measure | `EntryLog` (voids, idempotency, as-of), day and period progress |
| Schedule | `occurrences`, versions in effect, grace |
| Evaluate | `profileOf`, `evaluatePeriod`, `evaluateItem`, `streakOf` |
| Views | `buildToday`, `buildEverything`, `buildItemView`, `statusLine`, sentences, presets |
| Write | `markDone`, `skipOccurrence`, `undoEntry`, `correctEntry`, `createItem`, `editVersion`, archive and pause |
| Planning | `planReminders`, `diffPlan` |
| Export | `exportData`, `importData` |

Use `package:tend_domain/tend_domain.dart`. Run the tests with `dart test`.

The Today benchmark (tech spec 1 and 12: 300 items, 50,000 entries) is
`dart run benchmark/today_bench.dart`; see the file's header. A smaller timing
guard runs with the tests (`test/perf_test.dart`, tag `perf`; skip it with
`dart test -x perf`).
