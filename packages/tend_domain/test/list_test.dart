// Lists that alternate (6.6, VR4 to VR8): whose turn it is.
import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

import 'support/fixtures.dart';

const deep = 'a';
const quick = 'b';
const third = 'c';

Variations cleans({
  String start = mon,
  String next = deep,
  OnMissedLine onMissed = OnMissedLine.again,
  List<VariationLine> lines = const [
    VariationLine(deep, 'Deep'),
    VariationLine(quick, 'Quick'),
  ],
}) => Variations.list(
  lines,
  start: ListStart(d(start), next),
  onMissed: onMissed,
);

Schedule on(ScheduleRule rule, [Variations? list]) =>
    Schedule(rule, variations: list ?? cleans());

final everyDay = Every(1, EveryUnit.day, d('2026-11-01'));

Entry done(String day, {String? line, String? voids}) {
  final n = nextN();
  return Entry(
    id: 'e$n',
    userId: 'u1',
    deviceId: 'd1',
    itemId: 'i1',
    op: voids == null ? EntryOp.complete : EntryOp.void_,
    voids: voids,
    lineId: line,
    occurredOn: d(day),
    recordedAt: t0.add(Duration(days: 30, seconds: n)),
    tz: 'UTC',
    idempotencyKey: 'k$n',
  );
}

Entry skipped(String day) {
  final n = nextN();
  return Entry(
    id: 'e$n',
    userId: 'u1',
    deviceId: 'd1',
    itemId: 'i1',
    op: EntryOp.skip,
    occurredOn: d(day),
    recordedAt: t0.add(Duration(days: 30, seconds: n)),
    tz: 'UTC',
    idempotencyKey: 'k$n',
  );
}

/// The name each day from Monday 16 Nov to [to] has, seen on [today].
List<String?> names(
  Item it,
  List<Entry> entries, {
  required String today,
  String? to,
}) => [
  for (final p in evaluateItem(
    item: it,
    entries: entries,
    today: d(today),
    from: it.firstStart,
    to: d(to ?? today),
  ))
    if (!p.occurrence.periodStart.isBefore(d(mon))) p.occurrence.name,
];

ItemView seen(Item it, List<Entry> entries, String today) =>
    buildItemView(it, entries: entries, today: d(today));

void main() {
  group('VR5 what comes next follows what was last done', () {
    final it = item([ver(on(everyDay), from: mon)]);
    List<String?> after(List<Entry> es) => names(it, es, today: tue);

    test('done: the next line', () {
      expect(after([done(mon)]), ['Deep', 'Quick']);
    });

    test('a different one done: the one after it', () {
      expect(after([done(mon, line: quick)]), ['Quick', 'Deep']);
    });

    test('skipped, or missed: the same one again', () {
      expect(after([skipped(mon)]), ['Deep', 'Deep']);
      expect(after([]), ['Deep', 'Deep']);
    });

    test('done and undone: as if it had not happened', () {
      final e = done(mon);
      expect(after([e, done(mon, voids: e.id)]), ['Deep', 'Deep']);
    });

    test('it goes round, and three take turns', () {
      final three = item([
        ver(
          on(
            everyDay,
            cleans(
              lines: const [
                VariationLine(deep, 'A'),
                VariationLine(quick, 'B'),
                VariationLine(third, 'C'),
              ],
            ),
          ),
          from: mon,
        ),
      ]);
      expect(
        names(three, [
          done(mon),
          done(tue),
          done(wed),
          done('2026-11-19'),
        ], today: '2026-11-20'),
        ['A', 'B', 'C', 'A', 'B'],
      );
    });

    test('started but not finished: the same one again, at its amount', () {
      final run = item([
        ver(
          on(everyDay),
          from: mon,
          tracks: [
            const Track(
              id: 'main',
              measurement: Measurement(MeasureType.quantity, unit: 'km'),
              target: Target(
                Comparator.atLeast,
                5,
                lineValues: {deep: 10, quick: 5},
              ),
            ),
          ],
        ),
      ]);
      Entry ran(String day, num km) => Entry(
        id: 'r$day',
        userId: 'u1',
        deviceId: 'd1',
        itemId: 'i1',
        op: EntryOp.add,
        amount: km,
        occurredOn: d(day),
        recordedAt: t0.add(const Duration(days: 30)),
        tz: 'UTC',
        idempotencyKey: 'r$day',
      );
      // 6 of 10 km is short on a long day, though a short day asks for 5.
      final v = seen(run, [ran(mon, 6)], tue);
      expect(v.periods.first.result.state, PeriodState.partial);
      expect(v.current!.occurrence.name, 'Deep');
      expect(v.current!.occurrence.targets['main']!.value, 10);
      final w = seen(run, [ran(mon, 10), ran(tue, 5)], wed);
      expect(
        [for (final p in w.periods) p.occurrence.targets['main']!.value],
        [10, 5, 10],
      );
      expect(w.periods[1].result.state, PeriodState.completed);
    });

    test('days still to come are worked out as if each is done', () {
      expect(names(it, [], today: mon, to: '2026-11-19'), [
        'Deep',
        'Quick',
        'Deep',
        'Quick',
      ]);
      expect(names(it, [skipped(mon)], today: mon, to: wed), [
        'Deep',
        'Deep',
        'Quick',
      ]);
    });

    test('a chore keeps the same one up until it is done', () {
      final chore = item([
        ver(on(const AfterCompletion(3, EveryUnit.day)), from: mon),
      ]);
      expect(seen(chore, [], '2026-11-25').current!.occurrence.name, 'Deep');
      final v = seen(chore, [done('2026-11-25')], '2026-11-28');
      expect(v.current!.occurrence.name, 'Quick');
      expect(
        [for (final n in comingUp(v, count: 3)) n.name],
        ['Quick', 'Deep', 'Quick'],
      );
    });
  });

  group('VR5 on "N times a week" it moves on with each session', () {
    Item gym([Aggregation agg = Aggregation.sum]) => item([
      ver(
        on(const PeriodQuota(QuotaPeriod.week)),
        from: mon,
        tracks: [count(3, agg: agg)],
      ),
    ]);
    Entry session(String day, {String? line}) {
      final n = nextN();
      return Entry(
        id: 'e$n',
        userId: 'u1',
        deviceId: 'd1',
        itemId: 'i1',
        op: EntryOp.add,
        amount: 1,
        lineId: line,
        occurredOn: d(day),
        recordedAt: t0.add(Duration(days: 30, seconds: n)),
        tz: 'UTC',
        idempotencyKey: 'k$n',
      );
    }

    test('within a week, and on into the next', () {
      expect(
        seen(gym(), [session(mon)], tue).current!.occurrence.name,
        'Quick',
      );
      final three = [session(mon), session(tue), session(wed)];
      expect(
        seen(gym(), three, '2026-11-23').current!.occurrence.name,
        'Quick',
      );
      // The finished week is known by the last one done.
      expect(seen(gym(), three, wed).periods.last.occurrence.name, 'Deep');
    });

    test('two taps on one day are one session where days are counted', () {
      final twice = [session(mon), session(mon)];
      expect(seen(gym(), twice, tue).current!.occurrence.name, 'Deep');
      expect(
        seen(
          gym(Aggregation.distinctDays),
          twice,
          tue,
        ).current!.occurrence.name,
        'Quick',
      );
    });
  });

  test('VR6 carry on: the dates decide, whatever happened on them', () {
    final bins = item([
      ver(on(everyDay, cleans(onMissed: OnMissedLine.carryOn)), from: mon),
    ]);
    const want = ['Deep', 'Quick', 'Deep', 'Quick'];
    String? day(List<Entry> es, int i) =>
        names(bins, es, today: '2026-11-19')[i];
    expect(names(bins, [], today: '2026-11-19'), want);
    expect(names(bins, [], today: mon, to: '2026-11-19'), want);
    expect(names(bins, [skipped(mon), done(tue)], today: '2026-11-19'), want);
    // A different one done is recorded, and shifts nothing.
    final other = [done(mon, line: quick)];
    expect(
      [day(other, 0), day(other, 1), day(other, 2)],
      ['Quick', 'Quick', 'Deep'],
    );
  });

  test('VR6 a pause does not shift the dates; VR5 it keeps the same one', () {
    List<String?> next(OnMissedLine onMissed) => [
      for (final n in comingUp(
        seen(item([ver(on(everyDay, cleans(onMissed: onMissed)), from: mon)]), [
          done(mon),
        ], mon),
        count: 2,
        pauses: [
          Pause(
            id: 'p',
            itemId: 'i1',
            from: d(tue),
            to: d(tue),
            createdAt: t0,
            createdBy: 'u1',
          ),
        ],
      ))
        n.name,
    ];
    expect(next(OnMissedLine.carryOn), ['Deep', 'Quick']);
    expect(next(OnMissedLine.again), ['Quick', 'Deep']);
  });

  group('VR7 what was recorded wins', () {
    final it = item([ver(on(everyDay), from: mon)]);

    test('an older completion changes what is next, not what is logged', () {
      final tuesday = done(tue, line: deep); // Monday was missed
      expect(names(it, [tuesday], today: wed), ['Deep', 'Deep', 'Quick']);
      final late = done(mon, line: deep); // "I did it on Monday too"
      expect(names(it, [tuesday, late], today: wed), ['Deep', 'Deep', 'Quick']);
    });

    test('entries that disagree: the latest counts', () {
      expect(
        names(it, [done(mon, line: deep), done(mon, line: quick)], today: tue),
        ['Quick', 'Deep'],
      );
    });

    test('Done records the line that was up, or the one given', () {
      final v = seen(it, [], mon);
      Entry write({String? line}) =>
          markDone(ctx(), v, itemEntries: const [], lineId: line).require;
      expect(write().lineId, deep);
      expect(write(line: quick).lineId, quick);
      expect(Entry.fromRow(write().toRow()).lineId, deep);
      expect(
        skipOccurrence(ctx(), v, itemEntries: const []).require.lineId,
        deep,
      );
    });
  });

  group('VR8 Next up and edits', () {
    /// [it] with its list replaced by [list] from [from].
    Item edited(Item it, Variations list, String from) => item([
      ...it.versions,
      ver(on(it.versions.first.schedule.rule, list), from: from),
    ]);

    test('nextLineOf says what is up, open or not', () {
      final it = item([ver(on(everyDay), from: mon)]);
      expect(nextLineOf(seen(it, [], mon)), deep);
      expect(nextLineOf(seen(it, [done(mon)], mon)), quick);
      expect(nextLineOf(seen(item([ver(daily())]), [], mon)), isNull);
    });

    test('changed after today is done, today stays as it was', () {
      final it = item([ver(on(everyDay), from: mon)]);
      final es = [done(mon, line: deep)];
      final start = listStartFor(seen(it, es, mon), deep);
      expect(start, ListStart(d(tue), deep));
      final next = edited(it, cleans(start: tue, next: deep), mon);
      expect(names(next, es, today: mon, to: wed), ['Deep', 'Deep', 'Quick']);
      expect(nextLineOf(seen(next, es, mon)), deep);
    });

    test('changed while today is open, today takes it', () {
      final it = item([ver(on(everyDay), from: mon)]);
      final start = listStartFor(seen(it, [], mon), quick);
      expect(start, ListStart(d(mon), quick));
      expect(
        names(
          edited(it, cleans(next: quick), mon),
          [],
          today: mon,
          to: tue,
        ),
        ['Quick', 'Deep'],
      );
    });

    test('changed in the middle of a week that is open', () {
      final it = item([ver(on(Every(1, EveryUnit.week, d(mon))), from: mon)]);
      final start = listStartFor(seen(it, [], wed), quick);
      // The week goes on under its own version, and takes the new line.
      final next = edited(
        it,
        cleans(start: start.on.toIso(), next: quick),
        '2026-11-23',
      );
      expect(names(next, [], today: wed, to: '2026-11-30'), [
        'Quick',
        'Deep',
        'Quick',
      ]);
    });

    test('changed while an older one still waits, that one takes it', () {
      Item waits(Variations list) => item([
        ver(
          on(const Weekdays({1, 2, 3, 4, 5, 6, 7}), list),
          from: mon,
          policy: const Policy(onMiss: OnMiss.overdue, trackStreak: false),
        ),
      ]);
      final es = [done(mon, line: deep)];
      final view = seen(waits(cleans()), es, wed);
      expect(view.current!.occurrence.lineId, quick);
      expect(view.isOverdue, isTrue);
      final start = listStartFor(view, deep);
      expect(start, ListStart(d(tue), deep));
      final next = edited(
        waits(cleans()),
        cleans(start: tue, next: deep),
        '2026-11-19',
      );
      expect(seen(next, es, wed).current!.occurrence.lineId, deep);
      expect(nextLineOf(seen(next, es, wed)), deep);
    });

    test('a new start takes the place of a later, older one', () {
      final it = item([ver(on(everyDay), from: mon)]);
      final a = edited(it, cleans(start: tue, next: deep), mon);
      final b = edited(a, cleans(next: quick), mon);
      expect(names(b, [], today: mon, to: wed), ['Quick', 'Deep', 'Quick']);
    });

    test('a renamed line is renamed in history; a removed one is not lost', () {
      final it = item([ver(on(everyDay), from: mon)]);
      final es = [done(mon, line: deep), done(tue, line: quick)];
      final next = edited(
        it,
        cleans(
          start: wed,
          next: third,
          lines: const [
            VariationLine(deep, 'Big clean'),
            VariationLine(third, 'Dust'),
          ],
        ),
        wed,
      );
      expect(names(next, es, today: wed), ['Big clean', 'Quick', 'Dust']);
    });

    test('a list added after today was done starts tomorrow', () {
      final it = item([ver(Schedule(everyDay), from: mon)]);
      final es = [done(mon)];
      final start = listStartFor(seen(it, es, mon), deep);
      final next = edited(it, cleans(start: start.on.toIso()), mon);
      expect(names(next, es, today: mon, to: tue), [null, 'Deep']);
    });
  });

  test('VR7 linesDoneOn says which was done on a day', () {
    final it = item([ver(on(everyDay), from: mon)]);
    final view = seen(it, [done(mon, line: quick), done(tue)], wed);
    expect(linesDoneOn(view, d(mon)), [quick]);
    expect(linesDoneOn(view, d(tue)), [deep]); // none named: the one up
    expect(linesDoneOn(view, d(wed)), isEmpty);
  });

  test('VR2 a reminder names the line and its amount', () {
    final it = item([
      ver(
        on(everyDay),
        from: mon,
        tracks: [
          const Track(
            id: 'main',
            measurement: Measurement(MeasureType.quantity, unit: 'km'),
            target: Target(
              Comparator.atLeast,
              5,
              lineValues: {deep: 10, quick: 5},
            ),
          ),
        ],
      ),
    ]);
    final plan = planReminders(
      items: [it],
      entries: const [],
      reminders: [
        Reminder(
          id: 'r',
          itemId: 'i1',
          rule: const AtTime('18:00'),
          updatedAt: t0,
        ),
      ],
      now: DateTime.utc(2026, 11, 16, 9),
      horizon: const Duration(days: 2),
      zones: zones,
    );
    expect(
      [for (final n in plan.notifications) (n.name, n.lineId, n.amount?.$1)],
      [('Deep', deep, 10), ('Quick', quick, 5)],
    );
  });

  test('VR4 VR6 G3c a list that makes no sense is refused', () {
    List<String> issues(Schedule s, {List<Track>? tracks}) => [
      for (final i in validateVersion(ver(s, tracks: tracks))) i.rule,
    ];
    Track km(Map<String, num> lines, {Map<int, num> days = const {}}) => Track(
      id: 'main',
      measurement: const Measurement(MeasureType.quantity, unit: 'km'),
      target: Target(
        Comparator.atLeast,
        5,
        lineValues: lines,
        dayOverrides: days,
      ),
    );
    const one = [VariationLine(deep, 'Deep')];
    const unnamed = [VariationLine(deep), VariationLine(quick)];
    expect(issues(on(everyDay)), isEmpty);
    expect(issues(on(const OneTime())), ['VR4']);
    expect(issues(on(const AsNeeded())), ['VR4']);
    expect(issues(on(everyDay, cleans(lines: one))), ['VR4']);
    expect(issues(on(everyDay, cleans(lines: const [...one, ...one]))), [
      'VR4',
    ]);
    expect(
      issues(
        on(
          everyDay,
          cleans(
            lines: [for (var i = 0; i < 13; i++) VariationLine('$i', 'x')],
            next: '0',
          ),
        ),
      ),
      ['VR4'],
    );
    expect(issues(on(everyDay, cleans(next: 'gone'))), ['VR4']);
    expect(issues(on(everyDay, cleans(lines: unnamed))), ['VR4', 'VR4']);
    expect(
      issues(
        on(everyDay, cleans(lines: unnamed)),
        tracks: [
          km({deep: 10, quick: 5}),
        ],
      ),
      isEmpty,
    );
    expect(
      issues(
        on(everyDay),
        tracks: [
          km({'gone': 1}),
        ],
      ),
      ['G3c'],
    );
    expect(
      issues(
        on(everyDay),
        tracks: [
          km({deep: 0}),
        ],
      ),
      ['G3c'],
    );
    expect(
      issues(
        on(everyDay),
        tracks: [
          km({}, days: {6: 10}),
        ],
      ),
      ['VR4'],
    );
    expect(
      issues(
        on(const PeriodQuota(QuotaPeriod.week)),
        tracks: [
          km({deep: 2}),
        ],
      ),
      ['G3c'],
    );
    final carry = cleans(onMissed: OnMissedLine.carryOn);
    expect(issues(on(everyDay, carry)), isEmpty);
    expect(issues(on(const PeriodQuota(QuotaPeriod.week), carry)), ['VR6']);
    expect(issues(on(const AfterCompletion(2, EveryUnit.week), carry)), [
      'VR6',
    ]);
  });

  test('VR5 a range from the middle knows what came before', () {
    final it = item([ver(on(everyDay), from: mon)]);
    final part = evaluateItem(
      item: it,
      entries: [done(mon)],
      today: d(tue),
      from: d(tue),
      to: d(tue),
    );
    expect([for (final p in part) p.occurrence.name], ['Quick']);
  });

  test('a list survives being stored', () {
    final s = on(everyDay, cleans(onMissed: OnMissedLine.carryOn));
    expect(Schedule.fromJson(s.toJson()), s);
    const t = Target(Comparator.atLeast, 5, lineValues: {deep: 10});
    expect(Target.fromJson(t.toJson()), t);
  });
}
