import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

import 'support/fixtures.dart' hide ver;
import 'support/fixtures.dart' as fx show ver;

/// Versions here start on 5 Jan 2026 unless a test says otherwise.
ItemVersion ver(
  Schedule schedule, {
  String from = '2026-01-05',
  List<Track>? tracks,
  Policy policy = const Policy(),
  String? id,
}) => fx.ver(schedule, from: from, tracks: tracks, policy: policy, id: id);

/// Evaluates one occurrence of a single version, the period containing [on].
PeriodResult judge(
  ItemVersion v,
  List<Entry> entries, {
  required String today,
  String on = mon,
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

/// The state [judge] gives.
PeriodState stateOf(
  ItemVersion v,
  List<Entry> es,
  String today, {
  String on = mon,
}) => judge(v, es, today: today, on: on).state;

Pause pause(String from, {String? to, String id = 'p', String? itemId}) =>
    Pause(
      id: id,
      itemId: itemId,
      from: d(from),
      to: to == null ? null : d(to),
      createdAt: t0,
      createdBy: 'u',
    );

ItemEvent ev(
  String id,
  ItemEventKind k, {
  String on = '2026-11-01',
  int sec = 0,
}) => ItemEvent(
  id: id,
  itemId: 'i1',
  kind: k,
  onDate: d(on),
  recordedAt: t0.add(Duration(seconds: sec)),
  userId: 'u',
);

final everyDay = ver(daily('2026-01-05'));
final weekOf3 = ver(weekly, tracks: [count(3)]);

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

    ProfileInfo info(ItemVersion v) => profileOf(item([v]), v);

    void profiles(Map<Schedule, Profile> cases) {
      cases.forEach((s, p) => expect(of(s), p, reason: '$s'));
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
      profiles({
        daily('2026-01-05'): Profile.habit,
        const Schedule(Weekdays({1, 3, 5})): Profile.habit,
      });
    });

    test(
      'U2 a weekly period is still a habit; a longer one is a recurring task',
      () {
        Schedule every(int n, EveryUnit u) =>
            Schedule(Every(n, u, d('2026-01-05')));
        profiles({
          every(1, EveryUnit.week): Profile.habit,
          every(2, EveryUnit.week): Profile.recurringTask,
          every(1, EveryUnit.month): Profile.recurringTask,
        });
      },
    );

    test('U2 calendar days are judged by how often they recur', () {
      // Worked example 16, "Monthly expense report".
      profiles({
        const Schedule(MonthDays({MonthDays.lastDay})): Profile.recurringTask,
        const Schedule(MonthDays({1, 15})): Profile.recurringTask,
        const Schedule(MonthDays({1, 6, 11, 16, 21, 26})): Profile.habit,
        const Schedule(NthWeekday(-1, DateTime.friday)): Profile.recurringTask,
        const Schedule(YearDates([YearDate(3, 14)])): Profile.recurringTask,
        const Schedule(Weekdays({1})): Profile.habit,
        const Schedule(Weekdays({1, 3, 5})): Profile.habit,
      });
    });

    test('U3 habitMaxPeriodDays moves the cut-off', () {
      final s = Schedule(Every(2, EveryUnit.week, d('2026-01-05')));
      expect(of(s, p: const Policy(habitMaxPeriodDays: 14)), Profile.habit);
    });

    test('U2 PeriodQuota is a habit even for a month', () {
      expect(of(const Schedule(PeriodQuota(QuotaPeriod.month))), Profile.habit);
    });

    test('U2 AsNeeded is a habit without periods (HB3)', () {
      final i = info(ver(const Schedule(AsNeeded())));
      expect(i.profile, Profile.habit);
      expect(i.hasPeriods, isFalse);
      expect(i.trackStreak, isFalse);
    });

    test('U2 any avoid policy makes a habit, whatever the schedule', () {
      const avoid = Policy(behaviour: Behaviour.avoidLimit);
      expect(of(const Schedule(OneTime()), p: avoid), Profile.habit);
    });

    test('U1 routine and goal structures give those profiles', () {
      const s = Schedule(AsNeeded());
      expect(of(s, st: Structure.routine), Profile.routine);
      expect(of(s, st: Structure.goal), Profile.goal);
    });

    test('U2 habits fail on a miss and keep a streak; others go overdue', () {
      final h = info(everyDay);
      expect(h.onMiss, OnMiss.fail);
      expect(h.trackStreak, isTrue);
      final chore = info(
        ver(const Schedule(AfterCompletion(1, EveryUnit.month))),
      );
      expect(chore.onMiss, OnMiss.overdue);
      expect(chore.trackStreak, isFalse);
    });

    test('U3 a preset can make a weekly habit overdue instead of failed', () {
      final i = info(
        ver(
          weekly,
          policy: const Policy(onMiss: OnMiss.overdue, trackStreak: false),
        ),
      );
      expect(i.profile, Profile.habit);
      expect(i.onMiss, OnMiss.overdue);
      expect(i.trackStreak, isFalse);
    });

    test('K7 an avoid counter keeps no streak', () {
      final v = ver(
        daily('2026-01-05'),
        policy: const Policy(behaviour: Behaviour.avoidCounter),
      );
      expect(info(v).trackStreak, isFalse);
    });

    test('U5 the profile follows the current version', () {
      final old = ver(daily('2026-01-05'));
      final next = ver(const Schedule(OneTime()), from: '2026-11-01');
      expect(profileOf(item([old, next]), old).profile, Profile.habit);
      expect(profileOf(item([old, next]), next).profile, Profile.task);
    });
  });

  group('build habits (7.3 step 2, 7.2)', () {
    test('7.2 before the period starts it is upcoming', () {
      expect(stateOf(everyDay, [], '2026-11-15'), PeriodState.upcoming);
    });

    test('7.2 during the period, unmet, it is open', () {
      expect(stateOf(everyDay, [], mon), PeriodState.open);
    });

    test('E3 a complete entry meets a check habit', () {
      final r = judge(everyDay, [en(EntryOp.complete)], today: mon);
      expect(r.state, PeriodState.completed);
      expect(r.ratio, 1);
    });

    test('P2 a period met early is completed at once, later entries do not change it', () {
      final es = [add(1, on: mon), add(1, on: tue), add(1, on: wed)];
      expect(stateOf(weekOf3, es, wed), PeriodState.completed);
      es.add(add(5, on: '2026-11-19'));
      expect(stateOf(weekOf3, es, '2026-11-25'), PeriodState.completed);
    });

    test('7.2 closed with some progress is partial', () {
      final r = judge(weekOf3, [add(1, on: tue)], today: '2026-11-25');
      expect(r.state, PeriodState.partial);
      expect(r.ratio, closeTo(1 / 3, 1e-9));
    });

    test('7.2 closed with none is failed', () {
      expect(stateOf(weekOf3, [], '2026-11-25'), PeriodState.failed);
    });

    test('P1 a day closes at the end of the day', () {
      expect(stateOf(everyDay, [], tue), PeriodState.failed);
    });

    test('P1 a week stays open for its one grace day', () {
      expect(stateOf(weekOf3, [], '2026-11-23'), PeriodState.open);
      expect(stateOf(weekOf3, [], '2026-11-24'), PeriodState.failed);
    });

    test('P1 a late entry inside grace still counts', () {
      final v = ver(weekly, tracks: [count(1)]);
      final late = add(1, on: '2026-11-23');
      // 23 Nov belongs to the next week, so use forPeriod to log it late.
      final fixed = en(
        EntryOp.add,
        amount: 1,
        on: '2026-11-23',
        forPeriod: mon,
      );
      expect(stateOf(v, [late], '2026-11-23'), PeriodState.open);
      expect(stateOf(v, [fixed], '2026-11-23'), PeriodState.completed);
    });

    test('P1 the version grace setting changes when a period closes', () {
      final v = ver(
        weekly,
        tracks: [count(3)],
        policy: const Policy(graceDays: 3),
      );
      expect(stateOf(v, [], '2026-11-25'), PeriodState.open);
      expect(stateOf(v, [], '2026-11-26'), PeriodState.failed);
    });

    test(
      'FP4 missed is derived, never stored: removing the cause reopens it',
      () {
        final v = ver(weekly, tracks: [count(1)]);
        final a = en(EntryOp.add, amount: 1, on: tue, id: 'a');
        final voided = [a, en(EntryOp.void_, voids: 'a', on: tue)];
        expect(stateOf(v, [a], '2026-11-30'), PeriodState.completed);
        expect(stateOf(v, voided, '2026-11-30'), PeriodState.failed);
      },
    );
  });

  group('resolutions, pauses and archive (E9, L1, L2)', () {
    test('E9 skip makes the period skipped (user)', () {
      final r = judge(everyDay, [en(EntryOp.skip)], today: '2026-11-20');
      expect(r.state, PeriodState.skipped);
      expect(r.skipReason, SkipReason.user);
    });

    test('E9 cancel makes the period skipped (cancelled)', () {
      final r = judge(everyDay, [en(EntryOp.cancel)], today: '2026-11-20');
      expect(r.skipReason, SkipReason.cancelled);
    });

    test('E9 an explicit fail is failed even before the period closes', () {
      expect(stateOf(everyDay, [en(EntryOp.fail)], mon), PeriodState.failed);
    });

    test('E9 a met target wins over skip and fail', () {
      final es = [
        en(EntryOp.skip),
        en(EntryOp.complete, sec: 1),
        en(EntryOp.fail, sec: 2),
      ];
      expect(stateOf(everyDay, es, '2026-11-20'), PeriodState.completed);
    });

    test('E9 the latest of skip and fail wins', () {
      PeriodState latest(EntryOp a, EntryOp b) =>
          stateOf(everyDay, [en(a), en(b, sec: 1)], '2026-11-20');
      expect(latest(EntryOp.skip, EntryOp.fail), PeriodState.failed);
      expect(latest(EntryOp.fail, EntryOp.skip), PeriodState.skipped);
    });

    test('L2 a period whose last day is in a pause is skipped (pause)', () {
      final r = judge(
        everyDay,
        [],
        today: '2026-11-25',
        pauses: [pause('2026-11-10', to: '2026-11-20')],
      );
      expect(r.state, PeriodState.skipped);
      expect(r.skipReason, SkipReason.pause);
    });

    test('L2 an open-ended pause covers every later period', () {
      expect(
        judge(
          everyDay,
          [],
          today: '2026-12-25',
          pauses: [pause('2026-11-10')],
        ).skipReason,
        SkipReason.pause,
      );
    });

    test('L2 entries made during a pause are accepted and count', () {
      final r = judge(
        everyDay,
        [en(EntryOp.complete)],
        today: '2026-11-25',
        pauses: [pause('2026-11-10', to: '2026-11-20')],
      );
      expect(r.state, PeriodState.completed);
    });

    test('L2 a pause that does not cover the last day does not skip', () {
      final r = judge(
        everyDay,
        [],
        today: '2026-11-25',
        pauses: [pause(tue, to: '2026-11-20')],
      );
      expect(r.state, PeriodState.failed);
    });

    test('L1 a period closed while archived is skipped (archived)', () {
      final r = judge(
        everyDay,
        [],
        today: '2026-11-25',
        archived: [DateSpan(d('2026-11-10'))],
      );
      expect(r.state, PeriodState.skipped);
      expect(r.skipReason, SkipReason.archived);
    });

    // A week of three from 2 Nov, one done, judged on 20 Nov with the item
    // archived from [archivedFrom].
    PeriodResult archivedWeek(String archivedFrom) => judge(
      ver(weekly, tracks: [count(3)], from: '2026-11-02'),
      [add(1, on: '2026-11-03')],
      on: '2026-11-02',
      today: '2026-11-20',
      archived: [DateSpan(d(archivedFrom))],
    );

    test('L1 a week archived during its grace day is skipped, not failed', () {
      final r = archivedWeek('2026-11-09');
      expect(r.state, PeriodState.skipped);
      expect(r.skipReason, SkipReason.archived);
    });

    test('L1 a week archived after it closed stays as judged', () {
      expect(archivedWeek('2026-11-10').state, PeriodState.partial);
    });

    test('L1 archived spans come from archive and restore events', () {
      final spans = archivedSpans([
        ev('a', ItemEventKind.archive, sec: 1),
        ev('b', ItemEventKind.restore, on: '2026-11-10', sec: 2),
        ev('c', ItemEventKind.archive, on: '2026-11-20', sec: 3),
      ]);
      expect(spans.length, 2);
      expect(spans[0].from, d('2026-11-01'));
      expect(spans[0].to, d('2026-11-09'));
      expect(spans[1].from, d('2026-11-20'));
      expect(spans[1].to, isNull);
    });

    test('L1 archive state is the latest archive or restore event', () {
      final archive = ev('a', ItemEventKind.archive, sec: 1);
      expect(isArchived(const []), isFalse);
      expect(isArchived([archive]), isTrue);
      expect(
        isArchived([archive, ev('b', ItemEventKind.restore, sec: 2)]),
        isFalse,
      );
    });

    test('L1 restoring on the day it was archived leaves no archived day', () {
      final spans = archivedSpans([
        ev('a', ItemEventKind.archive, on: '2026-11-10', sec: 1),
        ev('b', ItemEventKind.restore, on: '2026-11-10', sec: 2),
      ]);
      expect(spans, isEmpty);
    });

    test('L1 archive and restore in the same instant: the later one wins', () {
      // Ids sort the other way round on purpose: order given decides.
      final archive = ev('z', ItemEventKind.archive);
      final restore = ev('a', ItemEventKind.restore);
      expect(isArchived([archive, restore]), isFalse);
      expect(isArchived([restore, archive]), isTrue);
      // Same day: no archived day.
      expect(archivedSpans([archive, restore]), isEmpty);
      expect(archivedSpans([restore, archive]).single.to, isNull);
    });

    test('L5 goal status events do not affect archive state', () {
      final e = ev('g', ItemEventKind.achieved);
      expect(isArchived([e]), isFalse);
      expect(archivedSpans([e]), isEmpty);
    });
  });

  group('several tracks and slots (7.3 step 5, S8, S9, M3)', () {
    final two = ver(
      weekly,
      tracks: [
        count(2, id: 'a'),
        count(2, id: 'b'),
      ],
    );
    final twoSlots = daily('2026-01-05', const ['morning', 'evening']);
    final perSlot = ver(
      twoSlots,
      tracks: [count(2)],
      policy: const Policy(slotEvaluation: SlotEvaluation.perSlot),
    );

    test('M3 completed only when every required track is met', () {
      final es = [add(2, trackId: 'a'), add(2, trackId: 'b')];
      expect(stateOf(two, es, wed), PeriodState.completed);
    });

    test('M3 one track met leaves the period open, then partial', () {
      final es = [add(2, trackId: 'a')];
      expect(stateOf(two, es, wed), PeriodState.open);
      expect(stateOf(two, es, '2026-12-01'), PeriodState.partial);
    });

    test('7.3 failed when no track progressed', () {
      expect(stateOf(two, [], '2026-12-01'), PeriodState.failed);
    });

    test('M3 an optional track never affects the result', () {
      final v = ver(
        weekly,
        tracks: [
          count(2, id: 'a'),
          count(9, id: 'b', required: false),
        ],
      );
      expect(stateOf(v, [add(2, trackId: 'a')], wed), PeriodState.completed);
    });

    test(
      'S8 with total evaluation two doses in the morning meet twice a day',
      () {
        final v = ver(twoSlots, tracks: [count(2)]);
        final es = [add(1, slot: 'morning'), add(1, slot: 'morning')];
        expect(stateOf(v, es, mon), PeriodState.completed);
      },
    );

    test('S9 with per-slot evaluation each slot needs its share', () {
      final twoInMorning = [add(1, slot: 'morning'), add(1, slot: 'morning')];
      expect(stateOf(perSlot, twoInMorning, mon), PeriodState.open);
      final both = [add(1, slot: 'morning'), add(1, slot: 'evening')];
      expect(stateOf(perSlot, both, mon), PeriodState.completed);
    });

    test('S9 the ratio is slots met over slots', () {
      final r = judge(perSlot, [add(1, slot: 'morning')], today: tue);
      expect(r.state, PeriodState.partial);
      expect(r.ratio, 0.5);
    });

    test('S9 an entry with no slot counts to totals but to no slot', () {
      expect(stateOf(perSlot, [add(2)], mon), PeriodState.open);
    });

    test('G3 the resolved weekday target is what is judged', () {
      final v = ver(
        daily('2026-01-05'),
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
      const sat = '2026-11-21';
      final r = judge(
        v,
        [add(30, on: sat)],
        today: sat,
        on: sat,
      );
      expect(r.state, PeriodState.open);
      expect(r.target, 45);
    });
  });

  group('avoid habits (7.3 steps 3 and 4, AV1 to AV3, K7)', () {
    ItemVersion limit(num n, {Policy? policy}) => ver(
      daily('2026-01-05'),
      tracks: [count(n, id: 'c', c: Comparator.atMost)],
      policy: policy ?? const Policy(behaviour: Behaviour.avoidLimit),
    );
    final confirm = en(EntryOp.complete);

    test('7.3 under the limit stays open until the day is confirmed', () {
      expect(stateOf(limit(3), [add(1)], mon), PeriodState.open);
    });

    test('7.3 confirming the day under the limit completes it', () {
      expect(stateOf(limit(3), [add(1), confirm], mon), PeriodState.completed);
    });

    test('7.3 using the allowance up exactly completes it', () {
      expect(stateOf(limit(2), [add(2)], mon), PeriodState.completed);
    });

    test('7.3 one more after the allowance is used up fails immediately', () {
      expect(stateOf(limit(2), [add(3)], mon), PeriodState.failed);
    });

    test('7.3 lowering the entries reverses the failure', () {
      expect(stateOf(limit(2), [add(2), add(1)], mon), PeriodState.failed);
      expect(stateOf(limit(2), [add(2)], mon), PeriodState.completed);
    });

    test('AV3 limit 0 is not complete until confirmed', () {
      expect(stateOf(limit(0), [], mon), PeriodState.open);
      expect(stateOf(limit(0), [confirm], mon), PeriodState.completed);
    });

    test('AV3 any slip at limit 0 fails the day, even if confirmed', () {
      expect(stateOf(limit(0), [add(1)], mon), PeriodState.failed);
      expect(stateOf(limit(0), [add(1), confirm], mon), PeriodState.failed);
    });

    test('7.3 a closed, unconfirmed day is unconfirmed, never a success', () {
      expect(stateOf(limit(3), [add(1)], wed), PeriodState.unconfirmed);
      expect(stateOf(limit(0), [], wed), PeriodState.unconfirmed);
    });

    test('7.3 limitResolution auto counts an unconfirmed day as completed', () {
      final v = limit(
        3,
        policy: const Policy(
          behaviour: Behaviour.avoidLimit,
          limitResolution: LimitResolution.auto,
        ),
      );
      expect(stateOf(v, [add(1)], wed), PeriodState.completed);
    });

    test('7.3 a skip or pause still applies to a limit day', () {
      expect(
        judge(limit(3), [en(EntryOp.skip)], today: wed).skipReason,
        SkipReason.user,
      );
    });

    test('7.3 step 4 an avoid counter is always tracked', () {
      final v = ver(
        daily('2026-01-05'),
        tracks: [count(1)],
        policy: const Policy(behaviour: Behaviour.avoidCounter),
      );
      expect(stateOf(v, [add(4)], mon), PeriodState.tracked);
      expect(stateOf(v, [], '2026-11-30'), PeriodState.tracked);
    });

    test(
      'AV2 a counter is only numbers: tracked even with a target, no streak',
      () {
        final v = limit(
          2,
          policy: const Policy(behaviour: Behaviour.avoidCounter),
        );
        // Over the "limit", under it, and nothing at all: all just tracked.
        for (final es in [
          [add(5)],
          [add(1)],
          <Entry>[],
        ]) {
          expect(stateOf(v, es, '2026-11-30'), PeriodState.tracked);
        }
        expect(judge(v, [add(5)], today: mon).progress, 5);
        expect(profileOf(item([v]), v).trackStreak, isFalse);
      },
    );

    test('RT3 a rating track with no target is tracked', () {
      final v = ver(
        daily('2026-01-05'),
        tracks: const [
          Track(id: 'mood', measurement: Measurement(MeasureType.rating)),
        ],
      );
      final rated = en(EntryOp.set, amount: 4, trackId: 'mood');
      expect(stateOf(v, [rated], wed), PeriodState.tracked);
    });

    test(
      'AV1 days since the last slip comes from the latest effective entry',
      () {
        final es = [add(1, on: '2026-11-10'), add(1, on: '2026-11-14')];
        expect(daysSinceLast(es, d(mon)), 2);
        expect(daysSinceLast(const [], d(mon)), isNull);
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
          occurredOn: d(mon),
          recordedAt: DateTime.utc(2026, 11, 16),
          tz: 'UTC',
          idempotencyKey: 'k-step',
        );
        final es = [
          en(EntryOp.complete, on: '2026-11-12'),
          add(2, on: '2026-11-14'),
          add(0, on: '2026-11-15'),
          en(EntryOp.set, amount: 0),
          en(EntryOp.skip),
          step,
        ];
        expect(es.map(countsAsDone), [true, true, false, false, false, false]);
        expect(lastDoneOn(es), d('2026-11-14'));
        expect(daysSinceLast(es, d(mon)), 2);
        expect(doneTodayEntry(es, d(mon)), isNull);
        expect(doneTodayEntry(es, d('2026-11-14')), es[1]);
      },
    );

    test('AV1 a set of zero is not a slip', () {
      final es = [
        add(1, on: '2026-11-10'),
        en(EntryOp.set, amount: 0, on: '2026-11-14'),
      ];
      expect(daysSinceLast(es, d(mon)), 6);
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
          everyDay,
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
          daily('2026-01-05'),
          tracks: [count(1800, type: MeasureType.duration)],
        );
        final r = judge(v, [
          record(en(EntryOp.add, amount: 600, trackId: 'main'), secs: 3600),
        ], today: mon);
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
    // A one-off with no due date, and one due 2026-11-10.
    final task = ver(
      Schedule(const OneTime(), startOn: d('2026-11-01')),
      from: '2026-11-01',
    );
    final due = ver(
      Schedule(OneTime(d('2026-11-10')), startOn: d('2026-11-01')),
      from: '2026-11-01',
    );
    PeriodResult dueBy(String today, [List<Entry> es = const []]) =>
        judge(due, es, today: today, on: '2026-11-05');

    test('TK1 a task before its due date is open, not overdue', () {
      final r = dueBy('2026-11-09');
      expect(r.state, PeriodState.open);
      expect(r.overdue, isFalse);
    });

    test('TK1 a task past its due date is open and overdue', () {
      final r = dueBy('2026-11-13');
      expect(r.state, PeriodState.open);
      expect(r.overdue, isTrue);
      expect(r.daysLate, 3);
    });

    test('TK2 a task never becomes failed, however late', () {
      final r = dueBy('2027-11-13');
      expect(r.state, PeriodState.open);
      expect(r.overdue, isTrue);
    });

    test(
      'TK1 a complete entry completes a task and it is no longer overdue',
      () {
        final r = dueBy('2026-11-13', [
          en(EntryOp.complete, on: '2026-11-12', forPeriod: '2026-11-01'),
        ]);
        expect(r.state, PeriodState.completed);
        expect(r.overdue, isFalse);
      },
    );

    test('TK1 a skip drops a task', () {
      final r = dueBy('2026-11-13', [en(EntryOp.skip, on: '2026-11-05')]);
      expect(r.state, PeriodState.skipped);
    });

    test(
      'TK2 a fail entry on a task is treated as dropping it, not failing it',
      () {
        final r = dueBy('2026-11-13', [en(EntryOp.fail, on: '2026-11-05')]);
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
      expect(
        [
          for (final late in [0, 1, 3, 7, 14, 100]) severityFor(p, late, 1),
        ],
        [
          Severity.none,
          Severity.mild,
          Severity.elevated,
          Severity.high,
          Severity.critical,
          Severity.critical,
        ],
      );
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
      final r = dueBy('2026-12-31');
      expect(r.state, PeriodState.open);
      expect(r.severity, Severity.critical);
    });

    test('P3 overdue is a flag on an open period, not a state of its own', () {
      final r = dueBy('2026-11-20');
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
      final mild = dueBy('2026-11-11');
      final critical = dueBy('2026-12-31');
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
        weekly,
        tracks: [count(3)],
        policy: const Policy(onMiss: OnMiss.overdue),
      );
      final r = judge(v, [add(1, on: tue)], today: '2026-12-10');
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

    /// Checks the streak of [rs] under [p] (default policy if omitted).
    void streak(
      List<PeriodResult> rs, {
      Policy p = const Policy(),
      required int current,
      int? best,
    }) {
      final s = streakOf(rs, p);
      expect(s.current, current, reason: 'current');
      if (best != null) expect(s.best, best, reason: 'best');
    }

    test('K1 completed periods extend the streak', () {
      streak([done, done, done], current: 3, best: 3);
    });

    test('K4 never miss twice: one miss in a row is forgiven', () {
      streak([done, done, fail, done], current: 3);
    });

    test('K4 two misses in a row end the streak', () {
      streak([done, done, fail, fail, done], current: 1, best: 2);
    });

    test('K4 tolerance 0 is a strict streak', () {
      streak([done, done, fail, done], p: none, current: 1, best: 2);
    });

    test('K4 a larger tolerance forgives more in a row', () {
      streak(
        [done, fail, fail, done],
        p: const Policy(missTolerance: 2),
        current: 2,
      );
    });

    test('K4 a forgiven miss at the end still holds the streak', () {
      streak([done, done, fail], current: 2);
    });

    test('K2 skipped, tracked, unconfirmed, open and upcoming are neutral', () {
      streak([done, skip, tracked, unconf, open, done], p: none, current: 2);
    });

    test('K5 an open period never breaks the current run', () {
      streak([done, done, open], p: none, current: 2);
    });

    test('K3 partial is neutral by default', () {
      streak([done, part, done], p: none, current: 2);
    });

    test('K3 partial can count as a miss', () {
      const p = Policy(missTolerance: 0, partialPolicy: PartialPolicy.miss);
      streak([done, part, done], p: p, current: 1);
    });

    test('K3 partial can count as done', () {
      const p = Policy(partialPolicy: PartialPolicy.done);
      streak([done, part, done], p: p, current: 3);
    });

    test('K5 best is the longest run ever, current is the latest', () {
      streak([done, done, done, fail, fail, done], current: 1, best: 3);
    });

    test('K1 no periods gives a streak of zero', () {
      streak(const [], current: 0, best: 0);
    });

    test('K1 a streak counts periods, not days: three a week for weeks', () {
      final v = ver(weekly, tracks: [count(3)], from: '2026-11-02');
      final es = [
        for (final day in ['02', '04', '06', '09', '11', '13'])
          add(1, on: '2026-11-$day'),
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
      String? to,
      List<Pause> pauses = const [],
      List<OccurrenceOverride> overrides = const [],
      DateTime? asOf,
    }) => evaluateItem(
      item: it,
      entries: es,
      today: d(today),
      from: d(from),
      to: d(to ?? today),
      pauses: pauses,
      overrides: overrides,
      asOf: asOf,
    );

    /// A chore every [n] [unit] from 1 Nov.
    ItemVersion chore(int n, EveryUnit unit) =>
        ver(Schedule(AfterCompletion(n, unit)), from: '2026-11-01');

    group('every period is judged (HB1)', () {
      // A daily habit from 1 Nov, judged on 30 Nov.
      final habit = ver(daily(), from: '2026-11-01');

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
        final out = run(
          item([habit]),
          [
            en(EntryOp.complete, on: '2026-11-03'),
            en(EntryOp.skip, on: '2026-11-05'),
          ],
          today: '2026-11-15',
          from: '2026-11-01',
          to: '2026-11-14',
          pauses: [pause('2026-11-10', to: '2026-11-11')],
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
          (weekly, 4), // weeks starting 2, 9, 16, 23 Nov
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
      final it = item([everyDay]);
      final es = [en(EntryOp.complete)];
      List<String> once() => [
        for (final p in run(
          it,
          es,
          today: '2026-11-20',
          from: '2026-11-15',
          to: '2026-11-19',
        ))
          p.result.toString(),
      ];
      expect(once(), once());
    });

    test('S5 an entry on a day with no period is ignored by results', () {
      final v = ver(const Schedule(Weekdays({1, 3, 5})));
      // 17 Nov 2026 is a Tuesday.
      final out = run(
        item([v]),
        [en(EntryOp.complete, on: tue)],
        today: '2026-11-22',
        from: mon,
        to: '2026-11-20',
      );
      expect(out.map((p) => p.occurrence.periodStart.toIso()), [
        mon,
        wed,
        '2026-11-20',
      ]);
      expect(out.every((p) => p.result.state == PeriodState.failed), isTrue);
    });

    test('S6 a chore chains from completions and is never failed (CH1)', () {
      final out = run(
        item([chore(2, EveryUnit.week)]),
        [en(EntryOp.complete, on: '2026-11-03')],
        today: '2026-12-20',
        from: '2026-11-01',
      );
      expect(out.first.result.state, PeriodState.completed);
      expect(out.last.result.state, PeriodState.open);
      expect(out.last.result.overdue, isTrue);
      expect(out.last.result.daysLate, greaterThan(30));
    });

    test('CH4 a skip restarts the interval from the skip date', () {
      final out = run(
        item([chore(2, EveryUnit.week)]),
        [en(EntryOp.skip, on: '2026-11-05')],
        today: '2026-11-10',
        from: '2026-11-01',
        to: '2026-12-31',
      );
      expect(out.first.result.state, PeriodState.skipped);
      expect(out.last.occurrence.periodStart, d('2026-11-19'));
    });

    group('a chore due inside a pause (L2, CH1)', () {
      List<EvaluatedPeriod> at(
        String today, {
        String? pauseTo = '2026-11-09',
      }) => run(
        item([chore(7, EveryUnit.day)]),
        [en(EntryOp.complete, on: '2026-11-01')],
        today: today,
        from: '2026-11-01',
        pauses: [pause('2026-11-06', to: pauseTo)],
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
        final out = at('2026-11-30', pauseTo: null);
        expect(out.last.result.skipReason, SkipReason.pause);
      });
    });

    group('a one-off due inside a pause (L2a)', () {
      final v = ver(Schedule(OneTime(d('2026-11-08'))), from: '2026-11-01');
      final p6to9 = pause('2026-11-06', to: '2026-11-09');
      List<EvaluatedPeriod> at(
        String today, {
        ItemVersion? version,
        Pause? p,
      }) => run(
        item([version ?? v]),
        const [],
        today: today,
        from: '2026-11-01',
        pauses: [p ?? p6to9],
      );

      test('is hidden while the pause lasts', () {
        expect(at('2026-11-09').single.result.skipReason, SkipReason.pause);
      });

      test('is overdue once the pause ends', () {
        final r = at('2026-11-12').single.result;
        expect(r.state, PeriodState.open);
        expect(r.overdue, isTrue);
      });

      test('L2b paused days are not late by default (waits)', () {
        expect(at('2026-11-12').single.result.daysLate, 3);
      });

      test('L2b keepsDeadline counts from the real due date', () {
        final strict = ver(
          Schedule(OneTime(d('2026-11-08'))),
          from: '2026-11-01',
          policy: const Policy(pauseLateness: PauseLateness.keepsDeadline),
        );
        final r = at('2026-11-12', version: strict).single.result;
        expect(r.overdue, isTrue);
        expect(r.daysLate, 4);
      });

      test('L2b a pause after the due day also waits', () {
        final later = pause('2026-11-10', to: '2026-11-11', id: 'p2');
        expect(at('2026-11-14', p: later).single.result.daysLate, 4);
      });

      test('L2 something that fails on a miss is skipped by the pause', () {
        // A monthly report set to "It counts as missed", due on the 8th.
        final fails = ver(
          const Schedule(MonthDays({8})),
          from: '2026-11-01',
          policy: const Policy(onMiss: OnMiss.fail),
        );
        final r = at(
          '2026-11-12',
          version: fails,
        ).firstWhere((p) => p.occurrence.dueOn == d('2026-11-08')).result;
        expect(r.state, PeriodState.skipped);
        expect(r.skipReason, SkipReason.pause);
      });
    });

    group('a repeating task due inside a pause (L2a)', () {
      final v = ver(
        const Schedule(MonthDays({15})),
        from: '2026-11-01',
        policy: const Policy(onMiss: OnMiss.overdue),
      );
      PeriodResult at(String today) => run(
        item([v]),
        const [],
        today: today,
        from: '2026-11-01',
        pauses: [pause('2026-11-10', to: '2026-11-20')],
      ).firstWhere((p) => p.occurrence.dueOn == d('2026-11-15')).result;

      test('is hidden while the pause lasts', () {
        expect(at('2026-11-18').skipReason, SkipReason.pause);
      });

      test('is overdue once the pause ends, late only from then', () {
        final r = at('2026-11-23');
        expect(r.state, PeriodState.open);
        expect(r.overdue, isTrue);
        expect(r.daysLate, 3);
      });
    });

    for (final op in [EntryOp.cancel, EntryOp.fail]) {
      test('CH4 a ${op.name} restarts the interval like a skip', () {
        final out = run(
          item([chore(7, EveryUnit.day)]),
          [en(EntryOp.complete, on: '2026-11-01'), en(op, on: '2026-11-08')],
          today: '2026-11-30',
          from: '2026-11-01',
        );
        final starts = [for (final p in out) p.occurrence.periodStart];
        expect(starts, [d('2026-11-01'), d('2026-11-08'), d('2026-11-15')]);
        expect(out[1].result.state, PeriodState.skipped);
        expect(out.last.result.state, PeriodState.open);
        expect(out.last.result.overdue, isTrue);
      });
    }

    test('CH5 backfilling a completion recomputes later periods', () {
      final it = item([chore(2, EveryUnit.week)]);
      int periods(List<Entry> es) =>
          run(it, es, today: '2026-11-20', from: '2026-11-01').length;
      expect(periods([]), 1);
      expect(periods([en(EntryOp.complete, on: '2026-11-03')]), 2);
    });

    test(
      'V2 each period is judged under the version in effect on its first day',
      () {
        final strict = ver(
          weekly,
          tracks: [count(3)],
          from: '2026-11-02',
          id: 'strict',
        );
        final easy = ver(weekly, tracks: [count(1)], from: mon, id: 'easy');
        final es = [add(1, on: '2026-11-03'), add(1, on: tue)];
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
      final v1 = ver(weekly, tracks: [count(3)], from: '2026-11-02', id: 'a');
      final v2 = ver(weekly, tracks: [count(1)], from: '2026-11-23', id: 'b');
      final es = [add(1, on: '2026-11-03')];
      PeriodState firstWeek(List<ItemVersion> vs) => run(
        item(vs),
        es,
        today: '2026-12-01',
        from: '2026-11-02',
        to: '2026-11-08',
      ).first.result.state;
      expect(firstWeek([v1, v2]), firstWeek([v1]));
      expect(firstWeek([v1, v2]), PeriodState.partial);
    });

    test('E10 asOf explains a past result by ignoring later entries', () {
      final it = item([everyDay]);
      final late = en(EntryOp.complete, sec: 5000);
      PeriodState at(DateTime? asOf) => run(
        it,
        [late],
        today: '2026-11-20',
        from: mon,
        to: mon,
        asOf: asOf,
      ).single.result.state;
      expect(at(null), PeriodState.completed);
      expect(at(t0), PeriodState.failed);
    });

    test('L2 a pause for all items skips every item', () {
      final out = run(
        item([everyDay]),
        [],
        today: '2026-12-05',
        from: mon,
        to: tue,
        pauses: [pause('2026-11-10', to: '2026-11-30')],
      );
      expect(out.every((e) => e.result.skipReason == SkipReason.pause), isTrue);
    });

    test('L2 a pause for another item is ignored', () {
      final out = run(
        item([everyDay]),
        [],
        today: '2026-12-05',
        from: mon,
        to: mon,
        pauses: [pause('2026-11-10', itemId: 'other')],
      );
      expect(out.single.result.state, PeriodState.failed);
    });

    test('6.5 an excluded occurrence is not expected, so it is not failed', () {
      final ov = OccurrenceOverride(
        id: 'o',
        itemId: 'i1',
        originalPeriodStart: d(mon),
        action: OverrideAction.exclude,
        createdAt: t0,
        createdBy: 'u',
      );
      final out = run(
        item([everyDay]),
        [],
        today: '2026-11-20',
        from: mon,
        to: tue,
        overrides: [ov],
      );
      expect(out.map((p) => p.occurrence.periodStart.toIso()), [tue]);
    });

    test('S4a the occurrences basis counts all overdue occurrences', () {
      final v = ver(
        daily('2026-01-05'),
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
