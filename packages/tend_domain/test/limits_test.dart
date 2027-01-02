// Limits and things to stop (domain spec 7.3, AV1 to AV5).
import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

import 'planning_test.dart' show iso, plan, reminder;
import 'support/fixtures.dart';

const avoid = Policy(behaviour: Behaviour.avoidLimit);

Item atMost(num n, {Map<int, num> byDay = const {}, Schedule? on}) => itemOn(
  on ?? daily(),
  id: 'i1',
  policy: avoid,
  tracks: [
    Track(
      id: 'main',
      measurement: const Measurement(MeasureType.count, step: 1),
      target: Target(Comparator.atMost, n, dayOverrides: byDay),
      inputMethod: InputMethod.increment,
    ),
  ],
);

ItemView view(Item it, List<Entry> es, String today) =>
    buildItemView(it, entries: es, today: d(today));

void main() {
  group('AV4 the kind of an item', () {
    HabitKind kind(Item it) => kindOf(it.versions.single);

    test('comes from its target', () {
      expect(kind(itemOn(daily())), HabitKind.build);
      expect(kind(itemOn(daily(), tracks: [count(3)])), HabitKind.build);
      expect(kind(atMost(3)), HabitKind.limit);
      expect(kind(atMost(0)), HabitKind.stop);
      // None on weekdays, two on Saturday, is a limit.
      expect(kind(atMost(0, byDay: {6: 2})), HabitKind.limit);
    });

    test('is known without the policy, as on a partner’s phone', () {
      final it = itemOn(daily(), tracks: [count(0, c: Comparator.atMost)]);
      expect(kind(it), HabitKind.stop);
    });

    test('a counter is not a limit, whatever its target', () {
      final it = itemOn(
        daily(),
        tracks: [count(1, c: Comparator.atMost)],
        policy: const Policy(behaviour: Behaviour.avoidCounter),
      );
      expect(kind(it), HabitKind.build);
    });
  });

  group('AV1 days so far', () {
    StopCount stop(List<Entry> es, String today) =>
        stopCountOf(view(atMost(0), es, today));

    test('from the first day, then from the last slip', () {
      expect(stop([], '2026-11-01').days, 0);
      expect(stop([], '2026-11-13').days, 12);
      final slip = add(1, on: '2026-11-10');
      expect(stop([slip], '2026-11-10').days, 0);
      expect(stop([slip], '2026-11-13').days, 3);
      expect(view(atMost(0), [slip], '2026-11-13').daysSince, 3);
    });

    test('an undone slip gives the days back', () {
      final slip = add(1, on: '2026-11-10');
      final undo = en(EntryOp.void_, on: '2026-11-10', voids: slip.id);
      expect(stop([slip, undo], '2026-11-13').days, 12);
    });

    test('AV5 "none today" is not a slip', () {
      final es = [add(1, on: '2026-11-05'), done('2026-11-13')];
      expect(stop(es, '2026-11-13').days, 8);
      expect(view(atMost(0), es, '2026-11-13').daysSince, 8);
    });

    test('the longest run, a present one included', () {
      expect(stop([add(1, on: '2026-11-10')], '2026-11-13').longest, 9);
      expect(stop([add(1, on: '2026-11-03')], '2026-11-13').longest, 10);
    });

    test('kept of the last 28 days: two slips on one day are one day', () {
      final es = [
        add(1, on: '2026-11-02'),
        add(1, on: '2026-12-01'),
        add(2, on: '2026-12-01'),
      ];
      final c = stop(es, '2026-12-10');
      expect((c.recentKept, c.recentDays), (27, 28));
      final young = stop([add(1, on: '2026-11-02')], '2026-11-05');
      expect((young.recentKept, young.recentDays), (4, 5));
    });
  });

  group('AV5 a use is not a completion', () {
    test('neither a slip nor a coffee gives a done row on Today', () {
      for (final it in [atMost(0), atMost(1)]) {
        final rows = buildToday(
          [it],
          entries: [add(2, on: mon)],
          today: d(mon),
          includeDoneToday: true,
        );
        expect(rows.where((r) => r.isDone), isEmpty);
      }
    });

    test('last time is the last use', () {
      final es = [add(1, on: '2026-11-12'), done('2026-11-14')];
      expect(view(atMost(2), es, mon).lastDone, d('2026-11-12'));
    });
  });

  test('7.3 a week’s limit is judged when the week ends', () {
    final it = atMost(3, on: weekly);
    PeriodState week(List<Entry> es, String today) => view(
      it,
      es,
      today,
    ).periods.firstWhere((p) => p.occurrence.contains(d(mon))).result.state;
    final three = [
      for (final x in [mon, tue, wed]) add(1, on: x),
    ];
    expect(week(three, wed), PeriodState.open);
    expect(week(three, '2026-11-23'), PeriodState.completed);
    expect(week([...three, add(1, on: wed)], wed), PeriodState.failed);
    // Nothing logged: asked on Monday, then left alone.
    expect(week([], '2026-11-23'), PeriodState.open);
    expect(week([], '2026-11-24'), PeriodState.unconfirmed);
  });

  test('K7 a streak of kept days: over breaks it, unknown does not', () {
    // Kept on the 1st to 3rd, nothing known on the 4th, kept on the 5th.
    final es = [
      for (final x in [1, 2, 3, 5]) add(1, on: '2026-11-0$x'),
    ];
    expect(view(atMost(2), es, '2026-11-07').streak.current, 4);
    final over = [...es, add(5, on: '2026-11-06'), add(5, on: '2026-11-07')];
    expect(view(atMost(2), over, '2026-11-08').streak.current, 0);
  });

  group('AV7 on Today', () {
    List<TodayRow> rows(Item it, List<Entry> es, String today) =>
        buildToday([it], entries: es, today: d(today), includeDoneToday: true);
    ItemStatus said(TodayRow r) => statusOf(r.view);

    test('a limit has one row all day, saying what is left', () {
      final it = atMost(1);
      final fresh = rows(it, [], mon).single;
      expect(fresh.isWatched, isTrue);
      expect(fresh.isDone, isFalse);
      expect(said(fresh), const StatusLimit(1));
      final one = [add(1, on: mon)];
      expect(said(rows(it, one, mon).single), const StatusLimit(0));
      final two = [...one, add(1, on: mon)];
      final over = rows(it, two, mon).single;
      expect(said(over), const StatusLimit(-1));
      // Over, today is judged; the row still acts on today, not on a
      // yesterday nobody has answered for.
      expect(over.view.current!.occurrence.contains(d(mon)), isTrue);
      expect(view(it, two, mon).current!.occurrence.contains(d(mon)), isFalse);
    });

    test('a week’s limit says so, and a unit is said', () {
      final it = atMost(3, on: weekly);
      expect(
        said(rows(it, [add(1, on: mon)], wed).single),
        const StatusLimit(2, period: QuotaPeriod.week),
      );
      final games = itemOn(
        daily(),
        policy: avoid,
        tracks: [minutesTrack(60, atMost: true)],
      );
      expect(
        said(rows(games, [], mon).single),
        const StatusLimit(60, unit: 'min'),
      );
    });

    test('something to stop says its days', () {
      expect(said(rows(atMost(0), [], mon).single), const StatusSinceSlip(15));
      final slip = [add(1, on: mon)];
      expect(said(rows(atMost(0), slip, mon).single), const StatusSinceSlip(0));
    });

    test('a day with no limit, and a pause, have no row', () {
      final weekend = atMost(2, on: const Schedule(Weekdays({6, 7})));
      expect(rows(weekend, [], mon), isEmpty);
      expect(
        statusOf(view(weekend, [], mon)),
        StatusNextLast(next: d('2026-11-21')),
      );
      final paused = buildToday(
        [atMost(0)],
        entries: const [],
        today: d(mon),
        pauses: [
          Pause(
            id: 'p1',
            itemId: 'i1',
            from: d(mon),
            createdAt: t0,
            createdBy: 'u1',
          ),
        ],
      );
      expect(paused, isEmpty);
    });

    test('they come after everything there is to do', () {
      final names = [
        for (final r in buildToday(
          [atMost(0), itemOn(daily(), id: 'i2')],
          entries: const [],
          today: d(mon),
        ))
          r.view.item.id,
      ];
      expect(names, ['i2', 'i1']);
    });
  });

  group('AV5 "Yesterday: none?"', () {
    LocalDate? asked(Item it, List<Entry> es, String today) =>
        limitQuestionOf(view(it, es, today))?.occurrence.periodEnd;

    test('asked once, about a day with nothing logged', () {
      expect(asked(atMost(2), [], tue), d(mon));
      expect(asked(atMost(2), [add(1, on: mon)], tue), isNull);
      expect(asked(atMost(2), [], '2026-11-01'), isNull); // its first day
      expect(asked(atMost(0), [], tue), isNull); // never for stopping
      expect(asked(itemOn(daily()), [], tue), isNull);
    });

    test('still asked when today is over already', () {
      expect(asked(atMost(1), [add(2, on: tue)], tue), d(mon));
    });

    test('a week is asked about on its next day only', () {
      final it = atMost(3, on: weekly);
      expect(asked(it, [], '2026-11-23'), d('2026-11-22'));
      expect(asked(it, [], '2026-11-24'), isNull);
    });

    test('"None" keeps that day, and is no use', () {
      final it = atMost(2);
      final v = view(it, [], tue);
      final e = sayNone(
        ctx(at: DateTime.utc(2026, 11, 17, 9)),
        v,
        itemEntries: const [],
        occurrence: limitQuestionOf(v)!.occurrence,
      ).require;
      expect((e.op, e.occurredOn), (EntryOp.complete, d(mon)));
      expect(asked(it, [e], tue), isNull);
      final after = view(it, [e], tue);
      expect(after.streak.current, 1);
      expect(after.lastDone, isNull);
      expect(statusOf(after), const StatusLimit(2));
    });
  });

  group('making one', () {
    final c = ctx(at: DateTime.utc(2026, 11, 17, 9));

    test('AV1 counting from an earlier day', () {
      WriteResult<NewItem> stop(String? from) => createItem(
        c,
        name: 'Smoking',
        schedule: daily(),
        tracks: [stopTrack()],
        policy: avoid,
        startedOn: from == null ? null : d(from),
      );
      expect(stop(null).require.version.effectiveFrom, d(tue));
      expect(stop('2026-10-01').require.version.effectiveFrom, d('2026-10-01'));
      expect(stop(wed).issues.single.rule, 'AV1');
    });

    test('AV4 it cannot become another kind', () {
      WriteResult<ItemVersion> edit(Item it, List<Track> to, Policy policy) =>
          editVersion(c, it, schedule: daily(), tracks: to, policy: policy);
      final rules = [
        edit(itemOn(daily()), [stopTrack()], avoid),
        edit(atMost(2), [stopTrack()], avoid),
        edit(atMost(2), [Track.check()], const Policy()),
      ].map((r) => r.issues.single.rule);
      expect(rules, everyElement('AV4'));
      expect(edit(atMost(2), [countTrack(3, atMost: true)], avoid).ok, isTrue);
    });
  });

  test('DV4 ten days within a limit is not "done ten times"', () {
    final es = [
      for (var i = 1; i <= 12; i++)
        add(1, on: '2026-11-${'$i'.padLeft(2, '0')}'),
    ];
    final kinds = smallWinsOf(view(atMost(2), es, mon)).map((w) => w.kind);
    expect(kinds, [SmallWinKind.firstFullWeek]);
  });

  group('DV4 small wins', () {
    List<String> wins(num n, List<Entry> es, String today, {Schedule? on}) => [
      for (final w in smallWinsOf(view(atMost(n, on: on), es, today)))
        '${w.kind.name} ${w.on} ${w.count}',
    ];

    test('a limit’s week is won once its last day is over', () {
      final es = [for (var i = 1; i <= 7; i++) add(1, on: '2026-11-0$i')];
      expect(wins(2, es, '2026-11-07'), isEmpty);
      expect(wins(2, es, '2026-11-08'), ['firstFullWeek 2026-11-08 7']);
      expect(wins(2, es, '2026-11-20'), ['firstFullWeek 2026-11-08 7']);
      // The seventh day said to be none, on the day itself.
      final none = [...es.take(6), done('2026-11-07')];
      expect(wins(2, none, '2026-11-07'), ['firstFullWeek 2026-11-07 7']);
    });

    test('something to stop: a week, a month and 100 days', () {
      expect(wins(0, [], '2026-11-07'), isEmpty);
      expect(wins(0, [], '2026-11-08'), ['week 2026-11-08 7']);
      expect(wins(0, [], '2027-02-09'), [
        'week 2026-11-08 7',
        'month 2026-12-01 30',
        'hundredDays 2027-02-09 100',
      ]);
    });

    test('a slip keeps them, and they can be reached again', () {
      final slip = add(1, on: '2026-11-11'); // after 10 days
      expect(wins(0, [slip], '2026-11-21'), [
        'week 2026-11-08 7',
        'week 2026-11-18 7',
      ]);
      expect(wins(0, [slip], '2026-11-22').last, 'longest 2026-11-22 11');
      // Two days is no record to beat.
      expect(wins(0, [add(1, on: '2026-11-03')], '2026-11-07'), isEmpty);
    });

    test('AV7 the look back counts neither, and says only their wins', () {
      final r = weekReviewOf(
        [
          view(atMost(2), [add(1, on: mon)], '2026-11-24'),
          view(atMost(0), [add(1, on: '2026-11-10')], '2026-11-24'),
        ],
        today: d('2026-11-24'),
        grid: WeekGrid.monday,
      )!;
      expect(r.items, isEmpty);
      expect([for (final w in r.wins) w.win.kind], contains(SmallWinKind.week));
    });
  });

  group('AV8 how each day went', () {
    String days(ItemView v, String from, String to) =>
        [for (final x in watchedDays(v, d(from), d(to)).values) x.name]
            .join(' ');

    test('a limit: kept, over, not known, and today still open', () {
      final es = [
        add(2, on: '2026-11-02'),
        add(3, on: '2026-11-03'),
        done('2026-11-05'),
        add(1, on: '2026-11-07'),
      ];
      expect(
        days(view(atMost(2), es, '2026-11-07'), '2026-10-31', '2026-11-08'),
        // Before it began; the 1st, 4th and 6th with nothing logged (the 6th
        // is still asked about); today; tomorrow.
        'plain unknown kept over unknown kept unknown plain plain',
      );
    });

    test('over is over at once, and a pause is a pause', () {
      final v = buildItemView(
        atMost(2),
        entries: [add(3, on: '2026-11-07')],
        today: d('2026-11-07'),
        pauses: [pause('2026-11-05', to: '2026-11-06')],
      );
      expect(days(v, '2026-11-05', '2026-11-07'), 'paused paused over');
    });

    test('a day with no limit says nothing', () {
      const weekdays = Schedule(Weekdays({1, 2, 3, 4, 5}));
      final v = view(atMost(2, on: weekdays), [], '2026-11-20');
      expect(
        days(v, '2026-11-13', '2026-11-16'),
        'unknown plain plain unknown',
      );
    });

    test('every day of a week says how the week went', () {
      const week = Schedule(PeriodQuota(QuotaPeriod.week));
      final v = view(atMost(1, on: week), [
        add(1, on: '2026-11-04'),
        add(2, on: '2026-11-10'),
      ], '2026-11-18');
      expect(
        days(v, '2026-11-02', '2026-11-08'),
        List.filled(7, 'kept').join(' '),
      );
      expect(
        days(v, '2026-11-09', '2026-11-15'),
        List.filled(7, 'over').join(' '),
      );
      expect(days(v, '2026-11-16', '2026-11-18'), 'plain plain plain');
    });

    test('something to stop marks only the slips', () {
      final v = view(atMost(0), [
        add(1, on: '2026-11-05'),
        done('2026-11-06'),
      ], '2026-11-07');
      expect(days(v, '2026-11-04', '2026-11-07'), 'plain slipped plain plain');
    });

    test('how much was used on a day', () {
      final undone = add(1, on: mon);
      final v = view(atMost(5), [
        add(1, on: mon),
        add(2, on: mon),
        undone,
        en(EntryOp.void_, on: mon, voids: undone.id),
        add(4, on: tue),
      ], tue);
      expect((usedOn(v, d(mon)), usedOn(v, d(wed))), (3, 0));
    });

    test('the average leaves out today and what nobody knows', () {
      final es = [
        add(3, on: '2026-11-12'),
        add(1, on: '2026-11-13'),
        done('2026-11-14'), // none
        add(9, on: mon), // today
      ];
      expect(averageUse(view(atMost(2), es, mon)), closeTo(4 / 3, 0.001));
      expect(averageUse(view(atMost(2), [], mon)), isNull);
      // Only the last 28 days.
      expect(
        averageUse(view(atMost(2), es, '2026-12-11')),
        closeTo(10 / 3, 0.001),
      );
    });

    test('a week’s limit averages weeks', () {
      const week = Schedule(PeriodQuota(QuotaPeriod.week));
      final v = view(atMost(3, on: week), [
        add(1, on: '2026-11-02'),
        add(1, on: '2026-11-05'),
        add(4, on: '2026-11-10'),
      ], '2026-11-18');
      expect(averageUse(v), 3);
    });
  });

  group('RM7 reminders', () {
    const nine = AtTime('21:00');
    DateTime at(int hour, [int day = 16]) => DateTime.utc(2026, 11, day, hour);

    List<PlannedNotification> planned(
      Item it, {
      List<Entry> es = const [],
      ReminderRule rule = nine,
      DateTime? now,
      List<Pause> pauses = const [],
      UserSettings? settings,
    }) => plan(
      [it],
      [reminder(it, rule)],
      entries: es,
      pauses: pauses,
      settings: settings,
      at: now ?? at(12),
      maxPerItem: null,
    );
    num left(PlannedNotification p) => (p.status! as StatusLimit).left;

    test('a limit says each day what is left', () {
      final out = planned(atMost(2), es: [add(1, on: mon)]);
      expect(out, hasLength(7));
      expect(iso(out.first), '2026-11-16T21:00:00.000Z');
      expect(out.map(left), [1, 2, 2, 2, 2, 2, 2]);
    });

    test('a week’s limit has one each day, not only when it is due', () {
      const week = Schedule(PeriodQuota(QuotaPeriod.week));
      final out = planned(
        atMost(3, on: week),
        es: [add(2, on: mon)],
      );
      expect(out.map(left), [1, 1, 1, 1, 1, 1, 1]);
      expect(out.map((p) => p.id).toSet(), hasLength(7));
      // Into the next week, which starts afresh.
      final later = planned(
        atMost(3, on: week),
        es: [add(2, on: mon)],
        now: at(12, 20),
      );
      expect(later.map(left), [1, 1, 1, 3, 3, 3, 3]);
    });

    test('something to stop says each day its days', () {
      final out = planned(atMost(0), es: [add(1, on: '2026-11-04')]);
      expect(
        [for (final p in out) (p.status! as StatusSinceSlip).days],
        [12, 13, 14, 15, 16, 17, 18],
      );
    });

    test('nothing over the limit, on the day of a slip, or once none is '
        'said', () {
      for (final (it, e) in [
        (atMost(2), add(3, on: mon)),
        (atMost(0), add(1, on: mon)),
        (atMost(2), done(mon)),
      ]) {
        final first = planned(it, es: [e]).first;
        expect(iso(first), '2026-11-17T21:00:00.000Z');
      }
      // At the limit it is worth knowing.
      expect(left(planned(atMost(2), es: [add(2, on: mon)]).first), 0);
    });

    test('nothing while paused, or on a day with no limit', () {
      final out = planned(
        atMost(2, on: const Schedule(Weekdays({1, 2, 3, 4, 5}))),
        pauses: [pause('2026-11-17', to: '2026-11-18')],
      );
      expect(out.map((p) => p.scheduledFor.day), [16, 19, 20]);
      const week = Schedule(PeriodQuota(QuotaPeriod.week));
      final weekly = planned(
        atMost(2, on: week),
        pauses: [pause('2026-11-17', to: '2026-11-18')],
      );
      expect(weekly.map((p) => p.scheduledFor.day), isNot(contains(17)));
    });

    test('at the default time without one of its own', () {
      final out = planned(
        atMost(0),
        rule: const RelativeToDue(0),
        settings: UserSettings(defaultReminderTime: '19:30'),
      );
      expect(iso(out.first), '2026-11-16T19:30:00.000Z');
    });

    test('one that has appeared stays until it is no longer true', () {
      final it = atMost(3);
      ReminderPlan at22(List<Entry> es, {DateTime? now}) => planReminders(
        items: [it],
        reminders: [reminder(it, nine)],
        entries: es,
        now: now ?? at(22),
        zones: const FakeZones(),
      );
      final had = [
        for (final p in planned(it).take(1)) ScheduledNotification.of(p),
      ];
      Iterable<ScheduledNotification> cancelled(ReminderPlan p) =>
          diffPlan(p, had).toCancel;
      expect(cancelled(at22([])), isEmpty);
      Entry late(num n) => en(
        EntryOp.add,
        amount: n,
        on: mon,
        recordedAt: DateTime.utc(2026, 11, 16, 21, 30),
      );
      expect(cancelled(at22([late(1)])), hasLength(1));
      expect(cancelled(at22([], now: at(8, 17))), hasLength(1));
    });

    test('the choice is kept as a time, or as the default', () {
      final it = atMost(2);
      List<Reminder> made(ReminderChoice c) =>
          remindersFor(it, it.versions.single, c, newId: () => 'r', now: t0);
      for (final c in const [
        ReminderChoice(),
        ReminderChoice(time: '21:00'),
        ReminderChoice.off,
      ]) {
        expect(ReminderChoice.of(made(c)), c);
      }
    });
  });
}
