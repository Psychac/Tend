import { deriveDue, type DerivedCompletion, type DueOverride } from './derive';
import type { LocalDate } from '../core';
import type { Schedule } from '../entities/schedule';

const d = (s: string) => s as LocalDate;

const weekly: Schedule = {
  id: 's1' as never,
  meta: {} as never,
  activityId: 'a1' as never,
  strategy: { kind: 'calendar', interval: { every: 1, unit: 'week' } },
  policy: { graceDays: 0 },
  timeZone: 'UTC' as never,
  startsOn: d('2026-11-02'),
  baselineOn: d('2026-11-02'),
};

const base = { schedule: weekly, today: d('2026-11-23'), baseline: d('2026-11-02') };

describe('derived due dates (spike)', () => {
  it('is deterministic: the same inputs always give the same answer', () => {
    const input = {
      ...base,
      completions: [{ plannedFor: d('2026-11-02'), on: d('2026-11-03') }],
      overrides: [],
    };
    expect(deriveDue(input)).toEqual(deriveDue(input));
  });

  it('gives the same answer whatever order two devices merge their records in', () => {
    const completions: DerivedCompletion[] = [
      { plannedFor: d('2026-11-02'), on: d('2026-11-02') },
      { plannedFor: d('2026-11-09'), on: d('2026-11-10') },
    ];
    const overrides: DueOverride[] = [
      { kind: 'skip', dueOn: d('2026-11-16'), at: d('2026-11-16') },
      { kind: 'snooze', dueOn: d('2026-11-23'), until: d('2026-11-25') },
    ];
    const a = deriveDue({ ...base, completions, overrides });
    // Completions are a set: order must not matter. (Overrides of one date are ordered by design.)
    const b = deriveDue({ ...base, completions: [...completions].reverse(), overrides });
    expect(a).toEqual(b);
  });

  it('cannot produce a duplicate of a date, however often it is asked', () => {
    const r = deriveDue({ ...base, completions: [], overrides: [] });
    const dates = r.items.map((i) => i.dueOn);
    expect(new Set(dates).size).toBe(dates.length);
  });

  it('folds a pile of misses into one overdue item and counts the rest', () => {
    const r = deriveDue({ ...base, completions: [], overrides: [] });
    expect(r.items[0]).toMatchObject({ dueOn: '2026-11-16' });
    expect(r.missedBefore).toBe(2); // 11-02 and 11-09
  });

  it('does not back-fill the time before the baseline (resume after a pause)', () => {
    const resumed = deriveDue({
      ...base,
      baseline: d('2026-11-20'),
      completions: [],
      overrides: [],
    });
    expect(resumed.missedBefore).toBe(0);
    expect(resumed.items[0]?.dueOn).toBe('2026-11-23');
  });

  it('owes nothing while paused', () => {
    const paused = { ...weekly, pausedAt: '2026-11-10T00:00:00.000Z' as never };
    expect(deriveDue({ ...base, schedule: paused, completions: [], overrides: [] }).items).toEqual(
      [],
    );
  });

  it('stops at the end date', () => {
    const ending = { ...weekly, endsOn: d('2026-11-30') };
    const r = deriveDue({ ...base, schedule: ending, completions: [], overrides: [] });
    expect(r.items.every((i) => i.dueOn <= '2026-11-30')).toBe(true);
  });

  it('a changed rule applies at once, with no outstanding rows to supersede', () => {
    const monthly: Schedule = {
      ...weekly,
      strategy: { kind: 'calendar', interval: { every: 1, unit: 'month' } },
    };
    const r = deriveDue({ ...base, schedule: monthly, completions: [], overrides: [] });
    expect(r.items.map((i) => i.dueOn)).toEqual(['2026-11-02', '2026-12-02']);
  });
});
