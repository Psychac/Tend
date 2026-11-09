import type { Repositories } from '@tend/contracts';
import {
  deriveDue,
  localDateOf,
  type ActivityId,
  type DerivedCompletion,
  type DerivedDue,
  type DerivedItem,
  type DueChange,
  type DueOverride,
  type Instant,
  type LocalDate,
  type Occurrence,
  type OccurrenceId,
  type Schedule,
} from '@tend/domain';

/**
 * Schedules whose due dates follow from the rule alone (calendar, fixed interval, after
 * completion). Nothing is stored for them: what is due is worked out from the rule, the
 * completions and the person's changes, so devices cannot disagree about it. Usage, condition
 * and event schedules are triggered by readings and completions, and one-off dates are the
 * person's own; those stay stored as occurrences.
 */
export const isRuleSchedule = (schedule: Schedule): boolean =>
  schedule.strategy.kind === 'calendar' ||
  schedule.strategy.kind === 'fixed_interval' ||
  schedule.strategy.kind === 'completion_interval';

const DERIVED_ID = /^(.+):(\d{4}-\d{2}-\d{2})$/;

/** The id of a derived item: the activity and the date the rule produced. Stable on every device. */
export const derivedOccurrenceId = (activityId: ActivityId, ruleDate: LocalDate): OccurrenceId =>
  `${activityId}:${ruleDate}` as OccurrenceId;

export function parseDerivedId(
  id: string,
): { activityId: ActivityId; dueOn: LocalDate } | undefined {
  const m = DERIVED_ID.exec(id);
  return m ? { activityId: m[1] as ActivityId, dueOn: m[2] as LocalDate } : undefined;
}

/** The rule date a completion answered: carried in the id of the item it was logged against. */
export const ruleDateOf = (c: {
  occurrenceId?: string | undefined;
  plannedFor?: LocalDate | undefined;
}): LocalDate | undefined =>
  (c.occurrenceId ? parseDerivedId(c.occurrenceId)?.dueOn : undefined) ?? c.plannedFor;

const toOverride = (c: DueChange): DueOverride =>
  c.kind === 'snooze'
    ? { kind: 'snooze', dueOn: c.dueOn, until: c.target! }
    : c.kind === 'move'
      ? { kind: 'move', dueOn: c.dueOn, to: c.target! }
      : { kind: c.kind, dueOn: c.dueOn, at: c.madeOn };

/** What is due for one rule-based schedule right now. */
export async function deriveForSchedule(
  repos: Repositories,
  schedule: Schedule,
  now: Instant,
): Promise<DerivedDue> {
  const [completions, changes] = await Promise.all([
    repos.completions.list({ activityId: schedule.activityId }),
    repos.dueChanges.list({ activityId: schedule.activityId }),
  ]);
  const done: DerivedCompletion[] = completions.map((c) => ({
    plannedFor: ruleDateOf(c),
    on: localDateOf(c.completedAt, schedule.timeZone),
  }));
  return deriveDue({
    schedule,
    today: localDateOf(now, schedule.timeZone),
    completions: done,
    overrides: changes.map(toOverride),
    baseline: schedule.baselineOn,
  });
}

/** An item the app shows: the date, as an occurrence, though nothing of it is stored. */
export function occurrenceOf(schedule: Schedule, item: DerivedItem): Occurrence {
  const base = {
    id: derivedOccurrenceId(schedule.activityId, item.dueOn),
    meta: schedule.meta,
    activityId: schedule.activityId,
    scheduleId: schedule.id,
  };
  if (item.via === 'snooze') {
    return { ...base, dueOn: item.dueOn, status: 'snoozed', snoozedUntil: item.effectiveOn };
  }
  if (item.via === 'move') {
    return { ...base, dueOn: item.effectiveOn, ruleDueOn: item.dueOn, status: 'pending' };
  }
  return { ...base, dueOn: item.dueOn, status: 'pending' };
}

export interface DueEntry {
  readonly occurrence: Occurrence;
  /** Earlier dates passed over since the activity was last done. */
  readonly missedBefore: number;
}

/**
 * Everything outstanding: the derived items of every active rule schedule, plus the stored
 * occurrences (one-off dates and triggered work). Optionally for one activity.
 */
export async function listDue(
  repos: Repositories,
  now: Instant,
  filter: { readonly activityId?: ActivityId | undefined } = {},
): Promise<DueEntry[]> {
  const [stored, schedules, activities] = await Promise.all([
    repos.occurrences.list({ status: ['pending', 'snoozed'], activityId: filter.activityId }),
    repos.schedules.list(),
    repos.activities.list({ includeArchived: true }),
  ]);
  const archived = new Set(activities.filter((a) => a.archivedAt !== undefined).map((a) => a.id));
  const out: DueEntry[] = stored.map((occurrence) => ({ occurrence, missedBefore: 0 }));
  for (const schedule of schedules) {
    if (!isRuleSchedule(schedule)) continue;
    if (filter.activityId && schedule.activityId !== filter.activityId) continue;
    if (archived.has(schedule.activityId)) continue;
    const derived = await deriveForSchedule(repos, schedule, now);
    derived.items.forEach((item, index) => {
      out.push({
        occurrence: occurrenceOf(schedule, item),
        // Only the first item can be the overdue one the earlier misses fold into.
        missedBefore:
          index === 0 && item.effectiveOn < localDateOf(now, schedule.timeZone)
            ? derived.missedBefore
            : 0,
      });
    });
  }
  return out;
}

async function answeredStatus(
  repos: Repositories,
  activityId: ActivityId,
  dueOn: LocalDate,
): Promise<'completed' | 'skipped' | 'cancelled' | undefined> {
  const done = await repos.completions.list({ activityId });
  if (done.some((c) => ruleDateOf(c) === dueOn)) return 'completed';
  const ended = (await repos.dueChanges.list({ activityId })).find(
    (c) => c.dueOn === dueOn && (c.kind === 'skip' || c.kind === 'cancel'),
  );
  return ended ? (ended.kind === 'skip' ? 'skipped' : 'cancelled') : undefined;
}

export interface ResolvedOccurrence {
  readonly occurrence: Occurrence;
  /** True when it is derived from a rule: changes are recorded as `DueChange`s, not saved on it. */
  readonly derived: boolean;
  readonly schedule?: Schedule | undefined;
}

/**
 * Finds an occurrence by id, whether it is stored or derived. A derived id is only valid for a
 * date the rule actually produces for that activity.
 */
export async function resolveOccurrence(
  repos: Repositories,
  id: OccurrenceId,
  now: Instant,
): Promise<ResolvedOccurrence | null> {
  const stored = await repos.occurrences.getById(id);
  if (stored) {
    const schedule = stored.scheduleId ? await repos.schedules.getById(stored.scheduleId) : null;
    return { occurrence: stored, derived: false, schedule: schedule ?? undefined };
  }
  const parsed = parseDerivedId(id);
  if (!parsed) return null;
  for (const schedule of await repos.schedules.listForActivity(parsed.activityId)) {
    if (!isRuleSchedule(schedule)) continue;
    const derived = await deriveForSchedule(repos, schedule, now);
    // A date passed over earlier can still be answered (done late, or backdated).
    const item =
      derived.items.find((i) => i.dueOn === parsed.dueOn) ??
      (derived.missedDates.includes(parsed.dueOn)
        ? { dueOn: parsed.dueOn, effectiveOn: parsed.dueOn }
        : undefined);
    if (item) return { occurrence: occurrenceOf(schedule, item), derived: true, schedule };

    // Already answered: report how, so a repeat is refused rather than treated as unknown.
    const answered = await answeredStatus(repos, parsed.activityId, parsed.dueOn);
    if (answered) {
      return {
        occurrence: {
          id,
          meta: schedule.meta,
          activityId: parsed.activityId,
          scheduleId: schedule.id,
          dueOn: parsed.dueOn,
          status: answered,
        },
        derived: true,
        schedule,
      };
    }
  }
  return null;
}

export interface EndedEntry {
  readonly kind: 'skipped' | 'cancelled' | 'missed';
  readonly occurrence: Occurrence;
  readonly at: Instant;
}

/**
 * Derived dates that ended without being done: skipped and cancelled by the person, and rule
 * dates that passed with nothing done. Optionally for one activity and a range of rule dates.
 */
export async function listEnded(
  repos: Repositories,
  now: Instant,
  filter: {
    readonly activityId?: ActivityId | undefined;
    readonly dueFrom?: LocalDate | undefined;
    readonly dueTo?: LocalDate | undefined;
  } = {},
): Promise<EndedEntry[]> {
  const [schedules, changes] = await Promise.all([
    repos.schedules.list(),
    repos.dueChanges.list({ activityId: filter.activityId }),
  ]);
  const inRange = (d: LocalDate) =>
    (!filter.dueFrom || d >= filter.dueFrom) && (!filter.dueTo || d <= filter.dueTo);
  const out: EndedEntry[] = [];
  for (const schedule of schedules) {
    if (!isRuleSchedule(schedule)) continue;
    if (filter.activityId && schedule.activityId !== filter.activityId) continue;
    const mine = changes.filter((c) => c.activityId === schedule.activityId);
    for (const c of mine) {
      if ((c.kind !== 'skip' && c.kind !== 'cancel') || !inRange(c.dueOn)) continue;
      const kind = c.kind === 'skip' ? 'skipped' : 'cancelled';
      out.push({
        kind,
        at: c.meta.createdAt,
        occurrence: {
          id: derivedOccurrenceId(c.activityId, c.dueOn),
          meta: c.meta,
          activityId: c.activityId,
          scheduleId: schedule.id,
          dueOn: c.dueOn,
          status: kind,
          resolvedAt: c.meta.createdAt,
        },
      });
    }
    const derived = await deriveForSchedule(repos, schedule, now);
    for (const dueOn of derived.missedDates.filter(inRange)) {
      const at = `${dueOn}T12:00:00.000Z` as Instant;
      out.push({
        kind: 'missed',
        at,
        occurrence: {
          id: derivedOccurrenceId(schedule.activityId, dueOn),
          meta: schedule.meta,
          activityId: schedule.activityId,
          scheduleId: schedule.id,
          dueOn,
          status: 'missed',
          resolvedAt: at,
        },
      });
    }
  }
  return out;
}

/**
 * What a completion or skip "produces" next. Only an after-completion schedule makes something
 * new (its next date follows the action); calendar and fixed schedules already had their dates.
 */
export async function followOn(
  repos: Repositories,
  schedule: Schedule | undefined,
  now: Instant,
): Promise<Occurrence[]> {
  return schedule?.strategy.kind === 'completion_interval'
    ? derivedOccurrences(repos, schedule, now)
    : [];
}

/** The items a rule schedule currently shows, as occurrences: the overdue one and what is ahead. */
export async function derivedOccurrences(
  repos: Repositories,
  schedule: Schedule | undefined,
  now: Instant,
): Promise<Occurrence[]> {
  if (!schedule || !isRuleSchedule(schedule)) return [];
  const derived = await deriveForSchedule(repos, schedule, now);
  return derived.items.map((i) => occurrenceOf(schedule, i));
}
