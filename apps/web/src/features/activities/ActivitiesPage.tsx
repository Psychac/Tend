import { useState } from 'react';
import { Link, useSearchParams } from 'react-router';
import {
  archiveActivity,
  deleteActivity,
  setActivityDueDate,
  listActivities,
  pauseActivitySchedule,
  resumeActivitySchedule,
  unarchiveActivity,
} from '@tend/application';
import type { AssetId, CategoryId, Result } from '@tend/domain';
import { useApp } from '../../app/providers/AppProvider';
import { describeError, formatDate, useAction, useLiveQuery } from '../../shared/hooks';
import { AttachmentsSection } from '../attachments/AttachmentsSection';
import { CategorySelect, PlaceSelect } from '../../shared/ui/pickers';
import { ConfirmDelete } from '../../shared/ui/ConfirmDelete';
import { LogDoneForm } from './LogDoneForm';

const small = 'btn';

export function ActivitiesPage() {
  const { deps } = useApp();
  const act = useAction();
  // A search result links here with the name filled in.
  const [searchParams] = useSearchParams();
  const [search, setSearch] = useState(searchParams.get('q') ?? '');
  const [showArchived, setShowArchived] = useState(false);
  const [categoryFilter, setCategoryFilter] = useState('');
  const [locationFilter, setLocationFilter] = useState('');
  const [error, setError] = useState<string | null>(null);
  const [filesOpen, setFilesOpen] = useState<ReadonlySet<string>>(new Set());
  const toggleFiles = (id: string) =>
    setFilesOpen((prev) => {
      const next = new Set(prev);
      if (!next.delete(id)) next.add(id);
      return next;
    });

  const [logOpen, setLogOpen] = useState<string | null>(null);
  const [dateOpen, setDateOpen] = useState<string | null>(null);
  const [newDate, setNewDate] = useState('');

  async function run(work: () => Promise<Result<unknown>>) {
    setError(null);
    const r = await act(work);
    if (!r.ok) setError(describeError(r.error));
  }
  const activities = useLiveQuery(
    ({ repos, deps }) =>
      listActivities(repos, {
        now: deps.clock.now(),
        search: search || undefined,
        includeArchived: showArchived,
        categoryId: categoryFilter ? (categoryFilter as CategoryId) : undefined,
        placeId: locationFilter ? (locationFilter as AssetId) : undefined,
      }),
    `s:${search}|${showArchived}|${categoryFilter}|${locationFilter}`,
  );

  return (
    <div className="space-y-4">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <h2 className="text-2xl font-semibold">Activities</h2>
        <div className="flex items-center gap-2">
          <Link to="/digital" className="btn">
            Digital upkeep
          </Link>
          <Link
            to="/activities/new"
            className="rounded bg-brand px-3 py-1 text-sm font-medium text-white hover:bg-brand-hover"
          >
            New activity
          </Link>
        </div>
      </div>

      <label className="block text-sm">
        <span className="sr-only">Search activities</span>
        <input
          type="search"
          placeholder="Search activities"
          value={search}
          onChange={(e) => setSearch(e.target.value)}
          className="w-full max-w-sm field"
        />
      </label>

      <div className="flex flex-wrap gap-4">
        <CategorySelect
          label="Category"
          empty="All categories"
          value={categoryFilter}
          onChange={setCategoryFilter}
          className="mt-1 block field"
        />
        <PlaceSelect
          label="Place"
          empty="All places"
          value={locationFilter}
          onChange={setLocationFilter}
          className="mt-1 block field"
        />
      </div>

      <label className="flex items-center gap-2 text-sm">
        <input
          type="checkbox"
          checked={showArchived}
          onChange={(e) => setShowArchived(e.target.checked)}
        />
        Show archived
      </label>

      {error ? (
        <p role="alert" className="text-sm text-danger">
          {error}
        </p>
      ) : null}

      {activities.status === 'loading' ? <p className="text-muted">Loading…</p> : null}
      {activities.status === 'error' ? (
        <p role="alert" className="text-danger">
          Could not load activities: {activities.message}
        </p>
      ) : null}
      {activities.status === 'ready' && activities.data.length === 0 ? (
        <p className="card border-dashed p-4 text-muted">
          {search
            ? 'No activities match your search.'
            : 'No activities yet. Create your first one.'}
        </p>
      ) : null}

      {activities.status === 'ready' ? (
        <ul className="space-y-2">
          {activities.data.map(
            ({ activity, schedules, nextDueOn, planned, categoryName, locationPath }) => (
              <li
                key={activity.id}
                className="flex flex-wrap items-center justify-between gap-2 card p-3"
              >
                <div>
                  <p className="font-medium">{activity.name}</p>
                  <p className="text-sm text-muted">
                    <span className="capitalize">{activity.type}</span>
                    {' · '}
                    {activity.archivedAt !== undefined
                      ? 'Archived'
                      : schedules.length === 0
                        ? planned
                          ? 'Planned, no date'
                          : 'One-off'
                        : schedules[0]?.pausedAt !== undefined
                          ? 'Recurring (paused)'
                          : 'Recurring'}
                    {nextDueOn ? ` · next ${formatDate(nextDueOn)}` : ''}
                    {categoryName ? ` · ${categoryName}` : ''}
                    {locationPath ? ` · ${locationPath}` : ''}
                  </p>
                </div>
                <div className="flex flex-wrap gap-2">
                  {activity.archivedAt === undefined ? (
                    <button
                      type="button"
                      className="btn btn-primary"
                      aria-expanded={logOpen === activity.id}
                      aria-label={`Log ${activity.name} as done`}
                      onClick={() => setLogOpen(logOpen === activity.id ? null : activity.id)}
                    >
                      Log done
                    </button>
                  ) : null}
                  {activity.archivedAt === undefined &&
                  schedules.length === 0 &&
                  (planned || nextDueOn) ? (
                    <button
                      type="button"
                      className={small}
                      aria-expanded={dateOpen === activity.id}
                      aria-label={`${nextDueOn ? 'Change date for' : 'Set date for'} ${activity.name}`}
                      onClick={() => {
                        setNewDate(nextDueOn ?? '');
                        setDateOpen(dateOpen === activity.id ? null : activity.id);
                      }}
                    >
                      {nextDueOn ? 'Change date' : 'Set date'}
                    </button>
                  ) : null}
                  <button
                    type="button"
                    className={small}
                    aria-expanded={filesOpen.has(activity.id)}
                    aria-label={`Files for ${activity.name}`}
                    onClick={() => toggleFiles(activity.id)}
                  >
                    Files
                  </button>
                  {activity.archivedAt === undefined ? (
                    <Link
                      to={`/activities/${activity.id}/edit`}
                      className={small}
                      aria-label={`Edit ${activity.name}`}
                    >
                      Edit
                    </Link>
                  ) : null}
                  {activity.archivedAt === undefined && schedules[0] ? (
                    <button
                      type="button"
                      className={small}
                      aria-label={`${schedules[0].pausedAt === undefined ? 'Pause' : 'Resume'} ${activity.name}`}
                      onClick={() =>
                        run(() =>
                          schedules[0]!.pausedAt === undefined
                            ? pauseActivitySchedule(deps, { scheduleId: schedules[0]!.id })
                            : resumeActivitySchedule(deps, { scheduleId: schedules[0]!.id }),
                        )
                      }
                    >
                      {schedules[0].pausedAt === undefined ? 'Pause' : 'Resume'}
                    </button>
                  ) : null}
                  {activity.archivedAt === undefined ? (
                    <button
                      type="button"
                      className={small}
                      aria-label={`Archive ${activity.name}`}
                      onClick={() => run(() => archiveActivity(deps, { activityId: activity.id }))}
                    >
                      Archive
                    </button>
                  ) : (
                    <button
                      type="button"
                      className={small}
                      aria-label={`Restore ${activity.name}`}
                      onClick={() =>
                        run(() => unarchiveActivity(deps, { activityId: activity.id }))
                      }
                    >
                      Restore
                    </button>
                  )}
                </div>
                <div className="w-full">
                  <ConfirmDelete
                    label={activity.name}
                    what={`Delete ${activity.name} for good? This can't be undone. An activity that has been done can only be archived.`}
                    onConfirm={async () => {
                      const r = await act(() => deleteActivity(deps, { activityId: activity.id }));
                      return r.ok ? null : describeError(r.error);
                    }}
                  />
                </div>
                {dateOpen === activity.id ? (
                  <form
                    className="flex w-full flex-wrap items-end gap-2"
                    aria-label={`Date for ${activity.name}`}
                    onSubmit={(e) => {
                      e.preventDefault();
                      void run(async () => {
                        const r = await setActivityDueDate(deps, {
                          activityId: activity.id,
                          dueOn: newDate,
                        });
                        if (r.ok) setDateOpen(null);
                        return r;
                      });
                    }}
                  >
                    <label className="block text-sm">
                      Due on
                      <input
                        type="date"
                        required
                        value={newDate}
                        onChange={(e) => setNewDate(e.target.value)}
                        className="mt-1 block field"
                      />
                    </label>
                    <button type="submit" className="btn btn-primary">
                      Save date
                    </button>
                  </form>
                ) : null}
                {logOpen === activity.id ? (
                  <div className="w-full">
                    <LogDoneForm activity={activity} onDone={() => setLogOpen(null)} />
                  </div>
                ) : null}
                {filesOpen.has(activity.id) ? (
                  <div className="w-full">
                    <AttachmentsSection
                      subject={{ type: 'activity', id: activity.id }}
                      label={activity.name}
                    />
                  </div>
                ) : null}
              </li>
            ),
          )}
        </ul>
      ) : null}
    </div>
  );
}
