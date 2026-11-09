import {
  addDays,
  deriveDue,
  localDateOf,
  type DerivedCompletion,
  type DerivedItem,
  type DueOverride,
  type Instant,
  type LocalDate,
  type Schedule,
} from '@tend/domain';
import { createActivity, type ScheduleInput } from './activities';
import {
  cancelOccurrence,
  completeOccurrence,
  rescheduleOccurrence,
  skipOccurrence,
  snoozeOccurrence,
} from './occurrences';
import { logCompletion } from './log-completion';
import { reconcileSchedules } from './schedules';
import { createHarness } from './testing/harness';

/**
 * SPIKE (docs/SPIKE-derived-due.md). Runs one scripted history through the real stored-occurrence
 * flow and through `deriveDue`, and compares what each says is owed after every simulated day.
 */

type Step =
  | { day: number; do: 'complete'; date: string; at?: string; rule?: string }
  | { day: number; do: 'log' }
  | { day: number; do: 'skip' | 'cancel'; date: string }
  | { day: number; do: 'snooze'; date: string; until: string }
  | { day: number; do: 'move'; date: string; to: string };

interface Scenario {
  readonly name: string;
  readonly schedule: ScheduleInput;
  readonly days: number;
  readonly steps: readonly Step[];
  /** Days the app is not opened (no reconcile, no actions). */
  readonly closed?: readonly number[];
}

const START = '2026-11-02' as LocalDate; // a Monday
const dateAt = (day: number): LocalDate => addDays(START as LocalDate, day);
const noonUtc = (day: number): Instant => `${dateAt(day)}T12:00:00.000Z` as Instant;
const must = <T>(r: { ok: boolean; value?: T; error?: { message: string } }): T => {
  if (!r.ok) throw new Error(r.error?.message ?? 'failed');
  return r.value as T;
};

const cal = (
  every: number,
  unit: 'day' | 'week' | 'month' | 'year',
  extra = {},
): ScheduleInput => ({
  strategy: { kind: 'calendar', interval: { every, unit }, ...extra },
  timeZone: 'UTC',
  startsOn: START,
});
const after = (days: number): ScheduleInput => ({
  strategy: { kind: 'completion_interval', interval: { every: days, unit: 'day' } },
  timeZone: 'UTC',
  startsOn: START,
});

/**
 * Compared by the date each item is actually due, which is what the Dashboard and Calendar show.
 * A move is stored differently (the stored flow overwrites the due date; derived keeps the rule
 * date and records where it moved to) but both show the same effective date.
 */
interface Reading {
  readonly stored: readonly { dueOn: string; effectiveOn: string }[];
  readonly derived: readonly { dueOn: string; effectiveOn: string }[];
}

async function run(sc: Scenario): Promise<{ day: number; r: Reading }[]> {
  const h = createHarness(noonUtc(0));
  const created = must(
    await createActivity(h.deps, { name: sc.name, type: 'routine', schedule: sc.schedule }),
  );
  const activityId = created.activity.id;
  const schedule = created.schedule as Schedule;
  const baseline = localDateOf(noonUtc(0), schedule.timeZone) as LocalDate;

  const completions: DerivedCompletion[] = [];
  const overrides: DueOverride[] = [];
  const out: { day: number; r: Reading }[] = [];

  const outstanding = async () =>
    (await h.repos.occurrences.list({ activityId, status: ['pending', 'snoozed'] })).sort((a, b) =>
      a.dueOn < b.dueOn ? -1 : 1,
    );
  const find = async (date: string) => {
    const o = (await outstanding()).find((x) => x.dueOn === date);
    if (!o) throw new Error(`day script refers to ${date}, which is not outstanding`);
    return o;
  };

  for (let day = 0; day < sc.days; day += 1) {
    h.clock.set(noonUtc(day));
    const today = dateAt(day);
    if (!sc.closed?.includes(day)) {
      await reconcileSchedules(h.deps);
      for (const s of sc.steps.filter((x) => x.day === day)) {
        if (s.do === 'complete') {
          const o = await find(s.date);
          must(
            await completeOccurrence(h.deps, {
              occurrenceId: o.id,
              ...(s.at ? { completedAt: `${s.at}T12:00:00.000Z` } : {}),
            }),
          );
          // Derived completions answer the rule date, which differs from `date` after a move.
          completions.push({
            plannedFor: (s.rule ?? s.date) as LocalDate,
            on: (s.at ?? today) as LocalDate,
          });
        } else if (s.do === 'log') {
          must(await logCompletion(h.deps, { activityId }));
          completions.push({ on: today });
        } else if (s.do === 'skip' || s.do === 'cancel') {
          const o = await find(s.date);
          if (s.do === 'skip') must(await skipOccurrence(h.deps, { occurrenceId: o.id }));
          else must(await cancelOccurrence(h.deps, { occurrenceId: o.id }));
          overrides.push({ kind: s.do, dueOn: s.date as LocalDate, at: today });
        } else if (s.do === 'snooze') {
          const o = await find(s.date);
          must(await snoozeOccurrence(h.deps, { occurrenceId: o.id, until: s.until }));
          overrides.push({
            kind: 'snooze',
            dueOn: s.date as LocalDate,
            until: s.until as LocalDate,
          });
        } else {
          const o = await find(s.date);
          const to = (s as { to: string }).to;
          must(await rescheduleOccurrence(h.deps, { occurrenceId: o.id, to }));
          overrides.push({ kind: 'move', dueOn: s.date as LocalDate, to: to as LocalDate });
        }
      }
      // The stored flow regenerates after a completion or skip, so compare after the day's work.
      const stored = (await outstanding()).map((o) => ({
        dueOn: o.dueOn as string,
        effectiveOn: (o.status === 'snoozed' && o.snoozedUntil
          ? o.snoozedUntil
          : o.dueOn) as string,
      }));
      const d = deriveDue({ schedule, today, completions, overrides, baseline });
      const derived = d.items.map((i: DerivedItem) => ({
        dueOn: i.dueOn as string,
        effectiveOn: i.effectiveOn as string,
      }));
      out.push({
        day,
        r: {
          stored: stored.sort((a, b) => (a.effectiveOn < b.effectiveOn ? -1 : 1)),
          derived,
        },
      });
    }
  }
  return out;
}

const same = (r: Reading): boolean =>
  JSON.stringify(r.stored.map((i) => i.effectiveOn)) ===
  JSON.stringify(r.derived.map((i) => i.effectiveOn));

const scenarios: Scenario[] = [
  {
    name: 'weekly, always done on the day',
    schedule: cal(1, 'week'),
    days: 60,
    steps: [0, 7, 14, 21, 28, 35, 42, 49, 56].map((d) => ({
      day: d,
      do: 'complete',
      date: dateAt(d),
    })),
  },
  {
    name: 'weekly, done late and early, one backdated',
    schedule: cal(1, 'week'),
    days: 60,
    steps: [
      { day: 9, do: 'complete', date: dateAt(7) },
      { day: 12, do: 'complete', date: dateAt(14) },
      { day: 22, do: 'complete', date: dateAt(21), at: dateAt(20) },
    ],
  },
  {
    name: 'weekly, a skip, a cancel and a snooze',
    schedule: cal(1, 'week'),
    days: 60,
    steps: [
      { day: 0, do: 'complete', date: dateAt(0) },
      { day: 7, do: 'skip', date: dateAt(7) },
      { day: 14, do: 'cancel', date: dateAt(14) },
      { day: 16, do: 'snooze', date: dateAt(21), until: dateAt(24) },
      { day: 31, do: 'complete', date: dateAt(28) },
    ],
  },
  {
    name: 'weekly, never touched (a pile of misses folds into one)',
    schedule: cal(1, 'week'),
    days: 40,
    steps: [],
  },
  {
    name: 'weekly, app closed for three weeks then opened',
    schedule: cal(1, 'week'),
    days: 40,
    closed: Array.from({ length: 21 }, (_, i) => 5 + i),
    steps: [{ day: 27, do: 'complete', date: dateAt(21) }],
  },
  {
    name: 'Mon/Thu twice a week',
    schedule: cal(1, 'week', { byWeekday: [1, 4] }),
    days: 40,
    steps: [
      { day: 0, do: 'complete', date: dateAt(0) },
      { day: 3, do: 'complete', date: dateAt(3) },
      { day: 10, do: 'skip', date: dateAt(7) },
    ],
  },
  {
    name: 'daily',
    schedule: cal(1, 'day'),
    days: 20,
    steps: [
      { day: 0, do: 'complete', date: dateAt(0) },
      { day: 1, do: 'complete', date: dateAt(1) },
      { day: 2, do: 'complete', date: dateAt(2) },
      { day: 3, do: 'complete', date: dateAt(3) },
      { day: 4, do: 'skip', date: dateAt(4) },
    ],
  },
  {
    name: 'monthly on the 31st (clamps to month end)',
    schedule: { ...cal(1, 'month', { byMonthDay: 31 }), startsOn: '2026-11-02' },
    days: 120,
    steps: [
      { day: 28, do: 'complete', date: '2026-11-30' },
      { day: 58, do: 'complete', date: '2026-12-31' },
    ],
  },
  {
    name: 'fixed interval every 10 days from an anchor',
    schedule: {
      strategy: { kind: 'fixed_interval', interval: { every: 10, unit: 'day' }, anchor: START },
      timeZone: 'UTC',
      startsOn: START,
    },
    days: 50,
    steps: [
      { day: 0, do: 'complete', date: dateAt(0) },
      { day: 10, do: 'complete', date: dateAt(10) },
      { day: 25, do: 'complete', date: dateAt(20) },
    ],
  },
  {
    name: 'after I complete it (30 days), done late, skipped, then logged',
    schedule: after(30),
    days: 150,
    steps: [
      { day: 0, do: 'complete', date: START },
      { day: 33, do: 'complete', date: dateAt(30) },
      { day: 70, do: 'skip', date: dateAt(63) },
      { day: 80, do: 'log' },
    ],
  },
  {
    name: 'after I complete it, cancelled and snoozed',
    schedule: after(14),
    days: 80,
    steps: [
      { day: 1, do: 'snooze', date: START, until: dateAt(3) },
      { day: 4, do: 'cancel', date: START },
    ],
  },
  {
    name: 'a time zone behind UTC',
    schedule: { ...cal(1, 'week'), timeZone: 'America/New_York' },
    days: 30,
    steps: [
      { day: 0, do: 'complete', date: dateAt(0) },
      { day: 7, do: 'complete', date: dateAt(7) },
    ],
  },
];

/**
 * Where the two models disagree on purpose, pinned so the difference is explicit. In every case
 * the person answers a later date while an earlier one is still owed. Stored occurrences keep
 * the earlier one overdue until it is acted on (or folded when another overdue one appears);
 * derived treats answering a date as answering everything before it.
 */
const knownDifferences: Scenario[] = [
  {
    // A stored bug, not a design choice: moving an item rewrites its due date, so the next
    // reconcile finds the original date missing and generates it again (a duplicate).
    name: 'weekly: move an item, then the next reconcile duplicates the original date (stored bug)',
    schedule: cal(1, 'week'),
    days: 34,
    steps: [
      { day: 0, do: 'complete', date: dateAt(0) },
      { day: 7, do: 'complete', date: dateAt(7) },
      { day: 14, do: 'complete', date: dateAt(14) },
      { day: 21, do: 'complete', date: dateAt(21) },
      { day: 26, do: 'move', date: dateAt(28), to: dateAt(29) },
    ],
  },
  {
    name: 'weekly: complete this week while last week is still owed',
    schedule: cal(1, 'week'),
    days: 20,
    steps: [{ day: 7, do: 'complete', date: dateAt(7) }],
  },
  {
    name: 'daily: complete today while yesterday is still owed',
    schedule: cal(1, 'day'),
    days: 6,
    steps: [{ day: 2, do: 'complete', date: dateAt(2) }],
  },
];

describe('derived due versus stored occurrences', () => {
  for (const sc of scenarios) {
    it(sc.name, async () => {
      const days = await run(sc);
      const diffs = days.filter(({ r }) => same(r) === false);
      const first = diffs[0];
      expect(
        diffs.length,
        first
          ? `${diffs.length} of ${days.length} days differ; first is day ${first.day} (${dateAt(first.day)})\n stored:  ${JSON.stringify(first.r.stored)}\n derived: ${JSON.stringify(first.r.derived)}`
          : '',
      ).toBe(0);
    });
  }
});

describe('known differences (pinned; see the notes above each case)', () => {
  for (const sc of knownDifferences) {
    it(sc.name, async () => {
      const days = await run(sc);
      const diffs = days.filter(({ r }) => same(r) === false);
      expect(diffs.length).toBeGreaterThan(0);
      // Stored still owes an extra, earlier date; derived never owes one stored does not.
      for (const { r } of diffs) {
        expect(r.derived.every((i) => r.stored.some((x) => x.effectiveOn === i.effectiveOn))).toBe(
          true,
        );
        expect(r.stored.length).toBeGreaterThan(r.derived.length);
      }
    });
  }
});
