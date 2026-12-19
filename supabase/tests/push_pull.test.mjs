// push and pull beyond the contract scenarios: paging, the cursor, reset,
// limits and the wire format (tech spec 9.3, 9.4, TX14, TX78, TX79).
//
// Not here: a transaction still open at the horizon. PGlite has one
// connection, so two transactions never overlap; that case is covered by
// FakeSyncServer's tests and checked on the dev project (delivery step 22).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { as, freshDb, refused, uuid } from './db.mjs';

const u1 = uuid('u1');

const tag = (n, name = `tag ${n}`) => ({
  table: 'tags',
  id: uuid(`t${n}`),
  op: 'put',
  data: { name, created_by: u1 },
});

const push = (db, changes, uid = u1) =>
  as(db, uid, (tx) => tx.query('select push($1)', [JSON.stringify(changes)]));

const pull = (db, cursor = null, limit = 1000, uid = u1) =>
  as(db, uid, async (tx) => (await tx.query('select pull($1, $2) p', [cursor, limit])).rows[0].p);

/** Every page from [cursor]: the changes, the cursor after, and how many pages. */
async function pullAll(db, cursor = null, limit = 1000) {
  const changes = [];
  let pages = 0;
  for (;;) {
    const page = await pull(db, cursor, limit);
    assert.ok(!page.reset, 'unexpected reset');
    changes.push(...page.changes);
    cursor = page.cursor;
    pages++;
    if (page.done) return { changes, cursor, pages };
    assert.ok(pages < 100, 'pull never finished');
  }
}

const ids = (changes) =>
  changes.map((c) => (c.remove ? `-${c.table}/${c.id}` : `${c.table}/${c.row.id}`));

test('TX79 small pages add up to one big page', async () => {
  const db = await freshDb();
  for (let n = 0; n < 7; n++) await push(db, [tag(n)]);
  const small = await pullAll(db, null, 2);
  const big = await pullAll(db);
  assert.deepEqual(ids(small.changes), ids(big.changes));
  assert.equal(big.changes.length, 7);
  assert.equal(small.pages, 4);
});

test('TX78 the cursor moves on: a second pull returns only what changed since', async () => {
  const db = await freshDb();
  await push(db, [tag(1), tag(2)]);
  const { cursor } = await pullAll(db);
  await push(db, [tag(2, 'renamed')]);
  const next = await pullAll(db, cursor);
  assert.deepEqual(ids(next.changes), [`tags/${uuid('t2')}`]);
  assert.equal(next.changes[0].row.name, 'renamed');
  assert.equal((await pullAll(db, next.cursor)).changes.length, 0);
});

test('TX79 a change made between two pages comes with the next pull', async () => {
  const db = await freshDb();
  for (let n = 0; n < 4; n++) await push(db, [tag(n)]);
  const first = await pull(db, null, 2);
  assert.equal(first.done, false);
  await push(db, [tag(0, 'renamed'), tag(9)]);
  const rest = await pullAll(db, first.cursor, 2);
  const after = await pullAll(db, rest.cursor);
  assert.deepEqual(ids(after.changes).sort(), [`tags/${uuid('t0')}`, `tags/${uuid('t9')}`].sort());
});

test('9.4 a cursor older than the kept removals gets a reset; a pull from zero never does', async () => {
  const db = await freshDb();
  for (let n = 0; n < 3; n++) await push(db, [tag(n)]);
  const old = (await pullAll(db)).cursor;
  await push(db, [{ table: 'tags', id: uuid('t0'), op: 'delete', data: null }]);
  await db.exec(`update sync_removals set created_at = now() - interval '91 days'`);
  await db.exec('select prune_sync_removals()');
  await push(db, [tag(5)]);

  assert.equal((await pull(db, old)).reset, true);
  const fresh = await pullAll(db, null, 1);
  assert.equal(fresh.changes.length, 3);
  assert.equal((await pull(db, fresh.cursor)).reset, undefined);
});

test('TX14 instants come back as UTC text to the millisecond; JSON columns as text', async () => {
  const db = await freshDb();
  await push(db, [{
    table: 'settings',
    id: `${u1}:weekStart`,
    op: 'put',
    data: { user_id: u1, key: 'weekStart', value: '"monday"', updated_at: '2026-12-01T08:00:00.123Z' },
  }]);
  const [c] = (await pullAll(db)).changes;
  assert.equal(c.row.updated_at, '2026-12-01T08:00:00.123Z');
  assert.equal(c.row.value, '"monday"');
  assert.equal('sync_xid' in c.row, false);
});

test('9.3 a refusal names its change, and nothing of the push stays', async () => {
  const db = await freshDb();
  const bad = { table: 'settings', id: 'not-mine', op: 'put',
    data: { user_id: u1, key: 'k', value: '1', updated_at: '2026-12-01T08:00:00.000Z' } };
  await assert.rejects(push(db, [tag(1), bad]), (e) => {
    assert.equal(e.code, '23514');
    assert.equal(e.hint, 'change 1');
    return true;
  });
  assert.equal((await pullAll(db)).changes.length, 0);
});

test('TX73 a push carries at most 500 changes', async () => {
  const db = await freshDb();
  await refused(push(db, Array.from({ length: 501 }, (_, n) => tag(n))), '22023');
});

test('9.3 unknown tables and functions are refused', async () => {
  const db = await freshDb();
  await refused(push(db, [{ table: 'profiles', id: u1, op: 'put', data: {} }]), '42P01');
  await refused(
    push(db, [{ table: 'items', id: u1, op: 'call', data: { fn: 'drop_everything', args: {} } }]),
    '42883',
  );
});

test('signed out, neither call works', async () => {
  const db = await freshDb();
  const anon = (sql, params) => db.transaction(async (tx) => {
    await tx.exec('set local role anon');
    return tx.query(sql, params);
  });
  await refused(anon('select push($1)', ['[]']), '42501');
  await refused(anon('select pull(null)'), '42501');
});
