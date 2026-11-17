import 'dart:convert';

import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

LocalDate d(String s) => LocalDate.parse(s);

Item mk(
  String id,
  Schedule schedule, {
  Measure measure = const CheckMeasure(),
  String? reminder,
  List<String> slots = const [],
  String created = '2026-01-01T00:00:00Z',
  int? grace,
  DateTime? archivedAt,
}) => Item(
  id: id,
  name: id,
  schedule: schedule,
  measure: measure,
  slots: [...slots, ?reminder],
  timezone: 'UTC',
  createdBy: 'u1',
  createdAt: DateTime.parse(created),
  graceDays: grace,
  archivedAt: archivedAt,
);

var _n = 0;
Fact done(String itemId, String key, String at, {num? amount}) => Fact(
  id: 'f${_n++}',
  itemId: itemId,
  windowKey: d(key),
  userId: 'u1',
  kind: FactKind.done,
  amount: amount,
  at: DateTime.parse(at),
  tz: 'UTC',
);

const allDays = WeekdaysSchedule({0, 1, 2, 3, 4, 5, 6});

void main() {
  final today = d('2026-11-17'); // a Tuesday

  group('Today', () {
    test('groups by reminder time and puts Anytime last', () {
      final items = [
        mk('any', allDays),
        mk('eve', allDays, reminder: '19:00'),
        mk('morn', allDays, reminder: '08:00'),
        mk('aft', allDays, reminder: '12:00'),
      ];
      final t = buildToday(items, facts: [], today: today);
      expect(t.map((e) => e.state.item.id), ['morn', 'aft', 'eve', 'any']);
      expect(t.map((e) => e.group), [
        TodayGroup.morning,
        TodayGroup.afternoon,
        TodayGroup.evening,
        TodayGroup.anytime,
      ]);
    });

    test('16:59 is afternoon and 17:00 is evening', () {
      expect(
        groupOf(mk('a', allDays, reminder: '16:59')),
        TodayGroup.afternoon,
      );
      expect(groupOf(mk('a', allDays, reminder: '17:00')), TodayGroup.evening);
      expect(groupOf(mk('a', allDays, reminder: '11:59')), TodayGroup.morning);
    });

    test('done items drop off and an empty list means all done', () {
      final items = [mk('a', allDays)];
      final facts = [done('a', '2026-11-17', '2026-11-17T08:00:00Z')];
      expect(buildToday(items, facts: facts, today: today), isEmpty);
    });

    test('overdue items sit above all groups, oldest first', () {
      final items = [
        mk('morn', allDays, reminder: '08:00'),
        // Thursdays with 2 grace days: Thu 12 Nov is still open on Tue? No:
        // grace ends Sat 14 Nov. Use Sundays with 3 grace: Sun 15 Nov, open to Wed.
        mk('sun', const WeekdaysSchedule({0}), grace: 3),
        mk('mon', const WeekdaysSchedule({1}), grace: 3),
      ];
      final t = buildToday(items, facts: [], today: today);
      expect(t.map((e) => e.state.item.id), ['sun', 'mon', 'morn']);
      expect(t.first.group, TodayGroup.overdue);
      expect(t.first.state.isOverdue, isTrue);
    });

    test('past grace the window is missed and nothing is shown', () {
      final items = [
        mk('sun', const WeekdaysSchedule({0}), grace: 0),
      ];
      expect(buildToday(items, facts: [], today: today), isEmpty);
    });

    test('never stacks multiple copies of one item', () {
      // Daily with 3 grace days and nothing logged: still one entry.
      final items = [mk('a', allDays, grace: 3)];
      expect(buildToday(items, facts: [], today: today), hasLength(1));
    });

    test('a yesterday-open window does not show once today is done', () {
      final items = [mk('a', allDays, grace: 1)];
      final facts = [done('a', '2026-11-17', '2026-11-17T08:00:00Z')];
      expect(buildToday(items, facts: facts, today: today), isEmpty);
    });

    test('perPeriod shows until the target is met', () {
      final items = [
        mk('gym', const PerPeriodSchedule(times: 2, period: Period.week)),
      ];
      expect(buildToday(items, facts: [], today: today), hasLength(1));
      final facts = [
        done('gym', '2026-11-16', '2026-11-16T08:00:00Z'),
        done('gym', '2026-11-16', '2026-11-17T08:00:00Z'),
      ];
      expect(buildToday(items, facts: facts, today: today), isEmpty);
    });

    test('perPeriod is never overdue', () {
      final items = [
        mk('gym', const PerPeriodSchedule(times: 2, period: Period.week)),
      ];
      final t = buildToday(items, facts: [], today: today);
      expect(t.single.state.isOverdue, isFalse);
    });

    test('archived items are skipped', () {
      final items = [
        mk('a', allDays, archivedAt: DateTime.parse('2026-11-01T00:00:00Z')),
      ];
      expect(buildToday(items, facts: [], today: today), isEmpty);
    });
  });

  group('Everything', () {
    test('sorts by next due, no-schedule items last by latest log', () {
      final monthly = mk(
        'monthly',
        IntervalSchedule(
          every: 1,
          unit: IntervalUnit.month,
          countFrom: CountFrom.fixed,
          start: d('2026-01-25'),
        ),
        grace: 0,
      );
      final weekly = mk(
        'weekly',
        const WeekdaysSchedule({5}),
        grace: 0,
      ); // Fridays
      final none1 = mk('none1', const NoSchedule());
      final none2 = mk('none2', const NoSchedule());
      final facts = [
        done('monthly', '2026-10-25', '2026-10-25T08:00:00Z'),
        done('none1', '2026-11-01', '2026-11-01T08:00:00Z'),
        done('none2', '2026-11-10', '2026-11-10T08:00:00Z'),
      ];
      final r = buildEverything(
        [none1, monthly, none2, weekly],
        facts: facts,
        today: today,
      );
      expect(r.map((e) => e.item.id), ['weekly', 'monthly', 'none2', 'none1']);
      expect(r[0].nextDue, d('2026-11-20'));
      expect(r[1].nextDue, d('2026-11-25'));
    });
  });

  group('sentences and status lines', () {
    test('schedule sentences use plain words', () {
      expect(
        scheduleSentence(
          IntervalSchedule(
            every: 2,
            unit: IntervalUnit.week,
            countFrom: CountFrom.fixed,
            start: d('2026-11-15'),
          ),
        ),
        'Every 2 weeks on Sunday',
      );
      expect(
        scheduleSentence(
          IntervalSchedule(
            every: 1,
            unit: IntervalUnit.month,
            countFrom: CountFrom.lastDone,
            start: d('2026-11-15'),
          ),
        ),
        'Every month, from when I last did it',
      );
      expect(scheduleSentence(allDays), 'Every day');
      expect(
        scheduleSentence(const WeekdaysSchedule({4, 1})),
        'Every Mon, Thu',
      );
      expect(
        scheduleSentence(
          const PerPeriodSchedule(times: 3, period: Period.week),
        ),
        '3 times a week',
      );
      expect(
        scheduleSentence(
          const PerPeriodSchedule(times: 1, period: Period.month),
        ),
        'Once a month',
      );
      expect(scheduleSentence(const NoSchedule()), 'No schedule');
    });

    test('dates are relative when close and absolute otherwise', () {
      expect(formatDate(today, today), 'today');
      expect(formatDate(d('2026-11-18'), today), 'tomorrow');
      expect(formatDate(d('2026-11-16'), today), 'yesterday');
      expect(formatDate(d('2026-11-20'), today), 'Fri');
      expect(formatDate(d('2026-11-30'), today), 'Mon 30 Nov');
      expect(formatDate(d('2026-10-12'), today), '12 Oct');
    });

    test('count item', () {
      final it = mk(
        'water',
        allDays,
        measure: const CountMeasure(target: 8, unit: 'glasses'),
      );
      final facts = [
        done('water', '2026-11-17', '2026-11-17T08:00:00Z', amount: 3),
      ];
      final s = stateOf(it, facts: facts, today: today);
      expect(statusLine(s), '3 of 8 glasses today');
    });

    test('perPeriod item', () {
      final it = mk(
        'gym',
        const PerPeriodSchedule(times: 3, period: Period.week),
      );
      final facts = [
        done('gym', '2026-11-16', '2026-11-16T08:00:00Z'),
        done('gym', '2026-11-16', '2026-11-17T08:00:00Z'),
      ];
      expect(
        statusLine(stateOf(it, facts: facts, today: today)),
        '2 of 3 this week',
      );
    });

    test('no-schedule item', () {
      final it = mk('x', const NoSchedule());
      expect(
        statusLine(stateOf(it, facts: [], today: today)),
        'Not logged yet',
      );
      final facts = [done('x', '2026-11-13', '2026-11-13T08:00:00Z')];
      expect(
        statusLine(stateOf(it, facts: facts, today: today)),
        'Last: 4 days ago',
      );
    });

    test('frequent item shows the streak', () {
      final it = mk('walk', allDays, created: '2026-11-14T00:00:00Z', grace: 0);
      final facts = [
        done('walk', '2026-11-14', '2026-11-14T08:00:00Z'),
        done('walk', '2026-11-15', '2026-11-15T08:00:00Z'),
        done('walk', '2026-11-16', '2026-11-16T08:00:00Z'),
      ];
      expect(
        statusLine(stateOf(it, facts: facts, today: today)),
        'Streak 3 · best 3',
      );
    });

    test('infrequent item shows next and last done', () {
      final it = mk(
        'service',
        IntervalSchedule(
          every: 12,
          unit: IntervalUnit.month,
          countFrom: CountFrom.fixed,
          start: d('2026-01-20'),
        ),
        grace: 3,
      );
      final facts = [done('service', '2026-01-20', '2026-01-22T08:00:00Z')];
      expect(
        statusLine(stateOf(it, facts: facts, today: today)),
        'Next: 20 Jan 2027 · last done 22 Jan'.replaceFirst(
          '20 Jan 2027',
          'Wed 20 Jan',
        ),
      );
    });

    test('next dates preview', () {
      final it = mk(
        'a',
        IntervalSchedule(
          every: 1,
          unit: IntervalUnit.week,
          countFrom: CountFrom.fixed,
          start: d('2026-11-02'),
        ),
      );
      final facts = [done('a', '2026-11-16', '2026-11-16T08:00:00Z')];
      final dates = nextDates(it, facts: facts, today: today, count: 3);
      expect(dates, [d('2026-11-23'), d('2026-11-30'), d('2026-12-07')]);
    });
  });

  group('presets', () {
    test('typing filters presets', () {
      expect(
        filterPresets('car').map((p) => p.id),
        containsAll(['wash-car', 'car-service']),
      );
      expect(filterPresets('zzz'), isEmpty);
      expect(filterPresets(''), hasLength(presets.length));
    });

    test('a preset builds an item with the right schedule and measure', () {
      final p = presets.firstWhere((p) => p.id == 'water');
      final it = itemFromPreset(
        p,
        id: 'x',
        timezone: 'UTC',
        createdBy: 'u1',
        now: DateTime.parse('2026-11-17T08:00:00Z'),
        today: today,
      );
      expect(it.measure, isA<CountMeasure>());
      expect(scheduleSentence(it.schedule), 'Every day');
      expect(it.presetId, 'water');
    });

    test('every preset yields a schedule that produces windows', () {
      for (final p in presets) {
        final it = itemFromPreset(
          p,
          id: p.id,
          timezone: 'UTC',
          createdBy: 'u1',
          now: DateTime.parse('2026-11-17T08:00:00Z'),
          today: today,
        );
        expect(
          windowsFor(it, until: today.addDays(400)),
          isNotEmpty,
          reason: p.id,
        );
      }
    });
  });

  group('export', () {
    test('an empty export is valid JSON and imports back', () {
      final json = jsonEncode(
        exportData(const TendData(), exportedAt: DateTime.utc(2026, 11, 17)),
      );
      final back = importData(jsonDecode(json) as Map<String, dynamic>);
      expect(back.items, isEmpty);
      expect(back.facts, isEmpty);
    });

    test('items, pauses and facts round-trip', () {
      final items = [
        mk(
          'a',
          const PerPeriodSchedule(times: 3, period: Period.week),
          reminder: '07:30',
        ),
        mk(
          'b',
          IntervalSchedule(
            every: 2,
            unit: IntervalUnit.month,
            countFrom: CountFrom.lastDone,
            start: d('2026-02-28'),
          ),
          measure: const CountMeasure(target: 8, unit: 'glasses'),
          grace: 2,
        ),
        mk('c', const WeekdaysSchedule({4, 1})),
        mk('d', const NoSchedule()),
      ];
      final facts = [
        done('b', '2026-02-28', '2026-03-01T08:00:00Z', amount: 8),
      ];
      final pauses = [Pause(id: 'p', itemId: 'a', from: d('2026-03-01'))];
      final text = jsonEncode(
        exportData(
          TendData(items: items, pauses: pauses, facts: facts),
          exportedAt: DateTime.utc(2026, 11, 17),
        ),
      );
      final back = importData(jsonDecode(text) as Map<String, dynamic>);
      // Re-exporting the imported data gives identical JSON.
      final again = jsonEncode(
        exportData(back, exportedAt: DateTime.utc(2026, 11, 17)),
      );
      expect(again, text);
      expect(back.items[1].graceDays, 2);
      expect(back.pauses.single.to, isNull);
    });

    test('rejects other files and newer versions', () {
      expect(() => importData({'app': 'other'}), throwsFormatException);
      expect(
        () => importData({'app': 'tend', 'version': 99}),
        throwsFormatException,
      );
    });
  });
}
