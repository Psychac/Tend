// The daily job that prunes old removals (tech spec 9.4), with pg_cron
// stubbed: PGlite does not have it. What pruning does to a pull is in
// push_pull.test.mjs.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { freshDb, rows, uuid } from './db.mjs';

const migration = readFileSync(
  new URL('../migrations/20261228000100_removal_retention.sql', import.meta.url), 'utf8');

/** pg_cron as a stub that keeps one job per name, as the real one does. */
const withCron = (db) => db.exec(`
  create schema cron;
  create table cron.job (jobname text primary key, schedule text, command text);
  create function cron.schedule(job_name text, schedule text, command text)
  returns bigint language sql as $$
    insert into cron.job values (job_name, schedule, command)
    on conflict (jobname) do update
      set schedule = excluded.schedule, command = excluded.command;
    select 1::bigint;
  $$;
`);

const jobs = (db) => rows(db, 'select jobname, schedule, command from cron.job');

test('9.4 pruning is scheduled once a day, and running the file again keeps one job', async () => {
  const db = await freshDb();
  await withCron(db);
  await db.exec(migration);
  await db.exec(migration);
  const all = await jobs(db);
  assert.equal(all.length, 1);
  assert.equal(all[0].jobname, 'tend-prune-sync-removals');
  assert.match(all[0].schedule, /^\d+ \d+ \* \* \*$/);
});

test('9.4 the scheduled command forgets removals past 90 days and keeps newer ones', async () => {
  const db = await freshDb();
  await withCron(db);
  await db.exec(migration);
  for (const [name, days] of [['old', 91], ['new', 89]]) {
    await db.query(
      `insert into sync_removals (table_name, row_id, audience, created_at)
       values ('tags', $1, array[$2::uuid], now() - make_interval(days => $3))`,
      [name, uuid('u1'), days],
    );
  }
  const [{ x }] = await rows(db,
    `select sync_xid::text x from sync_removals where row_id = 'old'`);

  const [job] = await jobs(db);
  // The job's session has its own search_path, so the command must not
  // depend on one.
  await db.exec(`set search_path = pg_catalog; ${job.command}; reset search_path`);

  assert.deepEqual(await rows(db, 'select row_id from sync_removals'), [{ row_id: 'new' }]);
  const [kept] = await rows(db, 'select forgotten_to::text f from sync_retention');
  assert.equal(kept.f, x);
});

test('9.4 without pg_cron the migration schedules nothing and does not fail', async () => {
  const db = await freshDb();
  await db.exec(migration);
  assert.deepEqual(await rows(db, `select 1 from pg_namespace where nspname = 'cron'`), []);
});
