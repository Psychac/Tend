import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

LocalDate d(String s) => LocalDate.parse(s);

Item item(
  Schedule schedule, {
  Measure measure = const CheckMeasure(),
  String tz = 'UTC',
  String created = '2026-01-01T00:00:00Z',
  int? grace,
}) => Item(
  id: 'i1',
  name: 'x',
  schedule: schedule,
  measure: measure,
  timezone: tz,
  createdBy: 'u1',
  createdAt: DateTime.parse(created),
  graceDays: grace,
);

IntervalSchedule every(
  int n,
  IntervalUnit unit,
  String start, {
  CountFrom from = CountFrom.fixed,
}) => IntervalSchedule(every: n, unit: unit, countFrom: from, start: d(start));

var _n = 0;
Fact fact(
  String key,
  String at, {
  FactKind kind = FactKind.done,
  num? amount,
  String user = 'u1',
  String? undoes,
  String? id,
}) => Fact(
  id: id ?? 'f${_n++}',
  itemId: 'i1',
  windowKey: d(key),
  userId: user,
  kind: kind,
  amount: amount,
  at: DateTime.parse(at),
  tz: 'UTC',
  undoes: undoes,
);

List<Outcome> outcomes(List<WindowResult> r) =>
    r.map((e) => e.outcome).toList();

void main() {
  group('LocalDate', () {
    test('month arithmetic clamps and keeps the anchor day', () {
      expect(d('2026-01-31').addMonths(1), d('2026-02-28'));
      expect(d('2026-01-31').addMonths(2, anchorDay: 31), d('2026-03-31'));
      expect(d('2024-01-31').addMonths(1), d('2024-02-29'));
    });
    test('weeks start on Monday', () {
      expect(d('2026-11-15').mondayOfWeek, d('2026-11-09'));
      expect(d('2026-11-09').mondayOfWeek, d('2026-11-09'));
    });
    test('rejects impossible dates', () {
      expect(() => LocalDate(2026, 2, 30), throwsArgumentError);
    });
  });

  group('windows', () {
    test(
      'fixed interval runs from one due date to the day before the next',
      () {
        final it = item(every(2, IntervalUnit.week, '2026-01-04'));
        final w = windowsFor(it, until: d('2026-02-01'));
        expect(w.map((e) => e.key), [
          d('2026-01-04'),
          d('2026-01-18'),
          d('2026-02-01'),
        ]);
        expect(w.first.end, d('2026-01-17'));
      },
    );

    test('monthly fixed keeps the anchor day across short months', () {
      final it = item(every(1, IntervalUnit.month, '2026-01-31'));
      final w = windowsFor(it, until: d('2026-03-31'));
      expect(w.map((e) => e.key), [
        d('2026-01-31'),
        d('2026-02-28'),
        d('2026-03-31'),
      ]);
    });

    test('weekdays gives one window per matching day', () {
      // Created Thu 2026-01-01. Mon(1) and Thu(4).
      final it = item(const WeekdaysSchedule({1, 4}));
      final w = windowsFor(it, until: d('2026-01-08'));
      expect(w.map((e) => e.key), [
        d('2026-01-01'),
        d('2026-01-05'),
        d('2026-01-08'),
      ]);
    });

    test('perPeriod week is Monday to Sunday', () {
      final it = item(const PerPeriodSchedule(times: 3, period: Period.week));
      final w = windowsFor(it, until: d('2026-01-12'));
      expect(w.first.key, d('2025-12-29')); // Monday of the creation week
      expect(w.first.end, d('2026-01-04'));
      expect(w.last.key, d('2026-01-12'));
    });

    test('perPeriod month is the calendar month', () {
      final it = item(const PerPeriodSchedule(times: 4, period: Period.month));
      final w = windowsFor(it, until: d('2026-02-10'));
      expect(w.map((e) => e.key), [d('2026-01-01'), d('2026-02-01')]);
      expect(w.first.end, d('2026-01-31'));
    });

    test('no schedule has no windows', () {
      expect(
        windowsFor(item(const NoSchedule()), until: d('2027-01-01')),
        isEmpty,
      );
    });

    test('lastDone shifts the next due date from when it was done', () {
      final it = item(
        every(1, IntervalUnit.week, '2026-01-01', from: CountFrom.lastDone),
      );
      // Due 1 Jan, done late on 4 Jan: next due 11 Jan, not 8 Jan.
      final facts = [fact('2026-01-01', '2026-01-04T09:00:00Z')];
      final w = windowsFor(it, until: d('2026-01-20'), facts: facts);
      expect(w.map((e) => e.key), [
        d('2026-01-01'),
        d('2026-01-11'),
        d('2026-01-18'),
      ]);
    });

    test('lastDone with no completion keeps the original cadence', () {
      final it = item(
        every(1, IntervalUnit.week, '2026-01-01', from: CountFrom.lastDone),
      );
      final w = windowsFor(it, until: d('2026-01-15'));
      expect(w.map((e) => e.key), [
        d('2026-01-01'),
        d('2026-01-08'),
        d('2026-01-15'),
      ]);
    });
  });

  group('outcomes', () {
    final daily = item(const WeekdaysSchedule({0, 1, 2, 3, 4, 5, 6}), grace: 0);

    test('done, missed and open', () {
      final r = resultsFor(
        daily,
        facts: [fact('2026-01-01', '2026-01-01T08:00:00Z')],
        today: d('2026-01-03'),
      );
      expect(outcomes(r), [Outcome.done, Outcome.missed, Outcome.open]);
    });

    test('grace days keep a window open past its end', () {
      final it = item(const WeekdaysSchedule({4}), grace: 2); // Thursdays
      expect(outcomes(resultsFor(it, facts: [], today: d('2026-01-03'))), [
        Outcome.open,
      ]);
      expect(outcomes(resultsFor(it, facts: [], today: d('2026-01-04'))), [
        Outcome.missed,
      ]);
    });

    test('skipped is neutral and not missed', () {
      final r = resultsFor(
        daily,
        facts: [
          fact('2026-01-01', '2026-01-01T08:00:00Z', kind: FactKind.skipped),
        ],
        today: d('2026-01-02'),
      );
      expect(r.first.outcome, Outcome.skipped);
    });

    test('a window inside a pause is paused, not missed', () {
      final r = resultsFor(
        daily,
        facts: [],
        pauses: [
          Pause(
            id: 'p',
            itemId: 'i1',
            from: d('2026-01-02'),
            to: d('2026-01-03'),
          ),
        ],
        today: d('2026-01-05'),
      );
      expect(outcomes(r), [
        Outcome.missed,
        Outcome.paused,
        Outcome.paused,
        Outcome.missed,
        Outcome.open,
      ]);
    });

    test('an open-ended pause covers everything from its start', () {
      final r = resultsFor(
        daily,
        facts: [],
        pauses: [Pause(id: 'p', itemId: 'i1', from: d('2026-01-02'))],
        today: d('2026-01-04'),
      );
      expect(outcomes(r), [
        Outcome.missed,
        Outcome.paused,
        Outcome.paused,
        Outcome.paused,
      ]);
    });

    test('count is done only once the target is reached', () {
      final it = item(
        const WeekdaysSchedule({4}),
        measure: const CountMeasure(target: 8, unit: 'glasses'),
        grace: 0,
      );
      final partial = resultsFor(
        it,
        facts: [fact('2026-01-01', '2026-01-01T08:00:00Z', amount: 5)],
        today: d('2026-01-01'),
      );
      expect(partial.single.outcome, Outcome.open);
      expect(partial.single.progress, 5);

      final full = resultsFor(
        it,
        facts: [
          fact('2026-01-01', '2026-01-01T08:00:00Z', amount: 5),
          fact('2026-01-01', '2026-01-01T12:00:00Z', amount: 3),
        ],
        today: d('2026-01-01'),
      );
      expect(full.single.outcome, Outcome.done);
    });

    test('perPeriod needs distinct days', () {
      final it = item(
        const PerPeriodSchedule(times: 3, period: Period.week),
        grace: 0,
      );
      // Week of Mon 2025-12-29. Two done on the same day count once.
      final facts = [
        fact('2025-12-29', '2025-12-29T07:00:00Z'),
        fact('2025-12-29', '2025-12-29T18:00:00Z'),
        fact('2025-12-29', '2025-12-31T07:00:00Z'),
      ];
      final r = resultsFor(it, facts: facts, today: d('2026-01-02'));
      expect(r.first.outcome, Outcome.open);
      expect(r.first.progress, 2);

      final r2 = resultsFor(
        it,
        facts: [...facts, fact('2025-12-29', '2026-01-02T07:00:00Z')],
        today: d('2026-01-02'),
      );
      expect(r2.first.outcome, Outcome.done);
    });

    test('perPeriod window is missed after the week and grace end', () {
      final it = item(
        const PerPeriodSchedule(times: 3, period: Period.week),
        grace: 1,
      );
      expect(
        outcomes(resultsFor(it, facts: [], today: d('2026-01-05'))).first,
        Outcome.open,
      );
      expect(
        outcomes(resultsFor(it, facts: [], today: d('2026-01-06'))).first,
        Outcome.missed,
      );
    });
  });

  group('undo', () {
    final daily = item(const WeekdaysSchedule({0, 1, 2, 3, 4, 5, 6}), grace: 0);

    test('undo removes the user\'s own fact', () {
      final r = resultsFor(
        daily,
        facts: [
          fact('2026-01-01', '2026-01-01T08:00:00Z', id: 'a'),
          fact(
            '2026-01-01',
            '2026-01-01T08:00:05Z',
            kind: FactKind.undo,
            undoes: 'a',
          ),
        ],
        today: d('2026-01-02'),
      );
      expect(r.first.outcome, Outcome.missed);
    });

    test('undo never cancels another user\'s fact', () {
      final r = resultsFor(
        daily,
        facts: [
          fact('2026-01-01', '2026-01-01T08:00:00Z', id: 'a', user: 'u2'),
          fact(
            '2026-01-01',
            '2026-01-01T08:00:05Z',
            kind: FactKind.undo,
            undoes: 'a',
            user: 'u1',
          ),
        ],
        today: d('2026-01-02'),
      );
      expect(r.first.outcome, Outcome.done);
    });
  });

  group('time zones', () {
    test('a late-evening completion lands on the item\'s local day', () {
      // 2026-01-01T20:00Z is already 2 Jan in Kolkata (UTC+5:30).
      expect(
        localDateOf(DateTime.parse('2026-01-01T20:00:00Z'), 'Asia/Kolkata'),
        d('2026-01-02'),
      );
      expect(
        localDateOf(DateTime.parse('2026-01-01T20:00:00Z'), 'America/New_York'),
        d('2026-01-01'),
      );
    });

    test('old zone names resolve and unknown ones fall back to UTC', () {
      expect(canonicalZone('Asia/Calcutta'), 'Asia/Kolkata');
      expect(canonicalZone('Asia/Kolkata'), 'Asia/Kolkata');
      expect(canonicalZone('Not/AZone'), 'UTC');
      final at = DateTime.parse('2026-01-01T20:00:00Z');
      expect(localDateOf(at, 'Asia/Calcutta'), d('2026-01-02'));
      expect(() => localDateOf(at, 'Not/AZone'), returnsNormally);
    });

    test('perPeriod distinct days use the item zone', () {
      final it = item(
        const PerPeriodSchedule(times: 2, period: Period.week),
        tz: 'Asia/Kolkata',
        created: '2025-12-30T00:00:00Z',
        grace: 0,
      );
      // 18:30Z and 19:00Z on the 30th are both 31 Dec in Kolkata? 18:30Z = 00:00 on 31st.
      // Both fall on 31 Dec local: one distinct day.
      final facts = [
        fact('2025-12-29', '2025-12-30T18:30:00Z'),
        fact('2025-12-29', '2025-12-30T19:00:00Z'),
      ];
      final r = resultsFor(it, facts: facts, today: d('2025-12-31'));
      expect(r.first.progress, 1);
    });
  });

  group('streaks (never miss twice)', () {
    WindowResult r(Outcome o) => WindowResult(
      window: Window(
        key: d('2026-01-01'),
        start: d('2026-01-01'),
        end: d('2026-01-01'),
      ),
      outcome: o,
      progress: 0,
    );
    Streak s(List<Outcome> o) => streakOf(o.map(r));

    test('counts consecutive done windows', () {
      final x = s([Outcome.done, Outcome.done, Outcome.done]);
      expect((x.current, x.best), (3, 3));
    });

    test('one miss keeps the streak and adds nothing', () {
      final x = s([Outcome.done, Outcome.done, Outcome.missed, Outcome.done]);
      expect((x.current, x.best), (3, 3));
    });

    test('two misses in a row end it', () {
      final x = s([
        Outcome.done,
        Outcome.done,
        Outcome.missed,
        Outcome.missed,
        Outcome.done,
      ]);
      expect((x.current, x.best), (1, 2));
    });

    test('neutral windows between misses do not separate them', () {
      final x = s([
        Outcome.done,
        Outcome.missed,
        Outcome.skipped,
        Outcome.paused,
        Outcome.missed,
      ]);
      expect(x.current, 0);
      expect(x.best, 1);
    });

    test('a done between misses resets the miss counter', () {
      final x = s([
        Outcome.done,
        Outcome.missed,
        Outcome.done,
        Outcome.missed,
        Outcome.done,
      ]);
      expect(x.current, 3);
    });

    test('open windows are ignored', () {
      final x = s([Outcome.done, Outcome.open]);
      expect(x.current, 1);
    });

    test('best streak survives a later reset', () {
      final x = s([
        Outcome.done,
        Outcome.done,
        Outcome.done,
        Outcome.missed,
        Outcome.missed,
        Outcome.done,
      ]);
      expect((x.current, x.best), (1, 3));
    });

    test('frequent means at least one window a week', () {
      expect(isFrequent(every(1, IntervalUnit.day, '2026-01-01')), isTrue);
      expect(isFrequent(every(1, IntervalUnit.week, '2026-01-01')), isTrue);
      expect(isFrequent(every(2, IntervalUnit.week, '2026-01-01')), isFalse);
      expect(isFrequent(every(1, IntervalUnit.month, '2026-01-01')), isFalse);
      expect(
        isFrequent(const PerPeriodSchedule(times: 3, period: Period.week)),
        isTrue,
      );
      expect(isFrequent(const NoSchedule()), isFalse);
    });
  });

  group('determinism', () {
    test('the same facts in any order give the same result', () {
      final it = item(const WeekdaysSchedule({0, 1, 2, 3, 4, 5, 6}), grace: 0);
      final facts = [
        fact('2026-01-01', '2026-01-01T08:00:00Z', id: 'a'),
        fact('2026-01-02', '2026-01-02T08:00:00Z', id: 'b'),
        fact('2026-01-03', '2026-01-03T08:00:00Z', id: 'c'),
      ];
      final a = resultsFor(it, facts: facts, today: d('2026-01-05'));
      final b = resultsFor(
        it,
        facts: facts.reversed.toList(),
        today: d('2026-01-05'),
      );
      expect(outcomes(a), outcomes(b));
    });
  });
}
