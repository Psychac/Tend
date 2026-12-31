// Row-level security and grants, table by table, as signed-in users (tech
// spec 5, TX26, TX27, TX88). The same rules guard push (which runs as the
// caller) and every other API call. See fixtures.mjs for who is who.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { as, refused, rows, uuid } from './db.mjs';
import {
  call, entry, i1, item, push, read, s1, t1, t3, u1, u2, u3, u4, version, world,
} from './fixtures.mjs';

const ids = async (db, uid, table, where = 'true') =>
  (await read(db, uid, `select id::text from ${table} where ${where} order by id`))
    .map((r) => r.id);

// ---- Items and what hangs on them -------------------------------------------

test('items: the creator and members read them; partners and strangers do not', async () => {
  const { db } = await world();
  assert.deepEqual(await ids(db, u1, 'items'), [i1, s1, t1].sort());
  assert.deepEqual(await ids(db, u2, 'items'), [s1]);
  assert.deepEqual(await ids(db, u3, 'items'), [t3]);
  assert.deepEqual(await ids(db, u4, 'items'), []);
});

test('items: members may edit; partners and strangers change nothing', async () => {
  const { db } = await world();
  await push(db, u2, [{ table: 'items', id: s1, op: 'patch', data: { name: 'by u2' } }]);
  await push(db, u3, [{ table: 'items', id: t1, op: 'patch', data: { name: 'by u3' } }]);
  await push(db, u4, [{ table: 'items', id: i1, op: 'patch', data: { name: 'by u4' } }]);
  const names = await read(db, u1, 'select id::text, name from items order by id');
  assert.deepEqual(Object.fromEntries(names.map((r) => [r.id, r.name])), {
    [i1]: 'Walk', [s1]: 'by u2', [t1]: 'Walk',
  });
});

test('items: an item in someone else\'s name, or over theirs, is refused', async () => {
  const { db } = await world();
  await refused(push(db, u4, [item(uuid('x'), u1)]), '42501');
  await refused(push(db, u4, [item(i1, u4)]), '42501');
  // A plain insert through the API, not push's upsert, meets the insert
  // policy alone.
  await refused(
    read(db, u4,
      `insert into items (id, structure, name, timezone, created_by, created_at)
       values ($1, 'simple', 'x', 'UTC', $2, now())`, [uuid('y'), u1]),
    '42501',
  );
});

test('item_versions: readable with any access, written only by those who may edit', async () => {
  const { db } = await world();
  assert.deepEqual(await ids(db, u3, 'item_versions', `item_id = '${t1}'`), [uuid(`v-${t1}`)]);
  assert.deepEqual(await ids(db, u4, 'item_versions'), []);
  await push(db, u2, [version(s1, u2, {}), { ...version(s1, u2), id: uuid('v2') }]);
  await refused(push(db, u3, [{ ...version(t1, u3), id: uuid('v3') }]), '42501');
  await refused(push(db, u2, [{ ...version(s1, u1), id: uuid('v4') }]), '42501');
});

for (const table of ['item_events', 'occurrence_overrides']) {
  test(`${table}: readable with any access, written only by those who may edit`, async () => {
    const { db } = await world();
    const row = (id, itemId, by) => ({
      table, id: uuid(id), op: 'put',
      data: table === 'item_events'
        ? { item_id: itemId, kind: 'archived', on_date: '2026-12-02',
            recorded_at: '2026-12-02T08:00:00.000Z', user_id: by }
        : { item_id: itemId, original_period_start: '2026-12-02', action: 'skip',
            created_at: '2026-12-02T08:00:00.000Z', created_by: by },
    });
    await push(db, u2, [row('a', s1, u2)]);
    assert.deepEqual(await ids(db, u1, table), [uuid('a')]);
    await refused(push(db, u3, [row('b', t1, u3)]), '42501');
    await refused(push(db, u4, [row('c', i1, u4)]), '42501');
    await refused(push(db, u2, [row('d', s1, u1)]), '42501');
  });
}

test('item_tags: the creator and members read and write; partners do not', async () => {
  const { db } = await world();
  const row = (itemId) => ({
    table: 'item_tags', id: `${itemId}:${uuid('tag')}`, op: 'put',
    data: { item_id: itemId, tag_id: uuid('tag') },
  });
  await push(db, u2, [row(s1)]);
  assert.equal((await ids(db, u1, 'item_tags')).length, 1);
  assert.equal((await ids(db, u2, 'item_tags')).length, 1);
  await refused(push(db, u3, [row(t1)]), '42501');
  await refused(push(db, u4, [row(i1)]), '42501');
  assert.deepEqual(await ids(db, u3, 'item_tags'), []);
});

const reminder = (name, itemId, more = {}) => ({
  table: 'reminders', id: uuid(name), op: 'put',
  data: { item_id: itemId, rule: '{"kind":"atSlot","slot":"morning"}', only_if_unmet: 1,
          updated_at: '2026-12-02T08:00:00.000Z', ...more },
});

test('TX90 reminders: each member reads and writes only their own', async () => {
  const { db } = await world();
  await push(db, u1, [reminder('r-u1', s1)]);
  await push(db, u2, [reminder('r-u2', s1)]);
  assert.deepEqual(await ids(db, u1, 'reminders'), [uuid('r-u1')]);
  assert.deepEqual(await ids(db, u2, 'reminders'), [uuid('r-u2')]);

  // Another member's: hidden from a patch and a delete, refused to a put.
  await push(db, u2, [
    { table: 'reminders', id: uuid('r-u1'), op: 'patch', data: { only_if_unmet: 0 } },
    { table: 'reminders', id: uuid('r-u1'), op: 'delete' },
  ]);
  await refused(push(db, u2, [reminder('r-u1', s1)]), '42501');
  const kept = await read(db, u1, 'select only_if_unmet from reminders');
  assert.deepEqual(kept, [{ only_if_unmet: 1 }]);

  await refused(push(db, u2, [reminder('r-as-u1', s1, { created_by: u1 })]), '42501');
  await refused(push(db, u3, [reminder('r-t1', t1)]), '42501');
  await refused(push(db, u4, [reminder('r-i1', i1)]), '42501');
});

test('TX90 joining a Shared item copies the inviter\'s reminders, once', async () => {
  const { db } = await world();
  const join = async (uid) => {
    const token = await call(db, u1, `select create_invite($1, 'shared')`, [s1]);
    await call(db, uid, 'select accept_invite($1)', [token]);
  };
  await push(db, u1, [reminder('r-u1', s1, { repeat: '{"everyMinutes":30}' })]);
  await push(db, u2, [reminder('r-u2', s1)]);
  await join(u4);
  const mine = await read(db, u4, 'select id::text, rule, repeat from reminders');
  assert.equal(mine.length, 1, 'the inviter\'s, not the other member\'s too');
  assert.notEqual(mine[0].id, uuid('r-u1'));
  assert.deepEqual(mine[0].rule, { kind: 'atSlot', slot: 'morning' });
  assert.deepEqual(mine[0].repeat, { everyMinutes: 30 });
  assert.deepEqual(await ids(db, u1, 'reminders'), [uuid('r-u1')]);

  // Leaving and joining again keeps the ones they had.
  await as(db, u4, (tx) => tx.query('select leave_item($1)', [s1]));
  await join(u4);
  assert.deepEqual(await ids(db, u4, 'reminders'), [mine[0].id]);
});

// ---- Entries ------------------------------------------------------------------

test('entries: a person reads only their own through the table', async () => {
  const { db } = await world();
  assert.deepEqual(await ids(db, u2, 'entries'), [uuid('e-s1-u2')]);
  assert.equal((await ids(db, u1, 'entries')).length, 3);
  assert.deepEqual(await ids(db, u3, 'entries'), []);
});

test('entries: written by the person, on an item they may edit (TX26)', async () => {
  const { db } = await world();
  await push(db, u2, [entry('ok', s1, u2)]);
  await refused(push(db, u2, [entry('as-u1', s1, u1)]), '42501');
  await refused(push(db, u3, [entry('partner', t1, u3)]), '42501');
  await refused(push(db, u4, [entry('stranger', i1, u4)]), '42501');
});

test('shared_entries: others\' shared entries, without what stays private (TX27)', async () => {
  const { db } = await world();
  const seen = await read(db, u2, 'select * from shared_entries order by id');
  assert.deepEqual(seen.map((r) => r.id), [uuid('e-s1-shared'), uuid('e-s1-u2')].sort());
  for (const column of ['note', 'cost', 'device_id', 'performed_by', 'duration_seconds']) {
    assert.equal(column in seen[0], false, column);
  }
  assert.deepEqual(
    (await read(db, u3, 'select id from shared_entries')).map((r) => r.id),
    [uuid('e-t1-shared')],
  );
  assert.deepEqual(await read(db, u4, 'select id from shared_entries'), []);
});

test('partner_items: the other copy without notes; nothing for strangers', async () => {
  const { db } = await world();
  const seen = await read(db, u3, `select * from partner_items where id = $1`, [t1]);
  assert.equal(seen.length, 1);
  assert.equal('notes' in seen[0], false);
  assert.deepEqual(await read(db, u4, 'select id from partner_items'), []);
});

// ---- The person's own rows ---------------------------------------------------

test('L2c SC1a what was there before the migrations reaches the others; twice is safe', async () => {
  const { db } = await world();
  await push(db, u1, [
    { table: 'pauses', id: uuid('p1'), op: 'put', data: { item_id: s1,
      from_date: '2026-12-05', to_date: null, created_at: '2026-12-01T08:00:00.000Z',
      created_by: u1 } },
    { table: 'settings', id: `${u1}:weekStart`, op: 'put', data: { user_id: u1,
      key: 'weekStart', value: '7', updated_at: '2026-12-01T08:00:00.000Z' } },
  ]);
  const got = async (cursor) => {
    const page = await call(db, u2, 'select pull($1)', [cursor]);
    return { cursor: page.cursor,
      ids: page.changes.map((c) => c.row?.id).filter(Boolean).sort() };
  };
  const { cursor } = await got(null);
  assert.deepEqual((await got(cursor)).ids, []);
  for (const f of ['20261231000100_pair_again', '20261231000200_shared_pause_and_week']) {
    const sql = readFileSync(new URL(`../migrations/${f}.sql`, import.meta.url), 'utf8');
    await db.exec(sql);
    await db.exec(sql);
  }
  assert.deepEqual((await got(cursor)).ids, [uuid('p1'), `${u1}:weekStart`].sort());
});

test('L2c pauses: on an item everyone\'s on it, of everything one\'s own; never deleted', async () => {
  const { db } = await world();
  const pause = (id, by, itemId) => ({
    table: 'pauses', id: uuid(id), op: 'put',
    data: { item_id: itemId, from_date: '2026-12-05', to_date: null,
            created_at: '2026-12-01T08:00:00.000Z', created_by: by },
  });
  await push(db, u2, [pause('p2', u2, s1), pause('p2-all', u2, null)]);
  assert.equal((await ids(db, u2, 'pauses')).length, 2);
  assert.deepEqual(await ids(db, u1, 'pauses'), [uuid('p2')]);
  assert.deepEqual(await ids(db, u4, 'pauses'), []);
  // The other member ends it, and changes nothing else.
  await push(db, u1, [{ table: 'pauses', id: uuid('p2'), op: 'patch',
    data: { to_date: '2026-12-08', created_by: u1 } }]);
  assert.deepEqual(
    await rows(db, `select to_date::text, created_by from pauses where id = $1`, [uuid('p2')]),
    [{ to_date: '2026-12-08', created_by: u2 }]);
  // Someone who is not on it changes nothing.
  await push(db, u4, [{ table: 'pauses', id: uuid('p2'), op: 'patch',
    data: { to_date: '2026-12-06' } }]);
  // A Together partner is sent none: the copies are apart.
  await push(db, u1, [pause('p1-t', u1, t1)]);
  assert.deepEqual(await ids(db, u3, 'pauses'), []);
  assert.deepEqual(
    (await rows(db, `select to_date::text from pauses where id = $1`, [uuid('p2')]))[0].to_date,
    '2026-12-08');
  await refused(push(db, u1, [pause('p5', u2, s1)]), '42501');
  await refused(push(db, u3, [pause('p3', u3, t1)]), '42501');
  await refused(push(db, u4, [pause('p4', u1, null)]), '42501');
  await refused(push(db, u2, [{ table: 'pauses', id: uuid('p2'), op: 'delete', data: null }]),
    '42501');
});

for (const table of ['settings', 'categories', 'tags']) {
  test(`${table}: each person's own`, async () => {
    const { db } = await world();
    const row = (by, n) => table === 'settings'
      ? { table, id: `${by}:k${n}`, op: 'put',
          data: { user_id: by, key: `k${n}`, value: '1', updated_at: '2026-12-02T08:00:00.000Z' } }
      : { table, id: uuid(`${table}-${n}`), op: 'put', data: { name: 'n', created_by: by } };
    await push(db, u1, [row(u1, 1)]);
    assert.equal((await ids(db, u1, table)).length, 1);
    assert.deepEqual(await ids(db, u2, table), []);
    await refused(push(db, u2, [row(u1, 2)]), '42501');
    // Someone else's row changes nothing, and cannot be taken over.
    await push(db, u2, [{ ...row(u1, 1), op: 'delete', data: null }]);
    assert.equal((await ids(db, u1, table)).length, 1);
  });
}

// ---- People, membership, access -----------------------------------------------

test('profiles: names of the person and those they share with; never a push token', async () => {
  const { db } = await world();
  const names = async (uid) =>
    (await read(db, uid, 'select display_name from profiles order by display_name'))
      .map((r) => r.display_name);
  assert.deepEqual(await names(u1), ['Asha', 'Ben', 'Chen']);
  assert.deepEqual(await names(u2), ['Asha', 'Ben']);
  assert.deepEqual(await names(u4), ['Dee']);
  await refused(read(db, u1, 'select push_token from profiles'), '42501');
});

test('profiles: a person edits only their own', async () => {
  const { db } = await world();
  await read(db, u2, `update profiles set display_name = 'x' where id = $1`, [u1]);
  await read(db, u2, `update profiles set display_name = 'Benny' where id = $1`, [u2]);
  const rows = await db.query('select id::text, display_name from profiles order by display_name');
  assert.deepEqual(rows.rows.map((r) => r.display_name), ['Asha', 'Benny', 'Chen', 'Dee']);
});

test('item_members, pairings, pairing_members: read by those in them, written by nobody', async () => {
  const { db } = await world();
  assert.equal((await ids(db, u2, 'item_members')).length, 2);
  assert.deepEqual(await ids(db, u4, 'item_members'), []);
  assert.equal((await ids(db, u3, 'pairing_members')).length, 2);
  assert.equal((await ids(db, u3, 'pairings')).length, 1);
  assert.deepEqual(await ids(db, u2, 'pairings'), []);
  await refused(read(db, u2, `update item_members set role = 'creator'`), '42501');
  await refused(read(db, u3, 'delete from pairing_members'), '42501');
});

test('item_access and person_links: each person\'s own rows, written by nobody', async () => {
  const { db } = await world();
  const access = await read(db, u3, 'select item_id::text, access from item_access order by access');
  assert.deepEqual(access, [{ item_id: t3, access: 'own' }, { item_id: t1, access: 'partner' }]);
  assert.equal((await ids(db, u4, 'person_links')).length, 0);
  assert.equal((await ids(db, u2, 'person_links')).length, 1);
  await refused(
    read(db, u4, `insert into item_access (id, item_id, user_id, access) values ('x', $1, $2, 'own')`,
      [i1, u4]),
    '42501',
  );
});

test('invites: the creator reads their own; nobody writes them directly', async () => {
  const { db } = await world();
  assert.equal((await read(db, u1, 'select token from invites')).length, 2);
  assert.deepEqual(await read(db, u2, 'select token from invites'), []);
  await refused(
    read(db, u4, `insert into invites (token, kind, item_id, created_by) values ('t', 'shared', $1, $2)`,
      [i1, u4]),
    '42501',
  );
});

// ---- What stays the server's -------------------------------------------------

test('sync tables are not readable through the API', async () => {
  const { db } = await world();
  await refused(read(db, u1, 'select * from sync_removals'), '42501');
  await refused(read(db, u1, 'select * from sync_retention'), '42501');
});

test('internal functions cannot be called through the API', async () => {
  const { db, pairing } = await world();
  for (const [sql, params] of [
    ['select end_pairing($1)', [pairing]],
    ['select refresh_item_access($1)', [i1]],
    ['select prune_sync_removals()', []],
    ['select pull_scope($1)', [u2]],
    ['select sync_out($1, $2)', ['items', '{}']],
  ]) {
    await refused(call(db, u1, sql, params), '42501');
  }
});

test('signed out, nothing is readable, and only invite_preview works', async () => {
  const { db } = await world();
  const anon = (sql, params = []) => db.transaction(async (tx) => {
    await tx.exec('set local role anon');
    return (await tx.query(sql, params)).rows;
  });
  for (const table of ['items', 'entries', 'profiles', 'shared_entries']) {
    await refused(anon(`select 1 from ${table}`), '42501');
  }
  const [preview] = await anon('select invite_preview($1) p', ['nope']);
  assert.equal(preview.p.state, 'unknown');
});
