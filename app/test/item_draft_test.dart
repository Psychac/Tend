import 'package:flutter_test/flutter_test.dart';
import 'package:tend/state/item_draft.dart';
import 'package:tend/words/words.dart';
import 'package:tend_domain/tend_domain.dart';

/// The add screen's rules (UX spec 3.5), without the screen.
void main() {
  final today = LocalDate(2026, 11, 16);
  ItemDraft fresh() => ItemDraft(today: today, name: 'Read');

  Item item({
    required Schedule schedule,
    required List<Track> tracks,
    Policy policy = const Policy(),
  }) => Item(
    id: 'i1',
    name: 'Read',
    timezone: 'UTC',
    createdBy: 'u1',
    createdAt: DateTime.utc(2026, 11),
    colour: 'teal',
    versions: [
      ItemVersion(
        id: 'v1',
        itemId: 'i1',
        effectiveFrom: LocalDate(2026, 11, 1),
        tracks: tracks,
        schedule: schedule,
        policy: policy,
        createdAt: DateTime.utc(2026, 11),
        createdBy: 'u1',
      ),
    ],
  );

  group('schedule', () {
    test('S2 every day is offered, and counted from today', () {
      final d = fresh()..rhythm = Rhythm.daily;
      expect(d.schedule.rule, Every(1, EveryUnit.day, today));
      expect(d.tracks.single.measurement.type, MeasureType.boolean);
    });

    test('a preset fills in its own schedule', () {
      final d = fresh()..pickPreset(presetById('gym')!);
      expect(d.when.sentence, '3 times a week');
      expect(d.name, 'Go to the gym');
      expect(d.preset?.id, 'gym');
    });

    test('6.4 only a one-day schedule keeps several times of day', () {
      final d = fresh()
        ..toggleSlot('morning')
        ..toggleSlot('evening');
      expect(d.shownSlots, ['morning', 'evening']);
      d.when = When(Every(1, EveryUnit.week, today));
      expect(d.shownSlots, ['morning']);
      d.toggleSlot('evening');
      expect(d.shownSlots, ['evening']);
    });

    test('a reminder comes with times of day, unless chosen', () {
      final d = fresh();
      expect(d.shownReminder.on, isFalse);
      d.toggleSlot('morning');
      expect(d.shownReminder.on, isTrue);
      d.reminder = ReminderChoice.off;
      expect(d.shownReminder.on, isFalse);
    });
  });

  group('counting', () {
    test('a checked item due twice a day counts once per time', () {
      final d = fresh()
        ..toggleSlot('morning')
        ..toggleSlot('evening');
      expect(d.tracks.single.target!.value, 2);
      expect(d.policy.slotEvaluation, SlotEvaluation.perSlot);
    });

    test('switching how it is counted starts the target afresh', () {
      final d = fresh()..countBy(HowCounted.time);
      expect(d.target, ItemDraft.startMinutes);
      expect(d.targetStep, ItemDraft.minuteStep);
      expect(d.tracks.single.measurement.type, MeasureType.duration);
      d.countBy(HowCounted.amount);
      expect(d.target, ItemDraft.startCount);
      expect(d.unit, ItemDraft.startAmountUnit);
      expect(d.tracks.single.measurement.unit, 'litres');
    });

    test('an empty unit is saved as "times"', () {
      final d = fresh()
        ..countBy(HowCounted.count)
        ..unit = '  ';
      expect(d.tracks.single.measurement.unit, 'times');
    });

    test('an unchanged quota keeps the track it was loaded with', () {
      final d = fresh()..pickPreset(presetById('gym')!);
      final aggregation = d.tracks.single.target!.aggregation;
      expect(aggregation, Aggregation.distinctDays);
      d.when = const When(PeriodQuota(QuotaPeriod.week), times: 4);
      expect(d.tracks.single.target!.aggregation, isNot(aggregation));
    });
  });

  group('targets that differ by weekday (G3)', () {
    const tue = DateTime.tuesday;
    const sat = DateTime.saturday;
    const sun = DateTime.sunday;
    final everyDay = Every(1, EveryUnit.day, today);

    ItemDraft run() => fresh()
      ..countBy(HowCounted.amount)
      ..unit = 'km'
      ..target = 5;
    Map<int, num> saved(ItemDraft d) => d.tracks.single.target!.dayOverrides;

    ItemDraft editing(
      Map<int, num> byDay, {
      ScheduleRule? rule,
      Policy policy = const Policy(),
    }) => ItemDraft.of(
      item(
        schedule: Schedule(rule ?? everyDay),
        tracks: [amountTrack(5, 'km', byDay: byDay)],
        policy: policy,
      ),
      today: today,
      reminder: null,
    );

    test('G3 an edit of something else keeps the weekday targets', () {
      final track = amountTrack(5, 'km', byDay: {tue: 6, sat: 10});
      final d = editing({sat: 10, tue: 6})..name = 'Run';
      expect(d.tracks.single, track);
      expect(d.targetOn(sat), 10);
      expect(d.targetOn(DateTime.monday), 5);
    });

    test('the usual number moves every day but those with their own', () {
      final d = run()..setTargetOn(sat, 10);
      d.target = 10; // passing Saturday's number does not take it along
      expect(saved(d), isEmpty);
      d.target = 12;
      expect(d.targetOn(tue), 12);
      expect(saved(d), {sat: 10});
    });

    test('a day set to the usual number is an ordinary day again', () {
      final d = run()
        ..setTargetOn(sat, 6)
        ..setTargetOn(sat, 5)
        ..target = 7;
      expect(d.targetOn(sat), 7);
      d
        ..setTargetOn(sat, 10)
        ..sameAsOtherDays(sat);
      expect(saved(d), isEmpty);
    });

    test('G3a a day off leaves the schedule and comes back as usual', () {
      final d = run()
        ..setTargetOn(sun, 8)
        ..takeDayOff(sun);
      expect(d.schedule.rule, const Weekdays({1, 2, 3, 4, 5, 6}));
      expect(saved(d), isEmpty);
      d.putDayBack(sun);
      expect(d.schedule.rule, everyDay);
      expect(d.targetOn(sun), 5);
    });

    test('a day off and back leaves the item\'s own daily rule', () {
      final own = Every(1, EveryUnit.day, LocalDate(2026, 3, 2));
      final d = editing({}, rule: own)
        ..takeDayOff(sun)
        ..putDayBack(sun);
      expect(d.schedule.rule, own);
    });

    test('the last day cannot be taken off', () {
      final d = run()..when = const When(Weekdays({tue}));
      expect(d.canTakeOff(tue), isFalse);
      d.takeDayOff(tue);
      expect(d.daysOn, {tue});
    });

    test('U3 a day off keeps what was chosen for a miss', () {
      final d = editing({}, policy: const Policy(onMiss: OnMiss.overdue))
        ..takeDayOff(sun);
      expect(d.miss, OnMiss.overdue);
    });

    test('G3b other schedules and ticked items have one target', () {
      final d = run()..setTargetOn(sat, 10);
      d.when = When(Every(1, EveryUnit.month, today));
      expect(d.canVaryByDay, isFalse);
      expect(saved(d), isEmpty);
      d.when = const When(Weekdays({tue, sat}));
      expect(saved(d), {sat: 10});
      d.countBy(HowCounted.check);
      expect(d.hasAmounts, isFalse);
      expect(saved(d), isEmpty);
    });

    test('VR1 a day can have a name, counted or only ticked', () {
      final d = fresh()..when = const When(Weekdays({tue, sat}));
      d
        ..setNameOn(sat, ' Long run ')
        ..setNameOn(tue, '  ');
      expect(
        d.schedule.variations,
        const Variations.byWeekday({sat: 'Long run'}),
      );
      expect(d.differs(sat), isTrue);
      expect(d.differs(tue), isFalse);
      d.sameAsOtherDays(sat);
      expect(d.schedule.variations, isNull);
    });

    test('VR1 an edit of something else keeps the names', () {
      final schedule = Schedule(
        everyDay,
        variations: const Variations.byWeekday({sat: 'Long run'}),
      );
      final d = ItemDraft.of(
        item(schedule: schedule, tracks: [Track.check()]),
        today: today,
        reminder: null,
      )..name = 'Run';
      expect(d.variesByDay, isTrue);
      expect(d.schedule, schedule);
      d.takeDayOff(sat);
      d.putDayBack(sat);
      expect(d.schedule.variations, isNull);
    });

    test('same every time saves none, and going back brings them again', () {
      final d = run()
        ..setTargetOn(sat, 10)
        ..setNameOn(sat, 'Long run')
        ..variesByDay = false;
      expect(saved(d), isEmpty);
      expect(d.schedule.variations, isNull);
      d.variesByDay = true;
      expect(saved(d), {sat: 10});
      expect(d.ownNames, {sat: 'Long run'});
    });

    test('S9 an uneven day has the item judged on its total', () {
      final d = run()
        ..target = 4
        ..toggleSlot('morning')
        ..toggleSlot('evening');
      expect(d.policy.slotEvaluation, SlotEvaluation.perSlot);
      d.setTargetOn(sat, 5);
      expect(d.policy.slotEvaluation, SlotEvaluation.total);
    });
  });

  group('if you miss one (U3, U6, D1)', () {
    test('a daily item counts as missed and keeps a streak by default', () {
      final d = fresh();
      expect(d.missApplies, isTrue);
      expect(d.miss, OnMiss.fail);
      expect(d.policy.onMiss, OnMiss.fail);
      expect(d.policy.trackStreak, isTrue);
      expect(d.waits, isFalse);
    });

    test('a monthly item waits by default', () {
      final d = fresh()..when = When(Every(1, EveryUnit.month, today));
      expect(d.miss, OnMiss.overdue);
      expect(d.waits, isTrue);
    });

    test('a choice belongs to its schedule: another one gets its default', () {
      final d = fresh()..miss = OnMiss.overdue;
      expect(d.miss, OnMiss.overdue);
      d.when = When(Every(1, EveryUnit.week, today));
      expect(d.miss, OnMiss.fail);
    });

    test('QS79 "If you miss one" follows the domain for every kind', () {
      for (final rule in [
        const OneTime(),
        const AfterCompletion(1, EveryUnit.week),
        const AsNeeded(),
        Every(1, EveryUnit.day, today),
        const PeriodQuota(QuotaPeriod.week),
      ]) {
        final d = fresh()..when = When(rule);
        expect(d.missApplies, !alwaysWaits(rule), reason: '$rule');
      }
    });

    test('a one-off always waits and saves no choice', () {
      final d = fresh()..when = const When(OneTime());
      expect(d.missApplies, isFalse);
      expect(d.waits, isTrue);
      expect(d.policy.onMiss, isNull);
    });
  });

  group('grace and pauses', () {
    test('P1 no grace chosen saves none, and shows the default', () {
      final d = fresh();
      expect(d.policy.graceDays, isNull);
      expect(d.shownGrace, d.defaultGrace);
      d.grace = 3;
      expect(d.policy.graceDays, 3);
    });

    test('L2b while paused is kept in the policy', () {
      final d = fresh()..pauseLateness = PauseLateness.keepsDeadline;
      expect(d.policy.pauseLateness, PauseLateness.keepsDeadline);
    });
  });

  group('editing', () {
    test('an edit loads what the item has', () {
      final d = ItemDraft.of(
        item(
          schedule: Schedule(Every(1, EveryUnit.day, today), slots: ['20:00']),
          tracks: [amountTrack(2, 'litres')],
          policy: const Policy(onMiss: OnMiss.overdue, graceDays: 1),
        ),
        today: today,
        reminder: const ReminderChoice(lead: ReminderLead.quarterBefore),
      );
      expect(d.name, 'Read');
      expect(d.colour, 'teal');
      expect(d.howCounted, HowCounted.amount);
      expect(d.target, 2);
      expect(d.unit, 'litres');
      expect(d.shownSlots, ['20:00']);
      expect(d.miss, OnMiss.overdue);
      expect(d.grace, 1);
      expect(d.shownReminder.lead, ReminderLead.quarterBefore);
    });

    test('an edit with no times and no reminder gets one with times', () {
      final d = ItemDraft.of(
        item(
          schedule: Schedule(Every(1, EveryUnit.day, today)),
          tracks: [Track.check()],
        ),
        today: today,
        reminder: ReminderChoice.off,
      );
      expect(d.shownReminder.on, isFalse);
      d.toggleSlot('morning');
      expect(d.shownReminder.on, isTrue);
    });
  });

  test('edit tells the listeners', () {
    final d = fresh();
    var heard = 0;
    d
      ..addListener(() => heard++)
      ..edit((d) => d.grace = 1);
    expect(heard, 1);
  });

  // Things people do halfway through: change their mind, type over what they
  // tapped, or leave something half done (rule 28, AV6a).
  group('the last thing done wins', () {
    ItemDraft typed(String text) => ItemDraft(today: today, name: text);
    void type(ItemDraft d, String text) => d.edit((d) => d.typeName(text));

    test('AV6a a schedule typed after a change by hand replaces it', () {
      final d = typed('Water plants')
        ..edit((d) => d.every(15, EveryUnit.day, fromLast: true));
      expect(d.when.rule, const AfterCompletion(15, EveryUnit.day));
      type(d, 'Water plants every 5 days');
      expect(d.when.rule, const AfterCompletion(5, EveryUnit.day));
      expect(d.name, 'Water plants');
    });

    test('AV6a a change by hand outlasts the rest of the name', () {
      final d = typed('Water plants')
        ..edit((d) => d.every(15, EveryUnit.day, fromLast: true));
      type(d, 'Water plants on the balcony');
      expect(d.when.rule, const AfterCompletion(15, EveryUnit.day));
    });

    test('AV6a changing one part leaves what was typed', () {
      final d = typed('Gym every mon and fri')
        ..edit((d) => d.toggleSlot('morning'));
      expect(d.when.rule, const Weekdays({1, 5}));
      expect(d.shownSlots, ['morning']);
      expect(d.isSaid(SetupPart.time), isTrue);
    });

    test('a limit and back keeps the schedule', () {
      final d = typed('Water plants')
        ..edit((d) => d.every(9, EveryUnit.day, fromLast: true))
        ..edit((d) => d.pickKind(HabitKind.limit))
        ..edit((d) => d.pickKind(HabitKind.build));
      expect(d.when.rule, const AfterCompletion(9, EveryUnit.day));
    });

    test('AV6a a limit picked by hand asks for its number', () {
      final d = typed('Snacks')..edit((d) => d.pickKind(HabitKind.limit));
      expect(d.limitKnown, isFalse);
      d.edit((d) => d.allow(3));
      expect(d.limitKnown, isTrue);
      expect(d.tracks.single.target!.value, 3);
    });

    test('using all the words keeps what they set up', () {
      final d = typed('Gym every monday')..edit((d) => d.useAllWords());
      expect(d.name, 'Gym every monday');
      expect(d.when.rule, const Weekdays({1}));
    });

    test('another known name brings its own rhythm', () {
      final d = typed('Water plants');
      final plants = d.when.rule;
      type(d, 'Change bedsheets');
      expect(d.when.rule, isNot(plants));
    });
  });

  group('CH1a when it was last done', () {
    test('the next one follows from it, and is never in the past', () {
      final d = ItemDraft(today: today, name: 'Water plants')
        ..every(14, EveryUnit.day, fromLast: true)
        ..lastDone = today.addDays(-4);
      expect(d.firstDay(const []), today.addDays(10));
      d.lastDone = today.addDays(-60);
      expect(d.firstDay(const []), today);
    });

    test('a rhythm on fixed dates lets go of it', () {
      final d = ItemDraft(today: today, name: 'Water plants')
        ..every(14, EveryUnit.day, fromLast: true)
        ..lastDone = today.addDays(-4)
        ..every(14, EveryUnit.day, fromLast: false);
      expect(d.lastDone, isNull);
    });
  });

  test('yearly in a month too short for the day takes its last day', () {
    final d = fresh()
      ..rhythm = Rhythm.yearly
      ..yearlyOn(1, 31)
      ..yearlyOn(2, 31);
    expect(d.when.rule, const YearDates([YearDate(2, 29)]));
  });
}
