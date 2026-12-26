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
    test('S2 a new item starts on the first quick pick, every day', () {
      final d = fresh();
      expect(d.quickPicks, hasLength(3));
      expect(d.when.rule, isA<Every>());
      expect(d.schedule.rule, Every(1, EveryUnit.day, today));
      expect(d.tracks.single.measurement.type, MeasureType.boolean);
    });

    test('a preset puts its own schedule first among three picks', () {
      final d = fresh()..pickPreset(presetById('gym')!);
      expect(d.quickPicks.first.sentence, '3 times a week');
      expect(d.quickPicks.map((w) => w.sentence).toSet(), hasLength(3));
      expect(d.name, 'Go to the gym');
      expect(d.colour, 'violet');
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
}
