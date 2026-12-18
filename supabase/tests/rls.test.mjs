// Row-level security, as signed-in users (tech spec 5, TX88). A start: the
// full set, table by table, is delivery step 12.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { as, freshDb, refused, uuid } from './db.mjs';

const u1 = uuid('u1');
const u2 = uuid('u2');
const i1 = uuid('i1');

async function withItem() {
  const db = await freshDb();
  await as(db, u1, (tx) =>
    tx.query(
      `insert into items (id, structure, name, timezone, created_by, created_at)
       values ($1, 'simple', 'Water', 'Asia/Kolkata', $2, now())`,
      [i1, u1],
    ));
  return db;
}

test('a person reads their own items and not someone else\'s', async () => {
  const db = await withItem();
  const mine = await as(db, u1, async (tx) => (await tx.query('select id from items')).rows);
  const theirs = await as(db, u2, async (tx) => (await tx.query('select id from items')).rows);
  assert.equal(mine.length, 1);
  assert.equal(theirs.length, 0);
});

test('an item made in someone else\'s name is refused', async () => {
  const db = await freshDb();
  await refused(
    as(db, u2, (tx) =>
      tx.query(
        `insert into items (id, structure, name, timezone, created_by, created_at)
         values ($1, 'simple', 'Water', 'Asia/Kolkata', $2, now())`,
        [i1, u1],
      )),
    '42501',
  );
});

test('an entry on someone else\'s item is refused', async () => {
  const db = await withItem();
  await refused(
    as(db, u2, (tx) =>
      tx.query(
        `insert into entries (id, item_id, user_id, device_id, op, occurred_on, recorded_at,
                              tz, source, idempotency_key)
         values ($1, $2, $3, $4, 'add', '2026-12-01', now(), 'UTC', 'manual', 'k1')`,
        [uuid('e1'), i1, u2, uuid('d1')],
      )),
    '42501',
  );
});

test('signed out, nothing is readable', async () => {
  const db = await withItem();
  const read = db.transaction(async (tx) => {
    await tx.exec('set local role anon');
    return (await tx.query('select id from items')).rows;
  });
  await refused(read, '42501');
});
