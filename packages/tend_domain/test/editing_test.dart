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
      bool inTime(String day) => doneOnTime(
        v.periods.singleWhere((p) => p.occurrence.periodStart == d(day)),
        v.log,
      );
      expect(inTime('2026-11-16'), isFalse);
      expect(inTime('2026-11-17'), isTrue);
    });

    test('QS63 a weekly item done later in its week is on time', () {
      final w = itemOn(weekly);
      final v = view(w, '2026-11-18', [done('2026-11-18', itemId: w.id)]);
      final done1 = v.periods.singleWhere(
        (p) => p.result.state == PeriodState.completed,
      );
      expect(doneOnTime(done1, v.log), isTrue);
    });
  });
}
