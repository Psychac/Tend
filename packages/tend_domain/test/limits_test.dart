// Limits and things to stop (domain spec 7.3, AV1 to AV5).
import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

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
}
