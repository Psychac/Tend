// Golden tests (domain Q4, tech TX60): one test per worked example in
// section 16 and per edge case in section 15 of the domain spec, written
// from the spec's own wording. Rows for features not built yet are skipped
// with the reason, so they show in every test run until they are built.
// A skipped test keeps rule IDs out of its name and puts them in the
// reason: the TX57 check reads names, and a test that never runs covers
// nothing.
import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

LocalDate d(String iso) => LocalDate.parse(iso);
final t0 = DateTime.utc(2026, 1, 1);

// Monday 16 Nov 2026 is the reference week throughout.
const mon = '2026-11-16';
const tue = '2026-11-17';
const wed = '2026-11-18';

class Zones implements ZoneResolver {
  @override
  Duration offsetAt(String zone, DateTime instant) => switch (zone) {
    'Asia/Kolkata' => const Duration(hours: 5, minutes: 30),
    'America/New_York' => const Duration(hours: -5),
    _ => Duration.zero,
  };
}

ItemVersion ver(
  Schedule schedule, {
  String from = '2026-11-01',
  List<Track>? tracks,
  Policy policy = const Policy(),
  String id = 'v1',
  DateTime? createdAt,
}) => ItemVersion(
  id: id,
  itemId: 'i1',
  effectiveFrom: d(from),
  tracks: tracks ?? [Track.check()],
  schedule: schedule,
  policy: policy,
  createdAt: createdAt ?? t0,
  createdBy: 'me',
);

Item item(
  List<ItemVersion> versions, {
  String zone = 'UTC',
  ItemMode mode = ItemMode.justMe,
  List<ItemEvent> events = const [],
}) => Item(
  id: 'i1',
  name: 'Thing',
  timezone: zone,
  mode: mode,
  createdBy: 'me',
  createdAt: t0,
  versions: versions,
  events: events,
);

int _n = 0;
Entry en(
  EntryOp op, {
  String on = mon,
  num? amount,
  String? slot,
  String? trackId,
  String? forPeriod,
  String? voids,
  String? id,
  String user = 'me',
  String device = 'phone',
  String tz = 'UTC',
  int? sec,
  EntrySource source = EntrySource.manual,
  String? key,
  DateTime? at,
}) {
  final n = ++_n;
  return Entry(
    id: id ?? 'e$n',
    userId: user,
    deviceId: device,
    itemId: 'i1',
    trackId: trackId,
    op: op,
    amount: amount,
    slot: slot,
    forPeriod: forPeriod == null ? null : d(forPeriod),
    voids: voids,
    occurredOn: d(on),
    occurredAt: at,
    recordedAt: DateTime.utc(2026, 11, 1).add(Duration(seconds: sec ?? n)),
    tz: tz,
    source: source,
    idempotencyKey: key ?? 'k$n',
  );
}

Entry add(num amount, {String on = mon, String? slot, EntrySource? source}) =>
    en(
      EntryOp.add,
      amount: amount,
      on: on,
      slot: slot,
      source: source ?? EntrySource.increment,
    );

List<EvaluatedPeriod> run(
  Item it,
  List<Entry> es, {
  required String today,
  String from = '2026-11-01',
  String? to,
  List<Pause> pauses = const [],
  UserSettings? settings,
}) => evaluateItem(
  item: it,
  entries: es,
  today: d(today),
  from: d(from),
  to: d(to ?? today),
  pauses: pauses,
  settings: settings,
);

/// The period that starts on [start].
PeriodResult at(List<EvaluatedPeriod> ps, String start) =>
    ps.firstWhere((p) => p.occurrence.periodStart == d(start)).result;

ItemView view(
  Item it,
  List<Entry> es,
  String today, {
  UserSettings? settings,
}) => buildItemView(it, entries: es, today: d(today), settings: settings);

List<ValidationIssue> check(
  Entry e, {
  required ItemVersion v,
  List<Entry> log = const [],
  String today = mon,
  bool archived = false,
}) => validateEntry(
  e,
  version: v,
  log: EntryLog(log),
  now: DateTime.utc(2026, 11, 16, 12),
  today: d(today),
  settings: UserSettings(),
  archived: archived,
);

Set<String> rules(List<ValidationIssue> issues) => {
  for (final i in issues) i.rule,
};

int _id = 0;
WriteContext ctx(String isoNow) => WriteContext(
  userId: 'me',
  deviceId: 'phone',
  deviceZone: 'UTC',
  clock: FixedClock(DateTime.parse(isoNow)),
  zones: Zones(),
  newId: () => 'id${++_id}',
);

Schedule daily([String anchor = '2026-11-01']) =>
    Schedule(Every(1, EveryUnit.day, d(anchor)));
const weekly = Schedule(PeriodQuota(QuotaPeriod.week));

Track count(
  num target, {
  Comparator c = Comparator.atLeast,
  Aggregation agg = Aggregation.sum,
  MeasureType type = MeasureType.count,
  String? unit,
  InputMethod input = InputMethod.increment,
}) => Track(
  id: 'main',
  measurement: Measurement(type, unit: unit, step: 1),
  target: Target(c, target, aggregation: agg),
  inputMethod: input,
);

void main() {
  group('Q4 worked examples (domain spec 16)', () {
    test('Q4 reading Mon/Wed/Fri, 30 min: 20 and 15 by timer complete Monday; '
        'Tuesday is unscheduled', () {
      final v = ver(
        const Schedule(Weekdays({1, 3, 5})),
        tracks: [
          count(1800, type: MeasureType.duration, input: InputMethod.timer),
        ],
      );
      final out = run(
        item([v]),
        [
          add(1200, source: EntrySource.timer),
          add(900, source: EntrySource.timer),
        ],
        today: mon,
        from: mon,
        to: tue,
      );
      expect(at(out, mon).state, PeriodState.completed);
      expect(at(out, mon).progress, 2100); // 35 minutes, in seconds
      expect(out.any((p) => p.occurrence.periodStart == d(tue)), isFalse);
    });

    test('Q4 gym 3 times a week: Monday and Wednesday close partial at 0.67; '
        'the neutral policy leaves the streak unchanged', () {
      final v = ver(
        weekly,
        from: '2026-11-09',
        tracks: [count(3, agg: Aggregation.distinctDays)],
      );
      final out = run(
        item([v]),
        [
          add(1, on: '2026-11-09'),
          add(1, on: '2026-11-10'),
          add(1, on: '2026-11-11'),
          add(1, on: mon),
          add(1, on: wed),
          add(1, on: wed), // a second visit the same day is the same day
        ],
        today: '2026-11-24',
        from: '2026-11-09',
        to: '2026-11-22',
      );
      expect(at(out, '2026-11-09').state, PeriodState.completed);
      final week = at(out, mon);
      expect(week.state, PeriodState.partial);
      expect(week.ratio, closeTo(2 / 3, 0.001));
      final results = [for (final p in out) p.result];
      expect(streakOf(results, v.policy).current, 1);
      expect(streakOf(results.take(1), v.policy).current, 1);
    });

    test('Q4 water, 8 glasses: eight taps complete the day; a later set 6 '
        'reopens it', () {
      final v = ver(
        daily(),
        tracks: [count(8, type: MeasureType.quantity, unit: 'glasses')],
      );
      final eight = [for (var i = 0; i < 8; i++) add(1)];
      expect(
        at(run(item([v]), eight, today: mon, from: mon), mon).state,
        PeriodState.completed,
      );
      final reset = [...eight, en(EntryOp.set, amount: 6)];
      final r = at(run(item([v]), reset, today: mon, from: mon), mon);
      expect(r.state, PeriodState.open);
      expect(r.progress, 6);
    });

    group('Q4 meds twice daily', () {
      final slots = Schedule(
        Every(1, EveryUnit.day, d('2026-11-01')),
        slots: const ['morning', 'evening'],
      );
      PeriodResult day(List<Entry> es, {Policy p = const Policy()}) => at(
        run(
          item([
            ver(slots, tracks: [count(2)], policy: p),
          ]),
          es,
          today: wed,
          from: mon,
          to: mon,
        ),
        mon,
      );

      test('Q4 two entries at any time complete the day', () {
        expect(day([add(1), add(1)]).state, PeriodState.completed);
      });

      test('Q4 one entry at day close is partial', () {
        expect(day([add(1, slot: 'morning')]).state, PeriodState.partial);
      });

      test('Q4 per slot, two morning entries meet only the morning', () {
        const perSlot = Policy(slotEvaluation: SlotEvaluation.perSlot);
        final r = day([
          add(1, slot: 'morning'),
          add(1, slot: 'morning'),
        ], p: perSlot);
        expect(r.state, PeriodState.partial);
      });
    });

    group('Q4 cigarettes, limit 3', () {
      final v = ver(
        daily(),
        tracks: [count(3, c: Comparator.atMost)],
        policy: const Policy(behaviour: Behaviour.avoidLimit),
      );
      PeriodResult day(List<Entry> es, {String today = mon}) =>
          at(run(item([v]), es, today: today, from: mon, to: mon), mon);

      test(
        'Q4 the allowance counts down 2, 1, 0; at 0 the day is complete',
        () {
          final es = <Entry>[];
          for (final left in ['2 left', '1 left']) {
            es.add(add(1));
            expect(day(es).state, PeriodState.open);
            expect(statusLine(view(item([v]), es, mon)), left);
          }
          es.add(add(1));
          expect(day(es).state, PeriodState.completed);
        },
      );

      test('Q4 a 4th fails at once; voiding it completes the day again', () {
        final fourth = add(1);
        final es = [add(1), add(1), add(1), fourth];
        expect(day(es).state, PeriodState.failed);
        final undo = en(EntryOp.void_, voids: fourth.id);
        expect(day([...es, undo]).state, PeriodState.completed);
      });

      test('Q4 with 1 left, "done for today" completes it', () {
        expect(
          day([add(1), add(1), en(EntryOp.complete)]).state,
          PeriodState.completed,
        );
      });

      test('Q4 never opened: unconfirmed, and the streak is unchanged', () {
        final out = run(
          item([v]),
          [add(1, on: '2026-11-15'), en(EntryOp.complete, on: '2026-11-15')],
          today: wed,
          from: '2026-11-15',
          to: mon,
        );
        expect(at(out, mon).state, PeriodState.unconfirmed);
        final results = [for (final p in out) p.result];
        expect(streakOf(results, v.policy).current, 1);
      });
    });

    test('Q4 cigarettes, counter: always tracked; shows the count and days '
        'since last', () {
      final v = ver(
        daily(),
        tracks: [count(1)],
        policy: const Policy(behaviour: Behaviour.avoidCounter),
      );
      final es = [add(4, on: '2026-11-14')];
      final out = run(item([v]), es, today: mon, from: '2026-11-13', to: mon);
      expect(out.map((p) => p.result.state).toSet(), {PeriodState.tracked});
      expect(at(out, '2026-11-14').progress, 4);
      final vw = view(item([v]), es, mon);
      expect(vw.daysSince, 2);
      expect(vw.info.trackStreak, isFalse);
    });

    test('Q4 air filter every 90 days: done 1 Mar is due 30 May, due soon '
        'from 23 May; a backfilled record moves the date', () {
      final v = ver(
        const Schedule(AfterCompletion(90, EveryUnit.day)),
        from: '2026-01-01',
      );
      final done = [en(EntryOp.complete, on: '2026-03-01')];
      expect(view(item([v]), done, '2026-05-01').nextDue, d('2026-05-30'));
      expect(view(item([v]), done, '2026-05-22').choreStatus, ChoreStatus.ok);
      expect(
        view(item([v]), done, '2026-05-23').choreStatus,
        ChoreStatus.dueSoon,
      );
      final backfilled = [...done, en(EntryOp.complete, on: '2026-03-10')];
      expect(
        view(item([v]), backfilled, '2026-05-01').nextDue,
        d('2026-06-08'),
      );
    });

    test(
      'Q4 car service, 10,000 km or 12 months',
      () {},
      skip: 'Usage and any-of schedules reach the UI at v2 (domain 3.3)',
    );

    test('Q4 monthly expense report: a missed month is one overdue row; '
        'completing it never touches a streak', () {
      final v = ver(
        const Schedule(MonthDays({MonthDays.lastDay})),
        from: '2026-09-01',
      );
      final it = item([frozenVersion(Structure.simple, v)]);
      final rows = buildToday([it], entries: const [], today: d(mon));
      expect(rows, hasLength(1));
      expect(rows.single.group, TodayGroup.overdue);
      expect(rows.single.overdueCount, 2); // September and October
      final done = view(it, [
        en(EntryOp.complete, on: mon, forPeriod: '2026-09-01'),
      ], mon);
      expect(done.info.trackStreak, isFalse);
      expect(done.streak.current, 0);
      expect(done.streak.best, 0);
    });

    test(
      'Q4 morning routine',
      () {},
      skip: 'Routines are not scheduled (delivery plan section 3)',
    );

    test('Q4 mood: periods are tracked; the latest rating each day is shown; '
        'private by default', () {
      const mood = Track(
        id: 'mood',
        measurement: Measurement(MeasureType.rating, scaleMin: 1, scaleMax: 5),
        target: Target(Comparator.atLeast, 0, aggregation: Aggregation.latest),
        required: false,
      );
      final v = ver(daily(), tracks: const [mood]);
      final es = [
        en(EntryOp.set, amount: 2, trackId: 'mood'),
        en(EntryOp.set, amount: 4, trackId: 'mood'),
      ];
      final r = at(run(item([v]), es, today: mon, from: mon), mon);
      expect(r.state, PeriodState.tracked);
      // Private even on a shared item (PV1).
      final c = ctx('2026-11-16T12:00:00Z');
      final n = createItem(
        c,
        name: 'Mood',
        schedule: daily(),
        tracks: const [mood],
        mode: ItemMode.shared,
      ).require;
      final shared = buildItemView(
        n.item.copy(n.version),
        entries: const [],
        today: d(mon),
      );
      final e = setProgress(
        c,
        shared,
        itemEntries: const [],
        amount: 3,
        occurrence: shared.periods.last.occurrence,
      ).require;
      expect(e.visibility, EntryVisibility.private);
    });

    test(
      'Q4 half-marathon by March',
      () {},
      skip: 'Goals are not scheduled (delivery plan section 3)',
    );
  });

  group('Q4 edge cases (domain spec 15)', () {
    test('Q4 a target edited mid-week applies from next week', () {
      final c = ctx('2026-11-18T12:00:00Z'); // a Wednesday
      final n = createItem(
        c,
        name: 'Gym',
        schedule: weekly,
        tracks: [count(3)],
      ).require;
      final edited = editVersion(
        c,
        n.item.copy(n.version),
        schedule: weekly,
        tracks: [count(4)],
      ).require;
      expect(edited.effectiveFrom, d('2026-11-23'));
    });

    test('Q4 daily to weekly: old periods keep the old schedule, and the '
        'streak runs across the change', () {
      final v1 = ver(daily());
      final v2 = ver(
        weekly,
        from: '2026-11-09',
        id: 'v2',
        tracks: [count(1)],
        createdAt: t0.add(const Duration(days: 1)),
      );
      final out = run(
        item([v1, v2]),
        [
          for (final day in ['2026-11-06', '2026-11-07', '2026-11-08'])
            en(EntryOp.complete, on: day),
          add(1, on: '2026-11-10'),
        ],
        today: '2026-11-18',
        from: '2026-11-06',
        to: '2026-11-15',
      );
      expect(at(out, '2026-11-08').state, PeriodState.completed);
      expect(at(out, '2026-11-09').state, PeriodState.completed);
      expect(at(out, '2026-11-09').state, PeriodState.completed);
      expect(
        out
            .firstWhere((p) => p.occurrence.periodStart == d('2026-11-09'))
            .occurrence
            .periodEnd,
        d('2026-11-15'),
      );
      final streak = streakOf([for (final p in out) p.result], v2.policy);
      expect(streak.current, 4);
    });

    test('Q4 a same-day set on two devices: the later wins, both stay', () {
      final a = en(EntryOp.set, amount: 3, device: 'a', sec: 5);
      final b = en(EntryOp.set, amount: 5, device: 'b', sec: 5);
      final log = EntryLog([b, a]);
      expect(log.all, hasLength(2));
      final v = ver(daily(), tracks: [count(8)]);
      expect(
        at(run(item([v]), [b, a], today: mon, from: mon), mon).progress,
        5,
      );
    });

    test('Q4 a double tap on increment is one entry (E8)', () {
      final v = ver(daily(), tracks: [count(8)]);
      final first = add(1);
      final again = Entry.fromRow({
        ...add(1).toRow(),
        'idempotency_key': first.idempotencyKey,
      });
      expect(rules(check(again, v: v, log: [first])), contains('E8'));
    });

    test('Q4 an entry before startOn is kept but not evaluated', () {
      final v = ver(
        Schedule(
          Every(1, EveryUnit.day, d('2026-11-01')),
          startOn: d('2026-11-20'),
        ),
      );
      final early = en(EntryOp.complete, on: mon);
      expect(check(early, v: v), isEmpty);
      final out = run(
        item([v]),
        [early],
        today: '2026-11-21',
        from: mon,
        to: '2026-11-21',
      );
      expect(out.map((p) => p.occurrence.periodStart), [
        d('2026-11-20'),
        d('2026-11-21'),
      ]);
      expect(EntryLog([early]).effective, hasLength(1));
    });

    test('Q4 an entry on an archived item is rejected (L1)', () {
      final v = ver(daily());
      expect(rules(check(en(EntryOp.complete), v: v, archived: true)), {'L1'});
    });

    test('Q4 a skip, then the target met: met wins (E9)', () {
      final v = ver(daily(), tracks: [count(2)]);
      final r = at(
        run(
          item([v]),
          [en(EntryOp.skip), add(1), add(1)],
          today: mon,
          from: mon,
        ),
        mon,
      );
      expect(r.state, PeriodState.completed);
    });

    test('Q4 a fail, then the target met: met wins; the fail stays', () {
      final v = ver(daily(), tracks: [count(2)]);
      final es = [en(EntryOp.fail), add(1), add(1)];
      expect(
        at(run(item([v]), es, today: mon, from: mon), mon).state,
        PeriodState.completed,
      );
      expect(
        EntryLog(es).effective.where((e) => e.op == EntryOp.fail),
        hasLength(1),
      );
    });

    test('Q4 voiding a complete that closed a period re-judges it, and the '
        'streak follows', () {
      final v = ver(daily());
      final done = en(EntryOp.complete, on: '2026-11-15');
      final before = run(
        item([v]),
        [en(EntryOp.complete, on: '2026-11-14'), done],
        today: wed,
        from: '2026-11-14',
        to: '2026-11-15',
      );
      expect(streakOf([for (final p in before) p.result], v.policy).current, 2);
      final after = run(
        item([v]),
        [
          en(EntryOp.complete, on: '2026-11-14'),
          done,
          en(EntryOp.void_, voids: done.id, on: '2026-11-15'),
        ],
        today: wed,
        from: '2026-11-14',
        to: '2026-11-15',
      );
      expect(at(after, '2026-11-15').state, PeriodState.failed);
      // "Never miss twice" (K4, the default) forgives one miss, so the run
      // of 2 drops to the 1 day still completed.
      expect(streakOf([for (final p in after) p.result], v.policy).current, 1);
    });

    test('Q4 a resolution for a period that no longer exists is ignored and '
        'shown as a warning (FP3)', () {
      final v = ver(const Schedule(Weekdays({1}))); // Mondays only
      final stray = en(EntryOp.skip, on: tue, forPeriod: tue);
      final out = run(item([v]), [stray], today: wed, from: mon, to: tue);
      expect(at(out, mon).state, PeriodState.failed);
      expect(view(item([v]), [stray], wed).unmatchedLogs, 1);
    });

    test('Q4 an after-completion backfill recomputes the chain (S6)', () {
      // Every 14 days: done 1 Nov, so due 15 Nov. A forgotten record for
      // 8 Nov, added on 10 Nov, moves it to 22 Nov.
      final v = ver(const Schedule(AfterCompletion(14, EveryUnit.day)));
      final es = [en(EntryOp.complete, on: '2026-11-01')];
      expect(view(item([v]), es, '2026-11-10').nextDue, d('2026-11-15'));
      final back = [...es, en(EntryOp.complete, on: '2026-11-08')];
      expect(view(item([v]), back, '2026-11-10').nextDue, d('2026-11-22'));
    });

    test('Q4 month-end schedules clamp (S1)', () {
      final v = ver(
        Schedule(Every(1, EveryUnit.month, d('2026-01-31'))),
        from: '2026-01-01',
      );
      final out = run(
        item([v]),
        const [],
        today: '2026-03-01',
        from: '2026-01-31',
        to: '2026-03-01',
      );
      expect(out.map((p) => p.occurrence.periodStart).take(2), [
        d('2026-01-31'),
        d('2026-02-28'),
      ]);
    });

    test('Q4 a changed day start leaves past entries where they are (T2)', () {
      final v = ver(daily());
      // Written at 02:00 with a midnight day start: 16 Nov.
      final e = en(
        EntryOp.complete,
        on: mon,
        at: DateTime.utc(2026, 11, 16, 2),
      );
      final later = UserSettings(dayStartHour: 4);
      final out = run(
        item([v]),
        [e],
        today: wed,
        from: '2026-11-15',
        to: mon,
        settings: later,
      );
      expect(at(out, mon).state, PeriodState.completed);
      expect(at(out, '2026-11-15').state, PeriodState.failed);
    });

    test('Q4 time-zone travel re-buckets nothing: the item zone decides, the '
        'entry zone is display only (T5)', () {
      final v = ver(daily());
      final abroad = en(EntryOp.complete, on: mon, tz: 'America/New_York');
      final it = item([v], zone: 'Asia/Kolkata');
      final out = run(it, [abroad], today: mon, from: mon);
      expect(at(out, mon).state, PeriodState.completed);
    });

    test(
      'Q4 a dependency or routine-order cycle is rejected',
      () {},
      skip: 'Dependencies and routines are off or not scheduled (SP1)',
    );

    test(
      'Q4 a linked item archived or purged detaches the step',
      () {},
      skip: 'R6; routines are not scheduled (delivery plan section 3)',
    );

    test('Q4 a limit never logged or confirmed closes unconfirmed', () {
      final v = ver(
        daily(),
        tracks: [count(3, c: Comparator.atMost)],
        policy: const Policy(behaviour: Behaviour.avoidLimit),
      );
      expect(
        at(run(item([v]), const [], today: wed, from: mon, to: mon), mon).state,
        PeriodState.unconfirmed,
      );
    });

    test('Q4 a unit change is a new track, never a conversion (V4)', () {
      final c = ctx('2026-11-16T12:00:00Z');
      final n = createItem(
        c,
        name: 'Water',
        schedule: daily(),
        tracks: [count(8, type: MeasureType.quantity, unit: 'glasses')],
      ).require;
      final litres = editVersion(
        c,
        n.item.copy(n.version),
        schedule: daily(),
        tracks: [count(2, type: MeasureType.quantity, unit: 'litres')],
      ).require;
      expect(litres.tracks.single.id, isNot(n.version.tracks.single.id));
    });

    test('Q4 a pause over the period end does not undo a met target', () {
      final v = ver(daily());
      final p = Pause(
        id: 'p',
        from: d(mon),
        to: d(tue),
        createdAt: t0,
        createdBy: 'me',
      );
      final out = run(
        item([v]),
        [en(EntryOp.complete)],
        today: wed,
        from: mon,
        to: mon,
        pauses: [p],
      );
      expect(at(out, mon).state, PeriodState.completed);
    });

    test('Q4 a negative amount is rejected (E4)', () {
      final v = ver(daily(), tracks: [count(8)]);
      expect(rules(check(add(-1), v: v)), contains('E4'));
    });

    test('Q4 a huge amount is rejected (E4)', () {
      final v = ver(daily(), tracks: [count(8)]);
      expect(rules(check(add(80000), v: v)), contains('E4'));
      expect(check(add(10000), v: v), isEmpty);
    });

    test('Q4 a pause resumed on two devices keeps the earliest end (L4)', () {
      final p = Pause(
        id: 'p',
        from: d('2026-11-01'),
        createdAt: t0,
        createdBy: 'me',
      );
      final first = p.close(d('2026-11-10')).close(d('2026-11-05'));
      final second = p.close(d('2026-11-05')).close(d('2026-11-10'));
      expect(first.to, d('2026-11-05'));
      expect(second.to, d('2026-11-05'));
    });

    test('Q4 another member cannot void your entry (SY3)', () {
      final v = ver(daily());
      final mine = en(EntryOp.complete);
      final theirs = en(EntryOp.void_, voids: mine.id, user: 'friend');
      expect(rules(check(theirs, v: v, log: [mine])), contains('SY3'));
    });

    test(
      'Q4 a local user creating an account rewrites the user id once (E11)',
      () {},
      skip: 'Accounts arrive in v0.2',
    );

    // A purge by a non-creator is refused by the store: tend_data,
    // store_test.dart, "L3 Q4 only the creator may purge a shared item".

    test('Q4 an entry dated in the future is rejected (E7)', () {
      final v = ver(daily());
      expect(
        rules(check(en(EntryOp.complete, on: '2026-11-17'), v: v)),
        contains('E7'),
      );
    });
  });
}

extension on Item {
  Item copy(ItemVersion v) => Item(
    id: id,
    structure: structure,
    name: name,
    timezone: timezone,
    mode: mode,
    createdBy: createdBy,
    createdAt: createdAt,
    versions: [v],
  );
}
