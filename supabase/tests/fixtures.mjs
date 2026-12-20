// A small world for the RLS and trigger tests, built through push and the
// functions the app calls, as phones would build it.
//
// u1 owns three items: i1 (just me), s1 (Shared with u2) and t1 (Together
// with u3, whose own copy is t3). u4 shares nothing with anyone.
import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { as, freshDb, uuid } from './db.mjs';

const templates = JSON.parse(readFileSync(
  join(dirname(fileURLToPath(import.meta.url)), '..', '..', 'sync-vectors', 'templates.json'),
  'utf8',
));

export const u1 = uuid('u1');
export const u2 = uuid('u2');
export const u3 = uuid('u3');
export const u4 = uuid('u4');
export const i1 = uuid('i1');
export const s1 = uuid('s1');
export const t1 = uuid('t1');
export const t3 = uuid('t3');

export const item = (id, by, more = {}) => ({
  table: 'items', id, op: 'put', data: { ...templates.item, created_by: by, ...more },
});
export const version = (itemId, by, more = {}) => ({
  table: 'item_versions', id: uuid(`v-${itemId}`), op: 'put',
  data: { ...templates.version, item_id: itemId, created_by: by, ...more },
});
export const entry = (name, itemId, by, more = {}) => ({
  table: 'entries', id: uuid(name), op: 'put',
  data: { ...templates.entry, device_id: uuid('d'), item_id: itemId, user_id: by,
          idempotency_key: `key-${name}`, ...more },
});

/** Pushes [changes] as [uid]. */
export const push = (db, uid, changes) =>
  as(db, uid, (tx) => tx.query('select push($1)', [JSON.stringify(changes)]));

/** Calls a function as [uid] and returns its single value. */
export const call = (db, uid, sql, params = []) =>
  as(db, uid, async (tx) => Object.values((await tx.query(sql, params)).rows[0] ?? {})[0]);

/** Rows of [sql] as [uid], through RLS. */
export const read = (db, uid, sql, params = []) =>
  as(db, uid, async (tx) => (await tx.query(sql, params)).rows);

let saved;

/** A copy of the world: built once per test file, then copied per test. */
export async function world() {
  if (!saved) {
    const { db, pairing } = await build();
    saved = { data: await db.dumpDataDir(), pairing };
  }
  return { db: await freshDb(saved.data), pairing: saved.pairing };
}

async function build() {
  const db = await freshDb();
  for (const [id, name] of [[u1, 'Asha'], [u2, 'Ben'], [u3, 'Chen'], [u4, 'Dee']]) {
    await db.query('insert into profiles (id, display_name, push_token) values ($1, $2, $3)',
      [id, name, `token-${name}`]);
  }
  await push(db, u1, [
    item(i1, u1), version(i1, u1),
    item(s1, u1), version(s1, u1),
    item(t1, u1), version(t1, u1),
  ]);
  await push(db, u3, [item(t3, u3), version(t3, u3)]);

  const shared = await call(db, u1, `select create_invite($1, 'shared')`, [s1]);
  await call(db, u2, 'select accept_invite($1)', [shared]);
  const together = await call(db, u1, `select create_invite($1, 'together')`, [t1]);
  const joined = await call(db, u3, 'select accept_invite($1, $2)', [together, t3]);

  await push(db, u1, [
    entry('e-s1-shared', s1, u1, { visibility: 'shared', note: 'felt good', cost: 5 }),
    entry('e-s1-private', s1, u1, { visibility: 'private' }),
    entry('e-t1-shared', t1, u1, { visibility: 'shared', note: 'mine' }),
  ]);
  await push(db, u2, [entry('e-s1-u2', s1, u2, { visibility: 'shared' })]);
  return { db, pairing: joined.pairing_id };
}
