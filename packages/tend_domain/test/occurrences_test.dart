import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

import 'support/fixtures.dart' hide ver;
import 'support/fixtures.dart' as fx show ver;

/// Versions here start on 1 Jan 2026 unless told otherwise.
ItemVersion ver(
  Schedule schedule, {
  String from = '2026-01-01',
  List<Track>? tracks,
  Policy policy = const Policy(),
  String? id,
}) => fx.ver(schedule, from: from, tracks: tracks, policy: policy, id: id);

List<Occurrence> occ(
  List<ItemVersion> versions,
  String from,
  String to, {
  List<OccurrenceOverride> overrides = const [],
  List<LocalDate> completions = const [],
  int weekStart = DateTime.monday,
}) => occurrences(
  itemId: 'i1',
  versions: versions,
  from: d(from),
  to: d(to),
  overrides: overrides,
  completions: completions,
  weeks: WeekGrid.fixed(weekStart),
);

List<String> starts(List<Occurrence> os) => [
  for (final o in os) o.periodStart.toIso(),
];

/// One test per case: one version on [schedule], the period starts from
/// [from] to [to], given [completions].
void startsCases(
  List<
    (
      String name,
      Schedule schedule,
      String from,
      String to,
      List<String> starts,
    )
  >
  cases, {
  String? versionFrom,
  List<String> Function(String name)? completions,
}) {
  for (final (name, schedule, from, to, want) in cases) {
    test(name, () {
      final os = occ(
        [ver(schedule, from: versionFrom ?? '2026-01-01')],
        from,
        to,
        completions: [
          for (final c in completions?.call(name) ?? const <String>[]) d(c),
        ],
      );
      expect(starts(os), want);
    });
  }
}

void main() {
  group('Every (6.1, 6.3, S1, S3)', () {
    test('S2 daily is one occurrence a day, a one-day period', () {
      final os = occ(
        [ver(Schedule(Every(1, EveryUnit.day, d('2026-11-01'))))],
        '2026-11-02',
        '2026-11-04',
      );
      expect(starts(os), ['2026-11-02', '2026-11-03', '2026-11-04']);
      expect(os.every((o) => o.lengthDays == 1), isTrue);
    });

    test('6.3 every 2 weeks: the period runs to the day before the next', () {
      final os = occ(
        [ver(Schedule(Every(2, EveryUnit.week, d('2026-11-02'))))],
        '2026-11-02',
        '2026-12-13',
      );
      expect(
        starts(os),
        ['2026-11-02', '2026-11-16', '2026-11-30', '2026-12-14'].sublist(0, 3),
      );
      expect(os.first.periodEnd, d('2026-11-15'));
      expect(os.first.lengthDays, 14);
    });

    test('S3 a chore-like occurrence is due on its period start', () {
      final os = occ(
        [ver(Schedule(Every(1, EveryUnit.week, d('2026-11-02'))))],
        '2026-11-02',
        '2026-11-08',
      );
      expect(os.single.dueOn, d('2026-11-02'));
    });

    startsCases([
      (
        'S1 Q5 monthly keeps the anchor day and clamps at month end',
        Schedule(Every(1, EveryUnit.month, d('2026-01-31'))),
        '2026-01-01',
        '2026-05-01',
        ['2026-01-31', '2026-02-28', '2026-03-31', '2026-04-30'],
      ),
      (
        'S1 Q5 a leap year gives 29 February',
        Schedule(Every(1, EveryUnit.month, d('2028-01-31'))),
        '2028-02-01',
        '2028-02-29',
        ['2028-01-31', '2028-02-29'],
      ),
      (
        'S1 Q5 yearly from 29 February lands on 28 February in common years',
        Schedule(Every(1, EveryUnit.year, d('2028-02-29'))),
        '2028-01-01',
        '2031-12-31',
        ['2028-02-29', '2029-02-28', '2030-02-28', '2031-02-28'],
      ),
      (
        '6.3 a period that began before the range is still returned',
        Schedule(Every(1, EveryUnit.week, d('2026-11-02'))),
        '2026-11-12',
        '2026-11-12',
        ['2026-11-09'],
      ),
      (
        '6.1 nothing is generated before the anchor',
        Schedule(Every(1, EveryUnit.day, d('2026-11-10'))),
        '2026-11-01',
        '2026-11-11',
        ['2026-11-10', '2026-11-11'],
      ),
    ]);

    test('S7 generation is deterministic for the same inputs', () {
      final vs = [ver(Schedule(Every(3, EveryUnit.day, d('2026-11-01'))))];
      expect(
        occ(vs, '2026-11-01', '2026-12-31').toString(),
        occ(vs, '2026-11-01', '2026-12-31').toString(),
      );
    });
  });

  group('calendar kinds (6.1)', () {
    startsCases([
      (
        '6.1 Weekdays uses ISO numbers',
        const Schedule(Weekdays({1, 3, 5})),
        '2026-11-16',
        '2026-11-22',
        ['2026-11-16', '2026-11-18', '2026-11-20'],
      ),
      (
        '6.1 MonthDays includes the last day of each month',
        const Schedule(MonthDays({1, MonthDays.lastDay})),
        '2026-02-01',
        '2026-03-31',
        ['2026-02-01', '2026-02-28', '2026-03-01', '2026-03-31'],
      ),
      (
        'S1 MonthDays 31 clamps to the last day of a shorter month',
        const Schedule(MonthDays({31})),
        '2026-04-01',
        '2026-04-30',
        ['2026-04-30'],
      ),
      (
        '6.1 NthWeekday second Tuesday',
        const Schedule(NthWeekday(2, DateTime.tuesday)),
        '2026-11-01',
        '2026-12-31',
        ['2026-11-10', '2026-12-08'],
      ),
      (
        '6.1 NthWeekday last Friday',
        const Schedule(NthWeekday(-1, DateTime.friday)),
        '2026-11-01',
        '2026-12-31',
        ['2026-11-27', '2026-12-25'],
      ),
      (
        '6.1 a fifth weekday that does not exist is skipped',
        const Schedule(NthWeekday(5, DateTime.friday)),
        '2026-11-01',
        '2026-11-30',
        [],
      ),
      (
        '6.1 YearDates repeat every year',
        const Schedule(YearDates([YearDate(12, 25)])),
        '2026-01-01',
        '2027-12-31',
        ['2026-12-25', '2027-12-25'],
      ),
      (
        'S1 YearDates 29 Feb falls on 28 Feb in common years',
        const Schedule(YearDates([YearDate(2, 29)])),
        '2027-01-01',
        '2028-12-31',
        ['2027-02-28', '2028-02-29'],
      ),
      (
        '6.1 SpecificDates gives exactly the listed dates in range',
        Schedule(
          SpecificDates([d('2026-12-24'), d('2026-11-20'), d('2027-01-01')]),
        ),
        '2026-11-01',
        '2026-12-31',
        ['2026-11-20', '2026-12-24'],
      ),
    ]);
  });

  group('PeriodQuota (6.1, S2, S3)', () {
    test('S2 a weekly quota is one occurrence per week', () {
      final os = occ(
        [ver(weekly, from: '2026-11-02')],
        '2026-11-02',
        '2026-11-22',
      );
      expect(starts(os), ['2026-11-02', '2026-11-09', '2026-11-16']);
      expect(os.first.periodEnd, d('2026-11-08'));
    });

    test('S3 a quota is due at the end of its period', () {
      final os = occ(
        [ver(weekly, from: '2026-11-02')],
        '2026-11-02',
        '2026-11-08',
      );
      expect(os.single.dueOn, d('2026-11-08'));
    });

    test('4.5 the week starts on the weekStart setting', () {
      final os = occ(
        [ver(weekly, from: '2026-11-01')],
        '2026-11-01',
        '2026-11-07',
        weekStart: DateTime.sunday,
      );
      expect(os.single.periodStart, d('2026-11-01'));
      expect(os.single.periodEnd, d('2026-11-07'));
    });

    test('6.3 a monthly quota covers the calendar month', () {
      final os = occ(
        [
          ver(
            const Schedule(PeriodQuota(QuotaPeriod.month)),
            from: '2026-02-01',
          ),
        ],
        '2026-02-01',
        '2026-03-31',
      );
      expect(starts(os), ['2026-02-01', '2026-03-01']);
      expect(os.first.periodEnd, d('2026-02-28'));
    });

    test('4.5 the week grid finds the first day of the week', () {
      final mon = WeekGrid.fixed(DateTime.monday);
      final sun = WeekGrid.fixed(DateTime.sunday);
      expect(mon.weekOf(d('2026-11-19')).$1, d('2026-11-16'));
      expect(sun.weekOf(d('2026-11-19')).$1, d('2026-11-15'));
      expect(mon.weekOf(d('2026-11-16')).$1, d('2026-11-16'));
    });

    test('QS50 T2 calendar rows follow a change of week start', () {
      final grid = WeekGrid.monday.change(DateTime.sunday, d('2026-11-18'));
      expect(grid.rowStartOf(d('2026-11-19')), d('2026-11-16'));
      // The stretched week is judged as one, but drawn in rows of seven.
      expect(grid.weekOf(d('2026-11-25')), (d('2026-11-16'), d('2026-11-28')));
      expect(grid.rowStartOf(d('2026-11-25')), d('2026-11-23'));
      expect(grid.rowStartOf(d('2026-11-30')), d('2026-11-29'));
      final s = UserSettings(
        weekStart: DateTime.sunday,
        weekStartChanges: grid.changes,
      );
      expect(identical(s.weekGrid, s.weekGrid), isTrue);
    });
  });

  group('AfterCompletion (6.3, S6)', () {
    const rule = AfterCompletion(2, EveryUnit.week);

    test('6.3 with no completion the first occurrence is open-ended', () {
      final os = occ(
        [ver(const Schedule(rule), from: '2026-11-01')],
        '2026-11-01',
        '2026-12-31',
      );
      expect(os.single.periodStart, d('2026-11-01'));
      expect(os.single.periodEnd, isNull);
    });

    test('S6 the next occurrence is the completion plus the interval', () {
      final os = occ(
        [ver(const Schedule(rule), from: '2026-11-01')],
        '2026-11-01',
        '2026-12-31',
        completions: [d('2026-11-03')],
      );
      expect(starts(os), ['2026-11-01', '2026-11-17']);
      expect(os.first.periodEnd, d('2026-11-16'));
      expect(os.last.periodEnd, isNull);
    });

    test('S6 CH1 doing it again before it is due restarts from then', () {
      final os = occ(
        [ver(const Schedule(rule), from: '2026-11-01')],
        '2026-11-01',
        '2027-01-31',
        completions: [d('2026-11-03'), d('2026-11-12')],
      );
      // Done 3 Nov (due 17 Nov), then early on 12 Nov: next due 26 Nov.
      expect(starts(os), ['2026-11-01', '2026-11-26']);
      expect(os.first.periodEnd, d('2026-11-25'));
    });

    // The completions for each case below, by name.
    final completed = {
      'S6 completions chain from the previous completion': [
        '2026-11-03',
        '2026-11-20',
      ],
      'S6 CH1 the air filter: done 1 Mar and again 20 May is due 18 Aug': [
        '2026-03-01',
        '2026-05-20',
      ],
      // 1 → 8; 6 → 13; 10 → 17; 20 is late for 17 and closes it → 27.
      'S6 several early completions chain to the latest': [
        '2026-11-01',
        '2026-11-06',
        '2026-11-10',
        '2026-11-20',
      ],
      'S6 doing it late pushes the whole cadence later': ['2026-11-30'],
      'S1 a monthly interval keeps the completion day, clamped': ['2026-01-31'],
    };
    startsCases(
      [
        (
          'S6 completions chain from the previous completion',
          const Schedule(rule),
          '2026-11-01',
          '2027-01-31',
          ['2026-11-01', '2026-11-17', '2026-12-04'],
        ),
        (
          'S6 several early completions chain to the latest',
          const Schedule(AfterCompletion(7, EveryUnit.day)),
          '2026-11-01',
          '2026-12-31',
          ['2026-11-01', '2026-11-17', '2026-11-27'],
        ),
        (
          'S6 doing it late pushes the whole cadence later',
          const Schedule(rule),
          '2026-11-01',
          '2027-01-31',
          ['2026-11-01', '2026-12-14'],
        ),
      ],
      versionFrom: '2026-11-01',
      completions: (name) => completed[name]!,
    );
    startsCases([
      (
        'S6 CH1 the air filter: done 1 Mar and again 20 May is due 18 Aug',
        const Schedule(AfterCompletion(90, EveryUnit.day)),
        '2026-01-01',
        '2026-12-31',
        ['2026-01-01', '2026-08-18'],
      ),
      (
        'S1 a monthly interval keeps the completion day, clamped',
        const Schedule(AfterCompletion(1, EveryUnit.month)),
        '2026-01-01',
        '2026-03-31',
        ['2026-01-01', '2026-02-28'],
      ),
    ], completions: (name) => completed[name]!);

    test(
      'S6 completionDatesOf takes whole completions only, sorted unique',
      () {
        Entry entry(String id, EntryOp op, String on, {String? sub}) => Entry(
          id: id,
          userId: 'u',
          deviceId: 'd',
          itemId: 'i1',
          op: op,
          subItemId: sub,
          occurredOn: d(on),
          recordedAt: t0,
          tz: 'UTC',
          idempotencyKey: id,
        );
        final dates = completionDatesOf([
          entry('a', EntryOp.complete, '2026-11-05'),
          entry('b', EntryOp.complete, '2026-11-02'),
          entry('c', EntryOp.complete, '2026-11-02'),
          entry('d', EntryOp.complete, '2026-11-09', sub: 's1'),
          entry('e', EntryOp.add, '2026-11-12'),
        ]);
        expect(dates, [d('2026-11-02'), d('2026-11-05')]);
      },
    );
  });

  group('OneTime, AsNeeded and reserved kinds', () {
    test('6.3 a one-off runs from its start to its due date', () {
      final os = occ(
        [
          ver(
            Schedule(OneTime(d('2026-12-10')), startOn: d('2026-12-01')),
            from: '2026-11-01',
          ),
        ],
        '2026-11-01',
        '2026-12-31',
      );
      expect(os.single.periodStart, d('2026-12-01'));
      expect(os.single.periodEnd, d('2026-12-10'));
      expect(os.single.dueOn, d('2026-12-10'));
    });

    test('6.3 a one-off with no due date is open-ended', () {
      final os = occ(
        [ver(const Schedule(OneTime()), from: '2026-11-05')],
        '2026-11-01',
        '2026-11-30',
      );
      expect(os.single.periodStart, d('2026-11-05'));
      expect(os.single.periodEnd, isNull);
      expect(os.single.dueOn, isNull);
    });

    test('6.3 a one-off appears in later ranges until it ends', () {
      final vs = [ver(Schedule(OneTime(d('2026-12-10'))), from: '2026-11-01')];
      expect(occ(vs, '2026-12-05', '2026-12-05').length, 1);
      expect(occ(vs, '2026-12-11', '2026-12-20'), isEmpty);
    });

    test('6.1 AsNeeded never expects anything', () {
      expect(
        occ([ver(const Schedule(AsNeeded()))], '2026-01-01', '2026-12-31'),
        isEmpty,
      );
    });

    test('6.2 reserved kinds generate nothing until v2', () {
      for (final rule in [
        const Usage('m', 100),
        const Triggered('storm'),
        const AnyOf([Schedule(AsNeeded())]),
      ]) {
        expect(occ([ver(Schedule(rule))], '2026-01-01', '2026-12-31'), isEmpty);
      }
    });
  });

  group('modifiers (6.1)', () {
    startsCases([
      (
        '6.1 startOn delays the first occurrence',
        Schedule(
          Every(1, EveryUnit.day, d('2026-11-01')),
          startOn: d('2026-11-05'),
        ),
        '2026-11-01',
        '2026-11-06',
        ['2026-11-05', '2026-11-06'],
      ),
      (
        '6.1 endOn stops the schedule',
        Schedule(
          Every(1, EveryUnit.day, d('2026-11-01')),
          endOn: d('2026-11-03'),
        ),
        '2026-11-01',
        '2026-11-10',
        ['2026-11-01', '2026-11-02', '2026-11-03'],
      ),
      (
        '6.1 excluded dates are skipped',
        Schedule(const Weekdays({1, 2, 3}), excludedDates: [d('2026-11-17')]),
        '2026-11-16',
        '2026-11-18',
        ['2026-11-16', '2026-11-18'],
      ),
    ]);

    test('6.4 slots travel with the occurrence', () {
      final os = occ(
        [
          ver(
            Schedule(
              Every(1, EveryUnit.day, d('2026-11-01')),
              slots: const ['morning', '19:00'],
            ),
          ),
        ],
        '2026-11-02',
        '2026-11-02',
      );
      expect(os.single.slots, ['morning', '19:00']);
    });
  });

  group('target resolution (S7, G3)', () {
    final tracks = [
      const Track(
        id: 'mins',
        measurement: Measurement(MeasureType.duration),
        target: Target(
          Comparator.atLeast,
          20,
          dayOverrides: {DateTime.saturday: 45},
        ),
      ),
    ];

    test('G3 the occurrence carries the weekday value', () {
      final os = occ(
        [
          ver(const Schedule(Weekdays({6, 7})), tracks: tracks),
        ],
        '2026-11-21', // Saturday
        '2026-11-22',
      );
      expect(os[0].targets['mins']!.value, 45);
      expect(os[1].targets['mins']!.value, 20);
    });

    test('G3 a quota uses the base value, there is no single day', () {
      final os = occ(
        [ver(weekly, tracks: tracks, from: '2026-11-16')],
        '2026-11-16',
        '2026-11-22',
      );
      expect(os.single.targets['mins']!.value, 20);
    });

    test('G4 tracks without a target resolve to nothing', () {
      final os = occ(
        [
          ver(
            const Schedule(Weekdays({1})),
            tracks: const [
              Track(id: 'mood', measurement: Measurement(MeasureType.rating)),
            ],
          ),
        ],
        '2026-11-16',
        '2026-11-16',
      );
      expect(os.single.targets, isEmpty);
    });
  });

  group('overrides (6.5)', () {
    final daily = ver(Schedule(Every(1, EveryUnit.day, d('2026-11-01'))));

    test('6.5 exclude removes the occurrence', () {
      final os = occ(
        [daily],
        '2026-11-16',
        '2026-11-18',
        overrides: [overrideOf('2026-11-17')],
      );
      expect(starts(os), ['2026-11-16', '2026-11-18']);
    });

    test('6.5 move shifts a one-day occurrence', () {
      final weekdays = ver(const Schedule(Weekdays({1, 3, 5})));
      final os = occ(
        [weekdays],
        '2026-11-16',
        '2026-11-22',
        overrides: [overrideOf('2026-11-18', to: '2026-11-19')],
      );
      expect(starts(os), ['2026-11-16', '2026-11-19', '2026-11-20']);
      final moved = os[1];
      expect(moved.dueOn, d('2026-11-19'));
      expect(moved.originalPeriodStart, d('2026-11-18'));
      expect(moved.key, d('2026-11-18'));
    });

    test('6.5 S7 an occurrence moved in from before the range is found', () {
      final weds = ver(const Schedule(Weekdays({3})));
      final os = occ(
        [weds],
        '2026-11-26',
        '2026-11-26',
        overrides: [overrideOf('2026-11-25', to: '2026-11-26')],
      );
      expect(starts(os), ['2026-11-26']);
      expect(os.single.key, d('2026-11-25'));
    });

    test('6.5 the latest override for an occurrence wins', () {
      final os = occ(
        [
          ver(const Schedule(Weekdays({3}))),
        ],
        '2026-11-16',
        '2026-11-22',
        overrides: [
          overrideOf('2026-11-18', sec: 1),
          overrideOf('2026-11-18', to: '2026-11-20', sec: 2),
        ],
      );
      expect(starts(os), ['2026-11-20']);
    });

    test(
      '6.5 moving a multi-day period keeps its span and sets the due day',
      () {
        final week = ver(weekly, from: '2026-11-16');
        final os = occ(
          [week],
          '2026-11-16',
          '2026-11-22',
          overrides: [overrideOf('2026-11-16', to: '2026-11-18')],
        );
        expect(os.single.periodStart, d('2026-11-16'));
        expect(os.single.periodEnd, d('2026-11-22'));
        expect(os.single.dueOn, d('2026-11-18'));
      },
    );

    test('6.5 moving beyond the period grows it to include the new date', () {
      final week = ver(weekly, from: '2026-11-16');
      final os = occ(
        [week],
        '2026-11-16',
        '2026-11-30',
        overrides: [overrideOf('2026-11-16', to: '2026-11-25')],
      );
      expect(os.first.periodEnd, d('2026-11-25'));
    });

    test('6.5 overrides for other items are ignored', () {
      final other = overrideOf('2026-11-17', itemId: 'other');
      final os = occ([daily], '2026-11-16', '2026-11-18', overrides: [other]);
      expect(os.length, 3);
    });

    test('6.5 an override changes the plan, never an entry', () {
      // The function takes no entries: nothing here can alter history.
      expect(
        occ(
          [daily],
          '2026-11-16',
          '2026-11-16',
          overrides: [overrideOf('2026-11-16')],
        ),
        isEmpty,
      );
    });
  });

  group('versions (V1 to V3)', () {
    test('V2 the version in effect on a date is the latest not after it', () {
      final a = ver(const Schedule(AsNeeded()), from: '2026-01-01', id: 'a');
      final b = ver(const Schedule(AsNeeded()), from: '2026-11-10', id: 'b');
      expect(versionInEffect([a, b], d('2026-11-09'))!.id, 'a');
      expect(versionInEffect([a, b], d('2026-11-10'))!.id, 'b');
      expect(versionInEffect([b, a], d('2027-01-01'))!.id, 'b');
    });

    test('V2 before the first version there is none', () {
      final a = ver(const Schedule(AsNeeded()), from: '2026-11-10');
      expect(versionInEffect([a], d('2026-11-09')), isNull);
    });

    test('V2 a new version applies to periods that start on or after it', () {
      final daily = ver(
        Schedule(Every(1, EveryUnit.day, d('2026-01-01'))),
        from: '2026-01-01',
        id: 'daily',
      );
      final weekdays = ver(
        const Schedule(Weekdays({1})),
        from: '2026-11-17',
        id: 'mon',
      );
      final os = occ([daily, weekdays], '2026-11-15', '2026-11-24');
      expect(
        [for (final o in os) '${o.periodStart}:${o.versionId}'],
        ['2026-11-15:daily', '2026-11-16:daily', '2026-11-23:mon'],
      );
    });

    test(
      'V2 a period already open finishes under the version it started with',
      () {
        final week = ver(weekly, from: '2026-11-02', id: 'old');
        final next = ver(
          weekly,
          from: '2026-11-18', // mid-week
          id: 'new',
        );
        final os = occ([week, next], '2026-11-16', '2026-11-29');
        // The week of 16 Nov began under "old" and finishes under it. The first
        // period starting on or after 18 Nov is the week of 23 Nov.
        expect(
          [for (final o in os) '${o.periodStart}:${o.versionId}'],
          ['2026-11-16:old', '2026-11-23:new'],
        );
        expect(os.first.periodEnd, d('2026-11-22'));
      },
    );

    test('V1 old versions are never changed by adding a new one', () {
      final old = ver(
        Schedule(Every(1, EveryUnit.day, d('2026-01-01'))),
        id: 'old',
      );
      final before = occ([old], '2026-11-01', '2026-11-10').toString();
      final newer = ver(
        const Schedule(AsNeeded()),
        from: '2026-11-11',
        id: 'new',
      );
      final after = occ([old, newer], '2026-11-01', '2026-11-10').toString();
      expect(after, before);
    });

    for (final (name, schedule, from, want) in [
      (
        'V3 a daily schedule takes a new version from today',
        Schedule(Every(1, EveryUnit.day, d('2026-01-01'))),
        '2026-01-01',
        '2026-11-19',
      ),
      (
        'V3 a weekly schedule takes a new version from next week',
        weekly,
        '2026-01-05',
        '2026-11-23',
      ),
      (
        'V3 a monthly quota takes a new version from next month',
        const Schedule(PeriodQuota(QuotaPeriod.month)),
        '2026-01-01',
        '2026-12-01',
      ),
      (
        'V3 with no period today the new version starts today',
        const Schedule(AsNeeded()),
        '2026-01-01',
        '2026-11-19',
      ),
    ]) {
      test(name, () {
        final v = ver(schedule, from: from);
        expect(defaultEffectiveFrom(v, d('2026-11-19')), d(want));
      });
    }

    test('V1 two versions with the same start: the later one wins', () {
      final a = ver(const Schedule(Weekdays({1})), from: '2026-11-01', id: 'a');
      final b = ver(const Schedule(Weekdays({2})), from: '2026-11-01', id: 'b');
      final os = occ([a, b], '2026-11-16', '2026-11-22');
      expect(starts(os), ['2026-11-17']);
    });
  });

  group('grace (P1, T3)', () {
    Occurrence one(
      Schedule s, {
      Policy policy = const Policy(),
      String from = '2026-01-05',
    }) {
      final v = ver(s, policy: policy, from: from);
      final o = occ([v], '2026-11-16', '2026-11-16').first;
      return o;
    }

    for (final (name, graceByLength) in [
      ('P1 a one-day period has no grace', {1: 0}),
      ('P1 7 to 27 days get one day of grace', {7: 1, 27: 1}),
      ('P1 28 days or more get three', {28: 3, 365: 3}),
      ('P1 an open-ended period has none', {null: 0}),
    ]) {
      test(name, () {
        graceByLength.forEach((days, grace) {
          expect(defaultGraceDays(days), grace, reason: '$days days');
        });
      });
    }

    test('P1 the version setting overrides the default', () {
      final v = ver(
        weekly,
        policy: const Policy(graceDays: 2),
        from: '2026-01-05',
      );
      final o = occ([v], '2026-11-16', '2026-11-16').first;
      expect(graceDaysFor(v, o), 2);
      final unset = ver(weekly, from: '2026-01-05');
      expect(graceDaysFor(unset, o), 1);
    });

    test('T3 a period stays open for its grace days after its last day', () {
      final o = one(weekly);
      expect(o.lastOpenDay(1), d('2026-11-23'));
      expect(o.lastOpenDay(0), d('2026-11-22'));
    });

    test('T3 an open-ended period never closes', () {
      final v = ver(const Schedule(OneTime()), from: '2026-11-01');
      final o = occ([v], '2026-11-01', '2026-11-30').first;
      expect(o.lastOpenDay(3), isNull);
    });
  });

  group('lookups', () {
    test('6.3 contains and occurrenceContaining find the period', () {
      final os = occ(
        [ver(weekly, from: '2026-11-02')],
        '2026-11-02',
        '2026-11-22',
      );
      expect(
        occurrenceContaining(os, d('2026-11-18'))!.periodStart,
        d('2026-11-16'),
      );
      expect(occurrenceContaining(os, d('2026-12-30')), isNull);
      expect(os.first.contains(d('2026-11-08')), isTrue);
      expect(os.first.contains(d('2026-11-09')), isFalse);
    });
  });

  group('validateVersion (6, 4.6)', () {
    Set<String> rules(ItemVersion v) => {
      for (final i in validateVersion(v)) i.rule,
    };

    test('a normal version is valid', () {
      expect(
        validateVersion(
          ver(Schedule(Every(1, EveryUnit.day, d('2026-11-01')))),
        ),
        isEmpty,
      );
    });

    test('6.1 bad schedule parameters are rejected', () {
      expect(rules(ver(Schedule(Every(0, EveryUnit.day, d('2026-11-01'))))), {
        '6.1',
      });
      expect(rules(ver(const Schedule(Weekdays({})))), {'6.1'});
      expect(rules(ver(const Schedule(Weekdays({0, 8})))), {'6.1'});
      expect(rules(ver(const Schedule(MonthDays({0})))), {'6.1'});
      expect(rules(ver(const Schedule(NthWeekday(6, 1)))), {'6.1'});
      expect(rules(ver(const Schedule(YearDates([YearDate(2, 30)])))), {'6.1'});
      expect(rules(ver(const Schedule(AfterCompletion(0, EveryUnit.day)))), {
        '6.1',
      });
    });

    test('6.1 an end before the start is rejected', () {
      expect(
        rules(
          ver(
            Schedule(
              const AsNeeded(),
              startOn: d('2026-12-01'),
              endOn: d('2026-11-01'),
            ),
          ),
        ),
        {'6.1'},
      );
    });

    test(
      'QS36 6.4 several times a day only on a schedule that allows them',
      () {
        expect(
          rules(ver(const Schedule(AsNeeded(), slots: ['morning', 'evening']))),
          {'6.4'},
        );
        expect(
          rules(
            ver(
              Schedule(
                Every(1, EveryUnit.week, d('2026-11-02')),
                slots: const ['08:00', '20:00'],
              ),
            ),
          ),
          {'6.4'},
        );
        expect(
          rules(ver(daily('2026-11-01', const ['morning', 'evening']))),
          isEmpty,
        );
      },
    );

    test('QS38 S4a U3 MV3 H2 the policy numbers are checked', () {
      Set<String> withPolicy(Policy p) =>
          rules(ver(const Schedule(AsNeeded()), policy: p));
      expect(withPolicy(const Policy()), isEmpty);
      expect(withPolicy(const Policy(severityThresholds: [14, 7, 3, 1])), {
        'S4a',
      });
      expect(withPolicy(const Policy(severityThresholds: [1, 3, 7])), {'S4a'});
      expect(withPolicy(const Policy(severityThresholds: [0, 3, 7, 14])), {
        'S4a',
      });
      expect(
        withPolicy(const Policy(severityThresholds: [1, 2, 4, 8])),
        isEmpty,
      );
      expect(withPolicy(const Policy(habitMaxPeriodDays: 0)), {'U3'});
      expect(withPolicy(const Policy(minimumWeight: 1.5)), {'MV3'});
      expect(withPolicy(const Policy(strengthHalfLife: 0)), {'H2'});
    });

    test('6.4 bad or repeated slots are rejected', () {
      expect(rules(ver(const Schedule(AsNeeded(), slots: ['teatime']))), {
        '6.4',
      });
      expect(rules(ver(const Schedule(AsNeeded(), slots: ['25:00']))), {'6.4'});
      expect(
        rules(ver(const Schedule(AsNeeded(), slots: ['morning', 'morning']))),
        {'6.4'},
      );
      expect(
        validateVersion(ver(daily('2026-11-01', const ['morning', '19:30']))),
        isEmpty,
      );
    });

    test('5.3 a version needs tracks with unique ids', () {
      expect(rules(ver(const Schedule(AsNeeded()), tracks: [])), {'5.3'});
      expect(
        rules(
          ver(
            const Schedule(AsNeeded()),
            tracks: [Track.check(), Track.check()],
          ),
        ),
        {'5.3'},
      );
    });

    test('MV1 the minimum must be smaller than the full target', () {
      const t = Track(
        id: 'a',
        measurement: Measurement(MeasureType.duration),
        target: Target(Comparator.atLeast, 600),
        minimumTarget: Target(Comparator.atLeast, 600),
      );
      expect(rules(ver(const Schedule(AsNeeded()), tracks: [t])), {'MV1'});
    });

    test('MV6 a minimum on a limit is rejected', () {
      const t = Track(
        id: 'a',
        measurement: Measurement(MeasureType.count),
        target: Target(Comparator.atMost, 5),
        minimumTarget: Target(Comparator.atMost, 2),
      );
      const limit = Policy(behaviour: Behaviour.avoidLimit);
      expect(
        rules(ver(const Schedule(AsNeeded()), tracks: [t], policy: limit)),
        {'MV6'},
      );
    });

    group('limits are "at most", building is "at least" (AV2)', () {
      Track counted(Comparator c, {bool required = true}) =>
          count(3, id: c.name, c: c, required: required);
      final daily = Schedule(Every(1, EveryUnit.day, d('2026-01-01')));
      Set<String> check(Behaviour b, List<Track> tracks) => rules(
        ver(
          daily,
          tracks: tracks,
          policy: Policy(behaviour: b),
        ),
      );

      test('AV2 a limit needs an at-most amount', () {
        expect(
          check(Behaviour.avoidLimit, [counted(Comparator.atMost)]),
          isEmpty,
        );
        expect(check(Behaviour.avoidLimit, [counted(Comparator.atLeast)]), {
          'AV2',
        });
        expect(check(Behaviour.avoidLimit, [Track.check()]), {'AV2'});
      });

      test('AV2 building something needs an at-least amount', () {
        expect(check(Behaviour.build, [counted(Comparator.atLeast)]), isEmpty);
        expect(check(Behaviour.build, [counted(Comparator.atMost)]), {'AV2'});
        // An optional track is never judged (M3), so it may be either.
        expect(
          check(Behaviour.build, [
            counted(Comparator.atLeast),
            counted(Comparator.atMost, required: false),
          ]),
          isEmpty,
        );
      });

      test('AV2 a counter takes any target, or none', () {
        for (final tracks in [
          [Track.check()],
          [counted(Comparator.atMost)],
          [counted(Comparator.atLeast)],
        ]) {
          expect(check(Behaviour.avoidCounter, tracks), isEmpty);
        }
      });
    });

    test('S9 per-slot needs a target that divides by the slot count', () {
      const t = Track(
        id: 'a',
        measurement: Measurement(MeasureType.count),
        target: Target(Comparator.atLeast, 3),
      );
      const slots = ['morning', 'evening'];
      expect(
        rules(
          ver(
            daily('2026-11-01', slots),
            tracks: [t],
            policy: const Policy(slotEvaluation: SlotEvaluation.perSlot),
          ),
        ),
        {'S9'},
      );
      expect(
        validateVersion(
          ver(
            daily('2026-11-01', slots),
            tracks: [t.copy(4)],
            policy: const Policy(slotEvaluation: SlotEvaluation.perSlot),
          ),
        ),
        isEmpty,
      );
    });

    group('weekday targets', () {
      Set<String> check(
        Map<int, num> byDay, {
        Comparator c = Comparator.atLeast,
        List<String> slots = const [],
      }) => rules(
        ver(
          daily('2026-11-01', slots),
          tracks: [
            Track(
              id: 'a',
              measurement: const Measurement(MeasureType.count),
              target: Target(c, 4, dayOverrides: byDay),
            ),
          ],
          policy: Policy(
            behaviour: c == Comparator.atMost
                ? Behaviour.avoidLimit
                : Behaviour.build,
            slotEvaluation: slots.isEmpty
                ? SlotEvaluation.total
                : SlotEvaluation.perSlot,
          ),
        ),
      );

      test('G3a an override is on a real weekday and above 0', () {
        expect(check({1: 1, 7: 10}), isEmpty);
        expect(check({0: 5}), {'G3a'});
        expect(check({8: 5}), {'G3a'});
        expect(check({6: -1}), {'G3a'});
        expect(check({6: 0}), {'G3a'});
      });

      test('G3a a limit can be 0 on a day, never negative', () {
        expect(check({6: 0}, c: Comparator.atMost), isEmpty);
        expect(check({6: -1}, c: Comparator.atMost), {'G3a'});
      });

      test('S9 G3a per slot, every weekday must split evenly', () {
        const two = ['morning', 'evening'];
        expect(check({6: 6}, slots: two), isEmpty);
        expect(check({6: 5}, slots: two), {'S9'});
      });
    });

    group('names by weekday', () {
      Schedule named(ScheduleRule rule, Map<int, String> names) =>
          Schedule(rule, variations: Variations.byWeekday(names));
      final everyDay = Every(1, EveryUnit.day, d('2026-11-01'));

      test('VR1 VR2 each occurrence carries its own weekday\'s name', () {
        final os = occ(
          [
            ver(named(const Weekdays({1, 4, 6}), {1: 'Legs', 4: 'Arms'})),
          ],
          '2026-11-16', // Monday
          '2026-11-22',
        );
        expect([for (final o in os) o.name], ['Legs', 'Arms', null]);
      });

      test('VR2 a moved occurrence keeps its name', () {
        final o = Occurrence(
          itemId: 'i1',
          versionId: 'v1',
          periodStart: d('2026-11-16'),
          name: 'Legs',
        );
        expect(o.name, 'Legs');
        final moved = occurrences(
          itemId: 'i1',
          versions: [
            ver(named(const Weekdays({1}), {1: 'Legs'})),
          ],
          from: d('2026-11-16'),
          to: d('2026-11-18'),
          overrides: [
            OccurrenceOverride(
              id: 'o1',
              itemId: 'i1',
              originalPeriodStart: d('2026-11-16'),
              action: OverrideAction.move,
              newDate: d('2026-11-17'),
              createdAt: DateTime.utc(2026, 11, 16),
              createdBy: 'u1',
            ),
          ],
        );
        expect(moved.single.name, 'Legs');
      });

      test('VR3 names need a weekday schedule, a real day and some text', () {
        expect(rules(ver(named(everyDay, {6: 'Long run'}))), isEmpty);
        expect(rules(ver(named(everyDay, {8: 'x'}))), {'VR3'});
        expect(rules(ver(named(everyDay, {6: ' '}))), {'VR3'});
        expect(
          rules(ver(named(const PeriodQuota(QuotaPeriod.week), {6: 'x'}))),
          {'VR3'},
        );
      });

      test('VR1 names survive being stored', () {
        final s = named(everyDay, {6: 'Long run', 1: 'Easy'});
        expect(Schedule.fromJson(s.toJson()), s);
        expect(Schedule(everyDay).toJson(), isNot(contains('variations')));
      });
    });

    test('S8 total slot evaluation has no divisibility rule', () {
      const t = Track(
        id: 'a',
        measurement: Measurement(MeasureType.count),
        target: Target(Comparator.atLeast, 3),
      );
      expect(
        validateVersion(
          ver(daily('2026-11-01', const ['morning', 'evening']), tracks: [t]),
        ),
        isEmpty,
      );
    });

    test('P1 and K4 negative grace and tolerance below zero are rejected', () {
      expect(
        rules(
          ver(const Schedule(AsNeeded()), policy: const Policy(graceDays: -1)),
        ),
        {'P1'},
      );
      expect(
        rules(
          ver(
            const Schedule(AsNeeded()),
            policy: const Policy(missTolerance: -1),
          ),
        ),
        {'K4'},
      );
    });
  });
}

extension on Track {
  Track copy(num value) => Track(
    id: id,
    measurement: measurement,
    target: Target(Comparator.atLeast, value),
  );
}
