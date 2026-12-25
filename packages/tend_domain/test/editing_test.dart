import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

import 'support/fixtures.dart';

Schedule mondays() => const Schedule(Weekdays({DateTime.monday}));

/// A saved version, made the way the editor makes one.
ItemVersion version(Schedule schedule) => frozenVersion(
  Structure.simple,
  draftVersion(
    itemId: 'i1',
    from: d('2026-11-01'),
    schedule: schedule,
    tracks: [Track.check()],
  ),
);

ItemView view(Item it, String today, [List<Entry> entries = const []]) =>
    buildItemView(it, entries: entries, today: d(today));

void main() {
  group('editing', () {
    test('a draft version is never mistaken for a saved one', () {
      final v = draftVersion(
        itemId: 'i9',
        from: d('2026-11-05'),
        schedule: daily(),
        tracks: [Track.check()],
      );
      expect(v.id, 'draft');
      expect(v.itemId, 'i9');
      expect(v.effectiveFrom, d('2026-11-05'));
      expect(v.policy.toJson(), const Policy().toJson());
    });

    test('an edit that changes nothing needs no new version', () {
      final current = version(daily());
      expect(
        definitionChanged(
          current,
          Structure.simple,
          schedule: daily(),
          tracks: [Track.check()],
          policy: const Policy(),
          today: d('2026-11-20'),
        ),
        isFalse,
      );
    });

    test('a new schedule, track or policy needs a new version', () {
      final current = version(daily());
      bool changed({Schedule? s, List<Track>? tracks, Policy? policy}) =>
          definitionChanged(
            current,
            Structure.simple,
            schedule: s ?? daily(),
            tracks: tracks,
            policy: policy,
            today: d('2026-11-20'),
          );
      expect(changed(s: mondays()), isTrue);
      expect(
        changed(
          tracks: [
            const Track(
              id: 'x',
              measurement: Measurement(MeasureType.count),
              target: Target(Comparator.atLeast, 3),
            ),
          ],
        ),
        isTrue,
      );
      expect(changed(policy: const Policy(graceDays: 3)), isTrue);
    });

    test('a reminder is carried, or given once the item has times', () {
      final timed = Schedule(daily().rule, slots: const ['morning']);
      const lead = ReminderChoice(lead: ReminderLead.atTheTime);
      expect(carriedReminder(lead, hadTimes: false, schedule: timed), lead);
      expect(
        carriedReminder(ReminderChoice.off, hadTimes: true, schedule: timed),
        ReminderChoice.off,
      );
      expect(
        carriedReminder(ReminderChoice.off, hadTimes: false, schedule: timed),
        ReminderChoice.defaultFor(timed),
      );
      expect(
        carriedReminder(
          ReminderChoice.off,
          hadTimes: false,
          schedule: daily(),
        ).on,
        isFalse,
      );
    });

    test('F18 why a day cannot be logged', () {
      final bins = itemOn(mondays());
      final v = view(bins, '2026-11-20');
      expect(
        notLoggableReason(v, d('2026-11-21'), d('2026-11-20')),
        NotLoggable.future,
      );
      expect(
        notLoggableReason(v, d('2026-10-26'), d('2026-11-20')),
        NotLoggable.beforeStart,
      );
      expect(
        notLoggableReason(v, d('2026-11-17'), d('2026-11-20')),
        NotLoggable.notDue,
      );
      expect(
        notLoggableReason(v, d('2026-11-16'), d('2026-11-20')),
        NotLoggable.other,
      );
    });
  });

  group('stats', () {
    test('the week glance counts each due day from the week start', () {
      final walk = itemOn(daily());
      final v = view(walk, '2026-11-18', [
        done('2026-11-16', itemId: walk.id),
        done('2026-11-18', itemId: walk.id),
      ]);
      final glance = WeekGlance.of(
        [v],
        today: d('2026-11-18'),
        grid: WeekGrid.fixed(1),
      );
      expect(glance.days, [d('2026-11-16'), d('2026-11-17'), d('2026-11-18')]);
      expect(glance.complete(d('2026-11-16')), isTrue);
      expect(glance.complete(d('2026-11-17')), isFalse);
      expect(glance.complete(d('2026-11-18')), isTrue);
      expect(glance.doneTotal, 2);
      expect(glance.onTime, 2);
    });

    test('QS63 a day done late does not count as on time', () {
      final walk = itemOn(daily());
      final v = view(walk, '2026-11-18', [
        en(
          EntryOp.complete,
          on: '2026-11-17',
          forPeriod: '2026-11-16',
          itemId: walk.id,
        ),
        done('2026-11-17', itemId: walk.id),
      ]);
      final glance = WeekGlance.of(
        [v],
        today: d('2026-11-18'),
        grid: WeekGrid.fixed(1),
      );
      expect(glance.doneTotal, 2);
      expect(glance.onTime, 1);
    });

    test('QS63 a weekly item done later in its week is on time', () {
      final w = itemOn(weekly);
      final v = view(w, '2026-11-18', [done('2026-11-18', itemId: w.id)]);
      final done1 = v.periods.singleWhere(
        (p) => p.result.state == PeriodState.completed,
      );
      expect(doneOnTime(done1, v.log), isTrue);
    });

    test('T2 the week glance follows the week start', () {
      final glance = WeekGlance.of(
        [view(itemOn(daily()), '2026-11-18')],
        today: d('2026-11-18'),
        grid: WeekGrid.fixed(0),
      );
      expect(glance.days.first, d('2026-11-15'));
    });

    test('the month percent counts judged periods only', () {
      final walk = itemOn(daily());
      expect(monthPercent(view(walk, '2026-11-01')), isNull);
      final v = view(walk, '2026-11-20', [
        for (var day = 1; day <= 15; day++)
          done('2026-11-${day.toString().padLeft(2, '0')}', itemId: walk.id),
      ]);
      final judged = v.periods.where(
        (p) =>
            p.result.state == PeriodState.completed ||
            p.result.state == PeriodState.partial ||
            p.result.state == PeriodState.failed,
      );
      expect(monthPercent(v), (15 * 100 / judged.length).round());
    });
  });
}
