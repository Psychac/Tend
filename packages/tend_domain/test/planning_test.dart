import 'package:tend_domain/src/crc32.dart';
import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

import 'support/fixtures.dart';

// Monday 16 Nov 2026, 07:00 UTC.
final now = DateTime.utc(2026, 11, 16, 7, 0);

Reminder reminder(
  Item it,
  ReminderRule rule, {
  String id = 'r1',
  bool onlyIfUnmet = true,
  ReminderRepeat? repeat,
}) => Reminder(
  id: id,
  itemId: it.id,
  rule: rule,
  onlyIfUnmet: onlyIfUnmet,
  repeat: repeat,
  updatedAt: t0,
);

List<PlannedNotification> plan(
  List<Item> items,
  List<Reminder> reminders, {
  List<Entry> entries = const [],
  List<Pause> pauses = const [],
  List<OccurrenceOverride> overrides = const [],
  DateTime? at,
  Duration horizon = const Duration(days: 7),
  int maxCount = 48,
  // Most tests are about when the next reminder lands; TX41 tests pass
  // null to see the whole horizon.
  int? maxPerItem = 1,
  UserSettings? settings,
}) => planReminders(
  items: items,
  entries: entries,
  reminders: reminders,
  pauses: pauses,
  overrides: overrides,
  settings: settings,
  now: at ?? now,
  horizon: horizon,
  maxCount: maxCount,
  maxPerItem: maxPerItem,
  zones: zones,
).notifications;

String iso(PlannedNotification p) => formatInstant(p.scheduledFor);

/// When the one notification for [rule], on an item on [schedule], is
/// planned for; null if none is.
String? lands(
  Schedule schedule,
  ReminderRule rule, {
  String zone = 'UTC',
  UserSettings? settings,
  bool onlyIfUnmet = true,
  List<(EntryOp, String)> entries = const [],
}) {
  final it = itemOn(schedule, zone: zone);
  final out = plan(
    [it],
    [reminder(it, rule, onlyIfUnmet: onlyIfUnmet)],
    entries: [for (final (op, on) in entries) en(op, itemId: it.id, on: on)],
    settings: settings,
  );
  return out.isEmpty ? null : iso(out.single);
}

void main() {
  group('time conversion (TX38)', () {
    test('a local time becomes the matching UTC instant', () {
      expect(
        localToInstant(d('2026-11-16'), '09:00', 'Asia/Kolkata', zones),
        DateTime.utc(2026, 11, 16, 3, 30),
      );
      expect(
        localToInstant(d('2026-11-16'), '09:00', 'UTC', zones),
        DateTime.utc(2026, 11, 16, 9),
      );
    });

    test('TX38 the same wall-clock time follows DST', () {
      expect(
        localToInstant(d('2026-03-28'), '09:00', 'Europe/Test', zones),
        DateTime.utc(2026, 3, 28, 8),
      );
      expect(
        localToInstant(d('2026-03-30'), '09:00', 'Europe/Test', zones),
        DateTime.utc(2026, 3, 30, 7),
      );
    });

    final marchDaily = Schedule(Every(1, EveryUnit.day, d('2026-03-20')));

    // T4: a duration is a span of instants, so the night the clocks go
    // forward (Europe/Test, 29 Mar, 02:00 local becomes 03:00) does not
    // stretch or shrink it.
    test('T4 Q5 repeats stay the same number of minutes apart across DST', () {
      final it = itemOn(marchDaily, zone: 'Europe/Test', from: '2026-03-20');
      final r = reminder(
        it,
        const AtTime('01:30'),
        repeat: const ReminderRepeat(everyMinutes: 60, times: 2),
      );
      final out = plan([it], [r], at: DateTime.utc(2026, 3, 28, 23, 45));
      // 01:30 local (+1) is 00:30 UTC; then 60 and 120 minutes later, even
      // though the wall clock reads 03:30 and 04:30.
      expect(out.map(iso), [
        '2026-03-29T00:30:00.000Z',
        '2026-03-29T01:30:00.000Z',
        '2026-03-29T02:30:00.000Z',
      ]);
    });

    test('T4 an offset before the due time is measured in instants', () {
      final it = itemOn(marchDaily, zone: 'Europe/Test', from: '2026-03-20');
      // Due at the default 09:00 local on 29 Mar (+2), 07:00 UTC. Eight hours
      // earlier is 23:00 UTC on 28 Mar, which the wall clock shows as 00:00.
      final out = plan(
        [it],
        [reminder(it, const RelativeToDue(-480))],
        at: DateTime.utc(2026, 3, 28, 22),
      );
      expect(iso(out.first), '2026-03-28T23:00:00.000Z');
    });

    test('localDateInZone reads the date in the zone', () {
      final late = DateTime.utc(2026, 11, 16, 20);
      expect(localDateInZone(late, 'Asia/Kolkata', zones), d('2026-11-17'));
      expect(localDateInZone(late, 'UTC', zones), d('2026-11-16'));
    });
  });

  group('rules (10.1)', () {
    test('atTime plans the next occurrence at that wall-clock time', () {
      final it = itemOn(daily());
      final out = plan([it], [reminder(it, const AtTime('09:00'))]);
      expect(out.length, 1);
      expect(iso(out.single), '2026-11-16T09:00:00.000Z');
      expect(out.single.title, 'Thing');
      expect(out.single.itemId, it.id);
    });

    test('a time already past today moves to tomorrow', () {
      expect(lands(daily(), const AtTime('06:00')), '2026-11-17T06:00:00.000Z');
    });

    test('atTime uses the item zone, not the device zone', () {
      expect(
        lands(daily(), const AtTime('09:00'), zone: 'Asia/Kolkata'),
        '2026-11-17T03:30:00.000Z',
      );
    });

    test('atSlot uses the slot clock and carries the slot', () {
      final it = itemOn(daily('2026-11-01', const ['morning', 'evening']));
      final out = plan([it], [reminder(it, const AtSlot('evening'))]);
      expect(iso(out.single), '2026-11-16T19:00:00.000Z');
      expect(out.single.slot, 'evening');
    });

    test('atSlot for a slot the item does not have plans nothing', () {
      expect(
        lands(daily('2026-11-01', const ['morning']), const AtSlot('evening')),
        isNull,
      );
    });

    test('X8 a day part is reminded at the time the settings give it', () {
      expect(
        lands(
          daily('2026-11-01', const ['evening']),
          const AtSlot('evening'),
          settings: UserSettings(eveningTime: '20:30'),
        ),
        '2026-11-16T20:30:00.000Z',
      );
    });

    group('remindersFor: the add screen choice (10.1)', () {
      List<Reminder> make(Item it, ReminderChoice choice) => remindersFor(
        it,
        it.versions.first,
        choice,
        newId: () => 'r${nextN()}',
        now: t0,
      );

      test('at the time: one atSlot per slot', () {
        final it = itemOn(daily('2026-11-01', const ['morning', '20:30']));
        final rs = make(it, const ReminderChoice());
        expect(rs.map((r) => r.rule), [
          const AtSlot('morning'),
          const AtSlot('20:30'),
        ]);
        expect(rs.every((r) => r.itemId == it.id), isTrue);
      });

      test('15 min before fires 15 minutes before the slot', () {
        final it = itemOn(daily('2026-11-01', const ['20:30']));
        final rs = make(
          it,
          const ReminderChoice(lead: ReminderLead.quarterBefore),
        );
        expect(rs.single.rule, const AtSlot('20:30', offsetMinutes: -15));
        expect(iso(plan([it], rs).single), '2026-11-16T20:15:00.000Z');
      });

      test('anytime is reminded at the default time, and can lead it', () {
        final it = itemOn(daily());
        expect(
          make(it, const ReminderChoice()).single.rule,
          const RelativeToDue(0),
        );
        final rs = make(
          it,
          const ReminderChoice(lead: ReminderLead.hourBefore),
        );
        expect(iso(plan([it], rs).single), '2026-11-16T08:00:00.000Z');
      });

      test('the day before is one reminder at the first time', () {
        final it = itemOn(daily('2026-11-01', const ['20:30', 'morning']));
        final rs = make(it, const ReminderChoice(lead: ReminderLead.dayBefore));
        expect(rs.single.rule, isA<DayBefore>());
      });

      test('off makes none; repeat is carried on every rule', () {
        final it = itemOn(daily('2026-11-01', const ['morning', 'evening']));
        expect(make(it, ReminderChoice.off), isEmpty);
        const again = ReminderRepeat(everyMinutes: 30, times: 3);
        final rs = make(it, const ReminderChoice(repeat: again));
        expect(rs.every((r) => r.repeat == again), isTrue);
      });

      test('a choice reads back from what it made', () {
        final it = itemOn(daily('2026-11-01', const ['evening']));
        for (final choice in [
          ReminderChoice.off,
          const ReminderChoice(),
          const ReminderChoice(lead: ReminderLead.quarterBefore),
          const ReminderChoice(
            lead: ReminderLead.hourBefore,
            repeat: ReminderRepeat(everyMinutes: 60, times: 1),
          ),
          const ReminderChoice(lead: ReminderLead.dayBefore),
        ]) {
          expect(ReminderChoice.of(make(it, choice)), choice);
        }
        final anytime = itemOn(daily());
        const c = ReminderChoice(lead: ReminderLead.quarterBefore);
        expect(ReminderChoice.of(make(anytime, c)), c);
      });

      test('a new item is reminded when it has a time, not when anytime', () {
        expect(
          ReminderChoice.defaultFor(daily('2026-11-01', const ['evening'])).on,
          isTrue,
        );
        expect(ReminderChoice.defaultFor(daily()).on, isFalse);
      });

      test('an atSlot offset survives JSON', () {
        const r = AtSlot('20:30', offsetMinutes: -60);
        expect(ReminderRule.fromJson(r.toJson()), r);
        expect(
          const AtSlot('morning').toJson().containsKey('offsetMinutes'),
          isFalse,
        );
      });
    });

    test('relativeToDue offsets from the due time', () {
      expect(
        lands(daily('2026-11-01', const ['evening']), const RelativeToDue(-30)),
        '2026-11-16T18:30:00.000Z',
      );
    });

    test('relativeToDue with no slot offsets from the default time', () {
      expect(
        lands(daily(), const RelativeToDue(60)),
        '2026-11-16T10:00:00.000Z',
      );
    });

    test('the default reminder time is a setting', () {
      expect(
        lands(
          daily(),
          const RelativeToDue(0),
          settings: UserSettings(defaultReminderTime: '08:15'),
        ),
        '2026-11-16T08:15:00.000Z',
      );
    });

    test('dayBefore reminds the day before the due day', () {
      final it = itemOn(const Schedule(Weekdays({3})));
      final out = plan([it], [reminder(it, const DayBefore('18:00'))]);
      // Wednesday 18 Nov is due; the day before is Tuesday 17 Nov.
      expect(iso(out.single), '2026-11-17T18:00:00.000Z');
      expect(out.single.occurrenceKey, d('2026-11-18'));
    });

    test('QS92 the day before follows the item time and the default', () {
      final evening = itemOn(const Schedule(Weekdays({3}), slots: ['evening']));
      final made = remindersFor(
        evening,
        evening.versions.first,
        const ReminderChoice(lead: ReminderLead.dayBefore),
        newId: () => 'r${nextN()}',
        now: t0,
      ).single;
      expect(made.rule, const DayBefore());
      expect(made.rule.toJson(), {'kind': 'dayBefore'});
      // Evening moves to 20:00: the day-before reminder moves with it.
      final later = UserSettings(eveningTime: '20:00');
      expect(
        iso(plan([evening], [made], settings: later).single),
        '2026-11-17T20:00:00.000Z',
      );
      // Anytime: the default reminder time, as it is now.
      final anytime = itemOn(const Schedule(Weekdays({3})));
      final r = reminder(anytime, const DayBefore());
      expect(
        iso(
          plan(
            [anytime],
            [r],
            settings: UserSettings(defaultReminderTime: '07:45'),
          ).single,
        ),
        '2026-11-17T07:45:00.000Z',
      );
      // An old one with its time copied in keeps that time.
      expect(
        ReminderRule.fromJson(const {'kind': 'dayBefore', 'time': '18:00'}),
        const DayBefore('18:00'),
      );
    });

    test('v2 rules plan nothing yet', () {
      final it = itemOn(daily());
      expect(plan([it], [reminder(it, const OnTrigger(), id: 'a')]), isEmpty);
      expect(
        plan([it], [reminder(it, const WhenUntilDue(5), id: 'b')]),
        isEmpty,
      );
    });

    test('a weekly quota is reminded on its due day, the last of the week', () {
      final it = itemOn(
        const Schedule(PeriodQuota(QuotaPeriod.week)),
        tracks: const [
          Track(
            id: 'main',
            measurement: Measurement(MeasureType.count),
            target: Target(Comparator.atLeast, 3),
          ),
        ],
      );
      // Tuesday: last week's one grace day is over, so this week is next.
      final out = plan(
        [it],
        [reminder(it, const AtTime('18:00'))],
        at: DateTime.utc(2026, 11, 17, 7),
      );
      expect(iso(out.single), '2026-11-22T18:00:00.000Z');
    });
  });

  group('suppression (RM2, RM4, TX43)', () {
    test('RM2 a completed occurrence is not reminded', () {
      // Today is done; the plan moves on to tomorrow.

      expect(
        lands(
          daily(),
          const AtTime('09:00'),
          entries: [(EntryOp.complete, mon)],
        ),
        '2026-11-17T09:00:00.000Z',
      );
    });

    test('RM2 a skipped occurrence is not reminded', () {
      expect(
        lands(daily(), const AtTime('09:00'), entries: [(EntryOp.skip, mon)]),
        '2026-11-17T09:00:00.000Z',
      );
    });

    test('RM2 onlyIfUnmet false still reminds after completion', () {
      expect(
        lands(
          daily(),
          const AtTime('09:00'),
          entries: [(EntryOp.complete, mon)],
          onlyIfUnmet: false,
        ),
        '2026-11-16T09:00:00.000Z',
      );
    });

    test(
      'TX43 completing an occurrence cancels its notification at the next plan',
      () {
        final it = itemOn(daily());
        final r = reminder(it, const AtTime('09:00'));
        final before = plan([it], [r]);
        final after = plan(
          [it],
          [r],
          entries: [en(EntryOp.complete, itemId: it.id)],
        );
        final diff = diffPlan(ReminderPlan(notifications: after, now: now), [
          for (final p in before) ScheduledNotification.of(p),
        ]);
        expect(diff.toCancel.map((s) => s.key), [before.single.key]);
        expect(diff.toSchedule.length, 1);
      },
    );

    test('L2 a paused item is not reminded', () {
      final it = itemOn(daily());
      final p = pause('2026-11-10', to: '2026-11-20');
      final out = plan(
        [it],
        [reminder(it, const AtTime('09:00'))],
        pauses: [p],
      );
      expect(iso(out.single), '2026-11-21T09:00:00.000Z');
    });

    test('L2 a pause silences reminders even with onlyIfUnmet false', () {
      final it = itemOn(daily());
      final p = pause('2026-11-10');
      expect(
        plan(
          [it],
          [reminder(it, const AtTime('09:00'), onlyIfUnmet: false)],
          pauses: [p],
        ),
        isEmpty,
      );
    });

    test('L1 an archived item is not reminded', () {
      final ev = archived('2026-11-10', itemId: 'x');
      final it = itemOn(daily(), events: [ev]);
      expect(plan([it], [reminder(it, const AtTime('09:00'))]), isEmpty);
    });

    test('an item with no reminders plans nothing', () {
      expect(plan([itemOn(daily())], const []), isEmpty);
    });

    test('a reminder for another item is ignored', () {
      final a = itemOn(daily());
      final b = itemOn(daily());
      final out = plan([a], [reminder(b, const AtTime('09:00'))]);
      expect(out, isEmpty);
    });
  });

  group('snooze and repeat (RM3)', () {
    test('RM3 a snooze holds the reminder until its time', () {
      final it = itemOn(daily());
      final snooze = en(
        EntryOp.snooze,
        itemId: it.id,
        at: DateTime.utc(2026, 11, 16, 12),
        forPeriod: '2026-11-16',
      );
      final out = plan(
        [it],
        [reminder(it, const AtTime('09:00'))],
        entries: [snooze],
      );
      expect(iso(out.single), '2026-11-16T12:00:00.000Z');
    });

    test('RM3 a snooze does not change the result of the period', () {
      final it = itemOn(daily());
      final snooze = en(
        EntryOp.snooze,
        itemId: it.id,
        at: DateTime.utc(2026, 11, 16, 12),
        forPeriod: '2026-11-16',
      );
      final views = buildItemView(
        it,
        entries: [snooze],
        today: d('2026-11-16'),
      );
      expect(views.isDue, isTrue);
      expect(views.result!.state, PeriodState.open);
    });

    test('RM3 snoozing one day does not move another day', () {
      final it = itemOn(daily());
      final snooze = en(
        EntryOp.snooze,
        itemId: it.id,
        at: DateTime.utc(2026, 11, 16, 12),
        forPeriod: '2026-11-16',
      );
      final out = plan(
        [it],
        [reminder(it, const AtTime('09:00'))],
        entries: [snooze],
        maxPerItem: null,
      );
      String at(String day) =>
          iso(out.firstWhere((p) => p.occurrenceKey == d(day)));
      expect(at('2026-11-16'), '2026-11-16T12:00:00.000Z');
      expect(at('2026-11-17'), '2026-11-17T09:00:00.000Z');
    });

    test('RM3 a repeat adds follow-ups after the first', () {
      final it = itemOn(daily());
      final r = reminder(
        it,
        const AtTime('09:00'),
        repeat: const ReminderRepeat(everyMinutes: 15, times: 2),
      );
      final out = plan([it], [r]);
      expect(out.map(iso), [
        '2026-11-16T09:00:00.000Z',
        '2026-11-16T09:15:00.000Z',
        '2026-11-16T09:30:00.000Z',
      ]);
      expect(out.map((p) => p.key).toSet().length, 3);
    });

    test('RM3 repeats stop once the occurrence is done', () {
      final it = itemOn(daily());
      final r = reminder(
        it,
        const AtTime('09:00'),
        repeat: const ReminderRepeat(everyMinutes: 15, times: 2),
      );
      final out = plan(
        [it],
        [r],
        entries: [en(EntryOp.complete, itemId: it.id)],
      );
      expect(out.first.occurrenceKey, d('2026-11-17'));
    });

    test('snoozeOccurrence writes an entry the planner honours', () {
      final c = WriteContext(
        userId: 'u',
        deviceId: 'd',
        deviceZone: 'UTC',
        clock: FixedClock(now),
        zones: zones,
        newId: () => 'w${nextN()}',
      );
      final created = createItem(c, name: 'x', schedule: daily()).require;
      final it = created.item.copyWith(versions: [created.version]);
      final view = buildItemView(it, entries: const [], today: d('2026-11-16'));
      final e = snoozeOccurrence(
        c,
        view,
        itemEntries: const [],
        minutes: 90,
      ).require;
      expect(e.op, EntryOp.snooze);
      expect(e.occurredAt, now.add(const Duration(minutes: 90)));
      expect(e.forPeriod, d('2026-11-16'));
      final out = plan(
        [it],
        [reminder(it, const AtTime('07:30'))],
        entries: [e],
      );
      expect(iso(out.single), '2026-11-16T08:30:00.000Z');
    });
  });

  group('overdue and catch-up', () {
    test('an overdue chore is reminded again at its time each day', () {
      final it = itemOn(
        const Schedule(AfterCompletion(1, EveryUnit.week)),
        from: '2026-11-01',
      );
      final out = plan([it], [reminder(it, const AtTime('09:00'))]);
      expect(iso(out.single), '2026-11-16T09:00:00.000Z');
      final later = plan(
        [it],
        [reminder(it, const AtTime('09:00'))],
        at: DateTime.utc(2026, 11, 16, 10),
      );
      expect(iso(later.single), '2026-11-17T09:00:00.000Z');
    });

    test('an overdue task past its due date is still reminded', () {
      expect(
        lands(
          Schedule(OneTime(d('2026-11-10')), startOn: d('2026-11-01')),
          const AtTime('09:00'),
        ),
        '2026-11-16T09:00:00.000Z',
      );
    });

    test('QS35 TX41 an overdue reminder with a lead keeps it, and is never '
        'placed in the past', () {
      final it = itemOn(
        const Schedule(AfterCompletion(1, EveryUnit.week), slots: ['08:00']),
        from: '2026-11-01',
      );
      final at = DateTime.utc(2026, 11, 16, 7, 30);
      // An hour before 08:00 is 07:00, gone at 07:30: tomorrow's, not
      // today's in the past.
      final slot = plan(
        [it],
        [reminder(it, const AtSlot('08:00', offsetMinutes: -60))],
        at: at,
      );
      expect(iso(slot.single), '2026-11-17T07:00:00.000Z');
      // An hour before 08:00 at 06:30: still today, with its lead.
      final early = plan(
        [it],
        [reminder(it, const AtSlot('08:00', offsetMinutes: -60))],
        at: DateTime.utc(2026, 11, 16, 6, 30),
      );
      expect(iso(early.single), '2026-11-16T07:00:00.000Z');
      // Relative to due keeps its offset on the catch-up day.
      final relative = plan(
        [it],
        [reminder(it, const RelativeToDue(-60))],
        at: at,
      );
      expect(iso(relative.single), '2026-11-17T07:00:00.000Z');
    });

    test('RM1a any lead: 45 minutes, and days, also once overdue', () {
      final it = itemOn(
        const Schedule(AfterCompletion(1, EveryUnit.week), slots: ['08:00']),
        from: '2026-11-20',
      );
      Reminder made(int before) => remindersFor(
        it,
        it.versions.single,
        ReminderChoice(minutesBefore: before),
        newId: () => 'r1',
        now: t0,
      ).single;
      expect(iso(plan([it], [made(45)]).single), '2026-11-20T07:15:00.000Z');
      expect(
        iso(plan([it], [made(2 * 24 * 60)]).single),
        '2026-11-18T08:00:00.000Z',
      );
      // Overdue: each day at its time, and never silent.
      expect(
        iso(
          plan(
            [it],
            [made(2 * 24 * 60)],
            at: DateTime.utc(2026, 11, 24, 7),
          ).single,
        ),
        '2026-11-24T08:00:00.000Z',
      );
      for (final c in const [
        ReminderChoice(minutesBefore: 45),
        ReminderChoice(lead: ReminderLead.hourBefore),
      ]) {
        final rs = remindersFor(
          it,
          it.versions.single,
          c,
          newId: () => 'r1',
          now: t0,
        );
        expect(ReminderChoice.of(rs), c);
      }
      expect(
        const ReminderChoice(minutesBefore: 45)
            .copyWith(lead: ReminderLead.hourBefore)
            .minutesBefore,
        isNull,
      );
    });

    test('a completed one-off is not reminded', () {
      final it = itemOn(
        Schedule(OneTime(d('2026-11-20')), startOn: d('2026-11-01')),
      );
      expect(
        plan(
          [it],
          [reminder(it, const AtTime('09:00'))],
          entries: [en(EntryOp.complete, itemId: it.id)],
        ),
        isEmpty,
      );
    });
  });

  group('reminders off in Settings (UX spec 3.8)', () {
    test('nothing is planned, and the reminders are kept', () {
      final it = itemOn(daily());
      final rs = [reminder(it, const AtTime('09:00'))];
      expect(plan([it], rs, settings: UserSettings(reminders: false)), isEmpty);
      // On again: the same reminder plans as before.
      expect(plan([it], rs, settings: UserSettings()), hasLength(1));
    });
  });

  group('what the line under the name is built from (UX spec 4)', () {
    test('a set time shows the schedule and that time', () {
      final it = itemOn(daily());
      final out = plan([it], [reminder(it, const AtTime('09:00'))]);
      expect(out.single.clock, '09:00');
      expect(out.single.schedule, it.versions.last.schedule);
    });

    test('a part of the day shows the time it reminds at', () {
      final it = itemOn(daily('2026-11-01', const ['evening']));
      final out = plan([it], [reminder(it, const AtSlot('evening'))]);
      expect(out.single.clock, '19:00');
    });

    test('a reminder before the time still shows the item\'s own time', () {
      final it = itemOn(daily('2026-11-01', const ['18:30']));
      final out = plan([it], [reminder(it, const RelativeToDue(-15))]);
      expect(iso(out.single), '2026-11-16T18:15:00.000Z');
      expect(out.single.clock, '18:30');
    });

    test('the day before says tomorrow, with no time', () {
      final it = itemOn(const Schedule(Weekdays({3})));
      final out = plan([it], [reminder(it, const DayBefore('20:00'))]);
      expect(out.single.clock, isNull);
    });
  });

  group('rolling horizon (TX41)', () {
    test('TX41 every day in the horizon is planned, not just the next', () {
      final it = itemOn(daily());
      final out = plan(
        [it],
        [reminder(it, const AtTime('09:00'))],
        maxPerItem: null,
      );
      // 07:00 on 16 Nov with a 7-day horizon: 16 to 22 Nov at 09:00.
      expect(out.map(iso), [
        for (var day = 16; day <= 22; day++) '2026-11-${day}T09:00:00.000Z',
      ]);
      expect(out.map((p) => p.key).toSet(), hasLength(7));
    });

    test('TX41 maxPerItem keeps only the nearest occurrences', () {
      final it = itemOn(daily());
      final out = plan(
        [it],
        [reminder(it, const AtTime('09:00'))],
        maxPerItem: 2,
      );
      expect(out.map((p) => p.occurrenceKey), [
        d('2026-11-16'),
        d('2026-11-17'),
      ]);
    });

    test('TX41 RM2 a day already done is skipped, the days after are not', () {
      final it = itemOn(daily());
      final out = plan(
        [it],
        [reminder(it, const AtTime('09:00'))],
        entries: [en(EntryOp.complete, itemId: it.id)],
        maxPerItem: null,
      );
      expect(out.first.occurrenceKey, d('2026-11-17'));
      expect(out, hasLength(6));
    });

    test('TX41 the 48 cap holds across items, nearest first', () {
      final items = [for (var i = 0; i < 10; i++) itemOn(daily(), name: 'i$i')];
      final rs = [
        for (var i = 0; i < 10; i++)
          reminder(items[i], AtTime('1$i:00'), id: 'r$i'),
      ];
      final out = plan(items, rs, maxPerItem: null);
      // 10 items over 7 days would be 70.
      expect(out, hasLength(48));
      for (var i = 1; i < out.length; i++) {
        expect(out[i].scheduledFor.isBefore(out[i - 1].scheduledFor), isFalse);
      }
    });

    test('TX41 nothing beyond the horizon is planned', () {
      final it = itemOn(const Schedule(Weekdays({1})));
      // Next Monday is 23 Nov; a 3-day horizon from Monday 16 Nov 10:00 misses it.
      final out = plan(
        [it],
        [reminder(it, const AtTime('09:00'))],
        at: DateTime.utc(2026, 11, 16, 10),
        horizon: const Duration(days: 3),
      );
      expect(out, isEmpty);
    });

    test('TX41 the nearest maxCount are kept', () {
      final items = [for (var i = 0; i < 10; i++) itemOn(daily(), name: 'i$i')];
      final rs = [
        for (var i = 0; i < 10; i++)
          reminder(items[i], AtTime('1${i % 10}:00'), id: 'r$i'),
      ];
      final out = plan(items, rs, maxCount: 4);
      expect(out.length, 4);
      final all = plan(items, rs);
      expect(out.map((p) => p.key), all.take(4).map((p) => p.key));
    });

    test('TX41 the plan is ordered by time', () {
      final a = itemOn(daily(), name: 'a');
      final b = itemOn(daily(), name: 'b');
      final out = plan(
        [a, b],
        [
          reminder(a, const AtTime('18:00'), id: 'ra'),
          reminder(b, const AtTime('08:00'), id: 'rb'),
        ],
      );
      expect(out.map((p) => p.itemId), [b.id, a.id]);
    });

    test('TX41 several reminders on one item each plan their own next one', () {
      final it = itemOn(daily('2026-11-01', const ['morning', 'evening']));
      final out = plan(
        [it],
        [
          reminder(it, const AtSlot('morning'), id: 'm'),
          reminder(it, const AtSlot('evening'), id: 'e'),
        ],
      );
      // 07:00 now: 08:00 and 19:00 are both still ahead today.
      expect(out.map((p) => p.slot), ['morning', 'evening']);
      expect(out.map((p) => p.occurrenceKey), [
        d('2026-11-16'),
        d('2026-11-16'),
      ]);
    });

    test('TX41 with one per item, a passed slot waits for the next day', () {
      final it = itemOn(daily('2026-11-01', const ['morning', 'evening']));
      final out = plan(
        [it],
        [
          reminder(it, const AtSlot('morning'), id: 'm'),
          reminder(it, const AtSlot('evening'), id: 'e'),
        ],
        at: DateTime.utc(2026, 11, 16, 12),
      );
      // Noon: this morning has passed, so only this evening is planned, not
      // tomorrow morning as well.
      expect(out.map((p) => p.slot), ['evening']);
      expect(out.single.occurrenceKey, d('2026-11-16'));
    });

    test(
      'TX41 over the horizon, both slots of the following days come too',
      () {
        final it = itemOn(daily('2026-11-01', const ['morning', 'evening']));
        final out = plan(
          [it],
          [
            reminder(it, const AtSlot('morning'), id: 'm'),
            reminder(it, const AtSlot('evening'), id: 'e'),
          ],
          at: DateTime.utc(2026, 11, 16, 12),
          maxPerItem: null,
        );
        expect(out.take(3).map((p) => '${p.occurrenceKey.toIso()} ${p.slot}'), [
          '2026-11-16 evening',
          '2026-11-17 morning',
          '2026-11-17 evening',
        ]);
      },
    );
  });

  group('carrying a reminder forward (F9, F10)', () {
    test(
      'RM1 TX39 a done day is not carried to today when onlyIfUnmet is off',
      () {
        final it = itemOn(daily());
        final out = plan(
          [it],
          [reminder(it, const AtTime('09:00'), onlyIfUnmet: false)],
          entries: [en(EntryOp.complete, itemId: it.id, on: '2026-11-15')],
        );
        expect(out.single.occurrenceKey, d('2026-11-16'));
        expect(iso(out.single), '2026-11-16T09:00:00.000Z');
      },
    );

    test('an open overdue chore is still reminded again today', () {
      final it = itemOn(const Schedule(AfterCompletion(7, EveryUnit.day)));
      final out = plan(
        [it],
        [reminder(it, const AtTime('09:00'))],
        entries: [en(EntryOp.complete, itemId: it.id, on: '2026-11-01')],
      );
      // Due 8 Nov, unmet: reminded today at its time, for the 8 Nov period.
      expect(iso(out.single), '2026-11-16T09:00:00.000Z');
      expect(out.single.occurrenceKey, d('2026-11-08'));
    });

    test('a day-before reminder whose day has passed plans nothing', () {
      expect(
        lands(Schedule(OneTime(d('2026-11-16'))), const DayBefore('20:00')),
        isNull,
      );
    });

    test('a day-before reminder still to come is planned', () {
      expect(
        lands(Schedule(OneTime(d('2026-11-18'))), const DayBefore('20:00')),
        '2026-11-17T20:00:00.000Z',
      );
    });
  });

  group('keys and ids (TX39)', () {
    test('TX39 the key is stable for the same inputs', () {
      final it = itemOn(daily());
      final r = reminder(it, const AtTime('09:00'));
      expect(plan([it], [r]).single.key, plan([it], [r]).single.key);
    });

    test('TX39 the key names item, occurrence, slot, reminder and repeat', () {
      expect(
        notificationKey(
          'i1',
          d('2026-11-16'),
          slot: 'evening',
          reminderId: 'r1',
          repeat: 2,
        ),
        'i1|2026-11-16|evening|r1|2',
      );
      expect(
        notificationKey('i1', d('2026-11-16'), reminderId: 'r1'),
        'i1|2026-11-16|-|r1|0',
      );
    });

    test('TX39 the numeric id is deterministic, positive and 31-bit', () {
      final id = notificationIdFor('i1|2026-11-16|-|r1|0');
      expect(id, notificationIdFor('i1|2026-11-16|-|r1|0'));
      expect(id, isNot(notificationIdFor('i1|2026-11-17|-|r1|0')));
      expect(id, inInclusiveRange(0, 0x7FFFFFFF));
    });

    test('TX39 the id of a planned notification matches its key', () {
      final it = itemOn(daily());
      final p = plan([it], [reminder(it, const AtTime('09:00'))]).single;
      expect(p.id, notificationIdFor(p.key));
    });

    test('crc32 matches the known check value', () {
      expect(crc32('123456789'), 0xCBF43926);
      expect(crc32(''), 0);
      expect(crc32('é'), crc32('é'));
    });
  });

  group('reconcile (TX40)', () {
    PlannedNotification planned(String key, DateTime at) => PlannedNotification(
      key: key,
      id: notificationIdFor(key),
      itemId: 'i',
      reminderId: 'r',
      occurrenceKey: d('2026-11-16'),
      scheduledFor: at,
      title: 't',
      schedule: const Schedule(AsNeeded()),
    );

    ScheduledNotification sched(PlannedNotification p) =>
        ScheduledNotification.of(p);

    test('TX40 an identical plan changes nothing', () {
      final a = planned('a', DateTime.utc(2026, 11, 16, 9));
      final diff = diffPlan(ReminderPlan(notifications: [a], now: now), [
        sched(a),
      ]);
      expect(diff.toSchedule, isEmpty);
      expect(diff.toCancel, isEmpty);
      expect(diff.unchanged, 1);
    });

    test('TX40 a new notification is scheduled', () {
      final a = planned('a', DateTime.utc(2026, 11, 16, 9));
      final diff = diffPlan(
        ReminderPlan(notifications: [a], now: now),
        const [],
      );
      expect(diff.toSchedule, [a]);
      expect(diff.toCancel, isEmpty);
    });

    test('TX40 one that is no longer wanted is cancelled', () {
      final a = planned('a', DateTime.utc(2026, 11, 16, 9));
      final diff = diffPlan(ReminderPlan(notifications: const [], now: now), [
        sched(a),
      ]);
      expect(diff.toCancel.map((s) => s.key), ['a']);
    });

    test('TX40 a changed time is rescheduled, not cancelled', () {
      final a = planned('a', DateTime.utc(2026, 11, 16, 9));
      final moved = planned('a', DateTime.utc(2026, 11, 16, 10));
      final diff = diffPlan(ReminderPlan(notifications: [moved], now: now), [
        sched(a),
      ]);
      expect(diff.toSchedule, [moved]);
      expect(diff.toCancel, isEmpty);
    });

    test('TX40 a scheduled row round trips through its table row', () {
      final a = planned('i|2026-11-16|-|r|0', DateTime.utc(2026, 11, 16, 9));
      final back = ScheduledNotification.fromRow(sched(a).toRow());
      expect(back.key, a.key);
      expect(back.id, a.id);
      expect(back.scheduledFor, a.scheduledFor);
      expect(back.occurrenceKey, a.occurrenceKey);
    });
  });

  group('T1a a time after midnight, when the day ends later', () {
    // The day of Monday 16 Nov ends at 4 am on Tuesday.
    final late = UserSettings(dayStartHour: 4);
    final it = itemOn(daily('2026-11-01', const ['00:30']));
    final r = reminder(it, const AtSlot('00:30'));

    test('T1a is planned for the next date, at the end of its day', () {
      final next = plan([it], [r], settings: late).single;
      expect(iso(next), '2026-11-17T00:30:00.000Z');
      expect(next.occurrenceKey, d(mon));
      // By then it is still Monday, so Done is for Monday.
      expect(occurredOnFor(next.scheduledFor, 'UTC', zones, late), d(mon));
    });

    test('T1a RM2 doing it that evening stops it', () {
      final next = plan(
        [it],
        [r],
        settings: late,
        entries: [en(EntryOp.complete, itemId: it.id, on: mon)],
      ).single;
      expect(iso(next), '2026-11-18T00:30:00.000Z');
      expect(next.occurrenceKey, d(tue));
    });

    test('T1a a lead is counted from there', () {
      final early = reminder(it, const AtSlot('00:30', offsetMinutes: -60));
      expect(
        iso(plan([it], [early], settings: late).single),
        '2026-11-16T23:30:00.000Z',
      );
    });

    test('T1a the default time and the day before follow it too', () {
      final s = UserSettings(dayStartHour: 4, defaultReminderTime: '01:00');
      expect(
        lands(daily(), const RelativeToDue(0), settings: s),
        '2026-11-17T01:00:00.000Z',
      );
      // Due Wednesday: the day before is Tuesday, which ends on Wednesday.
      expect(
        lands(const Schedule(Weekdays({3})), const DayBefore(), settings: s),
        '2026-11-18T01:00:00.000Z',
      );
    });

    test('T1a from the hour the day starts, times are on the day itself', () {
      for (final time in ['04:00', '23:30']) {
        final item = itemOn(daily('2026-11-01', [time]));
        final next = plan(
          [item],
          [reminder(item, AtSlot(time))],
          settings: late,
          at: DateTime.utc(2026, 11, 16, 3, 59),
        );
        // At 03:59 it is still Sunday, whose 04:00 and 23:30 are past.
        expect(iso(next.single), '2026-11-16T$time:00.000Z');
        expect(next.single.occurrenceKey, d(mon));
      }
    });

    test('T1a after midnight, yesterday is not yet overdue', () {
      final item = itemOn(daily('2026-11-01', const ['23:00']));
      final next = plan(
        [item],
        [reminder(item, const AtSlot('23:00'))],
        settings: late,
        at: DateTime.utc(2026, 11, 17, 1),
        maxPerItem: null,
      );
      // Monday's 23:00 has gone; the next is Tuesday's, once.
      expect(next.first.occurrenceKey, d(tue));
      expect(
        next.where((p) => iso(p) == '2026-11-17T23:00:00.000Z'),
        hasLength(1),
      );
    });
  });

  group('RM5 a shared item\'s times changed by someone else', () {
    Schedule at(List<String> slots) =>
        Schedule(Every(1, EveryUnit.day, d(mon)), slots: slots);

    /// The first day's reminders of an item now on [slots], for a person
    /// whose [mine] were made before.
    List<String> planned(
      List<String> slots,
      List<ReminderRule> mine, {
      ItemMode mode = ItemMode.shared,
    }) {
      final it = item([ver(at(slots))], mode: mode);
      return [
        for (final p in plan(
          [it],
          [for (final (i, r) in mine.indexed) reminder(it, r, id: 'r$i')],
        ))
          '${iso(p)} ${p.slot} ${p.reminderId}',
      ];
    }

    test('RM5 my reminder follows to the new time, with its lead', () {
      expect(planned(['09:00'], const [AtSlot('08:00', offsetMinutes: -15)]), [
        '2026-11-16T08:45:00.000Z 09:00 r0',
      ]);
    });

    test('RM5 a time added is reminded at too, and none twice', () {
      expect(planned(['08:00', '20:00'], const [AtSlot('08:00')]), [
        '2026-11-16T08:00:00.000Z 08:00 r0',
        '2026-11-16T20:00:00.000Z 20:00 r0',
      ]);
    });

    test('RM5 anytime given times: mine comes at each, with its lead', () {
      expect(planned(['08:00', '20:00'], const [RelativeToDue(-15)]), [
        '2026-11-16T07:45:00.000Z 08:00 r0',
        '2026-11-16T19:45:00.000Z 20:00 r0',
      ]);
    });

    test('RM5 made anytime: mine comes once, at the default time', () {
      expect(planned(const [], const [AtSlot('08:00'), AtSlot('20:00')]), [
        '2026-11-16T09:00:00.000Z null r0',
      ]);
    });

    test('RM5 anytime and left so: once, at the default time', () {
      expect(planned(const [], const [RelativeToDue(0)]), [
        '2026-11-16T09:00:00.000Z null r0',
      ]);
    });

    test('RM5 off stays off, and an item of one\'s own is untouched', () {
      expect(planned(['09:00'], const []), isEmpty);
      expect(planned(const [], const []), isEmpty);
      expect(
        planned(['09:00'], const [AtSlot('08:00')], mode: ItemMode.justMe),
        isEmpty,
      );
    });
  });
}
