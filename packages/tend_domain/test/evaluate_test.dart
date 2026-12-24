import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

final t0 = DateTime.utc(2026, 11, 1);
LocalDate d(String iso) => LocalDate.parse(iso);

int _n = 0;

ItemVersion ver(
  Schedule schedule, {
  String from = '2026-01-05',
  List<Track>? tracks,
  Policy policy = const Policy(),
  String? id,
}) {
  final n = ++_n;
  return ItemVersion(
    id: id ?? 'v$n',
    itemId: 'i1',
    effectiveFrom: d(from),
    tracks: tracks ?? [Track.check()],
    schedule: schedule,
    policy: policy,
    createdAt: t0.add(Duration(seconds: n)),
    createdBy: 'u1',
  );
}

Item item(
  List<ItemVersion> versions, {
  Structure structure = Structure.simple,
  List<ItemEvent> events = const [],
}) => Item(
  id: 'i1',
  structure: structure,
  name: 'x',
  timezone: 'UTC',
  createdBy: 'u1',
  createdAt: t0,
  versions: versions,
  events: events,
);

Entry en(
  EntryOp op, {
  String on = '2026-11-16',
  num? amount,
  int sec = 0,
  String? trackId,
  String? slot,
  String? id,
  String? voids,
  String? forPeriod,
}) {
  final n = ++_n;
  return Entry(
    id: id ?? 'e$n',
    userId: 'u',
    deviceId: 'd',
    itemId: 'i1',
    trackId: trackId,
    op: op,
    amount: amount,
    slot: slot,
    voids: voids,
    forPeriod: forPeriod == null ? null : d(forPeriod),
    occurredOn: d(on),
    recordedAt: t0.add(Duration(seconds: n + sec)),
    tz: 'UTC',
    idempotencyKey: 'k$n',
  );
}

Entry add(
  num amount, {
  String on = '2026-11-16',
  String? slot,
  String? trackId,
}) => en(EntryOp.add, amount: amount, on: on, slot: slot, trackId: trackId);

/// Evaluates one occurrence of a single version, the period containing [on].
PeriodResult judge(
  ItemVersion v,
  List<Entry> entries, {
  required String today,
  String on = '2026-11-16',
  Item? it,
  List<Pause> pauses = const [],
  List<DateSpan> archived = const [],
}) {
  final i = it ?? item([v]);
  final os = occurrences(itemId: 'i1', versions: [v], from: d(on), to: d(on));
  final o = os.first;
  final log = EntryLog(entries);
  return evaluatePeriod(
    occurrence: o,
    version: v,
    entries: log.forPeriod(o.periodStart, o.periodEnd ?? d('9999-12-31')),
    today: d(today),
    profile: profileOf(i, v),
    pauses: pauses,
    archived: archived,
  );
}

final daily = ver(Schedule(Every(1, EveryUnit.day, d('2026-01-05'))));
const weeklyQuota = Schedule(PeriodQuota(QuotaPeriod.week));

Track count(num value, {String id = 'c', bool required = true}) => Track(
  id: id,
  measurement: const Measurement(MeasureType.count),
  target: Target(Comparator.atLeast, value),
  required: required,
);

void main() {
  group('profile (4.3, U2, U3)', () {
    Profile of(
      Schedule s, {
      Policy p = const Policy(),
      Structure st = Structure.simple,
    }) {
      final v = ver(s, policy: p);
      return profileOf(item([v], structure: st), v).profile;
    }

    test('U2 OneTime is a task', () {
      expect(of(const Schedule(OneTime())), Profile.task);
    });

    test('U2 AfterCompletion, Usage, Triggered and AnyOf are chores', () {
      for (final r in [
        const AfterCompletion(1, EveryUnit.month),
        const Usage('m', 10),
        const Triggered('x'),
        const AnyOf([Schedule(AsNeeded())]),
      ]) {
        expect(of(Schedule(r)), Profile.chore, reason: '$r');
      }
    });

    test('U2 a daily or weekday schedule is a habit', () {
      expect(
        of(Schedule(Every(1, EveryUnit.day, d('2026-01-05')))),
        Profile.habit,
      );
      expect(of(const Schedule(Weekdays({1, 3, 5}))), Profile.habit);
    });

    test(
      'U2 a weekly period is still a habit; a longer one is a recurring task',
      () {
        expect(
          of(Schedule(Every(1, EveryUnit.week, d('2026-01-05')))),
          Profile.habit,
        );
        expect(
          of(Schedule(Every(2, EveryUnit.week, d('2026-01-05')))),
          Profile.recurringTask,
        );
        expect(
          of(Schedule(Every(1, EveryUnit.month, d('2026-01-05')))),
          Profile.recurringTask,
        );
      },
    );

    test('U2 calendar days are judged by how often they recur', () {
      // Worked example 16, "Monthly expense report".
      expect(
        of(const Schedule(MonthDays({MonthDays.lastDay}))),
        Profile.recurringTask,
      );
      expect(of(const Schedule(MonthDays({1, 15}))), Profile.recurringTask);
      expect(
        of(const Schedule(MonthDays({1, 6, 11, 16, 21, 26}))),
        Profile.habit,
      );
      expect(
        of(const Schedule(NthWeekday(-1, DateTime.friday))),
        Profile.recurringTask,
      );
      expect(
        of(const Schedule(YearDates([YearDate(3, 14)]))),
        Profile.recurringTask,
      );
      expect(of(const Schedule(Weekdays({1}))), Profile.habit);
      expect(of(const Schedule(Weekdays({1, 3, 5}))), Profile.habit);
    });

    test('U3 habitMaxPeriodDays moves the cut-off', () {
      final s = Schedule(Every(2, EveryUnit.week, d('2026-01-05')));
      expect(of(s, p: const Policy(habitMaxPeriodDays: 14)), Profile.habit);
    });

    test('U2 PeriodQuota is a habit even for a month', () {
      expect(of(const Schedule(PeriodQuota(QuotaPeriod.month))), Profile.habit);
    });

    test('U2 AsNeeded is a habit without periods (HB3)', () {
      final v = ver(const Schedule(AsNeeded()));
      final info = profileOf(item([v]), v);
      expect(info.profile, Profile.habit);
      expect(info.hasPeriods, isFalse);
      expect(info.trackStreak, isFalse);
    });

    test('U2 any avoid policy makes a habit, whatever the schedule', () {
      expect(
        of(
          const Schedule(OneTime()),
          p: const Policy(behaviour: Behaviour.avoidLimit),
        ),
        Profile.habit,
      );
    });

    test('U1 routine and goal structures give those profiles', () {
      expect(
        of(const Schedule(AsNeeded()), st: Structure.routine),
        Profile.routine,
      );
      expect(of(const Schedule(AsNeeded()), st: Structure.goal), Profile.goal);
    });

    test('U2 habits fail on a miss and keep a streak; others go overdue', () {
      final h = profileOf(item([daily]), daily);
      expect(h.onMiss, OnMiss.fail);
      expect(h.trackStreak, isTrue);
      final c = ver(const Schedule(AfterCompletion(1, EveryUnit.month)));
      final chore = profileOf(item([c]), c);
      expect(chore.onMiss, OnMiss.overdue);
      expect(chore.trackStreak, isFalse);
    });

    test('U3 a preset can make a weekly habit overdue instead of failed', () {
      final v = ver(
        weeklyQuota,
        policy: const Policy(onMiss: OnMiss.overdue, trackStreak: false),
      );
      final info = profileOf(item([v]), v);
      expect(info.profile, Profile.habit);
      expect(info.onMiss, OnMiss.overdue);
      expect(info.trackStreak, isFalse);
    });

    test('K7 an avoid counter keeps no streak', () {
      final v = ver(
        Schedule(Every(1, EveryUnit.day, d('2026-01-05'))),
        policy: const Policy(behaviour: Behaviour.avoidCounter),
      );
      expect(profileOf(item([v]), v).trackStreak, isFalse);
    });

    test('U5 the profile follows the current version', () {
      final old = ver(Schedule(Every(1, EveryUnit.day, d('2026-01-05'))));
      final next = ver(const Schedule(OneTime()), from: '2026-11-01');
      expect(profileOf(item([old, next]), old).profile, Profile.habit);
      expect(profileOf(item([old, next]), next).profile, Profile.task);
    });
  });

  group('build habits (7.3 step 2, 7.2)', () {
    test('7.2 before the period starts it is upcoming', () {
      expect(judge(daily, [], today: '2026-11-15').state, PeriodState.upcoming);
    });

    test('7.2 during the period, unmet, it is open', () {
      expect(judge(daily, [], today: '2026-11-16').state, PeriodState.open);
    });

    test('E3 a complete entry meets a check habit', () {
      final r = judge(daily, [en(EntryOp.complete)], today: '2026-11-16');
      expect(r.state, PeriodState.completed);
      expect(r.ratio, 1);
    });

    test('P2 a period met early is completed at once, later entries do not change it', () {
      final v = ver(weeklyQuota, tracks: [count(3)]);
      final es = [
        add(1, on: '2026-11-16'),
        add(1, on: '2026-11-17'),
        add(1, on: '2026-11-18'),
      ];
      expect(judge(v, es, today: '2026-11-18').state, PeriodState.completed);
      es.add(add(5, on: '2026-11-19'));
      expect(judge(v, es, today: '2026-11-25').state, PeriodState.completed);
    });

    test('7.2 closed with some progress is partial', () {
      final v = ver(weeklyQuota, tracks: [count(3)]);
      final r = judge(v, [add(1, on: '2026-11-17')], today: '2026-11-25');
      expect(r.state, PeriodState.partial);
      expect(r.ratio, closeTo(1 / 3, 1e-9));
    });

    test('7.2 closed with none is failed', () {
      final v = ver(weeklyQuota, tracks: [count(3)]);
      expect(judge(v, [], today: '2026-11-25').state, PeriodState.failed);
    });

    test('P1 a day closes at the end of the day', () {
      expect(judge(daily, [], today: '2026-11-17').state, PeriodState.failed);
    });

    test('P1 a week stays open for its one grace day', () {
      final v = ver(weeklyQuota, tracks: [count(3)]);
      expect(judge(v, [], today: '2026-11-23').state, PeriodState.open);
      expect(judge(v, [], today: '2026-11-24').state, PeriodState.failed);
    });

    test('P1 a late entry inside grace still counts', () {
      final v = ver(weeklyQuota, tracks: [count(1)]);
      final late = add(1, on: '2026-11-23');
      // 23 Nov belongs to the next week, so use forPeriod to log it late.
      final fixed = en(
        EntryOp.add,
        amount: 1,
        on: '2026-11-23',
        forPeriod: '2026-11-16',
      );
      expect(judge(v, [late], today: '2026-11-23').state, PeriodState.open);
      expect(
        judge(v, [fixed], today: '2026-11-23').state,
        PeriodState.completed,
      );
    });

    test('P1 the version grace setting changes when a period closes', () {
      final v = ver(
        weeklyQuota,
        tracks: [count(3)],
        policy: const Policy(graceDays: 3),
      );
      expect(judge(v, [], today: '2026-11-25').state, PeriodState.open);
      expect(judge(v, [], today: '2026-11-26').state, PeriodState.failed);
    });

    test(
      'FP4 missed is derived, never stored: removing the cause reopens it',
      () {
        final v = ver(weeklyQuota, tracks: [count(1)]);
        final a = en(EntryOp.add, amount: 1, on: '2026-11-17', id: 'a');
        final voided = EntryLog([
          a,
          en(EntryOp.void_, voids: 'a', on: '2026-11-17'),
        ]);
        final o = occurrences(
          itemId: 'i1',
          versions: [v],
          from: d('2026-11-16'),
          to: d('2026-11-16'),
        ).first;
        PeriodResult run(EntryLog log) => evaluatePeriod(
          occurrence: o,
          version: v,
          entries: log.forPeriod(o.periodStart, o.periodEnd!),
          today: d('2026-11-30'),
          profile: profileOf(item([v]), v),
        );
        expect(run(EntryLog([a])).state, PeriodState.completed);
        expect(run(voided).state, PeriodState.failed);
      },
    );
  });

  group('resolutions, pauses and archive (E9, L1, L2)', () {
    test('E9 skip makes the period skipped (user)', () {
      final r = judge(daily, [en(EntryOp.skip)], today: '2026-11-20');
      expect(r.state, PeriodState.skipped);
      expect(r.skipReason, SkipReason.user);
    });

    test('E9 cancel makes the period skipped (cancelled)', () {
      final r = judge(daily, [en(EntryOp.cancel)], today: '2026-11-20');
      expect(r.skipReason, SkipReason.cancelled);
    });

    test('E9 an explicit fail is failed even before the period closes', () {
      expect(
        judge(daily, [en(EntryOp.fail)], today: '2026-11-16').state,
        PeriodState.failed,
      );
    });

    test('E9 a met target wins over skip and fail', () {
      final es = [
        en(EntryOp.skip),
        en(EntryOp.complete, sec: 1),
        en(EntryOp.fail, sec: 2),
      ];
      expect(
        judge(daily, es, today: '2026-11-20').state,
        PeriodState.completed,
      );
    });

    test('E9 the latest of skip and fail wins', () {
      expect(
        judge(daily, [
          en(EntryOp.skip),
          en(EntryOp.fail, sec: 1),
        ], today: '2026-11-20').state,
        PeriodState.failed,
      );
      expect(
        judge(daily, [
          en(EntryOp.fail),
          en(EntryOp.skip, sec: 1),
        ], today: '2026-11-20').state,
        PeriodState.skipped,
      );
    });

    test('L2 a period whose last day is in a pause is skipped (pause)', () {
      final p = Pause(
        id: 'p',
        from: d('2026-11-10'),
        to: d('2026-11-20'),
        createdAt: t0,
        createdBy: 'u',
      );
      final r = judge(daily, [], today: '2026-11-25', pauses: [p]);
      expect(r.state, PeriodState.skipped);
      expect(r.skipReason, SkipReason.pause);
    });

    test('L2 an open-ended pause covers every later period', () {
      final p = Pause(
        id: 'p',
        from: d('2026-11-10'),
        createdAt: t0,
        createdBy: 'u',
      );
      expect(
        judge(daily, [], today: '2026-12-25', pauses: [p]).skipReason,
        SkipReason.pause,
      );
    });

    test('L2 entries made during a pause are accepted and count', () {
      final p = Pause(
        id: 'p',
        from: d('2026-11-10'),
        to: d('2026-11-20'),
        createdAt: t0,
        createdBy: 'u',
      );
      final r = judge(
        daily,
        [en(EntryOp.complete)],
        today: '2026-11-25',
        pauses: [p],
      );
      expect(r.state, PeriodState.completed);
    });

    test('L2 a pause that does not cover the last day does not skip', () {
      final p = Pause(
        id: 'p',
        from: d('2026-11-17'),
        to: d('2026-11-20'),
        createdAt: t0,
        createdBy: 'u',
      );
      expect(
        judge(daily, [], today: '2026-11-25', pauses: [p]).state,
        PeriodState.failed,
      );
    });

    test('L1 a period closed while archived is skipped (archived)', () {
      final r = judge(
        daily,
        [],
        today: '2026-11-25',
        archived: [DateSpan(d('2026-11-10'))],
      );
      expect(r.state, PeriodState.skipped);
      expect(r.skipReason, SkipReason.archived);
    });

    test('L1 a week archived during its grace day is skipped, not failed', () {
      final v = ver(weeklyQuota, tracks: [count(3)], from: '2026-11-02');
      final r = judge(
        v,
        [add(1, on: '2026-11-03')],
        on: '2026-11-02',
        today: '2026-11-20',
        archived: [DateSpan(d('2026-11-09'))],
      );
      expect(r.state, PeriodState.skipped);
      expect(r.skipReason, SkipReason.archived);
    });

    test('L1 a week archived after it closed stays as judged', () {
      final v = ver(weeklyQuota, tracks: [count(3)], from: '2026-11-02');
      final r = judge(
        v,
        [add(1, on: '2026-11-03')],
        on: '2026-11-02',
        today: '2026-11-20',
        archived: [DateSpan(d('2026-11-10'))],
      );
      expect(r.state, PeriodState.partial);
    });

    test('L1 archived spans come from archive and restore events', () {
      ItemEvent ev(String id, ItemEventKind k, String on, int sec) => ItemEvent(
        id: id,
        itemId: 'i1',
        kind: k,
        onDate: d(on),
        recordedAt: t0.add(Duration(seconds: sec)),
        userId: 'u',
      );
      final spans = archivedSpans([
        ev('a', ItemEventKind.archive, '2026-11-01', 1),
        ev('b', ItemEventKind.restore, '2026-11-10', 2),
        ev('c', ItemEventKind.archive, '2026-11-20', 3),
      ]);
      expect(spans.length, 2);
      expect(spans[0].from, d('2026-11-01'));
      expect(spans[0].to, d('2026-11-09'));
      expect(spans[1].from, d('2026-11-20'));
      expect(spans[1].to, isNull);
    });

    test('L1 archive state is the latest archive or restore event', () {
      ItemEvent ev(String id, ItemEventKind k, int sec) => ItemEvent(
        id: id,
        itemId: 'i1',
        kind: k,
        onDate: d('2026-11-01'),
        recordedAt: t0.add(Duration(seconds: sec)),
        userId: 'u',
      );
      expect(isArchived(const []), isFalse);
      expect(isArchived([ev('a', ItemEventKind.archive, 1)]), isTrue);
      expect(
        isArchived([
          ev('a', ItemEventKind.archive, 1),
          ev('b', ItemEventKind.restore, 2),
        ]),
        isFalse,
      );
    });

    test('L1 restoring on the day it was archived leaves no archived day', () {
      ItemEvent ev(String id, ItemEventKind k, int sec) => ItemEvent(
        id: id,
        itemId: 'i1',
        kind: k,
        onDate: d('2026-11-10'),
        recordedAt: t0.add(Duration(seconds: sec)),
        userId: 'u',
      );
      final spans = archivedSpans([
        ev('a', ItemEventKind.archive, 1),
        ev('b', ItemEventKind.restore, 2),
      ]);
      expect(spans, isEmpty);
    });

    test('L1 archive and restore in the same instant: the later one wins', () {
      ItemEvent ev(String id, ItemEventKind k) => ItemEvent(
        id: id,
        itemId: 'i1',
        kind: k,
        onDate: d('2026-11-01'),
        recordedAt: t0,
        userId: 'u',
      );
      // Ids sort the other way round on purpose: order given decides.
      final archive = ev('z', ItemEventKind.archive);
      final restore = ev('a', ItemEventKind.restore);
      expect(isArchived([archive, restore]), isFalse);
      expect(isArchived([restore, archive]), isTrue);
      expect(
        archivedSpans([archive, restore]),
        isEmpty,
      ); // same day: no archived day
      expect(archivedSpans([restore, archive]).single.to, isNull);
    });

    test('L5 goal status events do not affect archive state', () {
      final e = ItemEvent(
        id: 'g',
        itemId: 'i1',
        kind: ItemEventKind.achieved,
        onDate: d('2026-11-01'),
        recordedAt: t0,
        userId: 'u',
      );
      expect(isArchived([e]), isFalse);
      expect(archivedSpans([e]), isEmpty);
    });
  });

  group('several tracks and slots (7.3 step 5, S8, S9, M3)', () {
    final two = ver(
      weeklyQuota,
      tracks: [
        count(2, id: 'a'),
        count(2, id: 'b'),
      ],
    );

    test('M3 completed only when every required track is met', () {
      final es = [add(2, trackId: 'a'), add(2, trackId: 'b')];
      expect(judge(two, es, today: '2026-11-18').state, PeriodState.completed);
    });

    test('M3 one track met leaves the period open, then partial', () {
      final es = [add(2, trackId: 'a')];
      expect(judge(two, es, today: '2026-11-18').state, PeriodState.open);
      expect(judge(two, es, today: '2026-12-01').state, PeriodState.partial);
    });

    test('7.3 failed when no track progressed', () {
      expect(judge(two, [], today: '2026-12-01').state, PeriodState.failed);
    });

    test('M3 an optional track never affects the result', () {
      final v = ver(
        weeklyQuota,
        tracks: [
          count(2, id: 'a'),
          count(9, id: 'b', required: false),
        ],
      );
      expect(
        judge(v, [add(2, trackId: 'a')], today: '2026-11-18').state,
        PeriodState.completed,
      );
    });

    test(
      'S8 with total evaluation two doses in the morning meet twice a day',
      () {
        final v = ver(
          Schedule(
            Every(1, EveryUnit.day, d('2026-01-05')),
            slots: const ['morning', 'evening'],
          ),
          tracks: [count(2)],
        );
        final es = [add(1, slot: 'morning'), add(1, slot: 'morning')];
        expect(judge(v, es, today: '2026-11-16').state, PeriodState.completed);
      },
    );

    test('S9 with per-slot evaluation each slot needs its share', () {
      final v = ver(
        Schedule(
          Every(1, EveryUnit.day, d('2026-01-05')),
          slots: const ['morning', 'evening'],
        ),
        tracks: [count(2)],
        policy: const Policy(slotEvaluation: SlotEvaluation.perSlot),
      );
      final twoInMorning = [add(1, slot: 'morning'), add(1, slot: 'morning')];
      expect(
        judge(v, twoInMorning, today: '2026-11-16').state,
        PeriodState.open,
      );
      final both = [add(1, slot: 'morning'), add(1, slot: 'evening')];
      expect(judge(v, both, today: '2026-11-16').state, PeriodState.completed);
    });

    test('S9 the ratio is slots met over slots', () {
      final v = ver(
        Schedule(
          Every(1, EveryUnit.day, d('2026-01-05')),
          slots: const ['morning', 'evening'],
        ),
        tracks: [count(2)],
        policy: const Policy(slotEvaluation: SlotEvaluation.perSlot),
      );
      final r = judge(v, [add(1, slot: 'morning')], today: '2026-11-17');
      expect(r.state, PeriodState.partial);
      expect(r.ratio, 0.5);
    });

    test('S9 an entry with no slot counts to totals but to no slot', () {
      final v = ver(
        Schedule(
          Every(1, EveryUnit.day, d('2026-01-05')),
          slots: const ['morning', 'evening'],
        ),
        tracks: [count(2)],
        policy: const Policy(slotEvaluation: SlotEvaluation.perSlot),
      );
      expect(judge(v, [add(2)], today: '2026-11-16').state, PeriodState.open);
    });

    test('G3 the resolved weekday target is what is judged', () {
      final v = ver(
        Schedule(Every(1, EveryUnit.day, d('2026-01-05'))),
        tracks: const [
          Track(
            id: 'm',
            measurement: Measurement(MeasureType.duration),
            target: Target(
              Comparator.atLeast,
              20,
              dayOverrides: {DateTime.saturday: 45},
            ),
          ),
        ],
      );
      // 21 Nov 2026 is a Saturday.
      final r = judge(
        v,
        [add(30, on: '2026-11-21')],
        today: '2026-11-21',
        on: '2026-11-21',
      );
      expect(r.state, PeriodState.open);
      expect(r.target, 45);
    });
  });

  group('avoid habits (7.3 steps 3 and 4, AV1 to AV3, K7)', () {
    ItemVersion limit(num n, {Policy? policy}) => ver(
      Schedule(Every(1, EveryUnit.day, d('2026-01-05'))),
      tracks: [
        Track(
          id: 'c',
          measurement: const Measurement(MeasureType.count),
          target: Target(Comparator.atMost, n),
        ),
      ],
      policy: policy ?? const Policy(behaviour: Behaviour.avoidLimit),
    );

    test('7.3 under the limit stays open until the day is confirmed', () {
      expect(
        judge(limit(3), [add(1)], today: '2026-11-16').state,
        PeriodState.open,
      );
    });

    test('7.3 confirming the day under the limit completes it', () {
      final r = judge(limit(3), [
        add(1),
        en(EntryOp.complete),
      ], today: '2026-11-16');
      expect(r.state, PeriodState.completed);
    });

    test('7.3 using the allowance up exactly completes it', () {
      expect(
        judge(limit(2), [add(2)], today: '2026-11-16').state,
        PeriodState.completed,
      );
    });

    test('7.3 one more after the allowance is used up fails immediately', () {
      expect(
        judge(limit(2), [add(3)], today: '2026-11-16').state,
        PeriodState.failed,
      );
    });

    test('7.3 lowering the entries reverses the failure', () {
      final over = [add(2), add(1, on: '2026-11-16')];
      expect(
        judge(limit(2), over, today: '2026-11-16').state,
        PeriodState.failed,
      );
      expect(
        judge(limit(2), [add(2)], today: '2026-11-16').state,
        PeriodState.completed,
      );
    });

    test('AV3 limit 0 is not complete until confirmed', () {
      expect(judge(limit(0), [], today: '2026-11-16').state, PeriodState.open);
      expect(
        judge(limit(0), [en(EntryOp.complete)], today: '2026-11-16').state,
        PeriodState.completed,
      );
    });

    test('AV3 any slip at limit 0 fails the day, even if confirmed', () {
      expect(
        judge(limit(0), [add(1)], today: '2026-11-16').state,
        PeriodState.failed,
      );
      expect(
        judge(limit(0), [
          add(1),
          en(EntryOp.complete),
        ], today: '2026-11-16').state,
        PeriodState.failed,
      );
    });

    test('7.3 a closed, unconfirmed day is unconfirmed, never a success', () {
      expect(
        judge(limit(3), [add(1)], today: '2026-11-18').state,
        PeriodState.unconfirmed,
      );
      expect(
        judge(limit(0), [], today: '2026-11-18').state,
        PeriodState.unconfirmed,
      );
    });

    test('7.3 limitResolution auto counts an unconfirmed day as completed', () {
      final v = limit(
        3,
        policy: const Policy(
          behaviour: Behaviour.avoidLimit,
          limitResolution: LimitResolution.auto,
        ),
      );
      expect(
        judge(v, [add(1)], today: '2026-11-18').state,
        PeriodState.completed,
      );
    });

    test('7.3 a skip or pause still applies to a limit day', () {
      expect(
        judge(limit(3), [en(EntryOp.skip)], today: '2026-11-18').skipReason,
        SkipReason.user,
      );
    });

    test('7.3 step 4 an avoid counter is always tracked', () {
      final v = ver(
        Schedule(Every(1, EveryUnit.day, d('2026-01-05'))),
        tracks: [count(1)],
        policy: const Policy(behaviour: Behaviour.avoidCounter),
      );
      expect(
        judge(v, [add(4)], today: '2026-11-16').state,
        PeriodState.tracked,
      );
      expect(judge(v, [], today: '2026-11-30').state, PeriodState.tracked);
    });

    test(
      'AV2 a counter is only numbers: tracked even with a target, no streak',
      () {
        final v = ver(
          Schedule(Every(1, EveryUnit.day, d('2026-01-05'))),
          tracks: [
            const Track(
              id: 'c',
              measurement: Measurement(MeasureType.count),
              target: Target(Comparator.atMost, 2),
            ),
          ],
          policy: const Policy(behaviour: Behaviour.avoidCounter),
        );
        // Over the "limit", under it, and nothing at all: all just tracked.
        for (final es in [
          [add(5, on: '2026-11-16')],
          [add(1, on: '2026-11-16')],
          <Entry>[],
        ]) {
          final r = judge(v, es, today: '2026-11-30');
          expect(r.state, PeriodState.tracked);
        }
        expect(judge(v, [add(5)], today: '2026-11-16').progress, 5);
        expect(profileOf(item([v]), v).trackStreak, isFalse);
      },
    );

    test('RT3 a rating track with no target is tracked', () {
      final v = ver(
        Schedule(Every(1, EveryUnit.day, d('2026-01-05'))),
        tracks: const [
          Track(id: 'mood', measurement: Measurement(MeasureType.rating)),
        ],
      );
      expect(
        judge(v, [
          en(EntryOp.set, amount: 4, trackId: 'mood'),
        ], today: '2026-11-18').state,
        PeriodState.tracked,
      );
    });

    test(
      'AV1 days since the last slip comes from the latest effective entry',
      () {
        final es = [add(1, on: '2026-11-10'), add(1, on: '2026-11-14')];
        expect(daysSinceLast(es, d('2026-11-16')), 2);
        expect(daysSinceLast(const [], d('2026-11-16')), isNull);
      },
    );

    test(
      'QS16 one rule for done: last done, days since and done today agree',
      () {
        final step = Entry(
          id: 'step',
          userId: 'u',
          deviceId: 'd',
          itemId: 'i1',
          op: EntryOp.complete,
          subItemId: 'sub',
          occurredOn: d('2026-11-16'),
          recordedAt: DateTime.utc(2026, 11, 16),
          tz: 'UTC',
          idempotencyKey: 'k-step',
        );
        final es = [
          en(EntryOp.complete, on: '2026-11-12'),
          add(2, on: '2026-11-14'),
          add(0, on: '2026-11-15'),
          en(EntryOp.set, amount: 0, on: '2026-11-16'),
          en(EntryOp.skip, on: '2026-11-16'),
          step,
        ];
        expect(es.map(countsAsDone), [true, true, false, false, false, false]);
        expect(lastDoneOn(es), d('2026-11-14'));
        expect(daysSinceLast(es, d('2026-11-16')), 2);
        expect(doneTodayEntry(es, d('2026-11-16')), isNull);
        expect(doneTodayEntry(es, d('2026-11-14')), es[1]);
      },
    );

    test('AV1 a set of zero is not a slip', () {
      final es = [
        add(1, on: '2026-11-10'),
        en(EntryOp.set, amount: 0, on: '2026-11-14'),
      ];
      expect(daysSinceLast(es, d('2026-11-16')), 6);
    });

    test('K7 an avoid limit streak counts consecutive completed periods', () {
      const done = PeriodResult(state: PeriodState.completed);
      const fail = PeriodResult(state: PeriodState.failed);
      final s = streakOf([
        done,
        done,
        fail,
        fail,
        done,
      ], const Policy(behaviour: Behaviour.avoidLimit));
      expect(s.best, 2);
      expect(s.current, 1);
    });
  });

  group('maintenance records (CH3)', () {
    Entry record(Entry e, {String? by, int? secs, num? cost, String? note}) =>
        Entry.fromRow({
          ...e.toRow(),
          'performed_by': by,
          'duration_seconds': secs,
          'cost': cost,
          'note': note,
        });

    test(
      'CH3 a record is an ordinary completion; its details change nothing',
      () {
        for (final v in [
          daily,
          ver(const Schedule(AfterCompletion(1, EveryUnit.month))),
        ]) {
          final plain = en(EntryOp.complete, id: 'x');
          final detailed = record(
            plain,
            by: 'the plumber',
            secs: 5400,
            cost: 1200,
            note: 'replaced the washer',
          );
          final a = judge(v, [plain], today: '2026-11-20');
          final b = judge(v, [detailed], today: '2026-11-20');
          expect(b.state, PeriodState.completed);
          expect(
            [b.state, b.progress, b.ratio, b.overdue, b.severity],
            [a.state, a.progress, a.ratio, a.overdue, a.severity],
          );
        }
      },
    );

    test(
      'CH3 a duration on a record never counts toward a duration target',
      () {
        final v = ver(
          Schedule(Every(1, EveryUnit.day, d('2026-01-05'))),
          tracks: [
            const Track(
              id: 'main',
              measurement: Measurement(MeasureType.duration),
              target: Target(Comparator.atLeast, 1800),
            ),
          ],
        );
        final r = judge(v, [
          record(en(EntryOp.add, amount: 600, trackId: 'main'), secs: 3600),
        ], today: '2026-11-16');
        expect(r.progress, 600);
        expect(r.state, PeriodState.open);
      },
    );
  });

  group('recurring tasks (TK5)', () {
    // Worked example 16, "Monthly expense report": the 25th, waits until done.
    final report = ver(
      const Schedule(MonthDays({25})),
      from: '2026-10-01',
      policy: const Policy(onMiss: OnMiss.overdue),
    );
    List<EvaluatedPeriod> months(List<Entry> es, String today) => evaluateItem(
      item: item([report]),
      entries: es,
      today: d(today),
      from: d('2026-10-01'),
      to: d('2026-12-31'),
    );

    test('TK5 each month is its own instance, completed on its own', () {
      // October done late, in November; November not done yet.
      final out = months([
        en(EntryOp.complete, on: '2026-11-02', forPeriod: '2026-10-25'),
      ], '2026-11-30');
      final byDue = {for (final p in out) p.occurrence.dueOn: p.result};
      expect(byDue[d('2026-10-25')]!.state, PeriodState.completed);
      expect(byDue[d('2026-11-25')]!.state, PeriodState.open);
      expect(byDue[d('2026-11-25')]!.overdue, isTrue);
      expect(byDue[d('2026-12-25')]!.state, PeriodState.upcoming);
    });

    test('TK5 completing one month does not complete the next', () {
      final out = months([
        en(EntryOp.complete, on: '2026-10-25'),
      ], '2026-11-26');
      final states = [for (final p in out) p.result.state];
      expect(states.first, PeriodState.completed);
      expect(states.where((s) => s == PeriodState.completed), hasLength(1));
    });
  });

  group('overdue and severity (S4, S4a, TK1, TK2, CH1, CH2)', () {
    final task = ver(
      Schedule(const OneTime(), startOn: d('2026-11-01')),
      from: '2026-11-01',
    );

    // A one-off due 2026-11-10.
    final due = ver(
      Schedule(OneTime(d('2026-11-10')), startOn: d('2026-11-01')),
      from: '2026-11-01',
    );

    test('TK1 a task before its due date is open, not overdue', () {
      final r = judge(due, [], today: '2026-11-09', on: '2026-11-05');
      expect(r.state, PeriodState.open);
      expect(r.overdue, isFalse);
    });

    test('TK1 a task past its due date is open and overdue', () {
      final r = judge(due, [], today: '2026-11-13', on: '2026-11-05');
      expect(r.state, PeriodState.open);
      expect(r.overdue, isTrue);
      expect(r.daysLate, 3);
    });

    test('TK2 a task never becomes failed, however late', () {
      final r = judge(due, [], today: '2027-11-13', on: '2026-11-05');
      expect(r.state, PeriodState.open);
      expect(r.overdue, isTrue);
    });

    test(
      'TK1 a complete entry completes a task and it is no longer overdue',
      () {
        final r = judge(
          due,
          [en(EntryOp.complete, on: '2026-11-12', forPeriod: '2026-11-01')],
          today: '2026-11-13',
          on: '2026-11-05',
        );
        expect(r.state, PeriodState.completed);
        expect(r.overdue, isFalse);
      },
    );

    test('TK1 a skip drops a task', () {
      final r = judge(
        due,
        [en(EntryOp.skip, on: '2026-11-05')],
        today: '2026-11-13',
        on: '2026-11-05',
      );
      expect(r.state, PeriodState.skipped);
    });

    test(
      'TK2 a fail entry on a task is treated as dropping it, not failing it',
      () {
        final r = judge(
          due,
          [en(EntryOp.fail, on: '2026-11-05')],
          today: '2026-11-13',
          on: '2026-11-05',
        );
        expect(r.state, PeriodState.skipped);
      },
    );

    test('TK1 an open-ended task with no due date is never overdue', () {
      final r = judge(task, [], today: '2026-12-01', on: '2026-11-05');
      expect(r.state, PeriodState.open);
      expect(r.overdue, isFalse);
    });

    test('S4a severity rises with days late, thresholds 1, 3, 7, 14', () {
      const p = Policy();
      expect(severityFor(p, 0, 1), Severity.none);
      expect(severityFor(p, 1, 1), Severity.mild);
      expect(severityFor(p, 3, 1), Severity.elevated);
      expect(severityFor(p, 7, 1), Severity.high);
      expect(severityFor(p, 14, 1), Severity.critical);
      expect(severityFor(p, 100, 1), Severity.critical);
    });

    test('S4a the occurrences basis counts missed occurrences instead', () {
      const p = Policy(
        severityBasis: SeverityBasis.occurrences,
        severityThresholds: [1, 2, 4, 8],
      );
      expect(severityFor(p, 100, 1), Severity.mild);
      expect(severityFor(p, 0, 4), Severity.high);
    });

    test('S4a thresholds are configurable', () {
      const p = Policy(severityThresholds: [2, 4, 6, 8]);
      expect(severityFor(p, 1, 1), Severity.none);
      expect(severityFor(p, 2, 1), Severity.mild);
    });

    test('S4a severity never changes the period state', () {
      final r = judge(due, [], today: '2026-12-31', on: '2026-11-05');
      expect(r.state, PeriodState.open);
      expect(r.severity, Severity.critical);
    });

    test('P3 overdue is a flag on an open period, not a state of its own', () {
      final r = judge(due, [], today: '2026-11-20', on: '2026-11-05');
      expect(r.state, PeriodState.open);
      expect(r.overdue, isTrue);
      expect(PeriodState.values.map((s) => s.name), isNot(contains('overdue')));
    });

    test(
      'P3 a one-off never fails, even if its version says fail on a miss',
      () {
        final strict = ver(
          Schedule(OneTime(d('2026-11-10')), startOn: d('2026-11-01')),
          from: '2026-11-01',
          policy: const Policy(onMiss: OnMiss.fail, trackStreak: true),
        );
        final r = judge(strict, [], today: '2027-01-10', on: '2026-11-05');
        expect(r.state, PeriodState.open);
        expect(r.overdue, isTrue);
      },
    );

    test('P3 chores and "Just log" always wait too (U3)', () {
      for (final rule in [
        const AfterCompletion(7, EveryUnit.day),
        const AsNeeded(),
      ]) {
        final v = ver(
          Schedule(rule),
          policy: const Policy(onMiss: OnMiss.fail),
        );
        expect(profileOf(item([v]), v).onMiss, OnMiss.overdue);
      }
    });

    test('P3 severity changes neither the state nor the streak', () {
      // The same overdue task, mild and then critical.
      final mild = judge(due, [], today: '2026-11-11', on: '2026-11-05');
      final critical = judge(due, [], today: '2026-12-31', on: '2026-11-05');
      expect(mild.severity, Severity.mild);
      expect(critical.severity, Severity.critical);
      expect(critical.state, mild.state);
      const p = Policy();
      const done = PeriodResult(state: PeriodState.completed);
      expect(
        streakOf([done, done, critical], p).current,
        streakOf([done, done, mild], p).current,
      );
      expect(streakOf([done, done, critical], p).current, 2);
    });

    test('U4 onMiss overdue on a weekly habit never produces failed', () {
      final v = ver(
        weeklyQuota,
        tracks: [count(3)],
        policy: const Policy(onMiss: OnMiss.overdue),
      );
      final r = judge(v, [add(1, on: '2026-11-17')], today: '2026-12-10');
      expect(r.state, PeriodState.open);
      expect(r.overdue, isTrue);
    });
  });

  group('streak (7.4)', () {
    const done = PeriodResult(state: PeriodState.completed);
    const fail = PeriodResult(state: PeriodState.failed);
    const part = PeriodResult(state: PeriodState.partial);
    const skip = PeriodResult(state: PeriodState.skipped);
    const open = PeriodResult(state: PeriodState.open);
    const unconf = PeriodResult(state: PeriodState.unconfirmed);
    const tracked = PeriodResult(state: PeriodState.tracked);
    const none = Policy(missTolerance: 0);

    test('K1 completed periods extend the streak', () {
      final s = streakOf([done, done, done], const Policy());
      expect(s.current, 3);
      expect(s.best, 3);
    });

    test('K4 never miss twice: one miss in a row is forgiven', () {
      final s = streakOf([done, done, fail, done], const Policy());
      expect(s.current, 3);
    });

    test('K4 two misses in a row end the streak', () {
      final s = streakOf([done, done, fail, fail, done], const Policy());
      expect(s.current, 1);
      expect(s.best, 2);
    });

    test('K4 tolerance 0 is a strict streak', () {
      final s = streakOf([done, done, fail, done], none);
      expect(s.current, 1);
      expect(s.best, 2);
    });

    test('K4 a larger tolerance forgives more in a row', () {
      final s = streakOf([
        done,
        fail,
        fail,
        done,
      ], const Policy(missTolerance: 2));
      expect(s.current, 2);
    });

    test('K4 a forgiven miss at the end still holds the streak', () {
      expect(streakOf([done, done, fail], const Policy()).current, 2);
    });

    test('K2 skipped, tracked, unconfirmed, open and upcoming are neutral', () {
      final s = streakOf([done, skip, tracked, unconf, open, done], none);
      expect(s.current, 2);
    });

    test('K5 an open period never breaks the current run', () {
      expect(streakOf([done, done, open], none).current, 2);
    });

    test('K3 partial is neutral by default', () {
      expect(streakOf([done, part, done], none).current, 2);
    });

    test('K3 partial can count as a miss', () {
      const p = Policy(missTolerance: 0, partialPolicy: PartialPolicy.miss);
      expect(streakOf([done, part, done], p).current, 1);
    });

    test('K3 partial can count as done', () {
      const p = Policy(partialPolicy: PartialPolicy.done);
      expect(streakOf([done, part, done], p).current, 3);
    });

    test('K5 best is the longest run ever, current is the latest', () {
      final s = streakOf([done, done, done, fail, fail, done], const Policy());
      expect(s.best, 3);
      expect(s.current, 1);
    });

    test('K1 no periods gives a streak of zero', () {
      final s = streakOf(const [], const Policy());
      expect(s.current, 0);
      expect(s.best, 0);
    });

    test('K1 a streak counts periods, not days: three a week for weeks', () {
      final v = ver(weeklyQuota, tracks: [count(3)], from: '2026-11-02');
      final es = [
        for (final day in [
          '2026-11-02',
          '2026-11-04',
          '2026-11-06',
          '2026-11-09',
          '2026-11-11',
          '2026-11-13',
        ])
          add(1, on: day),
      ];
      final out = evaluateItem(
        item: item([v]),
        entries: es,
        today: d('2026-11-24'),
        from: d('2026-11-02'),
        to: d('2026-11-22'),
      );
      expect(out.map((p) => p.result.state), [
        PeriodState.completed,
        PeriodState.completed,
        PeriodState.failed,
      ]);
      expect(streakOf(out.map((p) => p.result), v.policy).current, 2);
    });
  });

  group('whole item (evaluateItem)', () {
    List<EvaluatedPeriod> run(
      Item it,
      List<Entry> es, {
      required String today,
      required String from,
      required String to,
      List<Pause> pauses = const [],
      List<OccurrenceOverride> overrides = const [],
      DateTime? asOf,
    }) => evaluateItem(
      item: it,
      entries: es,
      today: d(today),
      from: d(from),
      to: d(to),
      pauses: pauses,
      overrides: overrides,
      asOf: asOf,
    );

    group('every period is judged (HB1)', () {
      // A daily habit from 1 Nov, judged on 30 Nov.
      final habit = ver(
        Schedule(Every(1, EveryUnit.day, d('2026-11-01'))),
        from: '2026-11-01',
      );

      test(
        'HB1 a month with nothing logged: every day judged, every one failed',
        () {
          final out = run(
            item([habit]),
            const [],
            today: '2026-11-30',
            from: '2026-11-01',
            to: '2026-11-29',
          );
          // One period a day, none missing, none skipped for silence (X6 is
          // about the app not being opened; the closed day itself is a miss).
          expect(out.map((p) => p.occurrence.periodStart), [
            for (var i = 0; i < 29; i++) d('2026-11-01').addDays(i),
          ]);
          expect(out.map((p) => p.result.state).toSet(), {PeriodState.failed});
        },
      );

      test('HB1 a day is skipped only when the person or a pause says so', () {
        final pause = Pause(
          id: 'p',
          from: d('2026-11-10'),
          to: d('2026-11-11'),
          createdAt: t0,
          createdBy: 'u',
        );
        final out = run(
          item([habit]),
          [
            en(EntryOp.complete, on: '2026-11-03'),
            en(EntryOp.skip, on: '2026-11-05'),
          ],
          today: '2026-11-15',
          from: '2026-11-01',
          to: '2026-11-14',
          pauses: [pause],
        );
        final skipped = {
          for (final p in out)
            if (p.result.state == PeriodState.skipped)
              p.occurrence.periodStart: p.result.skipReason,
        };
        expect(skipped, {
          d('2026-11-05'): SkipReason.user,
          d('2026-11-10'): SkipReason.pause,
          d('2026-11-11'): SkipReason.pause,
        });
        expect(out, hasLength(14));
        expect(
          out.where((p) => p.result.state == PeriodState.failed),
          hasLength(10),
        );
      });

      test('HB1 holds for weekly quotas and chosen weekdays too', () {
        for (final (schedule, periods) in [
          (weeklyQuota, 4), // weeks starting 2, 9, 16, 23 Nov
          (const Schedule(Weekdays({1, 3, 5})), 12), // Mon, Wed, Fri
        ]) {
          final v = ver(schedule, from: '2026-11-02', tracks: [count(1)]);
          // Judged well after the last week's grace (P1) has ended.
          final out = run(
            item([v]),
            const [],
            today: '2026-12-10',
            from: '2026-11-02',
            to: '2026-11-29',
          );
          expect(out, hasLength(periods), reason: '$schedule');
          expect(
            out.every((p) => p.result.state == PeriodState.failed),
            isTrue,
            reason: '$schedule',
          );
        }
      });
    });

    test('Q2 evaluation is pure: the same inputs give the same results', () {
      final it = item([daily]);
      final es = [en(EntryOp.complete, on: '2026-11-16')];
      final a = run(
        it,
        es,
        today: '2026-11-20',
        from: '2026-11-15',
        to: '2026-11-19',
      );
      final b = run(
        it,
        es,
        today: '2026-11-20',
        from: '2026-11-15',
        to: '2026-11-19',
      );
      expect(
        a.map((p) => p.result.toString()),
        b.map((p) => p.result.toString()),
      );
    });

    test('S5 an entry on a day with no period is ignored by results', () {
      final v = ver(const Schedule(Weekdays({1, 3, 5})));
      final it = item([v]);
      // 17 Nov 2026 is a Tuesday.
      final out = run(
        it,
        [en(EntryOp.complete, on: '2026-11-17')],
        today: '2026-11-22',
        from: '2026-11-16',
        to: '2026-11-20',
      );
      expect(out.map((p) => p.occurrence.periodStart.toIso()), [
        '2026-11-16',
        '2026-11-18',
        '2026-11-20',
      ]);
      expect(out.every((p) => p.result.state == PeriodState.failed), isTrue);
    });

    test('S6 a chore chains from completions and is never failed (CH1)', () {
      final v = ver(
        const Schedule(AfterCompletion(2, EveryUnit.week)),
        from: '2026-11-01',
      );
      final it = item([v]);
      final out = run(
        it,
        [en(EntryOp.complete, on: '2026-11-03')],
        today: '2026-12-20',
        from: '2026-11-01',
        to: '2026-12-20',
      );
      expect(out.first.result.state, PeriodState.completed);
      expect(out.last.result.state, PeriodState.open);
      expect(out.last.result.overdue, isTrue);
      expect(out.last.result.daysLate, greaterThan(30));
    });

    test('CH4 a skip restarts the interval from the skip date', () {
      final v = ver(
        const Schedule(AfterCompletion(2, EveryUnit.week)),
        from: '2026-11-01',
      );
      final out = run(
        item([v]),
        [en(EntryOp.skip, on: '2026-11-05')],
        today: '2026-11-10',
        from: '2026-11-01',
        to: '2026-12-31',
      );
      expect(out.first.result.state, PeriodState.skipped);
      expect(out.last.occurrence.periodStart, d('2026-11-19'));
    });

    group('a chore due inside a pause (L2, CH1)', () {
      final v = ver(
        const Schedule(AfterCompletion(7, EveryUnit.day)),
        from: '2026-11-01',
      );
      final pause = Pause(
        id: 'p',
        from: d('2026-11-06'),
        to: d('2026-11-09'),
        createdAt: t0,
        createdBy: 'u',
      );
      List<EvaluatedPeriod> at(String today, {List<Pause>? pauses}) => run(
        item([v]),
        [en(EntryOp.complete, on: '2026-11-01')],
        today: today,
        from: '2026-11-01',
        to: today,
        pauses: pauses ?? [pause],
      );

      test('is hidden while the pause lasts', () {
        final out = at('2026-11-08');
        expect(out.last.occurrence.periodStart, d('2026-11-08'));
        expect(out.last.result.state, PeriodState.skipped);
        expect(out.last.result.skipReason, SkipReason.pause);
      });

      test('is due again once the pause ends', () {
        final out = at('2026-11-15');
        expect(out.last.occurrence.periodStart, d('2026-11-08'));
        expect(out.last.result.state, PeriodState.open);
        expect(out.last.result.overdue, isTrue);
      });

      test('an open-ended pause keeps it hidden', () {
        final open = Pause(
          id: 'p',
          from: d('2026-11-06'),
          createdAt: t0,
          createdBy: 'u',
        );
        final out = at('2026-11-30', pauses: [open]);
        expect(out.last.result.skipReason, SkipReason.pause);
      });
    });

    group('a one-off due inside a pause (L2a)', () {
      final v = ver(Schedule(OneTime(d('2026-11-08'))), from: '2026-11-01');
      final pause = Pause(
        id: 'p',
        from: d('2026-11-06'),
        to: d('2026-11-09'),
        createdAt: t0,
        createdBy: 'u',
      );
      EvaluatedPeriod at(String today) => run(
        item([v]),
        const [],
        today: today,
        from: '2026-11-01',
        to: today,
        pauses: [pause],
      ).single;

      test('is hidden while the pause lasts', () {
        expect(at('2026-11-09').result.skipReason, SkipReason.pause);
      });

      test('is overdue once the pause ends', () {
        final p = at('2026-11-12');
        expect(p.result.state, PeriodState.open);
        expect(p.result.overdue, isTrue);
      });

      test('L2b paused days are not late by default (waits)', () {
        expect(at('2026-11-12').result.daysLate, 3);
      });

      test('L2b keepsDeadline counts from the real due date', () {
        final strict = ver(
          Schedule(OneTime(d('2026-11-08'))),
          from: '2026-11-01',
          policy: const Policy(pauseLateness: PauseLateness.keepsDeadline),
        );
        final p = run(
          item([strict]),
          const [],
          today: '2026-11-12',
          from: '2026-11-01',
          to: '2026-11-12',
          pauses: [pause],
        ).single;
        expect(p.result.overdue, isTrue);
        expect(p.result.daysLate, 4);
      });

      test('L2b a pause after the due day also waits', () {
        final later = Pause(
          id: 'p2',
          from: d('2026-11-10'),
          to: d('2026-11-11'),
          createdAt: t0,
          createdBy: 'u',
        );
        final p = run(
          item([v]),
          const [],
          today: '2026-11-14',
          from: '2026-11-01',
          to: '2026-11-14',
          pauses: [later],
        ).single;
        expect(p.result.daysLate, 4);
      });

      test('L2 something that fails on a miss is skipped by the pause', () {
        // A monthly report set to "It counts as missed", due on the 8th.
        final fails = ver(
          const Schedule(MonthDays({8})),
          from: '2026-11-01',
          policy: const Policy(onMiss: OnMiss.fail),
        );
        final p = run(
          item([fails]),
          const [],
          today: '2026-11-12',
          from: '2026-11-01',
          to: '2026-11-12',
          pauses: [pause],
        ).firstWhere((p) => p.occurrence.dueOn == d('2026-11-08'));
        expect(p.result.state, PeriodState.skipped);
        expect(p.result.skipReason, SkipReason.pause);
      });
    });

    group('a repeating task due inside a pause (L2a)', () {
      final v = ver(
        const Schedule(MonthDays({15})),
        from: '2026-11-01',
        policy: const Policy(onMiss: OnMiss.overdue),
      );
      final pause = Pause(
        id: 'p',
        from: d('2026-11-10'),
        to: d('2026-11-20'),
        createdAt: t0,
        createdBy: 'u',
      );
      EvaluatedPeriod at(String today) => run(
        item([v]),
        const [],
        today: today,
        from: '2026-11-01',
        to: today,
        pauses: [pause],
      ).firstWhere((p) => p.occurrence.dueOn == d('2026-11-15'));

      test('is hidden while the pause lasts', () {
        expect(at('2026-11-18').result.skipReason, SkipReason.pause);
      });

      test('is overdue once the pause ends, late only from then', () {
        final p = at('2026-11-23');
        expect(p.result.state, PeriodState.open);
        expect(p.result.overdue, isTrue);
        expect(p.result.daysLate, 3);
      });
    });

    for (final op in [EntryOp.cancel, EntryOp.fail]) {
      test('CH4 a ${op.name} restarts the interval like a skip', () {
        final v = ver(
          const Schedule(AfterCompletion(7, EveryUnit.day)),
          from: '2026-11-01',
        );
        final out = run(
          item([v]),
          [en(EntryOp.complete, on: '2026-11-01'), en(op, on: '2026-11-08')],
          today: '2026-11-30',
          from: '2026-11-01',
          to: '2026-11-30',
        );
        final starts = [for (final p in out) p.occurrence.periodStart];
        expect(starts, [d('2026-11-01'), d('2026-11-08'), d('2026-11-15')]);
        expect(out[1].result.state, PeriodState.skipped);
        expect(out.last.result.state, PeriodState.open);
        expect(out.last.result.overdue, isTrue);
      });
    }

    test('CH5 backfilling a completion recomputes later periods', () {
      final v = ver(
        const Schedule(AfterCompletion(2, EveryUnit.week)),
        from: '2026-11-01',
      );
      final it = item([v]);
      final before = run(
        it,
        [],
        today: '2026-11-20',
        from: '2026-11-01',
        to: '2026-11-20',
      );
      final after = run(
        it,
        [en(EntryOp.complete, on: '2026-11-03')],
        today: '2026-11-20',
        from: '2026-11-01',
        to: '2026-11-20',
      );
      expect(before.length, 1);
      expect(after.length, 2);
    });

    test(
      'V2 each period is judged under the version in effect on its first day',
      () {
        final strict = ver(
          weeklyQuota,
          tracks: [count(3)],
          from: '2026-11-02',
          id: 'strict',
        );
        final easy = ver(
          weeklyQuota,
          tracks: [count(1)],
          from: '2026-11-16',
          id: 'easy',
        );
        final es = [add(1, on: '2026-11-03'), add(1, on: '2026-11-17')];
        final out = run(
          item([strict, easy]),
          es,
          today: '2026-11-30',
          from: '2026-11-02',
          to: '2026-11-22',
        );
        expect(out.map((p) => p.result.state), [
          PeriodState.partial,
          PeriodState.failed,
          PeriodState.completed,
        ]);
        expect(out.map((p) => p.occurrence.versionId), [
          'strict',
          'strict',
          'easy',
        ]);
      },
    );

    test('V2 an edit never re-judges a closed period', () {
      final v1 = ver(
        weeklyQuota,
        tracks: [count(3)],
        from: '2026-11-02',
        id: 'a',
      );
      final es = [add(1, on: '2026-11-03')];
      final before = run(
        item([v1]),
        es,
        today: '2026-12-01',
        from: '2026-11-02',
        to: '2026-11-08',
      );
      final v2 = ver(
        weeklyQuota,
        tracks: [count(1)],
        from: '2026-11-23',
        id: 'b',
      );
      final after = run(
        item([v1, v2]),
        es,
        today: '2026-12-01',
        from: '2026-11-02',
        to: '2026-11-08',
      );
      expect(after.first.result.state, before.first.result.state);
      expect(after.first.result.state, PeriodState.partial);
    });

    test('E10 asOf explains a past result by ignoring later entries', () {
      final it = item([daily]);
      final late = en(EntryOp.complete, on: '2026-11-16', sec: 5000);
      final now = run(
        it,
        [late],
        today: '2026-11-20',
        from: '2026-11-16',
        to: '2026-11-16',
      );
      final earlier = run(
        it,
        [late],
        today: '2026-11-20',
        from: '2026-11-16',
        to: '2026-11-16',
        asOf: t0,
      );
      expect(now.single.result.state, PeriodState.completed);
      expect(earlier.single.result.state, PeriodState.failed);
    });

    test('L2 a pause for all items skips every item', () {
      final p = Pause(
        id: 'p',
        from: d('2026-11-10'),
        to: d('2026-11-30'),
        createdAt: t0,
        createdBy: 'u',
      );
      final out = run(
        item([daily]),
        [],
        today: '2026-12-05',
        from: '2026-11-16',
        to: '2026-11-17',
        pauses: [p],
      );
      expect(out.every((e) => e.result.skipReason == SkipReason.pause), isTrue);
    });

    test('L2 a pause for another item is ignored', () {
      final p = Pause(
        id: 'p',
        itemId: 'other',
        from: d('2026-11-10'),
        createdAt: t0,
        createdBy: 'u',
      );
      final out = run(
        item([daily]),
        [],
        today: '2026-12-05',
        from: '2026-11-16',
        to: '2026-11-16',
        pauses: [p],
      );
      expect(out.single.result.state, PeriodState.failed);
    });

    test('6.5 an excluded occurrence is not expected, so it is not failed', () {
      final ov = OccurrenceOverride(
        id: 'o',
        itemId: 'i1',
        originalPeriodStart: d('2026-11-16'),
        action: OverrideAction.exclude,
        createdAt: t0,
        createdBy: 'u',
      );
      final out = run(
        item([daily]),
        [],
        today: '2026-11-20',
        from: '2026-11-16',
        to: '2026-11-17',
        overrides: [ov],
      );
      expect(out.map((p) => p.occurrence.periodStart.toIso()), ['2026-11-17']);
    });

    test('S4a the occurrences basis counts all overdue occurrences', () {
      final v = ver(
        Schedule(Every(1, EveryUnit.day, d('2026-01-05'))),
        policy: const Policy(
          onMiss: OnMiss.overdue,
          severityBasis: SeverityBasis.occurrences,
          severityThresholds: [1, 2, 4, 8],
        ),
      );
      final out = run(
        item([v]),
        [],
        today: '2026-11-20',
        from: '2026-11-15',
        to: '2026-11-19',
      );
      expect(out.length, 5);
      expect(out.every((p) => p.result.severity == Severity.high), isTrue);
    });

    test(
      'FP1 a period is judged by entries logged against it (done early)',
      () {
        final v = ver(
          const Schedule(PeriodQuota(QuotaPeriod.month)),
          tracks: [count(1)],
          from: '2026-11-01',
        );
        final es = [
          en(EntryOp.add, amount: 1, on: '2026-11-28', forPeriod: '2026-12-01'),
        ];
        final out = run(
          item([v]),
          es,
          today: '2026-11-29',
          from: '2026-11-01',
          to: '2026-12-31',
        );
        expect(out.map((p) => p.result.state), [
          PeriodState.open,
          PeriodState.completed,
        ]);
      },
    );
  });
}
