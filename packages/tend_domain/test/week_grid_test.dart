import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

import 'support/fixtures.dart';

void main() {
  group('week grid (4.5, T2)', () {
    test('a fixed grid gives seven-day weeks on its start', () {
      final g = WeekGrid.fixed(DateTime.sunday);
      expect(g.weekOf(d('2026-11-25')), (d('2026-11-22'), d('2026-11-28')));
    });

    test(
      'T2 Q5 Monday to Sunday on Wed 25 Nov stretches this week to Sat 5 Dec',
      () {
        final g = WeekGrid.fixed(DateTime.monday)
            .change(DateTime.sunday, d('2026-11-25'));
        expect(g.changes.single.from, d('2026-12-06'));
        // Past weeks do not move.
        expect(g.weekOf(d('2026-11-18')), (d('2026-11-16'), d('2026-11-22')));
        // This week runs on, 13 days.
        expect(g.weekOf(d('2026-11-25')), (d('2026-11-23'), d('2026-12-05')));
        expect(g.weekOf(d('2026-12-02')), (d('2026-11-23'), d('2026-12-05')));
        // Then weeks start on Sunday.
        expect(g.weekOf(d('2026-12-06')), (d('2026-12-06'), d('2026-12-12')));
        expect(g.weekStartOn(d('2026-11-30')), DateTime.monday);
        expect(g.weekStartOn(d('2026-12-06')), DateTime.sunday);
      },
    );

    test('T2 Monday to Tuesday stretches this week by one day', () {
      final g = WeekGrid.fixed(DateTime.monday)
          .change(DateTime.tuesday, d('2026-11-25'));
      expect(g.weekOf(d('2026-11-30')), (d('2026-11-23'), d('2026-11-30')));
      expect(g.weekOf(d('2026-12-01')), (d('2026-12-01'), d('2026-12-07')));
    });

    test(
      'changing again before it takes effect replaces the pending change',
      () {
        final once = WeekGrid.fixed(DateTime.monday)
            .change(DateTime.sunday, d('2026-11-25'));
        final back = once.change(DateTime.monday, d('2026-11-26'));
        expect(back.changes, isEmpty);
        expect(back.weekOf(d('2026-11-30')), (
          d('2026-11-30'),
          d('2026-12-06'),
        ));
        final other = once.change(DateTime.saturday, d('2026-11-26'));
        expect(other.changes.single.weekStart, DateTime.saturday);
        expect(other.changes.single.from, d('2026-12-05'));
      },
    );

    test('a second change after the first took effect keeps both', () {
      final g = WeekGrid.fixed(DateTime.monday)
          .change(DateTime.sunday, d('2026-11-25'))
          .change(DateTime.monday, d('2026-12-09'));
      expect(g.changes, hasLength(2));
      expect(g.weekOf(d('2026-11-18')), (d('2026-11-16'), d('2026-11-22')));
      expect(g.weekOf(d('2026-12-07')).$1, d('2026-12-06'));
      expect(g.weekStartOn(d('2027-01-04')), DateTime.monday);
    });

    test('ST2 the change is stored with the settings and read back', () {
      final s = UserSettings().withWeekStart(DateTime.sunday, d('2026-11-25'));
      final back = SettingRow.toSettings(
        'u',
        SettingRow.of('u', s, t0).map((r) => SettingRow.fromRow(r.toRow())),
      );
      expect(back.weekStart, DateTime.sunday);
      expect(back.weekStartChanges, s.weekStartChanges);
    });
  });

  group('T2 a week start change never re-judges a closed week', () {
    final it = itemOn(
      weekly,
      id: 'i1',
      name: 'Gym',
      from: '2026-11-02',
      tracks: [count(3, id: 'c')],
    );
    Entry done(String on) => add(1, on: on, source: EntrySource.manual);
    final entries = [
      done('2026-11-02'),
      done('2026-11-04'),
      done('2026-11-08'),
    ];

    List<EvaluatedPeriod> judge(UserSettings s) => evaluateItem(
      item: it,
      entries: entries,
      today: d('2026-11-25'),
      from: d('2026-11-02'),
      to: d('2026-11-25'),
      settings: s,
    );

    test('the week of 2 Nov stays completed after switching to Sunday', () {
      final before = judge(UserSettings());
      final after = judge(
        UserSettings().withWeekStart(DateTime.sunday, d('2026-11-25')),
      );
      expect(before.first.occurrence.periodStart, d('2026-11-02'));
      expect(before.first.result.state, PeriodState.completed);
      expect(
        [for (final p in after) p.occurrence.periodStart],
        [for (final p in before) p.occurrence.periodStart],
      );
      expect(
        [for (final p in after) p.result.state],
        [for (final p in before) p.result.state],
      );
      expect(after.last.occurrence.periodEnd, d('2026-12-05'));
    });
  });

  group('QS87 date and clock maths the screens used to do', () {
    test('a month calendar leaves the right blanks before its first day', () {
      // 1 Dec 2026 is a Tuesday.
      expect(WeekGrid.daysIntoRow(d('2026-12-01'), DateTime.monday), 1);
      expect(WeekGrid.daysIntoRow(d('2026-12-01'), DateTime.sunday), 2);
      expect(WeekGrid.daysIntoRow(d('2026-12-01'), DateTime.tuesday), 0);
      expect(WeekGrid.daysIntoRow(d('2026-12-01'), DateTime.wednesday), 6);
    });

    test('which weekday of the month, a fifth being the last', () {
      expect(d('2026-12-01').nthWeekdayOrLast, 1);
      expect(d('2026-12-22').nthWeekdayOrLast, 4);
      expect(d('2026-12-29').nthWeekdayInMonth, 5);
      expect(d('2026-12-29').nthWeekdayOrLast, -1);
    });

    test('the longest a month gets counts 29 February', () {
      expect(LocalDate.longestMonth(2), 29);
      expect(LocalDate.longestMonth(4), 30);
      expect(LocalDate.longestMonth(12), 31);
    });

    test('clock times and minutes convert both ways', () {
      expect(minutesOfClock('00:00'), 0);
      expect(minutesOfClock('20:30'), 1230);
      expect(clockOfMinutes(1230), '20:30');
      expect(clockOfMinutes(5), '00:05');
      for (var m = 0; m < 24 * 60; m += 7) {
        expect(minutesOfClock(clockOfMinutes(m)), m);
      }
    });

    test('pause quick dates live in the domain', () {
      expect(pauseBackOnDates(d('2026-11-17'), WeekGrid.monday), [
        d('2026-11-23'),
        d('2026-11-30'),
        d('2026-12-07'),
      ]);
    });
  });
}
