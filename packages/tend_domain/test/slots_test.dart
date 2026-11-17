import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

LocalDate d(String s) => LocalDate.parse(s);

Item mk(
  List<String> slots, {
  Schedule schedule = const WeekdaysSchedule({0, 1, 2, 3, 4, 5, 6}),
  Measure measure = const CheckMeasure(),
  String created = '2026-11-10T00:00:00Z',
}) => Item(
  id: 'meds',
  name: 'Take meds',
  schedule: schedule,
  measure: measure,
  slots: normalizeSlots(slots),
  timezone: 'UTC',
  createdBy: 'u1',
  createdAt: DateTime.parse(created),
);

var _n = 0;
Fact done(
  String key,
  String? slot,
  String at, {
  FactKind kind = FactKind.done,
}) => Fact(
  id: 'f${_n++}',
  itemId: 'meds',
  windowKey: d(key),
  slot: slot,
  userId: 'u1',
  kind: kind,
  at: DateTime.parse(at),
  tz: 'UTC',
);

void main() {
  final today = d('2026-11-17');

  group('slot helpers', () {
    test(
      'normalize orders by time of day, drops duplicates and bad values',
      () {
        expect(
          normalizeSlots([
            'evening',
            '07:30',
            'morning',
            'evening',
            'x',
            '25:00',
          ]),
          ['07:30', 'morning', 'evening'],
        );
      },
    );

    test('labels', () {
      expect(slotLabel('morning'), 'Morning');
      expect(slotLabel('20:30'), '8:30 pm');
      expect(slotLabel('00:05'), '12:05 am');
      expect(slotLabel('12:00'), '12:00 pm');
      expect(slotsSentence(['morning', 'evening']), 'Morning and evening');
      expect(
        slotsSentence(['08:00', '13:00', '20:30']),
        '8:00 am, 1:00 pm and 8:30 pm',
      );
    });

    test('only single-day schedules can repeat in a day', () {
      expect(allowsManySlots(const WeekdaysSchedule({1})), isTrue);
      IntervalSchedule every(int n, IntervalUnit u, CountFrom from) =>
          IntervalSchedule(every: n, unit: u, countFrom: from, start: today);
      expect(
        allowsManySlots(every(1, IntervalUnit.day, CountFrom.fixed)),
        isTrue,
      );
      expect(
        allowsManySlots(every(1, IntervalUnit.day, CountFrom.lastDone)),
        isFalse,
      );
      expect(
        allowsManySlots(const PerPeriodSchedule(times: 3, period: Period.week)),
        isFalse,
      );
      // A weekly item keeps only its first slot, as a Today group.
      final weekly = mk([
        'morning',
        'evening',
      ], schedule: every(1, IntervalUnit.week, CountFrom.fixed));
      expect(weekly.activeSlots, ['morning']);
      expect(weekly.isMultiSlot, isFalse);
    });
  });

  group('windows per slot', () {
    test('each day has one window per slot, in day order', () {
      final item = mk(['evening', 'morning']);
      final ws = windowsFor(item, until: d('2026-11-11'));
      expect(ws.map((w) => '${w.key.toIso()} ${w.slot}'), [
        '2026-11-10 morning',
        '2026-11-10 evening',
        '2026-11-11 morning',
        '2026-11-11 evening',
      ]);
    });

    test('a fact only completes its own slot', () {
      final item = mk(['morning', 'evening']);
      final facts = [done('2026-11-17', 'morning', '2026-11-17T08:00:00Z')];
      final s = stateOf(item, facts: facts, today: today);
      expect(s.slotCurrents.map((r) => r.window.slot), ['evening']);
      expect(s.current!.window.slot, 'evening');
    });

    test('Today shows one row per open slot, in the right groups', () {
      final item = mk(['morning', 'afternoon', '20:30']);
      final t = buildToday([item], facts: [], today: today);
      expect(t.map((e) => e.slot), ['morning', 'afternoon', '20:30']);
      expect(t.map((e) => e.group), [
        TodayGroup.morning,
        TodayGroup.afternoon,
        TodayGroup.evening,
      ]);
    });

    test('all slots done clears the item from Today', () {
      final item = mk(['morning', 'evening']);
      final facts = [
        done('2026-11-17', 'morning', '2026-11-17T08:00:00Z'),
        done('2026-11-17', 'evening', '2026-11-17T19:00:00Z'),
      ];
      expect(buildToday([item], facts: facts, today: today), isEmpty);
    });

    test('undo brings the slot back', () {
      final item = mk(['morning', 'evening']);
      final a = done('2026-11-17', 'morning', '2026-11-17T08:00:00Z');
      final undo = Fact(
        id: 'u',
        itemId: 'meds',
        windowKey: d('2026-11-17'),
        slot: 'morning',
        userId: 'u1',
        kind: FactKind.undo,
        at: DateTime.parse('2026-11-17T08:01:00Z'),
        tz: 'UTC',
        undoes: a.id,
      );
      final t = buildToday([item], facts: [a, undo], today: today);
      expect(t.map((e) => e.slot), ['morning', 'evening']);
    });

    test('skipping one slot leaves the other', () {
      final item = mk(['morning', 'evening']);
      final facts = [
        done(
          '2026-11-17',
          'morning',
          '2026-11-17T08:00:00Z',
          kind: FactKind.skipped,
        ),
      ];
      final t = buildToday([item], facts: facts, today: today);
      expect(t.map((e) => e.slot), ['evening']);
    });

    test('a missed slot yesterday is missed, not stacked on today', () {
      final item = mk(['morning', 'evening'], created: '2026-11-16T00:00:00Z');
      final facts = [done('2026-11-16', 'morning', '2026-11-16T08:00:00Z')];
      final results = resultsFor(item, facts: facts, today: today);
      final yesterday = results
          .where((r) => r.window.key == d('2026-11-16'))
          .toList();
      expect(yesterday.map((r) => r.outcome), [Outcome.done, Outcome.missed]);
      final t = buildToday([item], facts: facts, today: today);
      expect(t.map((e) => e.slot), ['morning', 'evening']);
      expect(t.every((e) => e.state.current!.window.key == today), isTrue);
    });

    test('a fact from before the item had slots counts for the first slot', () {
      final item = mk(['morning', 'evening']);
      final facts = [done('2026-11-17', null, '2026-11-17T09:00:00Z')];
      final s = stateOf(item, facts: facts, today: today);
      expect(s.slotCurrents.map((r) => r.window.slot), ['evening']);
    });

    test('count items track each slot against its own target', () {
      final item = mk([
        'morning',
        'evening',
      ], measure: const CountMeasure(target: 2, unit: 'pills'));
      final facts = [
        done('2026-11-17', 'morning', '2026-11-17T08:00:00Z'),
        done('2026-11-17', 'morning', '2026-11-17T08:05:00Z'),
        done('2026-11-17', 'evening', '2026-11-17T19:00:00Z'),
      ];
      final s = stateOf(item, facts: facts, today: today);
      expect(s.slotCurrents.map((r) => r.window.slot), ['evening']);
      expect(s.current!.progress, 1);
    });

    test('a single slot is just a Today group and adds no windows', () {
      final item = mk(['evening']);
      final ws = windowsFor(item, until: d('2026-11-11'));
      expect(ws.every((w) => w.slot == null), isTrue);
      expect(
        buildToday([item], facts: [], today: today).single.group,
        TodayGroup.evening,
      );
    });
  });

  group('streaks count days, not slots', () {
    test('one missed slot keeps the streak and adds nothing', () {
      final item = mk(['morning', 'evening'], created: '2026-11-13T00:00:00Z');
      Fact f(String day, String slot) => done(day, slot, '${day}T10:00:00Z');
      final facts = [
        f('2026-11-13', 'morning'),
        f('2026-11-13', 'evening'),
        f('2026-11-14', 'morning'), // evening missed: one miss, streak holds
        f('2026-11-15', 'morning'),
        f('2026-11-15', 'evening'),
        f('2026-11-16', 'morning'),
        f('2026-11-16', 'evening'),
      ];
      final s = stateOf(item, facts: facts, today: today);
      expect(s.streak.current, 3);
      expect(s.streak.best, 3);
    });
  });

  group('export', () {
    test('slots and fact slots round-trip', () {
      final item = mk(['morning', '20:30']);
      final fact = done('2026-11-17', 'morning', '2026-11-17T08:00:00Z');
      final out = importData(
        exportData(
          TendData(items: [item], facts: [fact]),
          exportedAt: DateTime.utc(2026),
        ),
      );
      expect(out.items.single.slots, ['morning', '20:30']);
      expect(out.facts.single.slot, 'morning');
    });

    test('an older export with reminderTime becomes one slot', () {
      final json = exportData(
        TendData(items: [mk([])]),
        exportedAt: DateTime.utc(2026),
      );
      final items = json['items']! as List;
      final item = Map<String, dynamic>.from(items.single as Map)
        ..remove('slots')
        ..['reminderTime'] = '08:00';
      final out = importData({
        ...json,
        'items': [item],
      });
      expect(out.items.single.slots, ['08:00']);
    });
  });
}
