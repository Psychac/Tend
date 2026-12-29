// Which line of a list an entry was for (domain VR7, v1.x lists): kept, sent
// back to the person, and sent to the others on a Shared item.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { uuid } from './db.mjs';
import { call, entry, push, read, s1, u1, u2, u4, world } from './fixtures.mjs';

const pulled = async (db, uid, table) =>
  (await call(db, uid, 'select pull(null, 1000)')).changes
    .filter((c) => c.table === table && c.row?.id === uuid('listed'));

async function listed() {
  const { db } = await world();
  await push(db, u1, [entry('listed', s1, u1, { visibility: 'shared', line_id: 'deep' })]);
  return db;
}

test('VR7 an entry keeps its line for the person and for the others', async () => {
  const db = await listed();
  assert.equal((await pulled(db, u1, 'entries'))[0].row.line_id, 'deep');
  assert.equal((await pulled(db, u2, 'shared_entries'))[0].row.line_id, 'deep');
  assert.deepEqual(
    (await read(db, u2, 'select line_id from shared_entries where id = $1', [uuid('listed')])),
    [{ line_id: 'deep' }],
  );
});

test('VR7 TX27 nothing else is sent with it, and a stranger gets nothing', async () => {
  const db = await listed();
  const row = (await pulled(db, u2, 'shared_entries'))[0].row;
  for (const column of ['note', 'cost', 'device_id', 'performed_by', 'duration_seconds']) {
    assert.equal(column in row, false, column);
  }
  assert.deepEqual(await pulled(db, u4, 'shared_entries'), []);
  assert.deepEqual(await read(db, u4, 'select id from shared_entries'), []);
});

test('VR7 an entry from an older phone has no line and is not refused', async () => {
  const { db } = await world();
  await push(db, u1, [entry('listed', s1, u1, { visibility: 'shared' })]);
  assert.equal((await pulled(db, u2, 'shared_entries'))[0].row.line_id, null);
});

test('running the migration again changes nothing', async () => {
  const db = await listed();
  await db.exec(readFileSync(
    new URL('../migrations/20261229000100_entry_line.sql', import.meta.url), 'utf8'));
  assert.equal((await pulled(db, u2, 'shared_entries'))[0].row.line_id, 'deep');
});
