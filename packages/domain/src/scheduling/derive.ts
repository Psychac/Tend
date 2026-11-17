import type { LocalDate } from '../core';
import type { Schedule } from '../entities/schedule';
import { DEFAULT_HORIZON_DAYS, sequenceDatesBetween } from './generate';
import { addDays, addUnits, maxDate } from './local-date';

/**
 * SPIKE (docs/archive/web-pwa/SPIKE-derived-due.md). What is due, worked out from the rule plus what a person
 * did, with nothing generated or stored. Pure and deterministic, so two devices holding the same
 * completions and overrides always agree. Covers calendar, fixed-interval and
 * completion-interval schedules.
 */

/**
 * A person's decision about one due date, keyed by the date the rule produced (`dueOn`).
 * `at` is the day they made it (needed so a skip restarts a completion interval).
 */
export type DueOverride =
  | { readonly kind: 'skip' | 'cancel'; readonly dueOn: LocalDate; readonly at: LocalDate }
  | { readonly kind: 'snooze'; readonly dueOn: LocalDate; readonly until: LocalDate }
  | { readonly kind: 'move'; readonly dueOn: LocalDate; readonly to: LocalDate };

export interface DerivedCompletion {
  /** The rule date it answered, if it answered one; absent for work logged outside the schedule. */
  readonly plannedFor?: LocalDate | undefined;
  /** The local date it was done. */
  readonly on: LocalDate;
}

export interface DerivedInput {
  readonly schedule: Schedule;
  readonly today: LocalDate;
  /** Voided completions already removed. */
  readonly completions: readonly DerivedCompletion[];
  /** In the order they were made; a later snooze or move of the same date wins. */
  readonly overrides: readonly DueOverride[];
  /**
   * Nothing before this date counts as owed. Without it a schedule would owe every date since
   * its start; it is the creation date, or the resume date after a pause (never back-filled).
   */
  readonly baseline: LocalDate;
  readonly horizonDays?: number | undefined;
}

export interface DerivedItem {
  /** The date the rule produced; the key overrides refer to. */
  readonly dueOn: LocalDate;
  /** The date it is actually due: after any snooze or move. */
  readonly effectiveOn: LocalDate;
  /** What moved it off the rule date, if anything. */
  readonly via?: 'snooze' | 'move' | undefined;
}

export interface DerivedDue {
  /** At most one past item (the latest); then today's and upcoming, soonest first. */
  readonly items: readonly DerivedItem[];
  /** Earlier past dates folded into the overdue item. */
  readonly missedBefore: number;
  /**
   * Every rule date that passed with no completion, skip or cancel, oldest first, whether or not
   * it is the overdue item shown. History and Insights read missed work from here.
   */
  readonly missedDates: readonly LocalDate[];
}

const effective = (
  dueOn: LocalDate,
  overrides: readonly DueOverride[],
): { on: LocalDate; via?: 'snooze' | 'move' } | null => {
  let result: { on: LocalDate; via?: 'snooze' | 'move' } = { on: dueOn };
  for (const o of overrides) {
    if (o.dueOn !== dueOn) continue;
    if (o.kind === 'skip' || o.kind === 'cancel') return null;
    if (o.kind === 'snooze') result = { on: o.until, via: 'snooze' };
    else if (o.kind === 'move') result = { on: o.to, via: 'move' };
  }
  return result;
};

export function deriveDue(input: DerivedInput): DerivedDue {
  const { schedule, today, completions, overrides, baseline } = input;
  if (schedule.pausedAt !== undefined) return { items: [], missedBefore: 0, missedDates: [] };
  const s = schedule.strategy;
  const horizon = addDays(today, input.horizonDays ?? DEFAULT_HORIZON_DAYS);

  let candidates: LocalDate[];
  let passedOver: LocalDate[] = [];
  if (s.kind === 'completion_interval') {
    const done = [
      ...completions.map((c) => c.on),
      ...overrides.flatMap((o) => (o.kind === 'skip' || o.kind === 'cancel' ? [o.at] : [])),
    ].sort();
    const last = done.at(-1);
    // Like the stored flow, the first date is the start date even when it is already past.
    candidates = [
      last === undefined ? schedule.startsOn : addUnits(last, s.interval.every, s.interval.unit),
    ];
  } else {
    // Dates a person has already answered, and the latest of them: older gaps are history.
    const answered = new Set<LocalDate>([
      ...completions.flatMap((c) => (c.plannedFor ? [c.plannedFor] : [])),
      ...overrides.flatMap((o) => (o.kind === 'skip' || o.kind === 'cancel' ? [o.dueOn] : [])),
    ]);
    const answeredUpTo = [...answered].sort().at(-1);
    const from = maxDate(baseline, answeredUpTo ? addDays(answeredUpTo, 1) : baseline);
    candidates = sequenceDatesBetween(schedule, from, horizon).filter((d) => !answered.has(d));
    // Dates before the latest answered one are not shown, but they were missed all the same.
    passedOver = answeredUpTo
      ? sequenceDatesBetween(schedule, baseline, answeredUpTo).filter(
          (d) =>
            !answered.has(d) &&
            d < today &&
            (schedule.endsOn === undefined || d <= schedule.endsOn),
        )
      : [];
  }

  const items: DerivedItem[] = [];
  for (const dueOn of candidates) {
    if (schedule.endsOn !== undefined && dueOn > schedule.endsOn) continue;
    const e = effective(dueOn, overrides);
    if (e !== null) items.push({ dueOn, effectiveOn: e.on, via: e.via });
  }
  items.sort((a, b) =>
    a.effectiveOn < b.effectiveOn ? -1 : a.effectiveOn > b.effectiveOn ? 1 : 0,
  );

  const past = items.filter((i) => i.effectiveOn < today);
  const rest = items.filter((i) => i.effectiveOn >= today);
  const latestPast = past.at(-1);
  const missedDates = [...passedOver, ...past.slice(0, -1).map((i) => i.dueOn)].sort();
  return {
    items: latestPast ? [latestPast, ...rest] : rest,
    missedBefore: Math.max(0, past.length - 1),
    missedDates,
  };
}
