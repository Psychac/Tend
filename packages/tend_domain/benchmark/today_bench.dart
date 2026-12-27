// Today recompute benchmark (tech spec 1 and 12).
//
// Builds 300 items of mixed kinds with 50,000 entries over two years, adds
// one write, then times:
//   - Today after a write as the app does it: the written item's view
//     rebuilt, the others reused (TX9). This is what the 50 ms budget is for;
//   - buildToday for every item, nothing reused (a cold start);
//   - buildItemView for every item;
//   - planReminders for every item.
//
// Run from packages/tend_domain:
//   dart run benchmark/today_bench.dart
// or, closer to a release build:
//   dart compile exe benchmark/today_bench.dart -o build/today_bench
//   build/today_bench
//
// It also prints a fingerprint of the results, so a speed change can be
// checked to give exactly the same output. test/perf_test.dart runs a
// smaller version with a generous budget on every `dart test`.

import 'package:tend_domain/tend_domain.dart';

import 'workload.dart';

void main(List<String> args) {
  final runs = args.isEmpty ? 10 : int.parse(args.first);
  final w = Workload.build();
  print('${w.items.length} items, ${w.entries.length} entries');

  var n = 0;
  List<Entry> afterWrite() => [...w.entries, w.write(++n)];

  final today = time(runs, () {
    final rows = buildToday(
      w.items,
      entries: afterWrite(),
      today: w.today,
      includeDoneToday: true,
    );
    return rows.length;
  });
  // As the app does it (TX9): views of untouched items are reused, so a
  // write rebuilds the written item's view and Today's rows. The heaviest
  // item is the one written, for the worst case.
  final byItem = <String, List<Entry>>{};
  for (final e in w.entries) {
    byItem.putIfAbsent(e.itemId, () => []).add(e);
  }
  final cached = {
    for (final item in w.items)
      item.id: buildItemView(
        item,
        entries: byItem[item.id] ?? const [],
        today: w.today,
      ),
  };
  final heaviest = w.items.reduce(
    (a, b) =>
        cached[a.id]!.periods.length >= cached[b.id]!.periods.length ? a : b,
  );
  final incremental = time(runs, () {
    final written = w.write(++n, heaviest);
    final rows = buildToday(
      w.items,
      entries: [...w.entries, written],
      today: w.today,
      includeDoneToday: true,
      viewOf: (item, itemEntries) => item.id == heaviest.id
          ? buildItemView(item, entries: itemEntries, today: w.today)
          : cached[item.id]!,
    );
    return rows.length;
  });

  final views = time(runs, () {
    final entries = afterWrite();
    final byItem = <String, List<Entry>>{};
    for (final e in entries) {
      byItem.putIfAbsent(e.itemId, () => []).add(e);
    }
    var count = 0;
    for (final item in w.items) {
      count += buildItemView(
        item,
        entries: byItem[item.id] ?? const [],
        today: w.today,
      ).periods.length;
    }
    return count;
  });
  final plan = time(runs, () {
    return planReminders(
      items: w.items,
      entries: afterWrite(),
      reminders: w.reminders,
      now: w.now,
      zones: const UtcZones(),
    ).notifications.length;
  });

  print('after a write  ${incremental.report}  (TX9 reuse; budget 50 ms)');
  print('buildToday     ${today.report}  (every view rebuilt)');
  print('buildItemView  ${views.report}');
  print('planReminders  ${plan.report}');
  print('fingerprint    ${fingerprint(w)}');
}

/// Times [run] [runs] times after one warm-up run.
Timing time(int runs, int Function() run) {
  run();
  final ms = <double>[];
  for (var i = 0; i < runs; i++) {
    final sw = Stopwatch()..start();
    run();
    ms.add(sw.elapsedMicroseconds / 1000);
  }
  ms.sort();
  return Timing(ms);
}

class Timing {
  Timing(this.ms);
  final List<double> ms;
  double get median => ms[ms.length ~/ 2];
  double get best => ms.first;
  String get report =>
      'median ${median.toStringAsFixed(1)} ms, '
      'best ${best.toStringAsFixed(1)} ms';
}

/// A hash of everything the timed calls return, to show a change in speed
/// left the results alone.
String fingerprint(Workload w) {
  final entries = [...w.entries, w.write(0)];
  final b = StringBuffer();
  for (final r in buildToday(
    w.items,
    entries: entries,
    today: w.today,
    includeDoneToday: true,
  )) {
    b.writeln('${r.key} ${r.group} ${r.overdueCount} ${r.severity}');
  }
  for (final item in w.items) {
    final v = buildItemView(item, entries: entries, today: w.today);
    b.writeln(
      '${item.id} ${v.overdueCount} ${v.overdueSince} ${v.severity} '
      '${v.nextDue} ${v.lastDone} ${v.streak.current}/${v.streak.best} '
      '${v.openSlots} ${v.unmatchedLogs} ${v.choreStatus}',
    );
    for (final p in v.periods) {
      final r = p.result;
      b.writeln(
        '${p.occurrence.key} ${r.state} ${r.progress} ${r.ratio} '
        '${r.skipReason} ${r.overdue} ${r.daysLate} ${r.severity}',
      );
    }
  }
  for (final p in planReminders(
    items: w.items,
    entries: entries,
    reminders: w.reminders,
    now: w.now,
    zones: const UtcZones(),
  ).notifications) {
    b.writeln('${p.key} ${p.scheduledFor}');
  }
  final text = b.toString();
  return '${crc(text).toRadixString(16)} (${text.length} chars)';
}

/// FNV-1a over the code units.
int crc(String s) {
  var h = 0x811c9dc5;
  for (final c in s.codeUnits) {
    h = ((h ^ c) * 0x01000193) & 0xFFFFFFFF;
  }
  return h;
}
