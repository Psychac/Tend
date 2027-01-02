import 'dart:io';

import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

import 'support/fixtures.dart';

ItemView view(
  Item it,
  String today, {
  List<Entry> entries = const [],
  List<Pause> pauses = const [],
}) => buildItemView(it, entries: entries, today: d(today), pauses: pauses);

void main() {
  group('QS89 rules the screens used to work out', () {
    test('how late a log was, from its period', () {
      final it = itemOn(daily(), id: 'i1');
      final v = view(it, '2026-11-18', entries: [done('2026-11-17')]);
      expect(daysLateOn(v, d('2026-11-17')), 0);
      expect(daysLateOn(v, d('2026-10-01')), isNull);
      // Weekly from Monday 16 Nov: due on the Monday, done on Wednesday.
      final weekly = itemOn(
        Schedule(Every(1, EveryUnit.week, d(mon))),
        id: 'i1',
        from: mon,
      );
      final late = view(weekly, wed, entries: [done(wed)]);
      expect(daysLateOn(late, d(wed)), 2);
    });

    test('a streak counts in the steps of its schedule', () {
      final a = d('2026-11-01');
      expect(streakUnitOf(Every(1, EveryUnit.day, a)), EveryUnit.day);
      expect(streakUnitOf(Every(1, EveryUnit.month, a)), EveryUnit.month);
      expect(
        streakUnitOf(const PeriodQuota(QuotaPeriod.month)),
        EveryUnit.month,
      );
      expect(streakUnitOf(const MonthDays({1})), EveryUnit.month);
      expect(streakUnitOf(const MonthDays({1, 15})), EveryUnit.day);
      expect(streakUnitOf(const AsNeeded()), isNull);
    });

    test('Everything puts each item in one section', () {
      final paused = itemOn(daily(), id: 'p', name: 'Paused');
      final due = itemOn(daily(), id: 'due', name: 'Due');
      final later = itemOn(
        Schedule(Every(1, EveryUnit.month, d('2026-12-01'))),
        id: 'later',
        name: 'Later',
        from: '2026-12-01',
      );
      final views = [
        for (final i in [paused, due, later]) view(i, wed),
      ];
      final s = everythingSections(
        views,
        today: d(wed),
        grid: WeekGrid.monday,
        isPaused: (i) => i.id == 'p',
      );
      expect(s.keys, EverythingSection.values);
      expect(s[EverythingSection.paused]!.map((v) => v.item.id), ['p']);
      expect(s[EverythingSection.today]!.map((v) => v.item.id), ['due']);
      expect(s[EverythingSection.later]!.map((v) => v.item.id), ['later']);
      expect(s[EverythingSection.finished], isEmpty);
    });

    test('Everything: a week with days to spare is not for today', () {
      final gym = itemOn(
        weekly,
        id: 'gym',
        tracks: [count(3, agg: Aggregation.distinctDays)],
      );
      List<String> today(String on) => everythingSections(
        [view(gym, on)],
        today: d(on),
        grid: WeekGrid.monday,
        isPaused: (_) => false,
      )[EverythingSection.today]!.map((v) => v.item.id).toList();
      expect(today(wed), isEmpty);
      // Three days left for three times.
      expect(today('2026-11-20'), ['gym']);
    });
  });

  test('S9 G3a one uneven weekday makes the item judged on its total', () {
    SlotEvaluation judged(Map<int, num> byDay) => slotEvaluationFor(
      Schedule(
        Every(1, EveryUnit.day, d('2026-11-01')),
        slots: const ['morning', 'evening'],
      ),
      Target(Comparator.atLeast, 4, dayOverrides: byDay),
    );
    expect(judged({6: 6}), SlotEvaluation.perSlot);
    expect(judged({6: 5}), SlotEvaluation.total);
  });

  test('G3b weekday targets are for daily and picked-weekday schedules', () {
    final from = d('2026-11-01');
    expect(weekdaysOf(Every(1, EveryUnit.day, from)), hasLength(7));
    expect(weekdaysOf(const Weekdays({1, 6})), {1, 6});
    for (final rule in <ScheduleRule>[
      Every(2, EveryUnit.day, from),
      Every(1, EveryUnit.week, from),
      const PeriodQuota(QuotaPeriod.week),
      const MonthDays({1}),
      const AfterCompletion(1, EveryUnit.day),
      const OneTime(),
      const AsNeeded(),
    ]) {
      expect(allowsWeekdayTargets(rule), isFalse, reason: '$rule');
    }
  });

  test('QS79 the draft rules live in the domain', () {
    const two = ['morning', 'evening'];
    final daily = Schedule(
      Every(1, EveryUnit.day, d('2026-11-01')),
      slots: two,
    );
    expect(
      slotEvaluationFor(daily, const Target(Comparator.atLeast, 4)),
      SlotEvaluation.perSlot,
    );
    expect(
      slotEvaluationFor(daily, const Target(Comparator.atLeast, 3)),
      SlotEvaluation.total,
    );
    expect(
      slotEvaluationFor(
        const Schedule(PeriodQuota(QuotaPeriod.week), slots: two),
        const Target(Comparator.atLeast, 4),
      ),
      SlotEvaluation.total,
    );
    expect(countTrack(3, unit: 'pages').measurement.type, MeasureType.count);
    expect(minutesTrack(20).measurement.step, 5);
    expect(alwaysWaits(const Usage('odometer', 100)), isTrue);
  });

  test('QS77 an occurrence gives a track its own target or the track\'s', () {
    final track = count(3);
    final plain = Occurrence(
      itemId: 'i1',
      versionId: 'v1',
      periodStart: d('2026-11-16'),
    );
    final changed = Occurrence(
      itemId: 'i1',
      versionId: 'v1',
      periodStart: d('2026-11-16'),
      targets: {'main': const Target(Comparator.atLeast, 5)},
    );
    expect(plain.targetFor(track)!.value, 3);
    expect(changed.targetFor(track)!.value, 5);
  });

  test('QS77 the target lookup is written once', () {
    final again = RegExp(r'targets\[[^\]]+\] \?\?');
    final slips = [
      for (final dir in ['lib', '../../app/lib'])
        for (final f in Directory(dir).listSync(recursive: true))
          if (f is File &&
              f.path.endsWith('.dart') &&
              !f.path.endsWith('occurrences.dart') &&
              again.hasMatch(f.readAsStringSync()))
            f.path,
    ];
    expect(slips, isEmpty);
  });

  test('QS74 a day state is the same rule for both calendars', () {
    DayState at(String day) => dayStateOf(
      d(day),
      itemId: 'i1',
      today: d('2026-11-18'),
      firstStart: d('2026-11-10'),
      done: {d('2026-11-12'), d('2026-11-13')},
      partly: {d('2026-11-13')},
      pauses: [pause('2026-11-14', to: '2026-11-15', itemId: 'i1')],
    );
    expect(at('2026-11-09'), DayState.coming); // before it started
    expect(at('2026-11-11'), DayState.missed);
    expect(at('2026-11-12'), DayState.done);
    expect(at('2026-11-13'), DayState.partly);
    expect(at('2026-11-14'), DayState.paused);
    expect(at('2026-11-18'), DayState.today);
    expect(at('2026-11-20'), DayState.coming);
  });

  test('QS73 a weekly occurrence moved to Thursday shows Thursday', () {
    final moved = Occurrence(
      itemId: 'i1',
      versionId: 'v1',
      periodStart: d('2026-11-16'),
      periodEnd: d('2026-11-22'),
      dueOn: d('2026-11-19'),
    );
    expect(displayDate(moved), d('2026-11-19'));
    final open = Occurrence(
      itemId: 'i1',
      versionId: 'v1',
      periodStart: d('2026-11-16'),
      periodEnd: d('2026-11-22'),
    );
    expect(displayDate(open), d('2026-11-16'));
  });

  group('slots (6.4)', () {
    test('S slot clock', () {
      expect(slotClock('morning'), '08:00');
      expect(slotClock('19:30'), '19:30');
    });

    test(
      'DV1 groups: morning before 12, afternoon to 16:59, evening from 17',
      () {
        expect(groupOfSlot(null), TodayGroup.anytime);
        expect(groupOfSlot('11:59'), TodayGroup.morning);
        expect(groupOfSlot('12:00'), TodayGroup.afternoon);
        expect(groupOfSlot('16:59'), TodayGroup.afternoon);
        expect(groupOfSlot('17:00'), TodayGroup.evening);
        expect(groupOfSlot('evening'), TodayGroup.evening);
      },
    );

    test('6.4 slots are ordered by time with invalid ones dropped', () {
      expect(
        normalizeSlots(['evening', 'bogus', '08:30', 'morning', 'morning']),
        ['morning', '08:30', 'evening'],
      );
    });

    test('X8 day part times and Today groups come from the settings', () {
      final s = UserSettings(
        morningTime: '06:00',
        eveningTime: '16:00',
        afternoonStartHour: 11,
        eveningStartHour: 18,
      );
      expect(slotClock('morning', s), '06:00');
      expect(normalizeSlots(['07:00', 'morning'], s), ['morning', '07:00']);
      // A day part is its own group, whatever time it stands for.
      expect(groupOfSlot('evening', s), TodayGroup.evening);
      expect(groupOfSlot('11:00', s), TodayGroup.afternoon);
      expect(groupOfSlot('17:30', s), TodayGroup.afternoon);
      expect(groupOfSlot('18:00', s), TodayGroup.evening);
    });

    test('6.4 only schedules with one-day periods allow several slots', () {
      expect(allowsManySlots(Every(1, EveryUnit.day, d('2026-11-01'))), isTrue);
      expect(allowsManySlots(const Weekdays({1})), isTrue);
      expect(
        allowsManySlots(Every(2, EveryUnit.day, d('2026-11-01'))),
        isFalse,
      );
      expect(allowsManySlots(const PeriodQuota(QuotaPeriod.week)), isFalse);
      expect(allowsManySlots(const AfterCompletion(1, EveryUnit.day)), isFalse);
    });
  });

  group('item view (11.1)', () {
    test('DV1 a daily habit is due today and open', () {
      final it = itemOn(daily());
      final v = view(it, '2026-11-16');
      expect(v.isDue, isTrue);
      expect(v.result!.state, PeriodState.open);
    });

    test('DV1 done today means nothing is due', () {
      final it = itemOn(daily());
      final v = view(
        it,
        '2026-11-16',
        entries: [en(EntryOp.complete, itemId: it.id)],
      );
      expect(v.isDue, isFalse);
      expect(v.lastDone, d('2026-11-16'));
    });

    test('K1 a streak counts completed days', () {
      final it = itemOn(daily());
      final es = [
        en(EntryOp.complete, itemId: it.id, on: '2026-11-14'),
        en(EntryOp.complete, itemId: it.id, on: '2026-11-15'),
        en(EntryOp.complete, itemId: it.id, on: '2026-11-16'),
      ];
      final v = view(it, '2026-11-16', entries: es);
      expect(v.streak.current, 3);
      expect(v.streak.best, 3);
    });

    test('K6 a chore keeps no streak', () {
      final it = itemOn(const Schedule(AfterCompletion(1, EveryUnit.week)));
      final v = view(
        it,
        '2026-11-16',
        entries: [en(EntryOp.complete, itemId: it.id, on: '2026-11-02')],
      );
      expect(v.streak.current, 0);
      expect(v.streak.best, 0);
    });

    test('UX 3.2 when nothing is open the next due date is found', () {
      final it = itemOn(const Schedule(Weekdays({1})));
      // 17 Nov is a Tuesday; the next Monday is 23 Nov.
      final v = view(it, '2026-11-17');
      expect(v.isDue, isFalse);
      expect(v.nextDue, d('2026-11-23'));
    });

    test('UX 3.2 nextDates lists the coming dates', () {
      final it = itemOn(const Schedule(Weekdays({1})));
      final v = view(it, '2026-11-17');
      expect(nextDates(v, count: 3), [
        d('2026-11-23'),
        d('2026-11-30'),
        d('2026-12-07'),
      ]);
    });

    test('UX 3.2 nextDates puts the open occurrence first', () {
      final it = itemOn(daily());
      final v = view(it, '2026-11-16');
      expect(nextDates(v, count: 3), [
        d('2026-11-16'),
        d('2026-11-17'),
        d('2026-11-18'),
      ]);
    });

    test('DV2 F12 nextDates follows the week start setting', () {
      final it = itemOn(
        const Schedule(PeriodQuota(QuotaPeriod.week)),
        tracks: [count(3)],
        from: '2026-11-15',
      );
      final s = UserSettings(weekStart: DateTime.sunday);
      final v = buildItemView(
        it,
        entries: const [],
        today: d('2026-11-26'),
        settings: s,
      );
      // Weeks run Sunday to Saturday and are due on Saturday.
      expect(nextDates(v, count: 3, settings: s), [
        d('2026-11-28'),
        d('2026-12-05'),
        d('2026-12-12'),
      ]);
    });

    test('QS58 a yearly date is found past the first look-ahead', () {
      final it = itemOn(
        const Schedule(YearDates([YearDate(12, 1)])),
        from: '2026-01-01',
      );
      final v = view(it, '2026-01-10');
      expect(nextDates(v, count: 3), [
        d('2026-12-01'),
        d('2027-12-01'),
        d('2028-12-01'),
      ]);
    });

    test('QS58 an ended schedule has no next dates', () {
      final it = itemOn(
        Schedule(const Weekdays({1, 3, 5}), endOn: d('2026-11-15')),
        from: '2026-11-01',
      );
      expect(nextDates(view(it, '2026-11-20')), isEmpty);
      final ending = itemOn(
        Schedule(const Weekdays({1, 3, 5}), endOn: d('2026-11-25')),
        from: '2026-11-01',
      );
      // Friday 20 Nov is open today, so it comes first.
      expect(nextDates(view(ending, '2026-11-20')), [
        d('2026-11-20'),
        d('2026-11-23'),
        d('2026-11-25'),
      ]);
    });

    test('QS58 a long chore chain counts from the last time done', () {
      final it = itemOn(
        const Schedule(AfterCompletion(1, EveryUnit.week)),
        from: '2024-01-01',
      );
      // Done every three days for two and a half years: each restarts the
      // week (S6), so it was never late, and the next is a week after the
      // last.
      final es = [
        for (var i = 0; i < 300; i++)
          en(
            EntryOp.complete,
            itemId: it.id,
            on: d('2024-01-01').addDays(3 * i).toIso(),
          ),
      ];
      final last = d('2024-01-01').addDays(3 * 299);
      final v = view(it, last.toIso(), entries: es);
      expect(v.nextDue, last.addDays(7));
      expect(v.isOverdue, isFalse);
    });

    test('QS64 an overdue chore projects on from today', () {
      final it = itemOn(
        const Schedule(AfterCompletion(1, EveryUnit.week)),
        from: '2026-11-01',
      );
      final v = view(
        it,
        '2026-11-30',
        entries: [done('2026-11-01', itemId: it.id)],
      );
      // Due 8 Nov and still open, so it comes first; then weekly from today.
      expect(nextDates(v), [
        d('2026-11-08'),
        d('2026-12-07'),
        d('2026-12-14'),
        d('2026-12-21'),
        d('2026-12-28'),
      ]);
    });

    test('DV2 F12 QS48 a chore projects on from its own log', () {
      final it = itemOn(
        const Schedule(AfterCompletion(2, EveryUnit.week)),
        from: '2026-11-01',
      );
      final es = [en(EntryOp.complete, itemId: it.id, on: '2026-11-20')];
      final v = view(it, '2026-11-26', entries: es);
      expect(v.nextDue, d('2026-12-04'));
      expect(nextDates(v, count: 3), [
        d('2026-12-04'),
        d('2026-12-18'),
        d('2027-01-01'),
      ]);
    });

    test('DV2 F12 a moved occurrence shows on its new date', () {
      final it = itemOn(const Schedule(Weekdays({3})), from: '2026-11-01');
      final move = overrideOf('2026-12-02', to: '2026-12-03', itemId: it.id);
      final v = buildItemView(
        it,
        entries: const [],
        today: d('2026-11-26'),
        overrides: [move],
      );
      expect(nextDates(v, count: 2, overrides: [move]), [
        d('2026-12-03'),
        d('2026-12-09'),
      ]);
    });

    test('DV2 F20 an open-ended pause shows no next date', () {
      final it = itemOn(const Schedule(Weekdays({1})));
      final p = pause('2026-11-01', itemId: it.id);
      expect(view(it, '2026-11-17', pauses: [p]).nextDue, isNull);
    });

    test('DV2 F20 a dated pause skips the dates it covers', () {
      final it = itemOn(const Schedule(Weekdays({1})));
      final p = pause('2026-11-20', to: '2026-11-30', itemId: it.id);
      expect(view(it, '2026-11-17', pauses: [p]).nextDue, d('2026-12-07'));
    });

    test('L1 an archived item is flagged', () {
      final ev = archived('2026-11-10', itemId: 'x');
      final it = itemOn(daily(), events: [ev]);
      expect(view(it, '2026-11-16').archived, isTrue);
    });

    test('UX 3.2 a finished one-off is marked done', () {
      final it = itemOn(Schedule(OneTime(d('2026-11-20'))));
      final v = view(
        it,
        '2026-11-16',
        entries: [en(EntryOp.complete, itemId: it.id)],
      );
      expect(v.done, isTrue);
    });

    test('V2 an item that has not started yet shows its first version', () {
      final it = itemOn(daily(), from: '2026-12-01');
      final v = view(it, '2026-11-16');
      expect(v.version, it.versions.first);
      expect(v.isDue, isFalse);
    });

    test(
      'TK6 overdue occurrences collapse into one count and a since date',
      () {
        final it = itemOn(
          daily(),
          policy: const Policy(onMiss: OnMiss.overdue),
        );
        final v = view(it, '2026-11-16');
        expect(
          v.overdueCount,
          15,
        ); // 1 Nov to 15 Nov are overdue; 16 Nov is due today
        expect(v.overdueSince, d('2026-11-01'));
        expect(v.severity, Severity.critical);
      },
    );
  });

  group('Today (DV1)', () {
    List<TodayRow> today(
      List<Item> items,
      String day, {
      List<Entry> entries = const [],
      List<Pause> pauses = const [],
      UserSettings? settings,
    }) => buildToday(
      items,
      entries: entries,
      today: d(day),
      pauses: pauses,
      settings: settings,
    );

    test('DV1 a due item is one row; a done item has none', () {
      final a = itemOn(daily(), name: 'A');
      final b = itemOn(daily(), name: 'B');
      final rows = today(
        [a, b],
        '2026-11-16',
        entries: [en(EntryOp.complete, itemId: b.id)],
      );
      expect(rows.map((r) => r.view.item.name), ['A']);
    });

    group('done today stays (DV1a)', () {
      List<TodayRow> withDone(List<Item> items, List<Entry> entries) =>
          buildToday(
            items,
            entries: entries,
            today: d('2026-11-16'),
            includeDoneToday: true,
          );

      test('DV1a a thing done today comes back as a done row', () {
        final a = itemOn(daily(), name: 'A');
        final b = itemOn(daily(), name: 'B');
        final done = en(EntryOp.complete, itemId: b.id);
        final rows = withDone([a, b], [done]);
        expect(rows.map((r) => (r.view.item.name, r.isDone)), [
          ('A', false),
          ('B', true),
        ]);
        expect(rows.last.doneEntry?.id, done.id);
      });

      test('DV1a the done row sits in its part of the day', () {
        final m = itemOn(
          Schedule(
            Every(1, EveryUnit.day, d('2026-11-01')),
            slots: ['evening'],
          ),
        );
        final rows = withDone([m], [en(EntryOp.complete, itemId: m.id)]);
        expect(rows.single.group, TodayGroup.evening);
      });

      test('DV1a undone, logged for another day, or off: no done row', () {
        final a = itemOn(daily(), name: 'A');
        final b = itemOn(daily(), name: 'B');
        final c = itemOn(daily(), name: 'C');
        final undone = en(EntryOp.complete, itemId: a.id);
        final voiding = en(EntryOp.void_, itemId: a.id, voids: undone.id);
        final rows = withDone(
          [a, b, c],
          [
            undone,
            voiding,
            en(EntryOp.complete, itemId: b.id, on: '2026-11-15'),
            en(EntryOp.complete, itemId: b.id),
            en(EntryOp.skip, itemId: c.id),
          ],
        );
        expect(rows.map((r) => (r.view.item.name, r.isDone)), [
          ('A', false),
          ('B', true),
        ]);
      });

      test('DV1a a count still under target is a row to do, not done', () {
        final w = itemOn(daily(), tracks: [count(8)]);
        final rows = withDone([w], [en(EntryOp.add, itemId: w.id, amount: 3)]);
        expect(rows.single.isDone, isFalse);
      });

      test('DV1a each time of day ticked stays, and is its own undo', () {
        final it = itemOn(
          Schedule(
            Every(1, EveryUnit.day, d('2026-11-01')),
            slots: const ['morning', 'evening'],
          ),
          tracks: [count(2)],
          policy: const Policy(slotEvaluation: SlotEvaluation.perSlot),
        );
        Entry at(String slot) =>
            en(EntryOp.add, itemId: it.id, amount: 1, slot: slot);
        final first = at('morning');
        var rows = withDone([it], [first]);
        expect(rows.map((r) => (r.slot, r.isDone)), [
          ('morning', true),
          ('evening', false),
        ]);
        expect(rows.first.doneEntry?.id, first.id);
        rows = withDone([it], [first, at('evening')]);
        expect(rows.map((r) => (r.slot, r.isDone)), [
          ('morning', true),
          ('evening', true),
        ]);
      });

      test('DV1a one of "3 times a week" is done for today', () {
        final gym = itemOn(
          const Schedule(PeriodQuota(QuotaPeriod.week)),
          tracks: [count(3)],
          from: '2026-11-16',
        );
        final went = en(EntryOp.add, itemId: gym.id, amount: 1);
        expect(withDone([gym], [went]).single.doneEntry?.id, went.id);
        final before = en(
          EntryOp.add,
          itemId: gym.id,
          amount: 1,
          on: '2026-11-15',
        );
        expect(withDone([gym], [before]).single.isDone, isFalse);
      });

      test('DV1a off by default, so DV1 is unchanged', () {
        final a = itemOn(daily());
        expect(
          buildToday(
            [a],
            entries: [en(EntryOp.complete, itemId: a.id)],
            today: d('2026-11-16'),
          ),
          isEmpty,
        );
      });
    });

    group('sections (DV1b)', () {
      TodaySection at(
        Item it,
        String clock, {
        String day = '2026-11-16',
        List<Entry> entries = const [],
      }) => sectionOf(
        buildToday(
          [it],
          entries: entries,
          today: d(day),
          includeDoneToday: true,
        ).single,
        minutesOfClock(clock),
      );
      Item slot(String s) => itemOn(
        Schedule(Every(1, EveryUnit.day, d('2026-11-01')), slots: [s]),
      );

      test('DV1b a part of the day is for later until it starts', () {
        expect(at(itemOn(daily()), '08:00'), TodaySection.now);
        expect(at(slot('morning'), '06:00'), TodaySection.now);
        expect(at(slot('morning'), '20:00'), TodaySection.now);
        expect(at(slot('evening'), '16:59'), TodaySection.later);
        expect(at(slot('evening'), '17:00'), TodaySection.now);
      });

      test('DV1b a clock time is for now from an hour before', () {
        expect(at(slot('21:00'), '19:59'), TodaySection.later);
        expect(at(slot('21:00'), '20:00'), TodaySection.now);
      });

      test('DV1b after midnight the evening is still now', () {
        final row = buildToday(
          [slot('evening')],
          entries: const [],
          today: d('2026-11-16'),
        ).single;
        expect(sectionOf(row, 24 * 60 + 30), TodaySection.now);
      });

      test('DV1b "3 times a week" has days to spare until it has not', () {
        final gym = itemOn(
          const Schedule(PeriodQuota(QuotaPeriod.week)),
          tracks: [count(3)],
          from: '2026-11-16',
        );
        // Three times in seven days, then three in the last three.
        expect(at(gym, '09:00'), TodaySection.anyDay);
        expect(at(gym, '09:00', day: '2026-11-19'), TodaySection.anyDay);
        expect(at(gym, '09:00', day: '2026-11-20'), TodaySection.now);
        // Ticking it does not move it.
        final went = en(
          EntryOp.add,
          itemId: gym.id,
          amount: 1,
          on: '2026-11-20',
        );
        expect(
          at(gym, '09:00', day: '2026-11-20', entries: [went]),
          TodaySection.now,
        );
      });

      test('DV1b a one-off is for now from the day it is due', () {
        final bill = itemOn(Schedule(OneTime(d('2026-11-18'))));
        expect(at(bill, '09:00'), TodaySection.anyDay);
        expect(at(bill, '09:00', day: '2026-11-18'), TodaySection.now);
        expect(
          at(itemOn(const Schedule(OneTime())), '09:00'),
          TodaySection.now,
        );
      });
    });

    test('DV1 groups: overdue, morning, afternoon, evening, anytime', () {
      Schedule at(List<String> slots) =>
          Schedule(Every(1, EveryUnit.day, d('2026-11-01')), slots: slots);
      final anytime = itemOn(daily(), name: 'Anytime');
      final morning = itemOn(at(['morning']), name: 'Morning');
      final afternoon = itemOn(at(['14:00']), name: 'Afternoon');
      final evening = itemOn(at(['evening']), name: 'Evening');
      final overdue = itemOn(
        daily(),
        name: 'Overdue',
        policy: const Policy(onMiss: OnMiss.overdue),
        from: '2026-11-10',
      );
      final rows = today([
        anytime,
        evening,
        afternoon,
        morning,
        overdue,
      ], '2026-11-16');
      expect(rows.map((r) => r.view.item.name), [
        'Overdue',
        'Morning',
        'Afternoon',
        'Evening',
        'Anytime',
      ]);
      expect(rows.first.group, TodayGroup.overdue);
    });

    test('DV1 within a group rows sort by time then name', () {
      Schedule at(String s) =>
          Schedule(Every(1, EveryUnit.day, d('2026-11-01')), slots: [s]);
      final b = itemOn(at('09:00'), name: 'b');
      final a = itemOn(at('09:00'), name: 'A');
      final early = itemOn(at('07:30'), name: 'z');
      final rows = today([b, a, early], '2026-11-16');
      expect(rows.map((r) => r.view.item.name), ['z', 'A', 'b']);
    });

    test('DV1 an item due twice a day has a row per open slot', () {
      final it = itemOn(
        Schedule(
          Every(1, EveryUnit.day, d('2026-11-01')),
          slots: const ['morning', 'evening'],
        ),
        tracks: [count(2)],
      );
      var rows = today([it], '2026-11-16');
      expect(rows.map((r) => r.slot), ['morning', 'evening']);
      expect(rows.map((r) => r.group), [
        TodayGroup.morning,
        TodayGroup.evening,
      ]);

      rows = today(
        [it],
        '2026-11-16',
        entries: [en(EntryOp.add, itemId: it.id, amount: 1)],
      );
      expect(rows.map((r) => r.slot), ['evening']);

      rows = today(
        [it],
        '2026-11-16',
        entries: [en(EntryOp.add, itemId: it.id, amount: 2)],
      );
      expect(rows, isEmpty);
    });

    test('S9 per-slot items drop only the slot that was met', () {
      final it = itemOn(
        Schedule(
          Every(1, EveryUnit.day, d('2026-11-01')),
          slots: const ['morning', 'evening'],
        ),
        tracks: [count(2)],
        policy: const Policy(slotEvaluation: SlotEvaluation.perSlot),
      );
      final rows = today(
        [it],
        '2026-11-16',
        entries: [en(EntryOp.add, itemId: it.id, amount: 1, slot: 'evening')],
      );
      expect(rows.map((r) => r.slot), ['morning']);
    });

    test('DV1 F14 a week still open in its grace day has its own row', () {
      final it = itemOn(
        const Schedule(PeriodQuota(QuotaPeriod.week)),
        tracks: [count(3)],
        from: '2026-11-09',
      );
      final es = [
        en(EntryOp.add, itemId: it.id, amount: 1, on: '2026-11-10'),
        en(EntryOp.add, itemId: it.id, amount: 1, on: '2026-11-12'),
      ];
      // Monday 16 Nov: last week (2 of 3) is in its grace day; this week opened.
      final rows = today([it], '2026-11-16', entries: es);
      expect(rows, hasLength(2));
      expect(rows.first.group, TodayGroup.overdue);
      expect(rows.first.view.current!.occurrence.periodStart, d('2026-11-09'));
      expect(rows.last.view.current!.occurrence.periodStart, d('2026-11-16'));
      expect(rows.last.view.isOverdue, isFalse);
      expect(rows.map((r) => r.key).toSet(), hasLength(2));
    });

    test(
      'TK6 F14 Done on a collapsed overdue row goes to the oldest period',
      () {
        final it = itemOn(
          daily(),
          policy: const Policy(onMiss: OnMiss.overdue),
          from: '2026-11-10',
        );
        final row = today([it], '2026-11-16').single;
        expect(row.view.current!.occurrence.periodStart, d('2026-11-10'));
        expect(row.view.overdueCount, 6);
        expect(row.overdueCount, 6);
        expect(row.overdueSince, d('2026-11-10'));
      },
    );

    test('S4a overdue rows sort by severity, then oldest first', () {
      Item late(String name, String from) => itemOn(
        daily(),
        name: name,
        policy: const Policy(onMiss: OnMiss.overdue),
        from: from,
      );
      final rows = today([
        late('recent', '2026-11-14'),
        late('old', '2026-10-01'),
        late('mid', '2026-11-05'),
      ], '2026-11-16');
      expect(rows.map((r) => r.view.item.name), ['old', 'mid', 'recent']);
    });

    test('DV1 a one-off appears seven days before it is due', () {
      final it = itemOn(Schedule(OneTime(d('2026-11-30'))));
      expect(today([it], '2026-11-22'), isEmpty);
      expect(today([it], '2026-11-23').length, 1);
    });

    test('DV1 the one-off lead time is a setting', () {
      final it = itemOn(Schedule(OneTime(d('2026-11-30'))));
      final s = UserSettings(oneOffLeadDays: 2);
      expect(today([it], '2026-11-27', settings: s), isEmpty);
      expect(today([it], '2026-11-28', settings: s).length, 1);
    });

    test('DV1 a one-off with a start date shows from that date', () {
      final it = itemOn(
        Schedule(OneTime(d('2026-12-20')), startOn: d('2026-11-10')),
      );
      expect(today([it], '2026-11-12').length, 1);
    });

    test('DV1 a one-off with no due date always shows', () {
      final it = itemOn(const Schedule(OneTime()));
      expect(today([it], '2026-11-12').length, 1);
    });

    test('L1 archived items are not on Today', () {
      final ev = archived('2026-11-10', itemId: 'x');
      final it = itemOn(daily(), events: [ev]);
      expect(today([it], '2026-11-16'), isEmpty);
    });

    test('L2 a paused item is not on Today', () {
      final it = itemOn(daily());
      final p = pause('2026-11-10');
      expect(today([it], '2026-11-16', pauses: [p]), isEmpty);
    });

    test('S5 an item whose period has not opened is not on Today', () {
      final it = itemOn(const Schedule(Weekdays({1})));
      expect(today([it], '2026-11-17'), isEmpty); // a Tuesday
    });
  });

  group('slots (QS36)', () {
    test('QS36 a weekly item with two slots per slot, as an import could '
        'bring, is judged by its total, as Today shows it', () {
      final it = itemOn(
        Schedule(
          Every(1, EveryUnit.week, d(mon)),
          slots: const ['morning', 'evening'],
        ),
        id: 'i1',
        tracks: [perSlotTrack(2)],
        policy: const Policy(slotEvaluation: SlotEvaluation.perSlot),
      );
      final open = view(it, mon);
      expect(open.openSlots, isEmpty); // one tile on Today
      final done = view(
        it,
        mon,
        entries: [
          en(EntryOp.add, amount: 1, id: 'a'),
          en(EntryOp.add, amount: 1, id: 'b', sec: 1),
        ],
      );
      // Two taps on that tile meet it.
      expect(done.periods.single.result.state, PeriodState.completed);
    });
  });

  group('Everything (UX 3.2)', () {
    List<ItemView> all(
      List<Item> items,
      String day, {
      List<Entry> entries = const [],
      bool done = false,
    }) => buildEverything(items, entries: entries, today: d(day), done: done);

    test('items sort by next due; due now first', () {
      final soon = itemOn(const Schedule(Weekdays({1})), name: 'Monday');
      final now = itemOn(daily(), name: 'Daily');
      final later = itemOn(const Schedule(Weekdays({4})), name: 'Thursday');
      final out = all([later, soon, now], '2026-11-17');
      expect(out.map((v) => v.item.name), ['Daily', 'Thursday', 'Monday']);
    });

    test('QS40 names that tie sort ignoring case', () {
      final zebra = itemOn(daily(), id: 'z', name: 'Zebra');
      final apple = itemOn(daily(), id: 'a', name: 'apple');
      final out = all([zebra, apple], '2026-11-17');
      expect(out.map((v) => v.item.name), ['apple', 'Zebra']);
      expect(compareNames('apple', 'Zebra'), lessThan(0));
      expect(compareNames('Apple', 'apple'), isNot(0)); // always one order
    });

    test('items with no schedule come last, most recently logged first', () {
      final a = itemOn(const Schedule(AsNeeded()), name: 'a');
      final b = itemOn(const Schedule(AsNeeded()), name: 'b');
      final x = itemOn(daily(), name: 'x');
      final out = all(
        [a, b, x],
        '2026-11-17',
        entries: [
          en(EntryOp.add, itemId: a.id, amount: 1, on: '2026-11-10'),
          en(EntryOp.add, itemId: b.id, amount: 1, on: '2026-11-15'),
        ],
      );
      expect(out.map((v) => v.item.name), ['x', 'b', 'a']);
    });

    test('UX 3.2 archived items are left out', () {
      final ev = archived('2026-11-10', itemId: 'x');
      expect(
        all([
          itemOn(daily(), events: [ev]),
        ], '2026-11-16'),
        isEmpty,
      );
    });

    test('DV2 a dropped one-off leaves the list too, and shows under Done', () {
      final it = itemOn(Schedule(OneTime(d('2026-11-20'))));
      final es = [en(EntryOp.skip, itemId: it.id)];
      expect(all([it], '2026-11-16', entries: es), isEmpty);
      final shown = all([it], '2026-11-16', entries: es, done: true).single;
      expect(shown.dropped, isTrue);
      expect(statusOf(shown), const StatusSkipped());
    });

    test(
      'DV2 "not done" on a one-off drops it too (TK2); undoing brings it back',
      () {
        final it = itemOn(Schedule(OneTime(d('2026-11-20'))));
        final no = en(EntryOp.fail, itemId: it.id);
        expect(all([it], '2026-11-16', entries: [no]), isEmpty);
        final undo = Entry.fromRow({
          ...en(EntryOp.void_, itemId: it.id).toRow(),
          'voids': no.id,
        });
        expect(all([it], '2026-11-16', entries: [no, undo]), hasLength(1));
      },
    );

    test('DV2 a one-off due inside a pause is not dropped', () {
      final it = itemOn(Schedule(OneTime(d('2026-11-18'))));
      final p = pause('2026-11-15', to: '2026-11-20');
      final out = buildEverything(
        [it],
        entries: const [],
        today: d('2026-11-19'),
        pauses: [p],
      );
      expect(out, hasLength(1));
      expect(out.single.done, isFalse);
    });

    test('DV2 overdue comes first, the longest overdue at the top', () {
      final late = itemOn(Schedule(OneTime(d('2026-11-01'))), name: 'Late');
      final later = itemOn(Schedule(OneTime(d('2026-11-10'))), name: 'Later');
      final now = itemOn(daily(), name: 'Daily');
      final out = all([now, later, late], '2026-11-16');
      expect(out.map((v) => v.item.name), ['Late', 'Later', 'Daily']);
    });

    test(
      'DV2 never-logged "Just log" items come after logged ones, by name',
      () {
        final b = itemOn(const Schedule(AsNeeded()), name: 'b');
        final a = itemOn(const Schedule(AsNeeded()), name: 'a');
        final logged = itemOn(const Schedule(AsNeeded()), name: 'z');
        final out = all(
          [b, a, logged],
          '2026-11-17',
          entries: [
            en(EntryOp.add, itemId: logged.id, amount: 1, on: '2026-11-10'),
          ],
        );
        expect(out.map((v) => v.item.name), ['z', 'a', 'b']);
      },
    );

    test('UX 3.2 finished one-offs leave the list and show under Done', () {
      final it = itemOn(Schedule(OneTime(d('2026-11-20'))));
      final es = [en(EntryOp.complete, itemId: it.id)];
      expect(all([it], '2026-11-16', entries: es), isEmpty);
      expect(all([it], '2026-11-16', entries: es, done: true).length, 1);
    });
  });

  group('status line (UX 3.5, DV3)', () {
    test('a frequent item shows its streak', () {
      final it = itemOn(daily());
      expect(statusOf(view(it, '2026-11-16')), const StatusStreak(0, 0));
      final es = [
        en(EntryOp.complete, itemId: it.id, on: '2026-11-15'),
        en(EntryOp.complete, itemId: it.id, on: '2026-11-14'),
      ];
      expect(
        statusOf(view(it, '2026-11-16', entries: es)),
        const StatusStreak(2, 2),
      );
    });

    test('an infrequent item shows next and last done', () {
      final it = itemOn(const Schedule(AfterCompletion(2, EveryUnit.week)));
      final v = view(
        it,
        '2026-11-16',
        entries: [en(EntryOp.complete, itemId: it.id, on: '2026-11-02')],
      );
      // Next due 16 Nov (two weeks after 2 Nov): due today, not overdue.
      expect(statusOf(v), StatusChore(lastDone: d('2026-11-02')));
      expect(v.choreStatus, ChoreStatus.due);
    });

    group('chore status (CH2)', () {
      final it = itemOn(
        const Schedule(AfterCompletion(90, EveryUnit.day)),
        from: '2026-01-01',
      );
      ItemView at(String today) => view(
        it,
        today,
        entries: [en(EntryOp.complete, itemId: it.id, on: '2026-03-01')],
      );

      test(
        'CH2 ok, then due soon from 7 days before, then due, then overdue',
        () {
          // Done 1 Mar, due 30 May (the air filter).
          expect(at('2026-05-22').choreStatus, ChoreStatus.ok);
          expect(at('2026-05-23').choreStatus, ChoreStatus.dueSoon);
          expect(
            statusOf(at('2026-05-23')),
            StatusChore(next: d('2026-05-30'), lastDone: d('2026-03-01')),
          );
          expect(at('2026-05-30').choreStatus, ChoreStatus.due);
          expect(at('2026-06-02').choreStatus, ChoreStatus.overdue);
        },
      );

      test('CH2 X8 the due soon days come from the settings', () {
        ChoreStatus? on(String today) => buildItemView(
          it,
          entries: [en(EntryOp.complete, itemId: it.id, on: '2026-03-01')],
          today: d(today),
          settings: UserSettings(dueSoonDays: 3),
        ).choreStatus;
        expect(on('2026-05-26'), ChoreStatus.ok);
        expect(on('2026-05-27'), ChoreStatus.dueSoon);
      });

      test('CH2 warnBefore in the version moves the due soon day', () {
        final v = ver(
          const Schedule(AfterCompletion(90, EveryUnit.day)),
          from: '2026-01-01',
        ).copyWith(extra: const {'warnBefore': 14});
        final withWarn = item([v], id: v.itemId, name: 'Filter');
        final done = [
          en(EntryOp.complete, itemId: withWarn.id, on: '2026-03-01'),
        ];
        expect(
          view(withWarn, '2026-05-16', entries: done).choreStatus,
          ChoreStatus.dueSoon,
        );
        expect(
          view(withWarn, '2026-05-15', entries: done).choreStatus,
          ChoreStatus.ok,
        );
      });

      test('a habit has no chore status', () {
        expect(view(itemOn(daily()), '2026-11-16').choreStatus, isNull);
      });
    });

    test(
      'FP3 a log for a day no longer on the schedule is counted, not judged',
      () {
        final it = itemOn(const Schedule(Weekdays({1})));
        // 17 Nov is a Tuesday: no period starts there.
        final v = view(
          it,
          '2026-11-18',
          entries: [
            en(
              EntryOp.complete,
              itemId: it.id,
              on: '2026-11-17',
              forPeriod: '2026-11-17',
            ),
          ],
        );
        expect(v.unmatchedLogs, 1);
      },
    );

    test('a count item shows progress with its unit', () {
      final it = itemOn(
        daily(),
        tracks: [count(8, unit: 'glasses', type: MeasureType.quantity)],
      );
      final v = view(
        it,
        '2026-11-16',
        entries: [en(EntryOp.add, itemId: it.id, amount: 3)],
      );
      expect(
        statusOf(v),
        const StatusAmount(
          done: 3,
          target: 8,
          type: MeasureType.quantity,
          unit: 'glasses',
          periodDays: 1,
        ),
      );
    });

    test('a duration item shows minutes', () {
      final it = itemOn(
        daily(),
        tracks: [count(1800, type: MeasureType.duration)],
      );
      final v = view(
        it,
        '2026-11-16',
        entries: [en(EntryOp.add, itemId: it.id, amount: 600)],
      );
      expect(
        statusOf(v),
        const StatusAmount(
          done: 600,
          target: 1800,
          type: MeasureType.duration,
          periodDays: 1,
        ),
      );
    });

    test('a quota item shows times this week', () {
      final it = itemOn(
        const Schedule(PeriodQuota(QuotaPeriod.week)),
        tracks: [count(3)],
      );
      final v = view(
        it,
        '2026-11-18',
        entries: [
          en(EntryOp.add, itemId: it.id, amount: 1, on: '2026-11-17'),
          en(EntryOp.add, itemId: it.id, amount: 1, on: '2026-11-18'),
        ],
      );
      expect(statusOf(v), const StatusQuota(2, 3, QuotaPeriod.week));
    });

    test('an item with no schedule shows when it was last logged', () {
      final it = itemOn(const Schedule(AsNeeded()));
      expect(statusOf(view(it, '2026-11-16')), const StatusLastLogged(null));
      final v = view(
        it,
        '2026-11-16',
        entries: [en(EntryOp.add, itemId: it.id, amount: 1, on: '2026-11-12')],
      );
      expect(statusOf(v), StatusLastLogged(d('2026-11-12')));
    });

    test('AV1 limit 0 shows days since the last slip', () {
      final it = itemOn(
        daily(),
        tracks: [count(0, c: Comparator.atMost)],
        policy: const Policy(behaviour: Behaviour.avoidLimit),
      );
      // With no slip, since the first day.
      expect(statusOf(view(it, '2026-11-16')), const StatusSinceSlip(15));
      final v = view(
        it,
        '2026-11-16',
        entries: [en(EntryOp.add, itemId: it.id, amount: 1, on: '2026-11-13')],
      );
      expect(statusOf(v), const StatusSinceSlip(3));
    });

    test('TK6 an overdue item says how many and since when', () {
      final it = itemOn(
        daily(),
        policy: const Policy(onMiss: OnMiss.overdue),
        from: '2026-11-10',
      );
      expect(
        statusOf(view(it, '2026-11-16')),
        StatusOverdue(6, d('2026-11-10')),
      );
    });

    test('S4 a single overdue item says when it was due', () {
      final it = itemOn(
        Schedule(OneTime(d('2026-11-14')), startOn: d('2026-11-01')),
      );
      expect(
        statusOf(view(it, '2026-11-16')),
        StatusOverdue(1, d('2026-11-14')),
      );
    });
  });
}
