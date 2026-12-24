import 'dart:math';

import 'package:tend_domain/tend_domain.dart';

/// A made-up but realistic data set for timing Today (tech spec 1, 12):
/// items of every common kind, with entries spread over about two years.
/// Seeded, so every run builds the same data.
class Workload {
  Workload._(this.items, this.entries, this.reminders, this.today, this.now);

  /// [itemCount] items and close to [entryCount] entries, the last on
  /// [today]. The spec's case is 300 items and 50,000 entries.
  factory Workload.build({
    int itemCount = 300,
    int entryCount = 50000,
    int days = 730,
    int seed = 42,
  }) {
    final rnd = Random(seed);
    final today = LocalDate(2026, 12, 24);
    final start = today.addDays(-days);
    final t0 = DateTime.utc(2024, 1, 1);
    final perItem = entryCount ~/ itemCount;
    final items = <Item>[];
    final entries = <Entry>[];
    final reminders = <Reminder>[];
    var n = 0;

    for (var i = 0; i < itemCount; i++) {
      final kind = _kinds[i % _kinds.length];
      final id = 'i$i';
      final version = ItemVersion(
        id: 'v$i',
        itemId: id,
        effectiveFrom: start,
        tracks: kind.tracks,
        schedule: kind.schedule(start),
        policy: kind.policy,
        createdAt: t0,
        createdBy: 'u',
      );
      items.add(
        Item(
          id: id,
          name: '${kind.name} $i',
          timezone: 'UTC',
          createdBy: 'u',
          createdAt: t0,
          versions: [version],
        ),
      );
      reminders.add(
        Reminder(
          id: 'r$i',
          itemId: id,
          rule: kind.schedule(start).slots.isEmpty
              ? const AtTime('09:00')
              : AtSlot(kind.schedule(start).slots.first),
          updatedAt: t0,
        ),
      );

      // Entries on random days, oldest first, with the odd skip, void and
      // log for another period mixed in.
      final made = <Entry>[];
      final onDays = [
        for (var k = 0; k < perItem; k++) start.addDays(rnd.nextInt(days + 1)),
      ]..sort();
      for (final on in onDays) {
        n++;
        final roll = rnd.nextInt(100);
        final slots = version.schedule.slots;
        final EntryOp op;
        num? amount;
        if (roll < 4) {
          op = EntryOp.skip;
        } else if (roll < 6 && made.isNotEmpty) {
          op = EntryOp.void_;
        } else if (kind.counted) {
          op = EntryOp.add;
          amount = 1 + rnd.nextInt(3);
        } else {
          op = EntryOp.complete;
        }
        final e = Entry(
          id: 'e$n',
          userId: 'u',
          deviceId: 'd',
          itemId: id,
          op: op,
          amount: amount,
          slot: slots.isEmpty ? null : slots[rnd.nextInt(slots.length)],
          forPeriod: roll >= 6 && roll < 8 ? on.addDays(-1) : null,
          voids: op == EntryOp.void_ ? made[rnd.nextInt(made.length)].id : null,
          occurredOn: on,
          recordedAt: t0.add(Duration(days: start.daysUntil(on), seconds: n)),
          tz: 'UTC',
          idempotencyKey: 'k$n',
        );
        made.add(e);
      }
      entries.addAll(made);
    }
    entries.shuffle(rnd);
    return Workload._(
      items,
      entries,
      reminders,
      today,
      DateTime.utc(today.year, today.month, today.day, 7),
    );
  }

  final List<Item> items;
  final List<Entry> entries;
  final List<Reminder> reminders;
  final LocalDate today;
  final DateTime now;

  /// A new entry, as a write would add: a done mark today on [item], or on
  /// the first item.
  Entry write(int n, [Item? item]) => Entry(
    id: 'w$n',
    userId: 'u',
    deviceId: 'd',
    itemId: (item ?? items.first).id,
    op: EntryOp.complete,
    occurredOn: today,
    recordedAt: now.add(Duration(seconds: n)),
    tz: 'UTC',
    idempotencyKey: 'w$n',
  );
}

/// Every zone is UTC.
class UtcZones implements ZoneResolver {
  const UtcZones();
  @override
  Duration offsetAt(String zone, DateTime instant) => Duration.zero;
}

class _Kind {
  const _Kind(
    this.name,
    this.schedule, {
    this.tracks = _checkTrack,
    this.policy = const Policy(),
    this.counted = false,
  });
  final String name;
  final Schedule Function(LocalDate start) schedule;
  final List<Track> tracks;
  final Policy policy;
  final bool counted;
}

const _checkTrack = [
  Track(
    id: 'main',
    measurement: Measurement(MeasureType.boolean),
    target: Target(Comparator.atLeast, 1),
    inputMethod: InputMethod.completeAll,
  ),
];
const _countTrack = [
  Track(
    id: 'main',
    measurement: Measurement(MeasureType.count),
    target: Target(Comparator.atLeast, 3),
  ),
];
const _glasses = [
  Track(
    id: 'main',
    measurement: Measurement(MeasureType.count, unit: 'glasses'),
    target: Target(Comparator.atLeast, 8),
  ),
];
const _twice = [
  Track(
    id: 'main',
    measurement: Measurement(MeasureType.count),
    target: Target(Comparator.atLeast, 2),
  ),
];

final _kinds = <_Kind>[
  _Kind('Daily', (s) => Schedule(Every(1, EveryUnit.day, s))),
  _Kind('Weekdays', (s) => const Schedule(Weekdays({1, 2, 3, 4, 5}))),
  _Kind('Every 3 days', (s) => Schedule(Every(3, EveryUnit.day, s))),
  _Kind(
    'Weekly quota',
    (s) => const Schedule(PeriodQuota(QuotaPeriod.week)),
    tracks: _countTrack,
    counted: true,
  ),
  _Kind(
    'Monthly quota',
    (s) => const Schedule(PeriodQuota(QuotaPeriod.month)),
    tracks: _countTrack,
    counted: true,
  ),
  _Kind('Chore', (s) => const Schedule(AfterCompletion(2, EveryUnit.week))),
  _Kind(
    'Water',
    (s) => Schedule(Every(1, EveryUnit.day, s)),
    tracks: _glasses,
    counted: true,
  ),
  _Kind(
    'Twice a day',
    (s) => Schedule(
      Every(1, EveryUnit.day, s),
      slots: const ['morning', 'evening'],
    ),
    tracks: _twice,
    policy: const Policy(slotEvaluation: SlotEvaluation.perSlot),
    counted: true,
  ),
  _Kind(
    'Weekly task',
    (s) => Schedule(Every(1, EveryUnit.week, s)),
    policy: const Policy(onMiss: OnMiss.overdue),
  ),
  _Kind('Monthly bill', (s) => const Schedule(MonthDays({1}))),
];
