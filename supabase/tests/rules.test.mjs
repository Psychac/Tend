// The data rules of tech spec 5 (TX23 to TX29) and the functions the app
// calls (9.10). Triggers apply to everyone, the database owner included, so
// some checks here run as the owner. See fixtures.mjs for who is who.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { as, refused, rows, uuid } from './db.mjs';
import {
  call, entry, i1, item, push, read, s1, t1, t3, u1, u2, u3, u4, version, world,
} from './fixtures.mjs';

// ---- TX25: append-only ----------------------------------------------------------

for (const table of ['entries', 'item_versions', 'occurrence_overrides', 'item_events']) {
  test(`TX25 ${table} refuses update and delete, even from the owner`, async () => {
    const { db } = await world();
    if (table === 'occurrence_overrides' || table === 'item_events') {
      await push(db, u1, [table === 'item_events'
        ? { table, id: uuid('x'), op: 'put', data: { item_id: i1, kind: 'archived',
            on_date: '2026-12-02', recorded_at: '2026-12-02T08:00:00.000Z', user_id: u1 } }
        : { table, id: uuid('x'), op: 'put', data: { item_id: i1,
            original_period_start: '2026-12-02', action: 'skip',
            created_at: '2026-12-02T08:00:00.000Z', created_by: u1 } }]);
    }
    await refused(db.query(`update ${table} set item_id = item_id`), '42501');
    await refused(db.query(`delete from ${table}`), '42501');
  });
}

test('TX25 items are deleted only by purge_item', async () => {
  const { db } = await world();
  await refused(db.query('delete from items where id = $1', [i1]), '42501');
});

// ---- TX26: entries -----------------------------------------------------------------

test('TX26 an undo names an entry, the person\'s own, and not an undo (SY3, E5)', async () => {
  const { db } = await world();
  const undo = (name, voids, by = u1, itemId = s1) =>
    entry(name, itemId, by, { op: 'void', amount: null, voids });
  await refused(push(db, u1, [undo('no-target', null)]), '23514');
  await refused(push(db, u1, [undo('unknown', uuid('nothing'))]), '23503');
  await refused(push(db, u2, [undo('not-mine', uuid('e-s1-shared'), u2)]), '42501');
  await push(db, u1, [undo('fine', uuid('e-s1-shared'))]);
  await refused(push(db, u1, [undo('of-an-undo', uuid('fine'))]), '23514');
});

test('TX28 received_at is the server\'s, whatever the phone sends', async () => {
  const { db } = await world();
  await push(db, u1, [entry('stamped', i1, u1, { received_at: '2000-01-01T00:00:00.000Z' })]);
  const [{ year }] = await rows(db,
    `select extract(year from received_at)::int as year from entries where id = $1`,
    [uuid('stamped')]);
  assert.notEqual(year, 2000);
});

// ---- TX29: pauses, and fixed identity ----------------------------------------------

test('U1 T5 an item\'s identity never changes; its metadata does', async () => {
  const { db } = await world();
  await push(db, u1, [{ table: 'items', id: i1, op: 'patch', data: {
    structure: 'goal', timezone: 'UTC', created_by: u4, created_at: '2000-01-01T00:00:00.000Z',
    name: 'Renamed',
  } }]);
  const [r] = await rows(db,
    `select structure, timezone, created_by::text, extract(year from created_at)::int y, name
     from items where id = $1`, [i1]);
  assert.deepEqual(r, { structure: 'simple', timezone: 'Asia/Kolkata', created_by: u1, y: 2026,
    name: 'Renamed' });
});

// ---- TX23: purge ---------------------------------------------------------------------

test('TX23 only the creator purges; an unknown item is already purged', async () => {
  const { db } = await world();
  await refused(call(db, u2, 'select purge_item($1)', [s1]), '42501');
  await call(db, u1, 'select purge_item($1)', [uuid('never-seen')]);
});

test('TX23 a purge removes the item and everything on it, for everyone', async () => {
  const { db } = await world();
  await call(db, u1, 'select purge_item($1)', [s1]);
  for (const table of ['entries', 'item_versions', 'item_members', 'invites', 'item_access']) {
    const [{ n }] = await rows(db, `select count(*)::int n from ${table} where item_id = $1`, [s1]);
    assert.equal(n, 0, table);
  }
  assert.equal((await rows(db, 'select 1 from items where id = $1', [s1])).length, 0);
  assert.equal((await rows(db, 'select 1 from items where id = $1', [i1])).length, 1);
});

test('TX23 purging a Together copy ends the pairing; the other copy keeps its history', async () => {
  const { db } = await world();
  await call(db, u1, 'select purge_item($1)', [t1]);
  const [copy] = await rows(db, 'select mode from items where id = $1', [t3]);
  assert.equal(copy.mode, 'just_me');
  assert.equal((await rows(db, 'select 1 from item_versions where item_id = $1', [t3])).length, 1);
});

// ---- Invites and leaving (9.10) -----------------------------------------------------

test('create_invite: only the creator, and never both Shared and Together (SO1)', async () => {
  const { db } = await world();
  await refused(call(db, u2, `select create_invite($1, 'shared')`, [s1]), '42501');
  await refused(call(db, u1, `select create_invite($1, 'together')`, [s1]), '23514');
  await refused(call(db, u1, `select create_invite($1, 'shared')`, [t1]), '23514');
  await refused(call(db, u1, `select create_invite($1, 'other')`, [i1]), '22023');
  await refused(call(db, u1, `select create_invite($1, 'together')`, [t1]), '23514');
});

test('accept_invite: unknown, used, expired and own invites are refused', async () => {
  const { db } = await world();
  await refused(call(db, u4, 'select accept_invite($1)', ['nope']), 'P0002');
  const token = await call(db, u1, `select create_invite($1, 'shared')`, [i1]);
  await refused(call(db, u1, 'select accept_invite($1)', [token]), '23514');
  await db.query(`update invites set expires_at = now() - interval '1 second' where token = $1`, [token]);
  await refused(call(db, u4, 'select accept_invite($1)', [token]), '23514');
  await db.query(`update invites set expires_at = now() + interval '1 day' where token = $1`, [token]);
  await call(db, u4, 'select accept_invite($1)', [token]);
  await refused(call(db, u2, 'select accept_invite($1)', [token]), '23514');
});

test('accept_invite: Together needs the person\'s own copy, uploaded first', async () => {
  const { db } = await world();
  await push(db, u1, [item(uuid('t-new'), u1), version(uuid('t-new'), u1)]);
  const token = await call(db, u1, `select create_invite($1, 'together')`, [uuid('t-new')]);
  await refused(call(db, u4, 'select accept_invite($1, $2)', [token, uuid('not-uploaded')]), '23503');
  await refused(call(db, u4, 'select accept_invite($1, $2)', [token, i1]), '23503');
  await refused(call(db, u3, 'select accept_invite($1, $2)', [token, t3]), '23514');
});

test('SO10 after a pair ends, either copy can be used for Together again', async () => {
  const { db, pairing } = await world();
  await call(db, u3, 'select leave_pairing($1)', [pairing]);
  const token = await call(db, u3, `select create_invite($1, 'together')`, [t3]);
  const { pairing_id: next } =
    await call(db, u1, 'select accept_invite($1, $2)', [token, t1]);
  assert.notEqual(next, pairing);
  // Still one pair at a time.
  await refused(db.query(
    `insert into pairing_members (pairing_id, user_id, item_id) values ($1, $2, $3)`,
    [uuid('third'), u4, t1]), '23505');
});

test('SO10 an unanswered invite stopped, the item can be used again', async () => {
  const { db } = await world();
  await call(db, u1, `select create_invite($1, 'together')`, [i1]);
  const [{ pairing_id: waiting }] = await rows(db,
    'select pairing_id from pairing_members where item_id = $1', [i1]);
  await call(db, u1, 'select leave_pairing($1)', [waiting]);
  assert.ok(await call(db, u1, `select create_invite($1, 'together')`, [i1]));
});

test('invite_preview: what the invited person sees, signed in or not', async () => {
  const { db } = await world();
  const token = await call(db, u1, `select create_invite($1, 'shared')`, [i1]);
  const preview = (uid) => uid
    ? call(db, uid, 'select invite_preview($1)', [token])
    : db.transaction(async (tx) => {
        await tx.exec('set local role anon');
        return (await tx.query('select invite_preview($1) p', [token])).rows[0].p;
      });
  const open = await preview(null);
  assert.equal(open.state, 'open');
  assert.equal(open.inviter, 'Asha');
  assert.equal(open.item.name, 'Walk');
  assert.ok(open.version.schedule);
  assert.equal('notes' in open.item, false);
  assert.equal((await preview(u1)).state, 'own');
  await call(db, u4, 'select accept_invite($1)', [token]);
  assert.equal((await preview(u2)).state, 'used');
});

test('SO3a invite_preview says whether it is taken in turns, by the newest start', async () => {
  const { db } = await world();
  const token = await call(db, u1, `select create_invite($1, 'shared')`, [i1]);
  const turns = async () => (await call(db, u1, 'select invite_preview($1)', [token])).turns;
  const say = (n, first, at) => db.query(
    `insert into item_versions (id, item_id, effective_from, schedule, tracks, policy, extra, created_at, created_by)
     select $1, item_id, effective_from, schedule, tracks, policy, $2::jsonb, created_at, created_by
     from item_versions where item_id = $3 limit 1`,
    [uuid(`turns-${n}`), JSON.stringify({ turns: { first, on: '2026-12-01', at } }), i1]);
  assert.equal(await turns(), false);
  await say(1, u1, '2026-12-01T10:00:00.000Z');
  assert.equal(await turns(), true);
  await say(2, null, '2026-12-03T10:00:00.000Z');
  assert.equal(await turns(), false);
  // An edit from an older screen carries the older start.
  await say(3, u1, '2026-12-01T10:00:00.000Z');
  assert.equal(await turns(), false);
});

test('leave_item: members leave; the creator and strangers cannot (SO2, L3)', async () => {
  const { db } = await world();
  await refused(call(db, u1, 'select leave_item($1)', [s1]), '42501');
  await refused(call(db, u4, 'select leave_item($1)', [s1]), '42501');
  await call(db, u2, 'select leave_item($1)', [s1]);
  assert.deepEqual(await read(db, u2, 'select id from items'), []);
  // u1 still sees what u2 did before leaving.
  assert.equal((await read(db, u1, 'select id from shared_entries where user_id = $1', [u2])).length, 1);
});

test('leave_pairing: either person ends it for both; copies become just me (SO10)', async () => {
  const { db, pairing } = await world();
  await refused(call(db, u4, 'select leave_pairing($1)', [pairing]), '42501');
  await call(db, u3, 'select leave_pairing($1)', [pairing]);
  const modes = await rows(db, 'select mode from items where id in ($1, $2)', [t1, t3]);
  assert.deepEqual(modes.map((r) => r.mode), ['just_me', 'just_me']);
  assert.deepEqual(await read(db, u3, 'select id from partner_items where id = $1', [t1]), []);
  await refused(call(db, u3, 'select leave_pairing($1)', [pairing]), '42501');
});

test('everything above runs as signed-in users: nothing works signed out', async () => {
  const { db } = await world();
  for (const sql of [
    `select create_invite('${i1}', 'shared')`,
    `select accept_invite('x')`,
    `select leave_item('${s1}')`,
    `select purge_item('${i1}')`,
  ]) {
    await refused(db.transaction(async (tx) => {
      await tx.exec('set local role anon');
      await tx.query(sql);
    }), '42501');
  }
  // Signed in, but with no user id: the functions themselves refuse.
  await refused(as(db, '', (tx) => tx.query(`select create_invite('${i1}', 'shared')`)), '42501');
});
