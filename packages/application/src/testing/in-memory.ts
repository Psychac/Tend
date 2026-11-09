import {
  ConflictError,
  type AttachmentStorage,
  type ActivityFilter,
  type AssetFilter,
  type CompletionFilter,
  type MeasurementFilter,
  type OccurrenceFilter,
  type Page,
  type Repositories,
  type UnitOfWork,
} from '@tend/contracts';
import { deliveryKey } from '@tend/domain';
import type {
  Activity,
  Asset,
  Attachment,
  AttachmentId,
  AuditEvent,
  Category,
  Completion,
  CompletionVoid,
  DueChange,
  Reminder,
  ReminderDelivery,
  EntityMeta,
  Measurement,
  Occurrence,
  Schedule,
} from '@tend/domain';

interface Row {
  readonly id: string;
  readonly meta: EntityMeta;
}

const paged = <T>(rows: T[], { limit, offset = 0 }: Page): T[] =>
  rows.slice(offset, limit === undefined ? undefined : offset + limit);

/** Mutable entities are version-checked; append-only ones ignore duplicate ids. */
class Table<T extends Row> {
  private rows = new Map<string, T>();

  get(id: string): T | null {
    return this.rows.get(id) ?? null;
  }

  all(): T[] {
    return [...this.rows.values()];
  }

  save(row: T): void {
    const existing = this.rows.get(row.id);
    if (existing && row.meta.version !== existing.meta.version + 1) {
      throw new ConflictError(
        `${row.id} is at version ${existing.meta.version}; cannot save version ${row.meta.version}`,
      );
    }
    this.rows.set(row.id, row);
  }

  append(row: T): void {
    if (!this.rows.has(row.id)) this.rows.set(row.id, row);
  }

  remove(id: string): void {
    this.rows.delete(id);
  }

  snapshot(): Map<string, T> {
    return new Map(this.rows);
  }

  restore(snapshot: Map<string, T>): void {
    this.rows = new Map(snapshot);
  }
}

/** A complete in-memory store implementing the repository and unit-of-work contracts. */
export function createInMemoryStore(): { repos: Repositories; uow: UnitOfWork } {
  const activities = new Table<Activity>();
  const assets = new Table<Asset>();
  const categories = new Table<Category>();
  const attachments = new Table<Attachment>();
  const schedules = new Table<Schedule>();
  const occurrences = new Table<Occurrence>();
  const completions = new Table<Completion>();
  const completionVoids = new Table<CompletionVoid>();
  const dueChanges = new Table<DueChange>();
  const reminders = new Table<Reminder>();
  const reminderDeliveries = new Table<ReminderDelivery>();
  const measurements = new Table<Measurement>();
  const audit = new Table<AuditEvent>();
  const tables = [
    activities,
    assets,
    categories,
    attachments,
    schedules,
    occurrences,
    completions,
    completionVoids,
    dueChanges,
    reminders,
    reminderDeliveries,
    measurements,
    audit,
  ] as const;

  const isVoided = (completionId: string) =>
    completionVoids.all().some((v) => v.completionId === completionId);

  const repos: Repositories = {
    activities: {
      getById: async (id) => activities.get(id),
      list: async (f: ActivityFilter) =>
        paged(
          activities
            .all()
            .filter(
              (a) =>
                (f.includeArchived || a.archivedAt === undefined) &&
                (f.type === undefined || a.type === f.type) &&
                (f.categoryId === undefined || a.categoryId === f.categoryId) &&
                (f.assetId === undefined || a.assetId === f.assetId) &&
                (f.search === undefined || a.name.toLowerCase().includes(f.search.toLowerCase())),
            )
            .sort((a, b) => a.name.localeCompare(b.name)),
          f,
        ),
      save: async (a) => activities.save(a),
      delete: async (id) => activities.remove(id),
    },
    assets: {
      getById: async (id) => assets.get(id),
      list: async (f: AssetFilter) =>
        paged(
          assets
            .all()
            .filter(
              (a) =>
                (f.status === undefined || a.status === f.status) &&
                (f.categoryId === undefined || a.categoryId === f.categoryId) &&
                (f.parentId === undefined || a.parentId === f.parentId) &&
                (f.kinds === undefined || f.kinds.includes(a.kind)) &&
                (f.search === undefined || a.name.toLowerCase().includes(f.search.toLowerCase())),
            )
            .sort((a, b) => a.name.localeCompare(b.name)),
          f,
        ),
      save: async (a) => assets.save(a),
      delete: async (id) => assets.remove(id),
    },
    categories: {
      getById: async (id) => categories.get(id),
      list: async () => categories.all(),
      save: async (c) => categories.save(c),
      delete: async (id) => categories.remove(id),
    },
    attachments: {
      getById: async (id) => attachments.get(id),
      listBySubject: async (s) =>
        attachments
          .all()
          .filter((a) => a.subject.type === s.type && a.subject.id === s.id)
          .sort((a, b) => (a.meta.createdAt < b.meta.createdAt ? -1 : 1)),
      list: async () => attachments.all(),
      save: async (a) => attachments.save(a),
      delete: async (id) => attachments.remove(id),
    },
    schedules: {
      getById: async (id) => schedules.get(id),
      list: async () => schedules.all(),
      listForActivity: async (id) => schedules.all().filter((s) => s.activityId === id),
      save: async (s) => schedules.save(s),
      delete: async (id) => schedules.remove(id),
    },
    occurrences: {
      getById: async (id) => occurrences.get(id),
      list: async (f: OccurrenceFilter) => {
        const rows = occurrences
          .all()
          .filter(
            (o) =>
              (f.activityId === undefined || o.activityId === f.activityId) &&
              (f.status === undefined || f.status.includes(o.status)) &&
              (f.dueFrom === undefined || o.dueOn >= f.dueFrom) &&
              (f.dueTo === undefined || o.dueOn <= f.dueTo),
          )
          .sort((a, b) => (a.dueOn < b.dueOn ? -1 : a.dueOn > b.dueOn ? 1 : 0));
        return paged(f.order === 'due_desc' ? rows.reverse() : rows, f);
      },
      save: async (o) => occurrences.save(o),
      delete: async (id) => occurrences.remove(id),
    },
    completions: {
      getById: async (id) => completions.get(id),
      add: async (c) => completions.append(c),
      list: async (f: CompletionFilter) =>
        paged(
          completions
            .all()
            .reverse() // ties on timestamp resolve to the most recently added
            .filter(
              (c) =>
                (f.includeVoided || !isVoided(c.id)) &&
                (f.activityId === undefined || c.activityId === f.activityId) &&
                (f.from === undefined || c.completedAt >= f.from) &&
                (f.to === undefined || c.completedAt <= f.to),
            )
            .sort((a, b) =>
              a.completedAt < b.completedAt ? 1 : a.completedAt > b.completedAt ? -1 : 0,
            ),
          f,
        ),
    },
    reminders: {
      getById: async (id) => reminders.get(id),
      list: async (f) =>
        reminders.all().filter((r) => f?.activityId === undefined || r.activityId === f.activityId),
      save: async (r) => reminders.save(r),
      delete: async (id) => reminders.remove(id),
    },
    reminderDeliveries: {
      add: async (d) => reminderDeliveries.append(d),
      keys: async () =>
        new Set(
          reminderDeliveries.all().map((d) => deliveryKey(d.reminderId, d.occurrenceId, d.dueOn)),
        ),
      list: async () => reminderDeliveries.all(),
    },
    dueChanges: {
      add: async (c) => dueChanges.append(c),
      deleteByActivity: async (activityId) => {
        for (const c of dueChanges.all()) if (c.activityId === activityId) dueChanges.remove(c.id);
      },
      list: async (f = {}) =>
        dueChanges.all().filter((c) => !f.activityId || c.activityId === f.activityId),
    },
    completionVoids: {
      add: async (v) => completionVoids.append(v),
      getByCompletion: async (completionId) =>
        completionVoids.all().find((v) => v.completionId === completionId) ?? null,
      list: async () => completionVoids.all(),
    },
    measurements: {
      add: async (m) => measurements.append(m),
      list: async (f: MeasurementFilter) =>
        paged(
          measurements
            .all()
            .reverse() // ties on timestamp resolve to the most recently added
            .filter(
              (m) =>
                (m.completionId === undefined || !isVoided(m.completionId)) &&
                (f.assetId === undefined || m.assetId === f.assetId) &&
                (f.activityId === undefined || m.activityId === f.activityId) &&
                (f.key === undefined || m.key === f.key) &&
                (f.from === undefined || m.measuredAt >= f.from) &&
                (f.to === undefined || m.measuredAt <= f.to),
            )
            .sort((a, b) =>
              a.measuredAt < b.measuredAt ? 1 : a.measuredAt > b.measuredAt ? -1 : 0,
            ),
          f,
        ),
    },
    audit: {
      add: async (e) => audit.append(e),
      list: async (f: Page) =>
        paged(
          audit
            .all()
            .sort((a, b) =>
              a.occurredAt < b.occurredAt ? 1 : a.occurredAt > b.occurredAt ? -1 : 0,
            ),
          f,
        ),
    },
  };

  const uow: UnitOfWork = {
    async run(work) {
      const snapshots = tables.map((t) => t.snapshot());
      try {
        return await work(repos);
      } catch (e) {
        tables.forEach((t, i) => (t as Table<Row>).restore(snapshots[i] as Map<string, Row>));
        throw e;
      }
    },
  };

  return { repos, uow };
}

export type MemoryFiles = AttachmentStorage & { readonly size: () => number };

/** Attachment files held in memory, for tests. */
export function createMemoryFiles(now: () => number = Date.now): MemoryFiles {
  const files = new Map<string, { data: Blob; modifiedAt: number }>();
  return {
    put: async (id, data) => void files.set(id, { data, modifiedAt: now() }),
    get: async (id) => files.get(id)?.data ?? null,
    remove: async (id) => void files.delete(id),
    list: async () =>
      [...files.entries()].map(([id, f]) => ({ id: id as AttachmentId, modifiedAt: f.modifiedAt })),
    size: () => files.size,
  };
}
