import { ConflictError } from '@tend/contracts';
import {
  createAsset,
  ok,
  type AssetId,
  type LocalDate,
  type Result,
  type ScheduleStrategy,
} from '@tend/domain';
import {
  archiveActivity,
  cancelOccurrence,
  completeOccurrence,
  createActivity,
  getDashboard,
  getHistory,
  logCompletion,
  pauseActivitySchedule,
  reconcileSchedules,
  recordMeasurement,
  rescheduleOccurrence,
  resumeActivitySchedule,
  skipOccurrence,
  snoozeOccurrence,
  transact,
  type CreateActivityInput,
} from './index';
import { createHarness, OWNER, type Harness } from './testing/harness';

function must<T>(r: Result<T>): T {
  if (!r.ok) throw new Error(`${r.error.code}: ${r.error.message}`);
  return r.value;
}

const weekly: ScheduleStrategy = { kind: 'calendar', interval: { every: 1, unit: 'week' } };
const every30Days: ScheduleStrategy = {
  kind: 'completion_interval',
  interval: { every: 30, unit: 'day' },
};

const base = (extra: Partial<CreateActivityInput> = {}): CreateActivityInput => ({
  name: 'Clean AC filter',
  type: 'maintenance',
  schedule: { strategy: weekly, timeZone: 'Asia/Kolkata', startsOn: '2026-11-05' },
  ...extra,
});

describe('createActivity', () => {
  it('creates the activity, schedule and first batch of occurrences', async () => {
    const h = createHarness();
    const r = must(await createActivity(h.deps, base()));
    expect(r.activity.name).toBe('Clean AC filter');
    // Thursdays within the 30-day horizon: Nov 5, 12, 19, 26 and Dec 3.
    expect(r.occurrences.map((o) => o.dueOn)).toEqual([
      '2026-11-05',
      '2026-11-12',
      '2026-11-19',
      '2026-11-26',
      '2026-12-03',
    ]);
    expect(await h.repos.audit.list({})).toHaveLength(1);
  });

  it('works without a schedule (one-off activity)', async () => {
    const h = createHarness();
    const r = must(await createActivity(h.deps, base({ schedule: undefined })));
    expect(r.schedule).toBeUndefined();
    expect(r.occurrences).toEqual([]);
  });

  it('rolls everything back when the schedule is invalid', async () => {
    const h = createHarness();
    const r = await createActivity(
      h.deps,
      base({
        schedule: {
          strategy: { kind: 'calendar', interval: { every: 0, unit: 'day' } },
          timeZone: 'Asia/Kolkata',
          startsOn: '2026-11-05',
        },
      }),
    );
    expect(!r.ok && r.error.code).toBe('validation');
    expect(await h.repos.activities.list({ includeArchived: true })).toEqual([]);
    expect(await h.repos.audit.list({})).toEqual([]);
  });

  it('rejects a bad timezone and an unknown referenced asset', async () => {
    const h = createHarness();
    const bad = await createActivity(
      h.deps,
      base({ schedule: { strategy: weekly, timeZone: 'Mars/Base', startsOn: '2026-11-05' } }),
    );
    expect(!bad.ok && bad.error.issues[0]?.path).toBe('schedule.timeZone');

    const missing = await createActivity(
      h.deps,
      base({ assetId: '99999999-9999-4999-8999-999999999999' as AssetId }),
    );
    expect(!missing.ok && missing.error.code).toBe('not_found');
  });
});

describe('completeOccurrence', () => {
  it('records the completion and resolves the occurrence', async () => {
    const h = createHarness();
    const { occurrences } = must(await createActivity(h.deps, base()));
    const first = occurrences[0]!;

    const r = must(
      await completeOccurrence(h.deps, {
        occurrenceId: first.id,
        notes: ' done ',
        cost: { minor: 15000, currency: 'INR' },
      }),
    );
    expect(r.occurrence.status).toBe('completed');
    expect(r.completion.plannedFor).toBe('2026-11-05');
    expect(r.completion.notes).toBe('done');
    expect(r.completion.cost).toEqual({ minor: 15000, currency: 'INR' });
    // Calendar schedules already have their future occurrences, so nothing new appears.
    expect(r.nextOccurrences).toEqual([]);
  });

  it('refuses to complete the same occurrence twice', async () => {
    const h = createHarness();
    const { occurrences } = must(await createActivity(h.deps, base()));
    const id = occurrences[0]!.id;
    must(await completeOccurrence(h.deps, { occurrenceId: id }));
    const again = await completeOccurrence(h.deps, { occurrenceId: id });
    expect(!again.ok && again.error.code).toBe('invariant');
    expect(await h.repos.completions.list({})).toHaveLength(1);
  });

  it('returns not_found for an unknown occurrence', async () => {
    const h = createHarness();
    const r = await completeOccurrence(h.deps, {
      occurrenceId: '99999999-9999-4999-8999-999999999999' as never,
    });
    expect(!r.ok && r.error.code).toBe('not_found');
  });

  it('completion interval: next due follows the actual completion date, early or late', async () => {
    const h = createHarness();
    const { occurrences } = must(
      await createActivity(
        h.deps,
        base({
          schedule: { strategy: every30Days, timeZone: 'Asia/Kolkata', startsOn: '2026-11-05' },
        }),
      ),
    );
    expect(occurrences.map((o) => o.dueOn)).toEqual(['2026-11-05']);

    // Done two days early in practice: backdate the completion to Nov 3.
    const early = must(
      await completeOccurrence(h.deps, {
        occurrenceId: occurrences[0]!.id,
        completedAt: '2026-11-03T08:00:00.000Z',
      }),
    );
    expect(early.nextOccurrences.map((o) => o.dueOn)).toEqual(['2026-12-03']);

    // Completed late, on Dec 10.
    h.clock.set('2026-12-10T06:30:00.000Z');
    const late = must(
      await completeOccurrence(h.deps, { occurrenceId: early.nextOccurrences[0]!.id }),
    );
    expect(late.nextOccurrences.map((o) => o.dueOn)).toEqual(['2027-01-09']);
  });

  it('enforces required measurements and checklist items, leaving state untouched on failure', async () => {
    const h = createHarness();
    const { occurrences } = must(
      await createActivity(
        h.deps,
        base({
          checklist: ['Remove filter'],
          measurementRequirements: [{ key: 'airflow', unit: 'm3/h', required: true }],
        }),
      ),
    );
    const id = occurrences[0]!.id;

    const missing = await completeOccurrence(h.deps, { occurrenceId: id });
    expect(!missing.ok && missing.error.issues.map((i) => i.path)).toEqual(['measurements']);

    const wrongUnit = await completeOccurrence(h.deps, {
      occurrenceId: id,
      measurements: [{ kind: 'numeric', key: 'airflow', value: 300, unit: 'cfm' }],
    });
    expect(wrongUnit.ok).toBe(false);

    const unknownItem = await completeOccurrence(h.deps, {
      occurrenceId: id,
      measurements: [{ kind: 'numeric', key: 'airflow', value: 300, unit: 'm3/h' }],
      checklistResults: [{ itemId: '99999999-9999-4999-8999-999999999999' as never, done: true }],
    });
    expect(unknownItem.ok).toBe(false);

    expect((await h.due()).find((o) => o.id === id)?.status).toBe('pending');
    expect(await h.repos.completions.list({})).toEqual([]);

    const good = must(
      await completeOccurrence(h.deps, {
        occurrenceId: id,
        measurements: [{ kind: 'numeric', key: 'airflow', value: 300, unit: 'm3/h' }],
      }),
    );
    expect(good.measurements).toHaveLength(1);
  });

  it('rejects a completion in the future', async () => {
    const h = createHarness();
    const { occurrences } = must(await createActivity(h.deps, base()));
    const r = await completeOccurrence(h.deps, {
      occurrenceId: occurrences[0]!.id,
      completedAt: '2026-11-06T00:00:00.000Z',
    });
    expect(!r.ok && r.error.code).toBe('validation');
  });
});

describe('skip, snooze and reschedule', () => {
  it('skipping restarts a completion interval from the skip date', async () => {
    const h = createHarness();
    const { occurrences } = must(
      await createActivity(
        h.deps,
        base({
          schedule: { strategy: every30Days, timeZone: 'Asia/Kolkata', startsOn: '2026-11-05' },
        }),
      ),
    );
    const r = must(
      await skipOccurrence(h.deps, { occurrenceId: occurrences[0]!.id, reason: 'away' }),
    );
    expect(r.occurrence.status).toBe('skipped');
    expect(r.nextOccurrences.map((o) => o.dueOn)).toEqual(['2026-12-05']);
  });

  it('snoozes to a later date and rejects bad input', async () => {
    const h = createHarness();
    const { occurrences } = must(await createActivity(h.deps, base()));
    const id = occurrences[0]!.id;
    expect(
      must(await snoozeOccurrence(h.deps, { occurrenceId: id, until: '2026-11-07' })).snoozedUntil,
    ).toBe('2026-11-07');
    const bad = await snoozeOccurrence(h.deps, { occurrenceId: id, until: 'tomorrow' });
    expect(!bad.ok && bad.error.code).toBe('validation');
  });

  it('reschedules, but not onto a date that already has an open occurrence', async () => {
    const h = createHarness();
    const { occurrences } = must(await createActivity(h.deps, base()));
    const [first, second] = [occurrences[0]!, occurrences[1]!];
    const clash = await rescheduleOccurrence(h.deps, { occurrenceId: first.id, to: second.dueOn });
    expect(!clash.ok && clash.error.code).toBe('invariant');
    expect(
      must(await rescheduleOccurrence(h.deps, { occurrenceId: first.id, to: '2026-11-08' })).dueOn,
    ).toBe('2026-11-08');
  });
});

describe('moving an occurrence', () => {
  it('is not undone by the next reconcile: the date it left is not generated again', async () => {
    const h = createHarness();
    const { occurrences } = must(
      await createActivity(h.deps, {
        name: 'Weekly',
        type: 'routine',
        schedule: {
          strategy: { kind: 'calendar', interval: { every: 1, unit: 'week' } },
          timeZone: 'UTC',
          startsOn: '2026-11-05',
        },
      }),
    );
    const moved = occurrences.find((o) => o.dueOn === '2026-11-12')!;
    must(await rescheduleOccurrence(h.deps, { occurrenceId: moved.id, to: '2026-11-13' }));

    h.clock.set('2026-11-06T06:30:00.000Z');
    await reconcileSchedules(h.deps);
    h.clock.set('2026-11-07T06:30:00.000Z');
    await reconcileSchedules(h.deps);

    const dates = (await h.due()).map((o) => o.dueOn);
    expect(dates.filter((d) => d === '2026-11-12')).toHaveLength(0);
    expect(dates.filter((d) => d === '2026-11-13')).toHaveLength(1);
    expect(new Set(dates).size).toBe(dates.length);
  });

  it('can be moved again, and the schedule still remembers its own date', async () => {
    const h = createHarness();
    const { occurrences } = must(
      await createActivity(h.deps, {
        name: 'Weekly',
        type: 'routine',
        schedule: {
          strategy: { kind: 'calendar', interval: { every: 1, unit: 'week' } },
          timeZone: 'UTC',
          startsOn: '2026-11-05',
        },
      }),
    );
    const o = occurrences.find((x) => x.dueOn === '2026-11-12')!;
    must(await rescheduleOccurrence(h.deps, { occurrenceId: o.id, to: '2026-11-13' }));
    const again = must(
      await rescheduleOccurrence(h.deps, { occurrenceId: o.id, to: '2026-11-14' }),
    );
    expect(again.ruleDueOn).toBe('2026-11-12');
  });
});

describe('pause, resume and reconcile', () => {
  it('does not generate while paused and does not back-fill after resume', async () => {
    const h = createHarness();
    const { schedule } = must(await createActivity(h.deps, base()));
    must(await pauseActivitySchedule(h.deps, { scheduleId: schedule!.id }));

    h.clock.set('2027-02-01T06:30:00.000Z');
    expect(must(await reconcileSchedules(h.deps))).toEqual({ created: 0 });
    expect(await h.due()).toEqual([]);

    must(await resumeActivitySchedule(h.deps, { scheduleId: schedule!.id }));
    const open = (await h.due()).filter((o) => o.dueOn >= ('2027-01-01' as LocalDate));
    // Thursdays from 2027-02-01 through 2027-03-03, none from the paused months.
    expect(open.map((o) => o.dueOn)).toEqual([
      '2027-02-04',
      '2027-02-11',
      '2027-02-18',
      '2027-02-25',
    ]);
  });

  it('shows a long absence as one overdue item, with nothing to reconcile', async () => {
    const h = createHarness();
    must(await createActivity(h.deps, base()));

    h.clock.set('2026-12-20T06:30:00.000Z');
    // Nothing is stored for a rule-based schedule, so there is nothing to generate or fold.
    expect(must(await reconcileSchedules(h.deps))).toEqual({ created: 0 });

    const due = await h.due();
    expect(due[0]?.dueOn).toBe('2026-12-17'); // the latest date that passed
    expect(await h.repos.occurrences.list({})).toEqual([]);
  });

  it('records the dates that passed in history and on the dashboard', async () => {
    const h = createHarness();
    must(await createActivity(h.deps, base()));
    h.clock.set('2026-12-20T06:30:00.000Z');

    const page = await getHistory(h.repos, {
      now: h.clock.now(),
      timeZone: 'Asia/Kolkata' as never,
      kind: 'missed',
    });
    // Nov 5, 12, 19, 26 and Dec 3, 10 passed with nothing done; Dec 17 is the overdue one.
    expect(page.entries.map((e) => e.kind === 'missed' && e.occurrence.dueOn).sort()).toEqual([
      '2026-11-05',
      '2026-11-12',
      '2026-11-19',
      '2026-11-26',
      '2026-12-03',
      '2026-12-10',
    ]);

    const dash = await getDashboard(h.repos, h.clock, { timeZone: 'Asia/Kolkata' as never });
    expect(dash.overdue[0]?.dueOn).toBe('2026-12-17');
    expect(dash.overdue[0]?.missedBefore).toBe(6);

    // Doing the work answers the earlier dates too: they stop counting as missed.
    must(await completeOccurrence(h.deps, { occurrenceId: dash.overdue[0]!.occurrence.id }));
    const later = await getDashboard(h.repos, h.clock, { timeZone: 'Asia/Kolkata' as never });
    expect(later.overdue).toEqual([]);
  });
});

describe('usage-based maintenance', () => {
  async function carWithOilChange(h: Harness) {
    const asset = must(
      createAsset({
        id: h.deps.ids.next<'Asset'>(),
        ownerId: OWNER,
        now: h.clock.now(),
        name: 'Car',
      }),
    );
    await h.repos.assets.save(asset);
    const { activity } = must(
      await createActivity(h.deps, {
        name: 'Oil change',
        type: 'maintenance',
        assetId: asset.id,
        schedule: {
          strategy: { kind: 'usage', every: { value: 5000, unit: 'km' }, meterKey: 'odometer' },
          timeZone: 'Asia/Kolkata',
          startsOn: '2026-11-05',
        },
      }),
    );
    return { asset, activity };
  }

  const reading = (assetId: AssetId, value: number) => ({
    assetId,
    measurement: { kind: 'numeric' as const, key: 'odometer', value, unit: 'km' },
  });

  it('becomes due when the odometer advances, once, and resets after service', async () => {
    const h = createHarness();
    const { asset } = await carWithOilChange(h);

    // The first reading is the baseline, so nothing is due.
    expect(
      must(await recordMeasurement(h.deps, reading(asset.id, 40000))).createdOccurrences,
    ).toEqual([]);
    expect(
      must(await recordMeasurement(h.deps, reading(asset.id, 44000))).createdOccurrences,
    ).toEqual([]);

    const due = must(await recordMeasurement(h.deps, reading(asset.id, 45200)));
    expect(due.createdOccurrences).toHaveLength(1);

    // Another reading while one is open does not duplicate it.
    expect(
      must(await recordMeasurement(h.deps, reading(asset.id, 45400))).createdOccurrences,
    ).toEqual([]);

    const open = await h.due();
    must(
      await completeOccurrence(h.deps, {
        occurrenceId: open[0]!.id,
        measurements: [{ kind: 'numeric', key: 'odometer', value: 45400, unit: 'km' }],
      }),
    );

    // Service resets the baseline to 45,400: due again at 50,400.
    expect(
      must(await recordMeasurement(h.deps, reading(asset.id, 50000))).createdOccurrences,
    ).toEqual([]);
    expect(
      must(await recordMeasurement(h.deps, reading(asset.id, 50500))).createdOccurrences,
    ).toHaveLength(1);
  });

  it('clears the open item when a service is logged with a reading (N1)', async () => {
    const h = createHarness();
    const { asset, activity } = await carWithOilChange(h);
    must(await recordMeasurement(h.deps, reading(asset.id, 40000)));
    must(await recordMeasurement(h.deps, reading(asset.id, 45200)));
    expect(await h.due()).toHaveLength(1);

    // Done without ticking the due item: the odometer at service resets the baseline.
    must(
      await logCompletion(h.deps, {
        activityId: activity.id,
        measurements: [{ kind: 'numeric', key: 'odometer', value: 45400, unit: 'km' }],
      }),
    );
    expect(await h.due()).toHaveLength(0);

    // Due again 5,000 km after the service, not before.
    expect(
      must(await recordMeasurement(h.deps, reading(asset.id, 50000))).createdOccurrences,
    ).toEqual([]);
    expect(
      must(await recordMeasurement(h.deps, reading(asset.id, 50500))).createdOccurrences,
    ).toHaveLength(1);
  });

  it('ignores readings for a different meter or asset', async () => {
    const h = createHarness();
    const { asset } = await carWithOilChange(h);
    must(await recordMeasurement(h.deps, reading(asset.id, 40000)));
    const other = must(
      createAsset({
        id: h.deps.ids.next<'Asset'>(),
        ownerId: OWNER,
        now: h.clock.now(),
        name: 'Bike',
      }),
    );
    await h.repos.assets.save(other);
    expect(
      must(await recordMeasurement(h.deps, reading(other.id, 99999))).createdOccurrences,
    ).toEqual([]);
  });
});

describe('archiveActivity', () => {
  it('hides the work, keeps history, and cannot be repeated', async () => {
    const h = createHarness();
    const { activity, occurrences } = must(await createActivity(h.deps, base()));
    must(await completeOccurrence(h.deps, { occurrenceId: occurrences[0]!.id }));
    expect((await h.due()).length).toBeGreaterThan(0);

    const archived = must(await archiveActivity(h.deps, { activityId: activity.id }));
    expect(archived.archivedAt).toBeDefined();

    // Nothing is stored for the dates, so archiving has nothing to supersede: it is just hidden.
    expect(await h.due()).toEqual([]);
    expect(await h.repos.completions.list({ activityId: activity.id })).toHaveLength(1);

    const again = await archiveActivity(h.deps, { activityId: activity.id });
    expect(!again.ok && again.error.code).toBe('invariant');

    // Archived activities are not brought back to life.
    h.clock.set('2027-03-01T06:30:00.000Z');
    expect(must(await reconcileSchedules(h.deps))).toEqual({ created: 0 });
    expect(await h.due()).toEqual([]);
  });
});

describe('transactions', () => {
  it('turns a stale-version save into a conflict error and rolls back', async () => {
    const h = createHarness();
    const { activity } = must(await createActivity(h.deps, base({ schedule: undefined })));

    const r = await transact(h.deps, async (repos) => {
      await repos.audit.add({
        id: h.deps.ids.next<'AuditEvent'>(),
        meta: activity.meta,
        entityType: 'probe',
        entityId: 'x',
        action: 'created',
        occurredAt: h.clock.now(),
      });
      await repos.activities.save(activity); // same version as stored: stale
      return ok(1);
    });
    expect(!r.ok && r.error.code).toBe('conflict');
    expect(await h.repos.audit.list({})).toHaveLength(1); // only the creation event survived
  });

  it('rolls back writes when a use case returns an error', async () => {
    const h = createHarness();
    const r = await transact(h.deps, async (repos) => {
      await repos.audit.add({
        id: h.deps.ids.next<'AuditEvent'>(),
        meta: { ownerId: OWNER, createdAt: h.clock.now(), updatedAt: h.clock.now(), version: 1 },
        entityType: 'probe',
        entityId: 'x',
        action: 'created',
        occurredAt: h.clock.now(),
      });
      return {
        ok: false as const,
        error: { code: 'invariant' as const, message: 'no', issues: [] },
      };
    });
    expect(r.ok).toBe(false);
    expect(await h.repos.audit.list({})).toEqual([]);
  });

  it('exposes ConflictError from the contracts for repository implementers', () => {
    expect(new ConflictError('x')).toBeInstanceOf(Error);
  });
});

describe('event-based schedules (after another activity)', () => {
  async function oilThenTyres(h: Harness, delayDays = 7) {
    const oil = must(
      await createActivity(h.deps, {
        name: 'Oil change',
        type: 'maintenance',
        schedule: { strategy: every30Days, timeZone: 'Asia/Kolkata', startsOn: '2026-11-05' },
      }),
    );
    const tyres = must(
      await createActivity(h.deps, {
        name: 'Rotate tyres',
        type: 'maintenance',
        schedule: {
          strategy: { kind: 'event', afterActivityId: oil.activity.id, delayDays },
          timeZone: 'Asia/Kolkata',
          startsOn: '2026-11-05',
        },
      }),
    );
    return { oil, tyres };
  }

  it('creates nothing until the other activity is completed', async () => {
    const h = createHarness();
    const { tyres } = await oilThenTyres(h);
    expect(tyres.occurrences).toEqual([]);
  });

  it('creates an occurrence the delay after the completion, once', async () => {
    const h = createHarness();
    const { oil, tyres } = await oilThenTyres(h);
    const done = must(await completeOccurrence(h.deps, { occurrenceId: oil.occurrences[0]!.id }));
    const triggered = done.nextOccurrences.filter((o) => o.activityId === tyres.activity.id);
    expect(triggered.map((o) => o.dueOn)).toEqual(['2026-11-12']);

    // Completing the trigger again while the follow-up is open does not duplicate it.
    const next = done.nextOccurrences.find((o) => o.activityId === oil.activity.id)!;
    const again = must(await completeOccurrence(h.deps, { occurrenceId: next.id }));
    expect(again.nextOccurrences.filter((o) => o.activityId === tyres.activity.id)).toEqual([]);
  });

  it('rejects an unknown trigger activity', async () => {
    const h = createHarness();
    const r = await createActivity(h.deps, {
      name: 'Rotate tyres',
      type: 'maintenance',
      schedule: {
        strategy: { kind: 'event', afterActivityId: 'missing' as never, delayDays: 1 },
        timeZone: 'Asia/Kolkata',
        startsOn: '2026-11-05',
      },
    });
    expect(r.ok).toBe(false);
  });
});

describe('condition-based schedules (reading crosses a limit)', () => {
  async function poolWithLime(h: Harness) {
    const asset = must(
      createAsset({
        id: h.deps.ids.next<'Asset'>(),
        ownerId: OWNER,
        now: h.clock.now(),
        name: 'Pool',
      }),
    );
    await h.repos.assets.save(asset);
    const { activity } = must(
      await createActivity(h.deps, {
        name: 'Lower pH',
        type: 'maintenance',
        assetId: asset.id,
        schedule: {
          strategy: { kind: 'condition', measurementKey: 'ph', comparator: 'gt', threshold: 7.5 },
          timeZone: 'Asia/Kolkata',
          startsOn: '2026-11-05',
        },
      }),
    );
    return { asset, activity };
  }
  const ph = (assetId: AssetId, value: number) => ({
    assetId,
    measurement: { kind: 'numeric' as const, key: 'ph', value, unit: 'pH' },
  });
  const fired = async (h: Harness, assetId: AssetId, value: number) =>
    must(await recordMeasurement(h.deps, ph(assetId, value))).createdOccurrences.length;

  it('fires once per crossing and re-arms after coming back', async () => {
    const h = createHarness();
    const { asset } = await poolWithLime(h);
    expect(await fired(h, asset.id, 7.2)).toBe(0);
    expect(await fired(h, asset.id, 7.6)).toBe(1);
    expect(await fired(h, asset.id, 7.9)).toBe(0);

    const [open] = await h.due();
    must(await completeOccurrence(h.deps, { occurrenceId: open!.id }));
    // Still above the limit after the work: not a new crossing.
    expect(await fired(h, asset.id, 7.8)).toBe(0);
    // Back below, then above again: fires again.
    expect(await fired(h, asset.id, 7.3)).toBe(0);
    expect(await fired(h, asset.id, 7.7)).toBe(1);
  });

  it('ignores other readings and does not duplicate an open occurrence', async () => {
    const h = createHarness();
    const { asset } = await poolWithLime(h);
    const other = must(
      await recordMeasurement(h.deps, {
        assetId: asset.id,
        measurement: { kind: 'numeric', key: 'chlorine', value: 9, unit: 'ppm' },
      }),
    );
    expect(other.createdOccurrences).toEqual([]);
    expect(await fired(h, asset.id, 7.6)).toBe(1);
    expect(await fired(h, asset.id, 7.2)).toBe(0);
    expect(await fired(h, asset.id, 7.6)).toBe(0); // crossed again, but one is still open
  });
});

describe('cancelOccurrence', () => {
  it('removes it from the list, keeps it in history, and does not bring the date back', async () => {
    const h = createHarness();
    const { occurrences } = must(await createActivity(h.deps, base()));
    const target = occurrences[0]!;
    must(await cancelOccurrence(h.deps, { occurrenceId: target.id, reason: 'sold the AC' }));

    const open = await h.due();
    expect(open.map((o) => o.dueOn)).not.toContain(target.dueOn);

    // Reconciling does not regenerate the cancelled date.
    must(await reconcileSchedules(h.deps));
    const again = await h.due();
    expect(again.map((o) => o.dueOn)).not.toContain(target.dueOn);

    const page = await getHistory(h.repos, {
      now: h.clock.now(),
      timeZone: 'Asia/Kolkata' as never,
      kind: 'cancelled',
    });
    expect(page.entries.map((e) => e.kind)).toEqual(['cancelled']);

    // It is final: an already-cancelled occurrence cannot be acted on again.
    expect((await cancelOccurrence(h.deps, { occurrenceId: target.id })).ok).toBe(false);
  });
});
