import type { Result, ScheduleStrategy } from '@tend/domain';
import {
  cancelOccurrence,
  completeOccurrence,
  createActivity,
  getDashboard,
  getHistory,
  reconcileSchedules,
  rescheduleOccurrence,
  skipOccurrence,
  snoozeOccurrence,
  undoCompletion,
  type CreateActivityInput,
} from './index';
import { createHarness } from './testing/harness';

function must<T>(r: Result<T>): T {
  if (!r.ok) throw new Error(`${r.error.code}: ${r.error.message}`);
  return r.value;
}

const KOLKATA = 'Asia/Kolkata' as never;
const weekly: ScheduleStrategy = { kind: 'calendar', interval: { every: 1, unit: 'week' } };
const chore = (): CreateActivityInput => ({
  name: 'Water plants',
  type: 'routine',
  schedule: { strategy: weekly, timeZone: 'Asia/Kolkata', startsOn: '2026-11-05' },
});

/**
 * Rule-based dates are derived from the schedule, the completions and the person's changes
 * (docs/archive/web-pwa/SPIKE-derived-due.md). Nothing is generated, so nothing can be duplicated or go stale.
 */
describe('derived due dates', () => {
  it('stores no occurrences, however often it is reconciled', async () => {
    const h = createHarness();
    must(await createActivity(h.deps, chore()));
    h.clock.set('2026-12-01T06:30:00.000Z');
    for (let i = 0; i < 3; i++) must(await reconcileSchedules(h.deps));
    expect(await h.repos.occurrences.list({})).toEqual([]);
    const dates = (await h.due()).map((o) => o.dueOn);
    expect(new Set(dates).size).toBe(dates.length);
  });

  it('gives a date the same id every time, so devices agree on it', async () => {
    const h = createHarness();
    const a = must(await createActivity(h.deps, chore()));
    const again = await h.due(a.activity.id);
    expect(again.map((o) => o.id)).toEqual(a.occurrences.map((o) => o.id));
    expect(a.occurrences[0]!.id).toBe(`${a.activity.id}:2026-11-05`);
  });

  it('answering a later date clears an earlier one that is still owed (the ruling)', async () => {
    const h = createHarness();
    const a = must(await createActivity(h.deps, chore()));
    h.clock.set('2026-11-16T06:30:00.000Z'); // Mon 16: Nov 5 and 12 passed, Nov 19 ahead
    const before = await getDashboard(h.repos, h.clock, { timeZone: KOLKATA });
    expect(before.overdue.map((i) => i.dueOn)).toEqual(['2026-11-12']);

    must(
      await completeOccurrence(h.deps, { occurrenceId: `${a.activity.id}:2026-11-12` as never }),
    );
    const after = await getDashboard(h.repos, h.clock, { timeZone: KOLKATA });
    expect(after.overdue).toEqual([]);

    // The earlier date is not lost: it is in History as missed.
    const missed = await getHistory(h.repos, {
      now: h.clock.now(),
      timeZone: KOLKATA,
      kind: 'missed',
    });
    expect(missed.entries.map((e) => e.kind === 'missed' && e.occurrence.dueOn)).toEqual([
      '2026-11-05',
    ]);
  });

  it('still lets an earlier date that was passed over be answered, late or backdated', async () => {
    const h = createHarness();
    const a = must(await createActivity(h.deps, chore()));
    h.clock.set('2026-11-20T06:30:00.000Z'); // Nov 5, 12 passed over, Nov 19 is the overdue one
    const r = must(
      await completeOccurrence(h.deps, { occurrenceId: `${a.activity.id}:2026-11-05` as never }),
    );
    expect(r.completion.plannedFor).toBe('2026-11-05');
    // Nov 19 is still owed: only the earlier date was answered.
    expect((await h.due()).map((o) => o.dueOn)).toContain('2026-11-19');
  });

  it('records a skip and a cancel without storing the date, and refuses a repeat', async () => {
    const h = createHarness();
    const a = must(await createActivity(h.deps, chore()));
    const [first, second] = a.occurrences;
    must(await skipOccurrence(h.deps, { occurrenceId: first!.id }));
    must(await cancelOccurrence(h.deps, { occurrenceId: second!.id }));

    const again = await skipOccurrence(h.deps, { occurrenceId: first!.id });
    expect(!again.ok && again.error.code).toBe('invariant');
    const done = await completeOccurrence(h.deps, { occurrenceId: first!.id });
    expect(!done.ok && done.error.code).toBe('invariant');

    expect(await h.repos.occurrences.list({})).toEqual([]);
    expect(await h.repos.dueChanges.list({ activityId: a.activity.id })).toHaveLength(2);
    const dates = (await h.due()).map((o) => o.dueOn);
    expect(dates).not.toContain('2026-11-05');
    expect(dates).not.toContain('2026-11-12');
    const page = await getHistory(h.repos, { now: h.clock.now(), timeZone: KOLKATA });
    expect(page.entries.map((e) => e.kind).sort()).toEqual(['cancelled', 'skipped']);
  });

  it('snoozes and moves a date without losing which date the rule produced', async () => {
    const h = createHarness();
    const a = must(await createActivity(h.deps, chore()));
    const [first, second] = a.occurrences;
    const snoozed = must(
      await snoozeOccurrence(h.deps, { occurrenceId: first!.id, until: '2026-11-07' }),
    );
    expect(snoozed.status).toBe('snoozed');
    const moved = must(
      await rescheduleOccurrence(h.deps, { occurrenceId: second!.id, to: '2026-11-14' }),
    );
    expect(moved.ruleDueOn).toBe('2026-11-12');

    const due = await h.due();
    expect(due.find((o) => o.id === first!.id)).toMatchObject({
      status: 'snoozed',
      snoozedUntil: '2026-11-07',
    });
    expect(due.find((o) => o.id === second!.id)).toMatchObject({
      dueOn: '2026-11-14',
      ruleDueOn: '2026-11-12',
    });
    // The moved date does not come back as its own rule date.
    expect(due.filter((o) => o.dueOn === '2026-11-12')).toEqual([]);
  });

  it('undoing a completion brings the date back, with nothing stored to reopen', async () => {
    const h = createHarness();
    const a = must(await createActivity(h.deps, chore()));
    const done = must(await completeOccurrence(h.deps, { occurrenceId: a.occurrences[0]!.id }));
    expect((await h.due()).map((o) => o.dueOn)).not.toContain('2026-11-05');

    const undone = must(await undoCompletion(h.deps, { completionId: done.completion.id }));
    expect(undone.reopened?.dueOn).toBe('2026-11-05');
    expect((await h.due()).map((o) => o.dueOn)).toContain('2026-11-05');
  });
});
