// Cheers (domain SO11, tech spec TX29a) and the push trigger (TX45, TX45a),
// over the world of fixtures.mjs: u1 and u3 keep t1/t3 together, u2 is a
// Shared member of s1, u4 shares nothing. Entries on s1 wake its other
// members (v0.3 step 5).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { refused, rows, uuid } from './db.mjs';
import { call, entry, push, read, s1, t1, t3, u1, u2, u3, u4, world } from './fixtures.mjs';

const cheer = (name, pairing, from, to, more = {}) => ({
  table: 'cheers', id: uuid(name), op: 'put',
  data: { pairing_id: pairing, from_user_id: from, to_user_id: to,
          sent_at: '2026-12-23T10:00:00.000Z', ...more },
});

const cheerIds = async (db, uid) =>
  (await read(db, uid, 'select id::text from cheers order by id')).map((r) => r.id);

/** The cheers in [uid]'s pull from the start. */
async function pulledCheers(db, uid) {
  const page = await call(db, uid, 'select pull()');
  return page.changes.filter((c) => c.table === 'cheers').map((c) => c.row);
}

// ---- Cheers -----------------------------------------------------------------

test('SO11 a cheer reaches both people of the pairing and no one else', async () => {
  const { db, pairing } = await world();
  await push(db, u1, [cheer('c1', pairing, u1, u3)]);
  assert.deepEqual(await cheerIds(db, u1), [uuid('c1')]);
  assert.deepEqual(await cheerIds(db, u3), [uuid('c1')]);
  assert.deepEqual(await cheerIds(db, u2), []);
  assert.deepEqual(await cheerIds(db, u4), []);

  const [row] = await pulledCheers(db, u3);
  assert.deepEqual(row, {
    id: uuid('c1'), pairing_id: pairing, from_user_id: u1, to_user_id: u3,
    sent_at: '2026-12-23T10:00:00.000Z',
  });
  assert.equal((await pulledCheers(db, u2)).length, 0);
});

test('TX29a a cheer is sent only by a member, as themselves, to the other member', async () => {
  const { db, pairing } = await world();
  // In someone else's name.
  await refused(push(db, u3, [cheer('c1', pairing, u1, u3)]), '42501');
  // By someone outside the pairing, or to them.
  await refused(push(db, u4, [cheer('c2', pairing, u4, u1)]), '42501');
  await refused(push(db, u1, [cheer('c3', pairing, u1, u2)]), '42501');
  // To oneself.
  await refused(push(db, u1, [cheer('c4', pairing, u1, u1)]), '42501');
  assert.deepEqual(await rows(db, 'select id from cheers'), []);
});

test('SO11 after leaving, past cheers stay and no new ones can be sent', async () => {
  const { db, pairing } = await world();
  await push(db, u1, [cheer('c1', pairing, u1, u3)]);
  await call(db, u3, 'select leave_pairing($1)', [pairing]);

  await refused(push(db, u3, [cheer('c2', pairing, u3, u1)]), '42501');
  await refused(push(db, u1, [cheer('c3', pairing, u1, u3)]), '42501');
  assert.deepEqual((await pulledCheers(db, u3)).map((c) => c.id), [uuid('c1')]);
  assert.deepEqual((await pulledCheers(db, u1)).map((c) => c.id), [uuid('c1')]);
});

test('SO11 a cheer is never changed or removed; a repeat adds nothing', async () => {
  const { db, pairing } = await world();
  await push(db, u1, [cheer('c1', pairing, u1, u3)]);
  await push(db, u1, [cheer('c1', pairing, u1, u3)]);
  await refused(
    push(db, u1, [{ table: 'cheers', id: uuid('c1'), op: 'patch',
                    data: { sent_at: '2026-12-24T10:00:00.000Z' } }]),
    '42501',
  );
  await refused(
    push(db, u1, [{ table: 'cheers', id: uuid('c1'), op: 'delete', data: null }]),
    '42501',
  );
  assert.deepEqual(
    await rows(db, `select id::text, to_char(sent_at at time zone 'UTC', 'YYYY-MM-DD') as day
                    from cheers`),
    [{ id: uuid('c1'), day: '2026-12-23' }],
  );
});

test('SO11 a cheer is no entry: the pair\'s entries are unchanged', async () => {
  const { db, pairing } = await world();
  const before = await rows(db, 'select count(*)::int as n from entries');
  await push(db, u1, [cheer('c1', pairing, u1, u3)]);
  assert.deepEqual(await rows(db, 'select count(*)::int as n from entries'), before);
});

// ---- Push -------------------------------------------------------------------

/** pg_net as a stub that records each request, and push switched on. */
async function withPush(db) {
  await db.exec(`
    create schema if not exists net;
    create table net.sent (n serial, url text, body jsonb, headers jsonb);
    create function net.http_post(url text, body jsonb default '{}',
        params jsonb default '{}', headers jsonb default '{}',
        timeout_milliseconds int default 5000)
    returns bigint language sql as $$
      insert into net.sent (url, body, headers) values (url, body, headers)
      returning n::bigint;
    $$;
    insert into push_settings (function_url, secret)
    values ('https://example.supabase.co/functions/v1/push', 'the-secret');
  `);
}

const sent = async (db) =>
  (await rows(db, 'select body, headers from net.sent order by n'))
    .map((r) => ({ to: r.body.token, secret: r.headers['x-tend-push-secret'] }));

// Each person's phone token, as fixtures.mjs registers it.
const phoneOf = { [u1]: 'token-Asha', [u2]: 'token-Ben', [u3]: 'token-Chen' };

test('TX45a a partner\'s shared entries wake the other phone once per push', async () => {
  const { db } = await world();
  await withPush(db);
  await push(db, u1, [
    entry('e1', t1, u1, { visibility: 'shared' }),
    entry('e2', t1, u1, { visibility: 'shared', occurred_on: '2026-12-02' }),
  ]);
  assert.deepEqual(await sent(db), [{ to: phoneOf[u3], secret: 'the-secret' }]);

  await push(db, u3, [entry('e3', t3, u3, { visibility: 'shared' })]);
  assert.deepEqual((await sent(db)).map((s) => s.to), [phoneOf[u3], phoneOf[u1]]);
});

test('TX45a a cheer wakes the person it is for', async () => {
  const { db, pairing } = await world();
  await withPush(db);
  await push(db, u3, [cheer('c1', pairing, u3, u1)]);
  assert.deepEqual((await sent(db)).map((s) => s.to), [phoneOf[u1]]);
});

test('TX45 a person with no phone token gets no push', async () => {
  const { db, pairing } = await world();
  await withPush(db);
  await db.query('update profiles set push_token = null where id = $1', [u1]);
  await push(db, u3, [cheer('c1', pairing, u3, u1)]);
  assert.deepEqual(await sent(db), []);
});

test('TX45 nothing is sent for private entries, repeats or refusals', async () => {
  const { db, pairing } = await world();
  await withPush(db);
  await push(db, u1, [entry('e1', t1, u1, { visibility: 'private' })]);
  await push(db, u1, [entry('e2', s1, u1, { visibility: 'private' })]);
  await push(db, u1, [entry('e-t1-shared', t1, u1, { visibility: 'shared', note: 'mine' })]);
  await push(db, u1, [entry('e-s1-shared', s1, u1, { visibility: 'shared' })]);
  await refused(push(db, u4, [cheer('c1', pairing, u4, u1)]), '42501');
  assert.deepEqual(await sent(db), []);
});

test('TX45 SC1 a shared entry on a Shared item wakes its other members, never the writer', async () => {
  const { db } = await world();
  await withPush(db);
  await push(db, u1, [
    entry('e1', s1, u1, { visibility: 'shared', op: 'complete' }),
    entry('e2', s1, u1, { visibility: 'shared', occurred_on: '2026-12-02' }),
  ]);
  assert.deepEqual(await sent(db), [{ to: phoneOf[u2], secret: 'the-secret' }]);

  await push(db, u2, [entry('e3', s1, u2, { visibility: 'shared' })]);
  assert.deepEqual((await sent(db)).map((s) => s.to), [phoneOf[u2], phoneOf[u1]]);
});

test('TX45 L2c a pause on a Shared item, and its end, wake the other members', async () => {
  const { db } = await world();
  await withPush(db);
  const to = async () => (await sent(db)).map((s) => s.to);
  const pause = (id, itemId, by) => ({ table: 'pauses', id: uuid(id), op: 'put',
    data: { item_id: itemId, from_date: '2026-12-05', to_date: null,
            created_at: '2026-12-01T08:00:00.000Z', created_by: by } });
  const end = (id, on) => ({ table: 'pauses', id: uuid(id), op: 'patch', data: { to_date: on } });
  await push(db, u2, [pause('p1', s1, u2), pause('p-all', null, u2)]);
  assert.deepEqual(await to(), [phoneOf[u1]]);
  await push(db, u1, [end('p1', '2026-12-08')]);
  assert.deepEqual(await to(), [phoneOf[u1], phoneOf[u2]]);
  // A later end is ignored (L4), so it wakes no one; nor does one's own item.
  await push(db, u1, [end('p1', '2026-12-20'), pause('p2', t1, u1)]);
  assert.deepEqual(await to(), [phoneOf[u1], phoneOf[u2]]);
});

test('TX45 a member who left a Shared item is woken no more', async () => {
  const { db } = await world();
  await withPush(db);
  await call(db, u2, 'select leave_item($1)', [s1]);
  await push(db, u1, [entry('e1', s1, u1, { visibility: 'shared' })]);
  assert.deepEqual(await sent(db), []);
});

test('TX45 after leaving, entries wake no one', async () => {
  const { db, pairing } = await world();
  await withPush(db);
  await call(db, u3, 'select leave_pairing($1)', [pairing]);
  await push(db, u1, [entry('e1', t1, u1, { visibility: 'shared' })]);
  assert.deepEqual(await sent(db), []);
});

test('TX45a without push settings or pg_net, writes still work', async () => {
  const { db, pairing } = await world();
  await push(db, u1, [
    entry('e1', t1, u1, { visibility: 'shared' }), cheer('c1', pairing, u1, u3),
  ]);
  assert.equal((await rows(db, 'select count(*)::int as n from cheers'))[0].n, 1);
});

test('push settings and queue_push are not reachable through the API', async () => {
  const { db } = await world();
  await withPush(db);
  await refused(read(db, u1, 'select * from push_settings'), '42501');
  await refused(call(db, u1, 'select queue_push($1)', [u3]), '42501');
});
