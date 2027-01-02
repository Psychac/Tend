import 'dart:convert';

import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

import 'support/fixtures.dart' show d, en, itemOn, ver;

final t0 = DateTime.utc(2026, 11, 19, 8, 30, 0, 123);

/// A version of i1 from 19 Nov.
ItemVersion version({
  Schedule schedule = const Schedule(AsNeeded()),
  Policy policy = const Policy(),
  Map<String, Object?>? extra,
}) => ItemVersion(
  id: 'v1',
  itemId: 'i1',
  effectiveFrom: d('2026-11-19'),
  tracks: [Track.check()],
  schedule: schedule,
  policy: policy,
  extra: extra,
  createdAt: t0,
  createdBy: 'u1',
);

/// A reminder at 07:30.
Reminder reminder({
  bool onlyIfUnmet = true,
  ReminderRepeat? repeat,
  ReminderSnooze? snooze,
}) => Reminder(
  id: 'r',
  itemId: 'i',
  rule: const AtTime('07:30'),
  onlyIfUnmet: onlyIfUnmet,
  repeat: repeat,
  snooze: snooze,
  updatedAt: t0,
);

Schedule roundTrip(Schedule s) => Schedule.fromJson(
  jsonDecode(jsonEncode(s.toJson())) as Map<String, Object?>,
);

void main() {
  test('QS76 the week start and its grid never disagree', () {
    var s = UserSettings();
    for (final (start, on) in [
      (DateTime.sunday, '2026-11-17'),
      (DateTime.saturday, '2026-12-02'),
      (DateTime.monday, '2027-01-12'),
    ]) {
      s = s.withWeekStart(start, d(on)).copyWith(dayStartHour: 4);
      expect(s.weekStart, start);
      expect(s.weekGrid.weekStartOn(d('2028-01-01')), start);
      // Weeks before the first change keep the first start.
      expect(s.weekGrid.weekStartOn(d('2026-11-01')), DateTime.monday);
      final again = UserSettings.fromKeyValues(s.toKeyValues());
      expect(again, s);
      expect(again.weekGrid.weekStartOn(d('2026-11-01')), DateTime.monday);
    }
  });

  group('instants (TX14)', () {
    test('TX14 format is UTC text with milliseconds and a Z', () {
      expect(formatInstant(t0), '2026-11-19T08:30:00.123Z');
      expect(
        formatInstant(DateTime.utc(2026, 1, 2)),
        '2026-01-02T00:00:00.000Z',
      );
    });

    test('TX14 a local DateTime is written as the same UTC instant', () {
      final local = DateTime.fromMillisecondsSinceEpoch(
        t0.millisecondsSinceEpoch,
      );
      expect(formatInstant(local), '2026-11-19T08:30:00.123Z');
    });

    test('TX14 microseconds are dropped, so text order equals time order', () {
      final precise = DateTime.utc(2026, 11, 19, 8, 30, 0, 123, 999);
      expect(formatInstant(precise), '2026-11-19T08:30:00.123Z');
    });

    test('TX14 parse round trips and rejects text without a Z', () {
      expect(parseInstant(formatInstant(t0)), t0);
      expect(
        () => parseInstant('2026-11-19T08:30:00.123'),
        throwsFormatException,
      );
      expect(
        () => parseInstant('2026-11-19T08:30:00+05:30'),
        throwsFormatException,
      );
    });
  });

  group('settings (4.5, 4.6)', () {
    test('ST defaults: zone is the device, day starts at 0, Monday, 5 min', () {
      final s = UserSettings();
      expect(s.homeTimezone, isNull);
      expect(s.dayStartHour, 0);
      expect(s.weekStart, DateTime.monday);
      expect(s.reminders, isTrue);
      expect(s.futureTolerance, const Duration(minutes: 5)); // E7
      expect(s.oneOffLeadDays, 7); // DV1
    });

    test('ST key values round trip', () {
      final s = UserSettings(
        homeTimezone: 'Asia/Kolkata',
        dayStartHour: 4,
        weekStart: DateTime.sunday,
        futureTolerance: const Duration(minutes: 10),
        oneOffLeadDays: 3,
        reminders: false,
        morningTime: '07:00',
        afternoonTime: '14:00',
        eveningTime: '20:00',
        afternoonStartHour: 11,
        eveningStartHour: 18,
        dueSoonDays: 3,
        snoozeMinutes: 30,
        undoSeconds: 10,
        suggestRaiseAfter: 0,
        suggestRaiseAfterWeekly: 8,
        suggestRaiseBy: 20,
        raiseNotNow: {'i1': d('2026-11-16'), 'i2': UserSettings.neverAsk},
        suggestShrinkAfter: 0,
        shrinkNotNow: {'i1': d('2026-11-16')},
        rhythmNotNow: {'i1': d('2026-11-16')},
      );
      final back = UserSettings.fromKeyValues(
        jsonDecode(jsonEncode(s.toKeyValues())) as Map<String, Object?>,
      );
      expect(back.toKeyValues(), s.toKeyValues());
    });

    test('ST missing keys default and unknown keys are ignored (TX22)', () {
      final s = UserSettings.fromKeyValues({'dayStartHour': 4, 'future': true});
      expect(s.dayStartHour, 4);
      expect(s.weekStart, DateTime.monday);
      expect(s.reminders, isTrue);
    });

    test('ST out of range values are rejected', () {
      expect(() => UserSettings(dayStartHour: 24), throwsArgumentError);
      expect(() => UserSettings(weekStart: 0), throwsArgumentError);
      expect(() => UserSettings(weekStart: 8), throwsArgumentError);
      expect(() => UserSettings(morningTime: '8am'), throwsArgumentError);
      expect(
        () => UserSettings(afternoonStartHour: 17, eveningStartHour: 17),
        throwsArgumentError,
      );
      expect(() => UserSettings(snoozeMinutes: 0), throwsArgumentError);
      expect(() => UserSettings(undoSeconds: 0), throwsArgumentError);
      expect(() => UserSettings(dueSoonDays: -1), throwsArgumentError);
    });

    test(
      'QS55 the setting table drives keys, defaults, checks and equality',
      () {
        expect(UserSettings.keys, [for (final f in UserSettings.fields) f.key]);
        // Defaults: an empty store reads as the plain constructor.
        expect(UserSettings.fromKeyValues(const {}), UserSettings());
        // Every field's default passes its own check.
        for (final f in UserSettings.fields) {
          expect(f.check?.call(f.defaultValue), isNull, reason: f.key);
        }
        // A round trip keeps every value, and equal settings are ==.
        final s = UserSettings(
          homeTimezone: 'Asia/Kolkata',
          weekStart: DateTime.sunday,
          snoozeMinutes: 15,
          clock24: true,
        );
        final back = UserSettings.fromKeyValues(s.toKeyValues());
        expect(back, s);
        expect(back.hashCode, s.hashCode);
        expect(back == UserSettings(), isFalse);
        // A stored value the table refuses throws, naming the key.
        expect(
          () => UserSettings.fromKeyValues(const {'snoozeMinutes': 0}),
          throwsA(
            isA<ArgumentError>().having((e) => e.name, 'name', 'snoozeMinutes'),
          ),
        );
        expect(
          () => UserSettings.fromKeyValues(const {'morningTime': 'soon'}),
          throwsArgumentError,
        );
      },
    );

    test('ST every stored key is named in UserSettings.keys', () {
      final all =
          UserSettings(
                homeTimezone: 'UTC',
                raiseNotNow: {'i1': d('2026-11-25')},
                shrinkNotNow: {'i1': d('2026-11-25')},
                rhythmNotNow: {'i1': d('2026-11-25')},
              )
              .withWeekStart(DateTime.sunday, d('2026-11-25'))
              .toKeyValues()
              .keys
              .toSet();
      expect(all, UserSettings.keys.toSet());
    });
  });

  group('schedule kinds (6.1, 6.2)', () {
    final rules = <String, ScheduleRule>{
      'every': Every(2, EveryUnit.week, d('2026-11-02')),
      'weekdays': const Weekdays({1, 3, 5}),
      'monthDays': const MonthDays({1, 15, MonthDays.lastDay}),
      'nthWeekday': const NthWeekday(-1, DateTime.friday),
      'yearDates': const YearDates([YearDate(2, 29), YearDate(12, 25)]),
      'specificDates': SpecificDates([d('2026-12-01'), d('2026-12-24')]),
      'periodQuota': const PeriodQuota(QuotaPeriod.week),
      'afterCompletion': const AfterCompletion(3, EveryUnit.month),
      'oneTime': OneTime(d('2026-12-31')),
      'oneTime without a date': const OneTime(),
      'asNeeded': const AsNeeded(),
      'usage': const Usage('meter-1', 10000),
      'triggered': const Triggered('storm'),
      'anyOf': AnyOf([
        const Schedule(Usage('meter-1', 10000)),
        Schedule(Every(12, EveryUnit.month, d('2026-01-01'))),
      ]),
    };

    rules.forEach((name, rule) {
      test('6.1 $name round trips through JSON', () {
        expect(roundTrip(Schedule(rule)), Schedule(rule));
      });
    });

    test('6.1 modifiers round trip: start, end, excluded dates, slots', () {
      final s = Schedule(
        const Weekdays({1, 2}),
        startOn: d('2026-11-01'),
        endOn: d('2027-01-31'),
        excludedDates: [d('2026-12-25')],
        slots: const ['morning', '19:30'],
      );
      final back = roundTrip(s);
      expect(back, s);
      expect(back.slots, ['morning', '19:30']);
      expect(back.excludedDates, [d('2026-12-25')]);
    });

    test('6.1 a schedule with no modifiers writes only its rule', () {
      expect(const Schedule(AsNeeded()).toJson().keys, ['rule']);
    });

    test('6.1 an unknown kind fails loudly', () {
      expect(
        () => ScheduleRule.fromJson({'kind': 'lunar'}),
        throwsFormatException,
      );
    });

    test('6.1 weekday sets compare equal whatever their insertion order', () {
      expect(const Weekdays({5, 1, 3}), const Weekdays({1, 3, 5}));
    });
  });

  group('tracks and targets (5.3, 5.4, 5.5)', () {
    test('M1 a check track is a boolean with an at-least-1 target', () {
      final t = Track.check();
      expect(t.measurement.type, MeasureType.boolean);
      expect(t.target, const Target(Comparator.atLeast, 1));
      expect(t.inputMethod, InputMethod.completeAll);
      expect(t.required, isTrue);
    });

    test('M2 a version holds a list of tracks, each with its own unit', () {
      const minutes = Track(
        id: 'mins',
        measurement: Measurement(MeasureType.duration),
        target: Target(Comparator.atLeast, 1800),
      );
      const pages = Track(
        id: 'pages',
        measurement: Measurement(MeasureType.quantity, unit: 'pages'),
        target: Target(Comparator.atLeast, 10),
        required: false,
      );
      for (final t in [minutes, pages]) {
        expect(Track.fromJson(t.toJson()), t);
      }
    });

    test('G3 weekday overrides round trip with integer keys', () {
      const t = Target(
        Comparator.atLeast,
        20,
        dayOverrides: {DateTime.saturday: 45},
      );
      final back = Target.fromJson(
        jsonDecode(jsonEncode(t.toJson())) as Map<String, Object?>,
      );
      expect(back.dayOverrides, {DateTime.saturday: 45});
      expect(back, t);
    });

    test('G1 a limit is an at-most target', () {
      const t = Target(Comparator.atMost, 2);
      expect(Target.fromJson(t.toJson()).comparator, Comparator.atMost);
    });

    test('G2 distinct days aggregation round trips', () {
      const t = Target(
        Comparator.atLeast,
        3,
        aggregation: Aggregation.distinctDays,
      );
      expect(Target.fromJson(t.toJson()).aggregation, Aggregation.distinctDays);
    });

    test('MV5 the minimum target and label are carried from the start', () {
      const t = Track(
        id: 'run',
        measurement: Measurement(MeasureType.duration),
        target: Target(Comparator.atLeast, 1800),
        minimumTarget: Target(Comparator.atLeast, 300),
        minimumLabel: 'Just put the shoes on',
      );
      final back = Track.fromJson(t.toJson());
      expect(back.minimumTarget, const Target(Comparator.atLeast, 300));
      expect(back.minimumLabel, 'Just put the shoes on');
    });

    test('RT1 a rating track carries its scale and labels', () {
      const m = Measurement(
        MeasureType.rating,
        scaleMin: 1,
        scaleMax: 5,
        scaleLabels: ['Awful', 'Low', 'Okay', 'Good', 'Great'],
      );
      expect(Measurement.fromJson(m.toJson()), m);
    });

    test('RT3 a rating track has no target by default', () {
      const t = Track(id: 'mood', measurement: Measurement(MeasureType.rating));
      expect(Track.fromJson(t.toJson()).target, isNull);
    });

    test('M3 a track is required unless marked optional', () {
      final json = Track.check().toJson()..remove('required');
      expect(Track.fromJson(json).required, isTrue);
    });
  });

  test('QS51 the small shared rules', () {
    final a = en(EntryOp.complete, itemId: 'a');
    final b = en(EntryOp.complete, itemId: 'b');
    final a2 = en(EntryOp.complete, itemId: 'a');
    expect(entriesByItem([a, b, a2]), {
      'a': [a, a2],
      'b': [b],
    });

    PeriodResult skipped(SkipReason r) =>
        PeriodResult(state: PeriodState.skipped, skipReason: r);
    expect(skipped(SkipReason.pause).isSilenced, isTrue);
    expect(skipped(SkipReason.archived).isSilenced, isTrue);
    expect(skipped(SkipReason.user).isSilenced, isFalse);
    expect(const PeriodResult(state: PeriodState.failed).isSilenced, isFalse);

    Pause pause(String? itemId) => Pause(
      id: 'p',
      itemId: itemId,
      from: d('2026-11-01'),
      createdAt: DateTime.utc(2026),
      createdBy: 'u1',
    );
    expect(pause(null).appliesTo('a'), isTrue);
    expect(pause('a').appliesTo('a'), isTrue);
    expect(pause('b').appliesTo('a'), isFalse);

    expect(EveryUnit.month.after(d('2026-01-31'), 1), d('2026-02-28'));
    expect(
      EveryUnit.month.after(d('2026-02-28'), 1, anchorDay: 31),
      d('2026-03-31'),
    );
    expect(EveryUnit.year.after(d('2028-02-29'), 1), d('2029-02-28'));
    expect(EveryUnit.week.nominalDays(2), 14);
  });

  test('QS54 warn-before is a typed, checked field', () {
    const chore = Schedule(AfterCompletion(90, EveryUnit.day));
    final plain = ver(chore);
    expect(plain.warnBefore, isNull);
    final warned = plain.copyWith(extra: plain.extraWithWarnBefore(14));
    expect(warned.warnBefore, 14);
    expect(validateVersion(warned), isEmpty);
    expect(warned.extraWithWarnBefore(null), isEmpty);

    final kept = plain.copyWith(extra: const {'interval': 3});
    expect(kept.extraWithWarnBefore(7), {'interval': 3, 'warnBefore': 7});

    for (final bad in [-1, 2.5, 'soon']) {
      final v = plain.copyWith(extra: {'warnBefore': bad});
      expect(validateVersion(v).map((i) => i.rule), contains('CH2'));
    }
  });

  test(
    'QS54 the day before is its own flag, and snooze honours a reminder',
    () {
      expect(ReminderLead.dayBefore.onDayBefore, isTrue);
      expect(
        [
          for (final l in ReminderLead.values)
            if (l.onDayBefore) l,
        ],
        [ReminderLead.dayBefore],
      );
      final atTime = Reminder(
        id: 'r',
        itemId: 'i1',
        rule: const AtSlot('08:00'),
        updatedAt: DateTime.utc(2026),
      );
      expect(ReminderChoice.of([atTime]).lead, ReminderLead.atTheTime);
      final s = UserSettings(snoozeMinutes: 20);
      expect(snoozeMinutesFor(null, s), 20);
      expect(snoozeMinutesFor(atTime, s), 20);
      final own = Reminder(
        id: 'r',
        itemId: 'i1',
        rule: const AtSlot('08:00'),
        snooze: const ReminderSnooze(minutes: 45),
        updatedAt: DateTime.utc(2026),
      );
      expect(snoozeMinutesFor(own, s), 45);
    },
  );

  group('policy (4.6, 7.1)', () {
    test('QS49 copyWith clears the fields where null means derive', () {
      const p = Policy(
        graceDays: 2,
        strengthHalfLife: 5,
        onMiss: OnMiss.overdue,
        trackStreak: false,
      );
      expect(p.copyWith(graceDays: () => null).graceDays, isNull);
      expect(p.copyWith(strengthHalfLife: () => null).strengthHalfLife, isNull);
      expect(p.copyWith().graceDays, 2);
      final derived = p.withDerivedBehaviour();
      expect(derived.onMiss, isNull);
      expect(derived.trackStreak, isNull);
      expect(derived.graceDays, 2);

      final i = itemOn(const Schedule(Weekdays({3})));
      final noted = i.copyWith(notes: () => 'n', categoryId: () => 'c');
      expect(noted.notes, 'n');
      expect(noted.copyWith(notes: () => null).notes, isNull);
      expect(noted.copyWith(categoryId: () => null).categoryId, isNull);

      final s = UserSettings(homeTimezone: 'Asia/Kolkata');
      expect(s.copyWith(homeTimezone: () => null).homeTimezone, isNull);
    });

    test('QS49 defaultOnMiss ignores a stored choice', () {
      const schedule = Schedule(Weekdays({3}));
      final plain = ver(schedule);
      final chosen = ver(
        schedule,
        policy: const Policy(onMiss: OnMiss.overdue, trackStreak: false),
      );
      final expected = profileFor(Structure.simple, plain).onMiss;
      expect(expected, isNot(OnMiss.overdue));
      expect(defaultOnMiss(Structure.simple, chosen), expected);
    });

    test('4.6 defaults match the settings table', () {
      const p = Policy();
      expect(p.behaviour, Behaviour.build);
      expect(p.partialPolicy, PartialPolicy.neutral); // K3
      expect(p.missTolerance, 1); // K4
      expect(p.slotEvaluation, SlotEvaluation.total); // S8
      expect(p.limitResolution, LimitResolution.confirm); // 7.3
      expect(p.minimumWeight, 0.5); // MV3
      expect(p.habitMaxPeriodDays, 7); // U3
      expect(p.severityBasis, SeverityBasis.daysLate); // S4a
      expect(p.severityThresholds, [1, 3, 7, 14]); // S4a
    });

    test('P1 grace, onMiss and trackStreak are derived unless set', () {
      const p = Policy();
      expect(p.graceDays, isNull);
      expect(p.onMiss, isNull);
      expect(p.trackStreak, isNull);
    });

    test('U3 explicit switches round trip', () {
      const p = Policy(
        behaviour: Behaviour.avoidLimit,
        partialPolicy: PartialPolicy.miss,
        graceDays: 2,
        missTolerance: 2,
        slotEvaluation: SlotEvaluation.perSlot,
        limitResolution: LimitResolution.auto,
        onMiss: OnMiss.overdue,
        trackStreak: false,
        severityBasis: SeverityBasis.occurrences,
        severityThresholds: [1, 2, 4, 8],
      );
      expect(
        Policy.fromJson(
          jsonDecode(jsonEncode(p.toJson())) as Map<String, Object?>,
        ),
        p,
      );
    });

    test('4.6 an empty JSON object decodes to the defaults (TX22)', () {
      expect(Policy.fromJson({}), const Policy());
    });
  });

  group('item and versions (4.1, 4.2)', () {
    final item = Item(
      id: 'i1',
      structure: Structure.simple,
      name: 'Water the plants',
      notes: 'Ferns need less',
      categoryId: 'c1',
      timezone: 'Asia/Kolkata',
      mode: ItemMode.justMe,
      createdBy: 'u1',
      createdAt: t0,
      presetId: 'water-plants',
    );

    test('U1 structure and zone are stored on the item', () {
      final back = Item.fromRow(item.toRow());
      expect(back.structure, Structure.simple);
      expect(back.timezone, 'Asia/Kolkata');
      expect(back.createdAt, t0);
    });

    test('4.1 the mode is stored as just_me, shared or together', () {
      expect(item.toRow()['mode'], 'just_me');
      for (final m in ItemMode.values) {
        expect(ItemMode.fromWire(m.wire), m);
      }
      expect(() => ItemMode.fromWire('everyone'), throwsFormatException);
    });

    test('4.3 the item row has no archived_at: archive is an event', () {
      expect(item.toRow().keys, isNot(contains('archived_at')));
    });

    test('V1 a version round trips through its row', () {
      final v = version(
        schedule: Schedule(Every(1, EveryUnit.week, d('2026-11-19'))),
        policy: const Policy(onMiss: OnMiss.overdue),
        extra: const {'choreIntervalDays': 7},
      );
      final row = v.toRow();
      expect(row['effective_from'], '2026-11-19');
      expect(row['schedule'], isA<String>()); // JSON text (TX16)
      final back = ItemVersion.fromRow(row);
      expect(back.effectiveFrom, d('2026-11-19'));
      expect(back.tracks, [Track.check()]);
      expect(back.schedule, v.schedule);
      expect(back.policy, v.policy);
      expect(back.extra, {'choreIntervalDays': 7});
    });

    test('V1 a version with no extra stores null', () {
      final v = version();
      expect(v.toRow()['extra'], isNull);
      expect(ItemVersion.fromRow(v.toRow()).extra, isNull);
    });

    test('V1 a corrupt JSON column fails loudly rather than loading wrong', () {
      final row = version().toRow()..['tracks'] = '{"not":"a list"}';
      expect(() => ItemVersion.fromRow(row), throwsFormatException);
    });
  });

  group('lifecycle (4.4)', () {
    test('L1 an archive event round trips', () {
      final e = ItemEvent(
        id: 'e1',
        itemId: 'i1',
        kind: ItemEventKind.archive,
        onDate: d('2026-11-20'),
        recordedAt: t0,
        userId: 'u1',
      );
      final back = ItemEvent.fromRow(e.toRow());
      expect(back.kind, ItemEventKind.archive);
      expect(back.onDate, d('2026-11-20'));
    });

    test('L5 goal status kinds are all storable', () {
      for (final k in ItemEventKind.values) {
        final e = ItemEvent(
          id: 'e',
          itemId: 'i',
          kind: k,
          onDate: d('2026-11-20'),
          recordedAt: t0,
          userId: 'u',
        );
        expect(ItemEvent.fromRow(e.toRow()).kind, k);
      }
      expect(
        ItemEventKind.values.map((k) => k.name),
        containsAll([
          'archive',
          'restore',
          'achieved',
          'abandoned',
          'paused',
          'resumed',
        ]),
      );
    });

    Pause pause({LocalDate? to}) => Pause(
      id: 'p1',
      from: d('2026-12-01'),
      to: to,
      createdAt: t0,
      createdBy: 'u1',
    );

    test('L2 a closed pause covers its range inclusively', () {
      final p = pause(to: d('2026-12-05'));
      expect(p.covers(d('2026-11-30')), isFalse);
      expect(p.covers(d('2026-12-01')), isTrue);
      expect(p.covers(d('2026-12-05')), isTrue);
      expect(p.covers(d('2026-12-06')), isFalse);
    });

    test('L2 an open-ended pause covers every day from its start', () {
      final p = pause();
      expect(p.covers(d('2026-11-30')), isFalse);
      expect(p.covers(d('2030-01-01')), isTrue);
    });

    test('L2 a pause with no item applies to all items', () {
      expect(pause().itemId, isNull);
      expect(Pause.fromRow(pause().toRow()).itemId, isNull);
    });

    test('L4 two devices ending the same pause agree on the earliest end', () {
      final open = pause();
      final ab = open.close(d('2026-12-05')).close(d('2026-12-09'));
      final ba = open.close(d('2026-12-09')).close(d('2026-12-05'));
      expect(ab.to, d('2026-12-05'));
      expect(ba.to, d('2026-12-05'));
    });

    test('L4 ending a pause before it starts leaves it covering no days', () {
      final p = pause();
      final off = p.close(p.from.addDays(-1));
      expect(off.covers(p.from), isFalse);
      expect(off.covers(p.from.addDays(-1)), isFalse);
    });

    OccurrenceOverride override(OverrideAction action, [LocalDate? to]) =>
        OccurrenceOverride(
          id: 'o1',
          itemId: 'i1',
          originalPeriodStart: d('2026-12-02'),
          action: action,
          newDate: to,
          createdAt: t0,
          createdBy: 'u1',
        );

    test('6.5 a move override round trips with its new date', () {
      final o = override(OverrideAction.move, d('2026-12-03'));
      final back = OccurrenceOverride.fromRow(o.toRow());
      expect(back.action, OverrideAction.move);
      expect(back.newDate, d('2026-12-03'));
    });

    test('6.5 an exclude override has no new date', () {
      final o = override(OverrideAction.exclude);
      expect(OccurrenceOverride.fromRow(o.toRow()).newDate, isNull);
    });
  });

  group('entries (5.1, 5.2)', () {
    Entry entry({
      String id = 'e1',
      String deviceId = 'd1',
      DateTime? recordedAt,
      EntryOp op = EntryOp.add,
      num? amount = 2,
    }) => Entry(
      id: id,
      userId: 'u1',
      deviceId: deviceId,
      itemId: 'i1',
      op: op,
      amount: amount,
      occurredOn: d('2026-11-19'),
      recordedAt: recordedAt ?? t0,
      tz: 'Asia/Kolkata',
      idempotencyKey: 'key-$id',
    );

    test('5.1 every field round trips through the row', () {
      final e = Entry(
        id: 'e1',
        userId: 'u1',
        deviceId: 'd1',
        itemId: 'i1',
        trackId: 't1',
        subItemId: 's1',
        meterId: 'm1',
        op: EntryOp.reading,
        amount: 12500.5,
        slot: 'evening',
        forPeriod: d('2026-11-16'),
        level: EntryLevel.minimum,
        visibility: EntryVisibility.shared,
        occurredOn: d('2026-11-19'),
        occurredAt: t0,
        recordedAt: t0.add(const Duration(minutes: 1)),
        tz: 'Asia/Kolkata',
        source: EntrySource.timer,
        voids: 'e0',
        supersedes: 'e0',
        timerSessionId: 'ts1',
        blockId: 'b1',
        idempotencyKey: 'k1',
        note: 'felt good',
      );
      final back = Entry.fromRow(e.toRow());
      expect(back.toRow(), e.toRow());
      expect(back.forPeriod, d('2026-11-16'));
      expect(back.level, EntryLevel.minimum);
      expect(back.occurredAt, t0);
    });

    test('5.2 every op round trips, including void', () {
      for (final op in EntryOp.values) {
        expect(Entry.fromRow(entry(op: op).toRow()).op, op);
      }
      expect(entry(op: EntryOp.void_).toRow()['op'], 'void');
    });

    test('5.2 the ops are exactly those in the spec', () {
      expect(EntryOp.values.map((o) => o.wire).toSet(), {
        'add', 'set', 'reading', 'complete', 'skip', 'fail', 'snooze',
        'cancel', 'trigger', 'void', //
      });
    });

    test('5.2 an unknown op fails loudly', () {
      final row = entry().toRow()..['op'] = 'teleport';
      expect(() => Entry.fromRow(row), throwsFormatException);
    });

    test('TX16 amounts are stored as real, whole numbers included', () {
      expect(entry(amount: 3).toRow()['amount'], 3.0);
      expect(entry(amount: 3).toRow()['amount'], isA<double>());
    });

    test('PV1 an entry is private unless marked shared', () {
      expect(entry().visibility, EntryVisibility.private);
      final row = entry().toRow()..remove('visibility');
      expect(Entry.fromRow(row).visibility, EntryVisibility.private);
    });

    test('E1 SY6 entries fold in (recordedAt, id) order; the device never '
        'breaks a tie (SH1)', () {
      final later = entry(
        id: 'a',
        recordedAt: t0.add(const Duration(seconds: 1)),
      );
      final lowDevice = entry(id: 'z', deviceId: 'd0');
      final byId = entry(id: 'b');
      final sorted = [later, byId, lowDevice, entry(id: 'a')]
        ..sort(Entry.compareForFold);
      expect(sorted.map((e) => '${e.deviceId}:${e.id}').toList(), [
        'd1:a', // same instant, lowest id
        'd1:b',
        'd0:z', // same instant: a lower device id does not move it first
        'd1:a', // a second later
      ]);
      expect(sorted.last, same(later));
    });

    test('E1 TX14 the fold order survives a round trip: time counts to the millisecond', () {
      // set 5 then add 1 within one millisecond, ids ordered the other way.
      final set5 = entry(
        id: 'zz',
        recordedAt: t0.add(const Duration(microseconds: 100)),
      );
      final add1 = entry(
        id: 'aa',
        recordedAt: t0.add(const Duration(microseconds: 900)),
      );
      List<String> order(List<Entry> es) => [
        for (final e in [...es]..sort(Entry.compareForFold)) e.id,
      ];
      final inMemory = order([set5, add1]);
      final readBack = order([
        Entry.fromRow(set5.toRow()),
        Entry.fromRow(add1.toRow()),
      ]);
      expect(inMemory, readBack);
    });
  });

  group('reminders (10.1)', () {
    final rules = <String, ReminderRule>{
      'atTime': const AtTime('07:30'),
      'atSlot': const AtSlot('evening'),
      'relativeToDue': const RelativeToDue(-30),
      'dayBefore': const DayBefore('18:00'),
      'onTrigger': const OnTrigger(),
      'whenUntilDue': const WhenUntilDue(500),
    };

    rules.forEach((name, rule) {
      test('10.1 $name round trips through the row', () {
        final r = Reminder(id: 'r1', itemId: 'i1', rule: rule, updatedAt: t0);
        expect(Reminder.fromRow(r.toRow()).rule, rule);
      });
    });

    test('RM2 onlyIfUnmet defaults to true and is stored as 1', () {
      final r = reminder();
      expect(r.onlyIfUnmet, isTrue);
      expect(r.toRow()['only_if_unmet'], 1);
    });

    test('RM2 onlyIfUnmet false is stored as 0 and read back', () {
      final r = reminder(onlyIfUnmet: false);
      expect(r.toRow()['only_if_unmet'], 0);
      expect(Reminder.fromRow(r.toRow()).onlyIfUnmet, isFalse);
    });

    test('RM3 repeat and snooze are stored as JSON or null', () {
      final plain = reminder();
      expect(plain.toRow()['repeat'], isNull);
      expect(plain.toRow()['snooze'], isNull);

      final full = reminder(
        repeat: const ReminderRepeat(everyMinutes: 10, times: 3),
        snooze: const ReminderSnooze(minutes: 15),
      );
      final back = Reminder.fromRow(full.toRow());
      expect(back.repeat, const ReminderRepeat(everyMinutes: 10, times: 3));
      expect(back.snooze, const ReminderSnooze(minutes: 15));
    });
  });

  group('clock (TX5)', () {
    test('TX5 a fixed clock always returns its instant', () {
      final c = FixedClock(t0);
      expect(c.now(), t0);
      expect(c.now(), t0);
    });
  });
}
