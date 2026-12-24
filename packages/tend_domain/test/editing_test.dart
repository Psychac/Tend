import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

LocalDate d(String iso) => LocalDate.parse(iso);

Schedule daily() => Schedule(Every(1, EveryUnit.day, d('2026-11-01')));
Schedule mondays() => const Schedule(Weekdays({DateTime.monday}));

ItemVersion version(Schedule schedule, {String id = 'i1'}) => frozenVersion(
  Structure.simple,
  draftVersion(
    itemId: id,
    from: d('2026-11-01'),
    schedule: schedule,
    tracks: [Track.check()],
  ),
);

Item item(Schedule schedule, {String id = 'i1'}) => Item(
  id: id,
  structure: Structure.simple,
  name: 'Thing',
  timezone: 'UTC',
  createdBy: 'u',
  createdAt: DateTime.utc(2026, 11),
  versions: [version(schedule, id: id)],
);

int _n = 0;
Entry done(Item it, String on) {
  final n = ++_n;
  return Entry(
    id: 'e$n',
    userId: 'u',
    deviceId: 'd',
    itemId: it.id,
    op: EntryOp.complete,
    occurredOn: d(on),
    recordedAt: DateTime.utc(2026, 11).add(Duration(seconds: n)),
    tz: 'UTC',
    idempotencyKey: 'k$n',
  );
}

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
      final bins = item(mondays());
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
      final walk = item(daily());
      final v = view(walk, '2026-11-18', [
        done(walk, '2026-11-16'),
        done(walk, '2026-11-18'),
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

    test('T2 the week glance follows the week start', () {
      final glance = WeekGlance.of(
        [view(item(daily()), '2026-11-18')],
        today: d('2026-11-18'),
        grid: WeekGrid.fixed(0),
      );
      expect(glance.days.first, d('2026-11-15'));
    });

    test('the month percent counts judged periods only', () {
      final walk = item(daily());
      expect(monthPercent(view(walk, '2026-11-01')), isNull);
      final v = view(walk, '2026-11-20', [
        for (var day = 1; day <= 15; day++)
          done(walk, '2026-11-${day.toString().padLeft(2, '0')}'),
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

  group('calendar words', () {
    test('Sunday is 7 or 0; the rest match DateTime', () {
      expect(weekdayName(DateTime.monday), 'Monday');
      expect(weekdayShort(DateTime.sunday), 'Sun');
      expect(weekdayShort(0), 'Sun');
      expect(weekdayLetter(d('2026-11-18').weekday0), 'W');
      expect(weekdayLetter(8), 'M');
      expect(monthName(1), 'January');
      expect(monthShort(12), 'Dec');
    });
  });
}
