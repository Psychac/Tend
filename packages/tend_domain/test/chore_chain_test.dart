// A chore's due dates across edits, and when it is counted (S6, CH1).
import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

import 'support/fixtures.dart';

Schedule every(int days) => Schedule(AfterCompletion(days, EveryUnit.day));

/// A chore every [days] from [from], edited on each of [edits] to that many
/// days.
Item chore(
  int days, {
  String from = '2026-10-01',
  List<(String, int)> edits = const [],
  List<Track>? tracks,
}) => item([
  ver(every(days), from: from, tracks: tracks),
  for (final (on, n) in edits) ver(every(n), from: on, tracks: tracks),
]);

ItemView viewOn(Item i, List<Entry> es, String today) =>
    buildItemView(i, entries: es, today: d(today));

void main() {
  group('RV1 an edit keeps the date a chore was last done', () {
    test('CH1 S6 not yet due: it is due the new interval after that', () {
      final v = viewOn(chore(90, edits: [(mon, 60)]), [
        done('2026-11-01'),
      ], mon);
      expect(v.current, isNull);
      expect(v.nextDue, d('2026-12-31'));
      expect(v.choreStatus, ChoreStatus.ok);
    });

    test('CH1 an edit that leaves the interval alone changes nothing', () {
      final v = viewOn(chore(90, edits: [(mon, 90)]), [
        done('2026-11-01'),
      ], mon);
      expect(v.nextDue, d('2027-01-30'));
    });

    test('CH1 overdue: it stays one overdue period, since the same day', () {
      final i = chore(8, edits: [(mon, 10)]);
      final v = viewOn(i, [done('2026-11-01')], mon);
      final open = [
        for (final p in v.periods)
          if (p.result.state == PeriodState.open) p,
      ];
      expect(open.single.occurrence.dueOn, d('2026-11-11'));
      expect(v.choreStatus, ChoreStatus.overdue);

      final after = viewOn(i, [done('2026-11-01'), done(mon)], mon);
      expect(after.nextDue, d('2026-11-26'));
      expect(
        after.periods.where((p) => p.result.state == PeriodState.completed),
        hasLength(2),
      );
    });

    test('V3 a shorter interval is due today at the earliest', () {
      final v = viewOn(chore(90, edits: [(mon, 5)]), [done('2026-11-01')], mon);
      expect(v.current!.occurrence.dueOn, d(mon));
      expect(v.choreStatus, ChoreStatus.due);
    });

    test('S6 doing it early after the edit still moves the next one', () {
      final i = chore(90, edits: [(mon, 60)]);
      final es = [done('2026-11-01'), done('2026-12-20')];
      expect(viewOn(i, es, '2026-12-31').nextDue, d('2027-02-18'));
    });

    test('CH1 never done: it waits since its first day', () {
      final v = viewOn(chore(30, edits: [(mon, 60)]), const [], mon);
      expect(v.current!.occurrence.dueOn, d('2026-10-01'));
    });

    test('several edits follow on from each other', () {
      final i = chore(90, edits: [('2026-11-10', 60), (mon, 30)]);
      final v = viewOn(i, [done('2026-11-01')], mon);
      expect(v.nextDue, d('2026-12-01'));
      expect(v.periods, hasLength(1));
    });

    test('V1 V3 editVersion makes one that applies today', () {
      final i = chore(90);
      final r = editVersion(ctx(), i, schedule: every(60));
      expect(r.require.effectiveFrom, d(mon));
    });
  });

  group('RV2 a counted chore comes due again', () {
    final twice = [count(2)];
    test('CH1 E2 the day the target is reached restarts it', () {
      final i = chore(3, from: '2026-11-01', tracks: twice);
      final es = [add(1, on: mon), add(1, on: mon)];
      expect(viewOn(i, es, mon).nextDue, d('2026-11-19'));
      final later = viewOn(i, es, '2026-12-06');
      expect(later.current!.occurrence.dueOn, d('2026-11-19'));
      expect(later.choreStatus, ChoreStatus.overdue);
    });

    test('E2 it can be reached over several days', () {
      final i = chore(3, from: '2026-11-01', tracks: twice);
      final v = viewOn(i, [add(1, on: mon), add(1, on: wed)], wed);
      expect(v.nextDue, d('2026-11-21'));
    });

    test('E2 part of it does not restart it', () {
      final i = chore(3, from: '2026-11-01', tracks: twice);
      final v = viewOn(i, [add(1, on: mon)], '2026-11-20');
      expect(v.current!.occurrence.dueOn, d('2026-11-01'));
      expect(v.current!.result.progress, 1);
    });

    test('CH4 a skip restarts it as well', () {
      final i = chore(3, from: '2026-11-01', tracks: twice);
      final v = viewOn(i, [en(EntryOp.skip)], mon);
      expect(v.nextDue, d('2026-11-19'));
    });

    test('V3 asking for less can be met by what is there', () {
      final i = item([
        ver(every(3), tracks: twice),
        ver(every(3), from: tue, tracks: [count(1)]),
      ]);
      final v = viewOn(i, [add(1, on: mon)], tue);
      expect(v.current, isNull);
      expect(v.nextDue, d('2026-11-19'));
    });
  });
}
