import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

final t0 = DateTime.utc(2026, 11, 1);
LocalDate d(String iso) => LocalDate.parse(iso);

int _n = 0;

ItemVersion ver(
  Schedule schedule, {
  String from = '2026-11-01',
  List<Track>? tracks,
  Policy policy = const Policy(),
}) {
  final n = ++_n;
  return ItemVersion(
    id: 'v$n',
    itemId: 'i$n',
    effectiveFrom: d(from),
    tracks: tracks ?? [Track.check()],
    schedule: schedule,
    policy: policy,
    createdAt: t0.add(Duration(seconds: n)),
    createdBy: 'u',
  );
}

/// An item with one version; the version's itemId is the item's id.
Item item(
  Schedule schedule, {
  String name = 'Thing',
  String from = '2026-11-01',
  List<Track>? tracks,
  Policy policy = const Policy(),
  Structure structure = Structure.simple,
  List<ItemEvent> events = const [],
}) {
  final v = ver(schedule, from: from, tracks: tracks, policy: policy);
  return Item(
    id: v.itemId,
    structure: structure,
    name: name,
    timezone: 'UTC',
    createdBy: 'u',
    createdAt: t0,
    versions: [v],
    events: events,
  );
}

Entry en(
  Item it,
  EntryOp op, {
  String on = '2026-11-16',
  num? amount,
  String? slot,
  String? forPeriod,
}) {
  final n = ++_n;
  return Entry(
    id: 'e$n',
    userId: 'u',
    deviceId: 'd',
    itemId: it.id,
    op: op,
    amount: amount,
    slot: slot,
    forPeriod: forPeriod == null ? null : d(forPeriod),
    occurredOn: d(on),
    recordedAt: t0.add(Duration(seconds: n)),
    tz: 'UTC',
    idempotencyKey: 'k$n',
  );
}

ItemView view(
  Item it,
  String today, {
  List<Entry> entries = const [],
  List<Pause> pauses = const [],
}) => buildItemView(it, entries: entries, today: d(today), pauses: pauses);

Schedule daily() => Schedule(Every(1, EveryUnit.day, d('2026-11-01')));

Track count(num v, {String? unit, MeasureType type = MeasureType.count}) =>
    Track(
      id: 'main',
      measurement: Measurement(type, unit: unit),
      target: Target(Comparator.atLeast, v),
    );

void main() {
  group('slots (6.4)', () {
    test('S slot clock and labels', () {
      expect(slotClock('morning'), '08:00');
      expect(slotClock('19:30'), '19:30');
      expect(slotLabel('morning'), 'Morning');
      expect(slotLabel('20:30'), '8:30 pm');
      expect(slotLabel('00:05'), '12:05 am');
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

    test('6.4 a slots sentence reads naturally', () {
      expect(slotsSentence(['morning', 'evening']), 'Morning and evening');
      expect(
        slotsSentence(['08:00', '13:00', '20:30']),
        '8:00 am, 1:00 pm and 8:30 pm',
      );
      expect(slotsSentence([]), '');
    });
  });

  group('sentences (UX 3.5)', () {
    String s(ScheduleRule r) => scheduleSentence(Schedule(r));

    test('formatDate is relative when close and absolute otherwise', () {
      final today = d('2026-11-19');
      expect(formatDate(d('2026-11-19'), today), 'today');
      expect(formatDate(d('2026-11-20'), today), 'tomorrow');
      expect(formatDate(d('2026-11-18'), today), 'yesterday');
      expect(formatDate(d('2026-11-22'), today), 'Sun');
      expect(formatDate(d('2026-11-30'), today), 'Mon 30 Nov');
      expect(formatDate(d('2026-11-10'), today), '10 Nov');
    });

    test('daysAgo', () {
      expect(daysAgo(d('2026-11-19'), d('2026-11-19')), 'today');
      expect(daysAgo(d('2026-11-18'), d('2026-11-19')), 'yesterday');
      expect(daysAgo(d('2026-11-15'), d('2026-11-19')), '4 days ago');
    });

    test('Every reads in plain words', () {
      expect(s(Every(1, EveryUnit.day, d('2026-11-01'))), 'Every day');
      expect(
        s(Every(2, EveryUnit.week, d('2026-11-22'))),
        'Every 2 weeks on Sunday',
      );
      expect(
        s(Every(1, EveryUnit.month, d('2026-11-01'))),
        'Every month on the 1st',
      );
      expect(
        s(Every(2, EveryUnit.month, d('2026-01-31'))),
        'Every 2 months on the 31st',
      );
      expect(
        s(Every(1, EveryUnit.year, d('2026-03-14'))),
        'Every year on 14 Mar',
      );
      expect(s(Every(3, EveryUnit.day, d('2026-03-14'))), 'Every 3 days');
      expect(s(Every(3, EveryUnit.day, d('2026-11-01'))), 'Every 3 days');
    });

    test('Weekdays', () {
      expect(s(const Weekdays({1, 2, 3, 4, 5, 6, 7})), 'Every day');
      expect(s(const Weekdays({5, 1, 3})), 'Every Mon, Wed, Fri');
    });

    test('MonthDays, NthWeekday and YearDates', () {
      expect(s(const MonthDays({1, 15})), 'On the 1st, 15th of each month');
      expect(
        s(const MonthDays({22, MonthDays.lastDay})),
        'On the 22nd, last day of each month',
      );
      expect(
        s(const NthWeekday(2, DateTime.tuesday)),
        'The 2nd Tuesday of each month',
      );
      expect(
        s(const NthWeekday(-1, DateTime.friday)),
        'The last Friday of each month',
      );
      expect(s(const YearDates([YearDate(12, 25)])), 'Every year on 25 Dec');
    });

    test('the rest', () {
      expect(s(const PeriodQuota(QuotaPeriod.week)), 'Any days in the week');
      expect(
        s(const AfterCompletion(2, EveryUnit.week)),
        'Every 2 weeks, from when I last did it',
      );
      expect(
        s(const AfterCompletion(1, EveryUnit.month)),
        'Every month, from when I last did it',
      );
      expect(s(const OneTime()), 'Just once');
      expect(s(OneTime(d('2026-12-01'))), 'Just once, by Tue 1 Dec');
      expect(s(const AsNeeded()), 'No schedule');
      expect(s(SpecificDates([d('2026-12-01')])), 'On 1 date');
    });

    test('a count-per-period habit reads as its target', () {
      expect(quotaSentence(QuotaPeriod.week, 3), '3 times a week');
      expect(quotaSentence(QuotaPeriod.month, 1), 'Once a month');
      final v = ver(
        const Schedule(PeriodQuota(QuotaPeriod.week)),
        tracks: [count(3)],
      );
      expect(versionSentence(v), '3 times a week');
    });
  });

  group('item view (11.1)', () {
    test('DV1 a daily habit is due today and open', () {
      final it = item(daily());
      final v = view(it, '2026-11-16');
      expect(v.isDue, isTrue);
      expect(v.result!.state, PeriodState.open);
    });

    test('DV1 done today means nothing is due', () {
      final it = item(daily());
      final v = view(it, '2026-11-16', entries: [en(it, EntryOp.complete)]);
      expect(v.isDue, isFalse);
      expect(v.lastDone, d('2026-11-16'));
    });

    test('K1 a streak counts completed days', () {
      final it = item(daily());
      final es = [
        en(it, EntryOp.complete, on: '2026-11-14'),
        en(it, EntryOp.complete, on: '2026-11-15'),
        en(it, EntryOp.complete, on: '2026-11-16'),
      ];
      final v = view(it, '2026-11-16', entries: es);
      expect(v.streak.current, 3);
      expect(v.streak.best, 3);
    });

    test('K6 a chore keeps no streak', () {
      final it = item(const Schedule(AfterCompletion(1, EveryUnit.week)));
      final v = view(
        it,
        '2026-11-16',
        entries: [en(it, EntryOp.complete, on: '2026-11-02')],
      );
      expect(v.streak.current, 0);
      expect(v.streak.best, 0);
    });

    test('UX 3.2 when nothing is open the next due date is found', () {
      final it = item(const Schedule(Weekdays({1})));
      // 17 Nov is a Tuesday; the next Monday is 23 Nov.
      final v = view(it, '2026-11-17');
      expect(v.isDue, isFalse);
      expect(v.nextDue, d('2026-11-23'));
    });

    test('UX 3.2 nextDates lists the coming dates', () {
      final it = item(const Schedule(Weekdays({1})));
      final v = view(it, '2026-11-17');
      expect(nextDates(v, count: 3), [
        d('2026-11-23'),
        d('2026-11-30'),
        d('2026-12-07'),
      ]);
    });

    test('UX 3.2 nextDates puts the open occurrence first', () {
      final it = item(daily());
      final v = view(it, '2026-11-16');
      expect(nextDates(v, count: 3), [
        d('2026-11-16'),
        d('2026-11-17'),
        d('2026-11-18'),
      ]);
    });

    test('DV2 F12 nextDates follows the week start setting', () {
      final it = item(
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

    test('DV2 F12 a chore lists its next due and projects on from there', () {
      final it = item(
        const Schedule(AfterCompletion(2, EveryUnit.week)),
        from: '2026-11-01',
      );
      final es = [en(it, EntryOp.complete, on: '2026-11-20')];
      final v = view(it, '2026-11-26', entries: es);
      expect(v.nextDue, d('2026-12-04'));
      expect(nextDates(v, count: 3, entries: es), [
        d('2026-12-04'),
        d('2026-12-18'),
        d('2027-01-01'),
      ]);
    });

    test('DV2 F12 a moved occurrence shows on its new date', () {
      final it = item(const Schedule(Weekdays({3})), from: '2026-11-01');
      final move = OccurrenceOverride(
        id: 'o',
        itemId: it.id,
        originalPeriodStart: d('2026-12-02'),
        action: OverrideAction.move,
        newDate: d('2026-12-03'),
        createdAt: t0,
        createdBy: 'u',
      );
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
      final it = item(const Schedule(Weekdays({1})));
      final p = Pause(
        id: 'p',
        itemId: it.id,
        from: d('2026-11-01'),
        createdAt: t0,
        createdBy: 'u',
      );
      expect(view(it, '2026-11-17', pauses: [p]).nextDue, isNull);
    });

    test('DV2 F20 a dated pause skips the dates it covers', () {
      final it = item(const Schedule(Weekdays({1})));
      final p = Pause(
        id: 'p',
        itemId: it.id,
        from: d('2026-11-20'),
        to: d('2026-11-30'),
        createdAt: t0,
        createdBy: 'u',
      );
      expect(view(it, '2026-11-17', pauses: [p]).nextDue, d('2026-12-07'));
    });

    test('L1 an archived item is flagged', () {
      final ev = ItemEvent(
        id: 'a',
        itemId: 'x',
        kind: ItemEventKind.archive,
        onDate: d('2026-11-10'),
        recordedAt: t0,
        userId: 'u',
      );
      final it = item(daily(), events: [ev]);
      expect(view(it, '2026-11-16').archived, isTrue);
    });

    test('UX 3.2 a finished one-off is marked done', () {
      final it = item(Schedule(OneTime(d('2026-11-20'))));
      final v = view(it, '2026-11-16', entries: [en(it, EntryOp.complete)]);
      expect(v.done, isTrue);
    });

    test('V2 an item that has not started yet shows its first version', () {
      final it = item(daily(), from: '2026-12-01');
      final v = view(it, '2026-11-16');
      expect(v.version, it.versions.first);
      expect(v.isDue, isFalse);
    });

    test(
      'TK6 overdue occurrences collapse into one count and a since date',
      () {
        final it = item(daily(), policy: const Policy(onMiss: OnMiss.overdue));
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
      final a = item(daily(), name: 'A');
      final b = item(daily(), name: 'B');
      final rows = today(
        [a, b],
        '2026-11-16',
        entries: [en(b, EntryOp.complete)],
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
        final a = item(daily(), name: 'A');
        final b = item(daily(), name: 'B');
        final done = en(b, EntryOp.complete);
        final rows = withDone([a, b], [done]);
        expect(rows.map((r) => (r.view.item.name, r.isDone)), [
          ('A', false),
          ('B', true),
        ]);
        expect(rows.last.doneEntry?.id, done.id);
      });

      test('DV1a the done row sits in its part of the day', () {
        final m = item(
          Schedule(
            Every(1, EveryUnit.day, d('2026-11-01')),
            slots: ['evening'],
          ),
        );
        final rows = withDone([m], [en(m, EntryOp.complete)]);
        expect(rows.single.group, TodayGroup.evening);
      });

      test('DV1a undone, logged for another day, or off: no done row', () {
        final a = item(daily(), name: 'A');
        final b = item(daily(), name: 'B');
        final c = item(daily(), name: 'C');
        final undone = en(a, EntryOp.complete);
        final voiding = Entry(
          id: 'void-1',
          userId: 'u',
          deviceId: 'd',
          itemId: a.id,
          op: EntryOp.void_,
          voids: undone.id,
          occurredOn: d('2026-11-16'),
          recordedAt: t0.add(const Duration(days: 30)),
          tz: 'UTC',
          idempotencyKey: 'kv1',
        );
        final rows = withDone(
          [a, b, c],
          [
            undone,
            voiding,
            en(b, EntryOp.complete, on: '2026-11-15'),
            en(b, EntryOp.complete),
            en(c, EntryOp.skip),
          ],
        );
        expect(rows.map((r) => (r.view.item.name, r.isDone)), [
          ('A', false),
          ('B', true),
        ]);
      });

      test('DV1a a count still under target is a row to do, not done', () {
        final w = item(daily(), tracks: [count(8)]);
        final rows = withDone([w], [en(w, EntryOp.add, amount: 3)]);
        expect(rows.single.isDone, isFalse);
      });

      test('DV1a off by default, so DV1 is unchanged', () {
        final a = item(daily());
        expect(
          buildToday(
            [a],
            entries: [en(a, EntryOp.complete)],
            today: d('2026-11-16'),
          ),
          isEmpty,
        );
      });
    });

    test('DV1 an empty list means all done for today', () {
      final a = item(daily());
      expect(
        today([a], '2026-11-16', entries: [en(a, EntryOp.complete)]),
        isEmpty,
      );
    });

    test('DV1 groups: overdue, morning, afternoon, evening, anytime', () {
      Schedule at(List<String> slots) =>
          Schedule(Every(1, EveryUnit.day, d('2026-11-01')), slots: slots);
      final anytime = item(daily(), name: 'Anytime');
      final morning = item(at(['morning']), name: 'Morning');
      final afternoon = item(at(['14:00']), name: 'Afternoon');
      final evening = item(at(['evening']), name: 'Evening');
      final overdue = item(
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
      final b = item(at('09:00'), name: 'b');
      final a = item(at('09:00'), name: 'A');
      final early = item(at('07:30'), name: 'z');
      final rows = today([b, a, early], '2026-11-16');
      expect(rows.map((r) => r.view.item.name), ['z', 'A', 'b']);
    });

    test('DV1 an item due twice a day has a row per open slot', () {
      final it = item(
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
        entries: [en(it, EntryOp.add, amount: 1)],
      );
      expect(rows.map((r) => r.slot), ['evening']);

      rows = today(
        [it],
        '2026-11-16',
        entries: [en(it, EntryOp.add, amount: 2)],
      );
      expect(rows, isEmpty);
    });

    test('S9 per-slot items drop only the slot that was met', () {
      final it = item(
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
        entries: [en(it, EntryOp.add, amount: 1, slot: 'evening')],
      );
      expect(rows.map((r) => r.slot), ['morning']);
    });

    test('DV1 F14 a week still open in its grace day has its own row', () {
      final it = item(
        const Schedule(PeriodQuota(QuotaPeriod.week)),
        tracks: [count(3)],
        from: '2026-11-09',
      );
      final es = [
        en(it, EntryOp.add, amount: 1, on: '2026-11-10'),
        en(it, EntryOp.add, amount: 1, on: '2026-11-12'),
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
        final it = item(
          daily(),
          policy: const Policy(onMiss: OnMiss.overdue),
          from: '2026-11-10',
        );
        final row = today([it], '2026-11-16').single;
        expect(row.view.current!.occurrence.periodStart, d('2026-11-10'));
        expect(row.view.overdueCount, 6);
      },
    );

    test('TK6 overdue occurrences of one item are one row with a count', () {
      final it = item(
        daily(),
        policy: const Policy(onMiss: OnMiss.overdue),
        from: '2026-11-10',
      );
      final rows = today([it], '2026-11-16');
      expect(rows.length, 1);
      expect(rows.single.overdueCount, 6);
      expect(rows.single.overdueSince, d('2026-11-10'));
    });

    test('S4a overdue rows sort by severity, then oldest first', () {
      Item late(String name, String from) => item(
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
      final it = item(Schedule(OneTime(d('2026-11-30'))));
      expect(today([it], '2026-11-22'), isEmpty);
      expect(today([it], '2026-11-23').length, 1);
    });

    test('DV1 the one-off lead time is a setting', () {
      final it = item(Schedule(OneTime(d('2026-11-30'))));
      final s = UserSettings(oneOffLeadDays: 2);
      expect(today([it], '2026-11-27', settings: s), isEmpty);
      expect(today([it], '2026-11-28', settings: s).length, 1);
    });

    test('DV1 a one-off with a start date shows from that date', () {
      final it = item(
        Schedule(OneTime(d('2026-12-20')), startOn: d('2026-11-10')),
      );
      expect(today([it], '2026-11-12').length, 1);
    });

    test('DV1 a one-off with no due date always shows', () {
      final it = item(const Schedule(OneTime()));
      expect(today([it], '2026-11-12').length, 1);
    });

    test('L1 archived items are not on Today', () {
      final ev = ItemEvent(
        id: 'a',
        itemId: 'x',
        kind: ItemEventKind.archive,
        onDate: d('2026-11-10'),
        recordedAt: t0,
        userId: 'u',
      );
      final it = item(daily(), events: [ev]);
      expect(today([it], '2026-11-16'), isEmpty);
    });

    test('L2 a paused item is not on Today', () {
      final it = item(daily());
      final p = Pause(
        id: 'p',
        from: d('2026-11-10'),
        createdAt: t0,
        createdBy: 'u',
      );
      expect(today([it], '2026-11-16', pauses: [p]), isEmpty);
    });

    test('S5 an item whose period has not opened is not on Today', () {
      final it = item(const Schedule(Weekdays({1})));
      expect(today([it], '2026-11-17'), isEmpty); // a Tuesday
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
      final soon = item(const Schedule(Weekdays({1})), name: 'Monday');
      final now = item(daily(), name: 'Daily');
      final later = item(const Schedule(Weekdays({4})), name: 'Thursday');
      final out = all([later, soon, now], '2026-11-17');
      expect(out.map((v) => v.item.name), ['Daily', 'Thursday', 'Monday']);
    });

    test('items with no schedule come last, most recently logged first', () {
      final a = item(const Schedule(AsNeeded()), name: 'a');
      final b = item(const Schedule(AsNeeded()), name: 'b');
      final x = item(daily(), name: 'x');
      final out = all(
        [a, b, x],
        '2026-11-17',
        entries: [
          en(a, EntryOp.add, amount: 1, on: '2026-11-10'),
          en(b, EntryOp.add, amount: 1, on: '2026-11-15'),
        ],
      );
      expect(out.map((v) => v.item.name), ['x', 'b', 'a']);
    });

    test('UX 3.2 archived items are left out', () {
      final ev = ItemEvent(
        id: 'a',
        itemId: 'x',
        kind: ItemEventKind.archive,
        onDate: d('2026-11-10'),
        recordedAt: t0,
        userId: 'u',
      );
      expect(
        all([
          item(daily(), events: [ev]),
        ], '2026-11-16'),
        isEmpty,
      );
    });

    test('DV2 a dropped one-off leaves the list too, and shows under Done', () {
      final it = item(Schedule(OneTime(d('2026-11-20'))));
      final es = [en(it, EntryOp.skip)];
      expect(all([it], '2026-11-16', entries: es), isEmpty);
      final shown = all([it], '2026-11-16', entries: es, done: true).single;
      expect(shown.dropped, isTrue);
      expect(statusLine(shown), 'Skipped');
    });

    test(
      'DV2 "not done" on a one-off drops it too (TK2); undoing brings it back',
      () {
        final it = item(Schedule(OneTime(d('2026-11-20'))));
        final no = en(it, EntryOp.fail);
        expect(all([it], '2026-11-16', entries: [no]), isEmpty);
        final undo = Entry.fromRow({
          ...en(it, EntryOp.void_).toRow(),
          'voids': no.id,
        });
        expect(all([it], '2026-11-16', entries: [no, undo]), hasLength(1));
      },
    );

    test('DV2 a one-off due inside a pause is not dropped', () {
      final it = item(Schedule(OneTime(d('2026-11-18'))));
      final p = Pause(
        id: 'p',
        from: d('2026-11-15'),
        to: d('2026-11-20'),
        createdAt: t0,
        createdBy: 'u',
      );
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
      final late = item(Schedule(OneTime(d('2026-11-01'))), name: 'Late');
      final later = item(Schedule(OneTime(d('2026-11-10'))), name: 'Later');
      final now = item(daily(), name: 'Daily');
      final out = all([now, later, late], '2026-11-16');
      expect(out.map((v) => v.item.name), ['Late', 'Later', 'Daily']);
    });

    test(
      'DV2 never-logged "Just log" items come after logged ones, by name',
      () {
        final b = item(const Schedule(AsNeeded()), name: 'b');
        final a = item(const Schedule(AsNeeded()), name: 'a');
        final logged = item(const Schedule(AsNeeded()), name: 'z');
        final out = all(
          [b, a, logged],
          '2026-11-17',
          entries: [en(logged, EntryOp.add, amount: 1, on: '2026-11-10')],
        );
        expect(out.map((v) => v.item.name), ['z', 'a', 'b']);
      },
    );

    test('UX 3.2 finished one-offs leave the list and show under Done', () {
      final it = item(Schedule(OneTime(d('2026-11-20'))));
      final es = [en(it, EntryOp.complete)];
      expect(all([it], '2026-11-16', entries: es), isEmpty);
      expect(all([it], '2026-11-16', entries: es, done: true).length, 1);
    });
  });

  group('status line (UX 3.5, DV3)', () {
    test('a frequent item shows its streak', () {
      final it = item(daily());
      expect(statusLine(view(it, '2026-11-16')), 'Start your streak');
      final es = [
        en(it, EntryOp.complete, on: '2026-11-15'),
        en(it, EntryOp.complete, on: '2026-11-14'),
      ];
      expect(
        statusLine(view(it, '2026-11-16', entries: es)),
        'Streak 2 · best 2',
      );
    });

    test('an infrequent item shows next and last done', () {
      final it = item(const Schedule(AfterCompletion(2, EveryUnit.week)));
      final v = view(
        it,
        '2026-11-16',
        entries: [en(it, EntryOp.complete, on: '2026-11-02')],
      );
      // Next due 16 Nov (two weeks after 2 Nov): due today, not overdue.
      expect(statusLine(v), 'Due today · last done 2 Nov');
      expect(v.choreStatus, ChoreStatus.due);
    });

    group('chore status (CH2)', () {
      final it = item(
        const Schedule(AfterCompletion(90, EveryUnit.day)),
        from: '2026-01-01',
      );
      ItemView at(String today) => view(
        it,
        today,
        entries: [en(it, EntryOp.complete, on: '2026-03-01')],
      );

      test(
        'CH2 ok, then due soon from 7 days before, then due, then overdue',
        () {
          // Done 1 Mar, due 30 May (the air filter).
          expect(at('2026-05-22').choreStatus, ChoreStatus.ok);
          expect(at('2026-05-23').choreStatus, ChoreStatus.dueSoon);
          expect(
            statusLine(at('2026-05-23')),
            'Due soon, Sat 30 May · last done 1 Mar',
          );
          expect(at('2026-05-30').choreStatus, ChoreStatus.due);
          expect(at('2026-06-02').choreStatus, ChoreStatus.overdue);
        },
      );

      test('CH2 X8 the due soon days come from the settings', () {
        ChoreStatus? on(String today) => buildItemView(
          it,
          entries: [en(it, EntryOp.complete, on: '2026-03-01')],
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
        );
        final withWarn = Item(
          id: v.itemId,
          name: 'Filter',
          timezone: 'UTC',
          createdBy: 'u',
          createdAt: t0,
          versions: [
            ItemVersion(
              id: v.id,
              itemId: v.itemId,
              effectiveFrom: v.effectiveFrom,
              tracks: v.tracks,
              schedule: v.schedule,
              extra: const {'warnBefore': 14},
              createdAt: t0,
              createdBy: 'u',
            ),
          ],
        );
        final done = [en(withWarn, EntryOp.complete, on: '2026-03-01')];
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
        expect(view(item(daily()), '2026-11-16').choreStatus, isNull);
      });
    });

    test(
      'FP3 a log for a day no longer on the schedule is counted, not judged',
      () {
        final it = item(const Schedule(Weekdays({1})));
        // 17 Nov is a Tuesday: no period starts there.
        final v = view(
          it,
          '2026-11-18',
          entries: [
            en(it, EntryOp.complete, on: '2026-11-17', forPeriod: '2026-11-17'),
          ],
        );
        expect(v.unmatchedLogs, 1);
      },
    );

    test('a count item shows progress with its unit', () {
      final it = item(
        daily(),
        tracks: [count(8, unit: 'glasses', type: MeasureType.quantity)],
      );
      final v = view(
        it,
        '2026-11-16',
        entries: [en(it, EntryOp.add, amount: 3)],
      );
      expect(statusLine(v), '3 of 8 glasses today');
    });

    test('a duration item shows minutes', () {
      final it = item(
        daily(),
        tracks: [count(1800, type: MeasureType.duration)],
      );
      final v = view(
        it,
        '2026-11-16',
        entries: [en(it, EntryOp.add, amount: 600)],
      );
      expect(statusLine(v), '10 of 30 min today');
    });

    test('a quota item shows times this week', () {
      final it = item(
        const Schedule(PeriodQuota(QuotaPeriod.week)),
        tracks: [count(3)],
      );
      final v = view(
        it,
        '2026-11-18',
        entries: [
          en(it, EntryOp.add, amount: 1, on: '2026-11-17'),
          en(it, EntryOp.add, amount: 1, on: '2026-11-18'),
        ],
      );
      expect(statusLine(v), '2 of 3 this week');
    });

    test('an item with no schedule shows when it was last logged', () {
      final it = item(const Schedule(AsNeeded()));
      expect(statusLine(view(it, '2026-11-16')), 'Not logged yet');
      final v = view(
        it,
        '2026-11-16',
        entries: [en(it, EntryOp.add, amount: 1, on: '2026-11-12')],
      );
      expect(statusLine(v), 'Last: 4 days ago');
    });

    test('AV1 limit 0 shows days since the last slip', () {
      final it = item(
        daily(),
        tracks: [
          const Track(
            id: 'main',
            measurement: Measurement(MeasureType.count),
            target: Target(Comparator.atMost, 0),
          ),
        ],
        policy: const Policy(behaviour: Behaviour.avoidLimit),
      );
      expect(statusLine(view(it, '2026-11-16')), 'No slips logged');
      final v = view(
        it,
        '2026-11-16',
        entries: [en(it, EntryOp.add, amount: 1, on: '2026-11-13')],
      );
      expect(statusLine(v), '3 days since the last slip');
    });

    test('7.3 a limit above 0 shows the allowance left', () {
      final it = item(
        daily(),
        tracks: [
          const Track(
            id: 'main',
            measurement: Measurement(MeasureType.count),
            target: Target(Comparator.atMost, 3),
          ),
        ],
        policy: const Policy(behaviour: Behaviour.avoidLimit),
      );
      final v = view(
        it,
        '2026-11-16',
        entries: [en(it, EntryOp.add, amount: 1)],
      );
      expect(statusLine(v), '2 left');
    });

    test('TK6 an overdue item says how many and since when', () {
      final it = item(
        daily(),
        policy: const Policy(onMiss: OnMiss.overdue),
        from: '2026-11-10',
      );
      expect(statusLine(view(it, '2026-11-16')), 'Overdue ×6, since 10 Nov');
    });

    test('S4 a single overdue item says when it was due', () {
      final it = item(
        Schedule(OneTime(d('2026-11-14')), startOn: d('2026-11-01')),
      );
      expect(statusLine(view(it, '2026-11-16')), 'Overdue, was due 14 Nov');
    });

    test('a slot row starts with its slot', () {
      final it = item(daily());
      expect(
        statusLine(view(it, '2026-11-16'), slot: 'evening'),
        'Evening · Start your streak',
      );
    });
  });
}
