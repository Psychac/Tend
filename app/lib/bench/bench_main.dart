import 'dart:io';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:tend_domain/tend_domain.dart';
import 'package:uuid/uuid.dart';

import '../data/sqlite_store.dart';
import '../data/store.dart';
import '../platform/zones.dart';
import '../state/controller.dart';

/// Stack spike item 5 (tech spec section 13): measures the budgets in tech
/// spec section 1 on a phone. Not part of the app. Build it as a release APK
/// (`flutter build apk --release -t lib/bench/bench_main.dart`), run it, and read
/// the `tend-bench:` lines from logcat. It uses its own `bench.db`; the
/// app's `tend.db` is never touched.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final lines = ValueNotifier<List<String>>([]);
  void say(String s) {
    // ignore: avoid_print
    print('tend-bench: $s');
    lines.value = [...lines.value, s];
  }

  runApp(
    MaterialApp(
      home: Scaffold(
        body: SafeArea(
          child: ValueListenableBuilder(
            valueListenable: lines,
            builder: (_, l, _) => ListView(
              padding: const EdgeInsets.all(16),
              children: [for (final s in l) Text(s)],
            ),
          ),
        ),
      ),
    ),
  );

  await deviceTimezone(); // loads the zone database
  // Let the first frame go before the heavy work.
  await Future<void>.delayed(const Duration(milliseconds: 500));
  try {
    await _run('heavy', items: 300, entries: 50000, say: say);
    await _run('typical', items: 20, entries: 5000, say: say);
    say('done');
  } catch (e, s) {
    say('failed: $e\n$s');
  }
}

/// "Now" in the benchmark: mid-November, after ten months of history.
final _now = DateTime.utc(2026, 11, 17, 9);
final _start = DateTime.utc(2026, 1, 5, 9);

Future<void> _run(
  String label, {
  required int items,
  required int entries,
  required void Function(String) say,
}) async {
  say('--- $label: $items items, $entries entries');
  final data = await _fixture(items, entries);

  final dir = await getApplicationSupportDirectory();
  final file = 'bench-$label.sqlite';
  for (final suffix in ['', '-wal', '-shm', '-journal']) {
    final f = File(p.join(dir.path, '$file$suffix'));
    if (f.existsSync()) f.deleteSync();
  }

  var store = await SqliteStore.open(fileName: file);
  var sw = Stopwatch()..start();
  await store.save(data);
  say('bulk write: ${sw.elapsedMilliseconds} ms');
  await store.close();

  // Cold read: a fresh connection, as at app start.
  sw = Stopwatch()..start();
  store = await SqliteStore.open(fileName: file);
  final opened = sw.elapsedMilliseconds;
  final c = TendController(store: store, timezone: 'UTC', clock: () => _now);
  await c.load();
  final loaded = sw.elapsedMilliseconds;
  final first = c.reads.todayTiles;
  final ready = sw.elapsedMilliseconds;
  say(
    'open db: $opened ms; load: ${loaded - opened} ms; '
    'first Today: ${ready - loaded} ms; total: $ready ms '
    '(${first.length} tiles)',
  );

  // Today recompute, as after any write (budget under 50 ms; TX9 at 8 ms).
  final today = <int>[];
  for (var i = 0; i < 15; i++) {
    final s = Stopwatch()..start();
    c.reads.todayTiles;
    today.add(s.elapsedMicroseconds);
  }
  say('Today recompute: ${_stats(today)}');

  final every = <int>[];
  for (var i = 0; i < 5; i++) {
    final s = Stopwatch()..start();
    c.reads.everything;
    every.add(s.elapsedMicroseconds);
  }
  say('Everything: ${_stats(every)}');

  // Mark done, tap to persisted (budget under 100 ms).
  final due = [
    for (final row in c.reads.todayTiles)
      if (!row.isDone) row.view,
  ];
  final done = <int>[];
  final rebuild = <int>[];
  for (final v in due.take(8)) {
    final s = Stopwatch()..start();
    await c.markDone(v);
    done.add(s.elapsedMicroseconds);
    final r = Stopwatch()..start();
    c.reads.todayTiles;
    rebuild.add(r.elapsedMicroseconds);
  }
  say('mark done to persisted: ${_stats(done)}');
  say('Today after the write: ${_stats(rebuild)}');
  await store.close();
}

String _stats(List<int> micros) {
  final ms = [for (final m in micros) m / 1000]..sort();
  String f(double v) => v.toStringAsFixed(1);
  return 'median ${f(ms[ms.length ~/ 2])} ms, '
      'min ${f(ms.first)}, max ${f(ms.last)} (n=${ms.length})';
}

/// [items] made from the presets, ten months old, with [entries] done
/// entries spread over their days.
Future<TendBackup> _fixture(int items, int entries) async {
  final made = TendController(
    store: MemoryStore(),
    timezone: 'UTC',
    clock: () => _start,
  );
  await made.load();
  for (var i = 0; i < items; i++) {
    await made.addFromPreset(presets[i % presets.length]);
  }
  final base = made.data;
  final rng = Random(7);
  const uuid = Uuid();
  final days = _now.difference(_start).inDays;
  final list = <Entry>[];
  final perItem = (entries / items).ceil();
  for (final item in base.assembledItems) {
    final track =
        mainTrack(item.versions.first) ?? item.versions.first.tracks.first;
    final picked = <int>{};
    while (picked.length < min(perItem, days)) {
      picked.add(rng.nextInt(days));
    }
    for (final d in picked) {
      if (list.length >= entries) break;
      final at = _start.add(Duration(days: d, minutes: rng.nextInt(600)));
      final id = uuid.v4();
      list.add(
        Entry(
          id: id,
          userId: 'local',
          deviceId: 'bench',
          itemId: item.id,
          trackId: track.id,
          op: EntryOp.complete,
          occurredOn: LocalDate(at.year, at.month, at.day),
          occurredAt: at,
          recordedAt: at,
          tz: 'UTC',
          idempotencyKey: id,
        ),
      );
    }
  }
  return TendBackup(
    categories: base.categories,
    tags: base.tags,
    items: base.items,
    versions: base.versions,
    events: base.events,
    entries: list,
    pauses: base.pauses,
    overrides: base.overrides,
    reminders: base.reminders,
    settings: base.settings,
  );
}
