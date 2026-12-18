// Change tracking for sync (tech spec 9.4, TX75 to TX77, TX80).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { as, freshDb, rows, uuid } from './db.mjs';

const u1 = uuid('u1');
const u2 = uuid('u2');
const i1 = uuid('i1');

async function start() {
  const db = await freshDb();
  for (const [id, name] of [[u1, 'Asha'], [u2, 'Ben']]) {
    await as(db, id, (tx) =>
      tx.query('insert into profiles (id, display_name) values ($1, $2)', [id, name]));
  }
  await as(db, u1, (tx) =>
    tx.query(
      `insert into items (id, structure, name, timezone, created_by, created_at)
       values ($1, 'simple', 'Water', 'Asia/Kolkata', $2, now())`,
      [i1, u1],
    ));
  return db;
}

async function share(db) {
  const token = await as(db, u1, async (tx) =>
    (await tx.query(`select create_invite($1, 'shared') t`, [i1])).rows[0].t);
  await as(db, u2, (tx) => tx.query('select accept_invite($1)', [token]));
}

const xid = async (db, table, id) =>
  BigInt((await rows(db, `select sync_xid::text x from ${table} where id = $1`, [id]))[0].x);

const removals = (db) =>
  rows(db, `select table_name, row_id, item_id::text, audience::text[], sync_xid::text
            from sync_removals order by id`);

test('TX75 every insert and update is stamped, whatever the writer sends', async () => {
  const db = await start();
  const first = await xid(db, 'items', i1);
  await as(db, u1, (tx) =>
    tx.query(`update items set name = 'Water plants', sync_xid = '1' where id = $1`, [i1]));
  assert.ok((await xid(db, 'items', i1)) > first);
});

test('a new item gives its creator own access', async () => {
  const db = await start();
  const access = await rows(db, 'select user_id::text, access from item_access');
  assert.deepEqual(access, [{ user_id: u1, access: 'own' }]);
});

test('TX77 a refresh leaves unchanged access rows alone', async () => {
  const db = await start();
  const own = `${i1}:${u1}`;
  const before = await xid(db, 'item_access', own);
  await share(db);
  const access = await rows(db, 'select user_id::text, access from item_access order by access');
  assert.deepEqual(access, [
    { user_id: u2, access: 'member' },
    { user_id: u1, access: 'own' },
  ]);
  assert.equal(await xid(db, 'item_access', own), before);
  assert.equal((await rows(db, 'select id from person_links')).length, 2);
});

test('TX76 a deleted reminder is a removal for everyone who could read it', async () => {
  const db = await start();
  await share(db);
  const r1 = uuid('r1');
  await as(db, u1, async (tx) => {
    await tx.query(
      `insert into reminders (id, item_id, rule, updated_at) values ($1, $2, '{}', now())`,
      [r1, i1],
    );
  });
  await as(db, u2, (tx) => tx.query('delete from reminders where id = $1', [r1]));
  const [r] = await removals(db);
  assert.equal(r.table_name, 'reminders');
  assert.equal(r.row_id, r1);
  assert.equal(r.item_id, i1);
  assert.deepEqual([...r.audience].sort(), [u1, u2].sort());
});

test('TX80 leaving removes the leaver\'s access and both person links', async () => {
  const db = await start();
  await share(db);
  await as(db, u2, (tx) => tx.query('select leave_item($1)', [i1]));
  const r = await removals(db);
  assert.deepEqual(
    r.map((x) => [x.table_name, x.row_id, x.audience.join()]),
    [
      ['item_access', `${i1}:${u2}`, u2],
      ['people', u1, u2],
      ['people', u2, u1],
    ].sort((a, b) => a[0].localeCompare(b[0]) || a[2].localeCompare(b[2])),
  );
  assert.equal(new Set(r.map((x) => x.sync_xid)).size, 1, 'one transaction');
});

test('TX76 a purge is one item_purged removal, then the access removals', async () => {
  const db = await start();
  await share(db);
  await as(db, u1, (tx) =>
    tx.query(
      `insert into reminders (id, item_id, rule, updated_at) values ($1, $2, '{}', now())`,
      [uuid('r1'), i1],
    ));
  await as(db, u1, (tx) => tx.query('select purge_item($1)', [i1]));
  const r = await removals(db);
  // item_purged first, so a phone deletes the item with its audit line
  // before anything else of that transaction; then everyone's access and
  // links go, in the order the deletes happen.
  assert.equal(r[0].table_name, 'item_purged');
  assert.deepEqual(r.slice(1).map((x) => x.table_name).sort(), [
    'item_access',
    'item_access',
    'people',
    'people',
  ]);
  assert.deepEqual([...r[0].audience].sort(), [u1, u2].sort());
  assert.equal(new Set(r.map((x) => x.sync_xid)).size, 1, 'one transaction');
});

test('9.4 pruning forgets old removals and remembers how far', async () => {
  const db = await start();
  await share(db);
  await as(db, u2, (tx) => tx.query('select leave_item($1)', [i1]));
  const newest = (await removals(db)).at(-1).sync_xid;
  await db.exec(`update sync_removals set created_at = now() - interval '91 days'`);
  await db.exec('select prune_sync_removals()');
  assert.equal((await removals(db)).length, 0);
  const [kept] = await rows(db, 'select forgotten_to::text f from sync_retention');
  assert.equal(kept.f, newest);
});

test('sync_removals is not readable through the API', async () => {
  const db = await start();
  await assert.rejects(as(db, u1, (tx) => tx.query('select * from sync_removals')), {
    code: '42501',
  });
});
