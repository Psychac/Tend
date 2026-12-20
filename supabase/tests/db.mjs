// A fresh Postgres with Tend's schema, for each test (tech spec TX88).
//
// PGlite is Postgres compiled to WebAssembly: real Postgres, in this
// process, with nothing to install or host. The migrations are applied once;
// each test then starts from a copy of that database.
import { PGlite } from '@electric-sql/pglite';
import { readFileSync, readdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import assert from 'node:assert/strict';
import { afterEach } from 'node:test';

const migrations = join(dirname(fileURLToPath(import.meta.url)), '..', 'migrations');

// What a Supabase project has before our migrations run: the API roles and
// auth.uid(), which reads the signed-in user from the request's JWT claims.
const supabase = `
  create role anon nologin;
  create role authenticated nologin;
  create role service_role nologin bypassrls;
  create schema auth;
  grant usage on schema auth to anon, authenticated, service_role;
  create function auth.uid() returns uuid language sql stable as $$
    select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid
  $$;
`;

let template;

// The databases the current test opened, closed when it ends: each holds
// its own Postgres in memory, and an open one keeps Node's process alive.
const open = [];
afterEach(async () => {
  for (const db of open.splice(0)) await db.close();
});

/**
 * A new database with every migration applied, or a copy of [from], a
 * database saved with `dumpDataDir()`.
 */
export async function freshDb(from) {
  if (from) {
    const copy = new PGlite({ loadDataDir: from });
    open.push(copy);
    return copy;
  }
  if (!template) {
    const db = new PGlite();
    await db.exec(supabase);
    for (const f of readdirSync(migrations).filter((f) => f.endsWith('.sql')).sort()) {
      try {
        await db.exec(readFileSync(join(migrations, f), 'utf8'));
      } catch (e) {
        throw new Error(`${f}: ${e.message}`);
      }
    }
    template = await db.dumpDataDir();
    await db.close();
  }
  const db = new PGlite({ loadDataDir: template });
  open.push(db);
  return db;
}

/**
 * Runs [fn] as the signed-in user [uid], through the `authenticated` role, as
 * the Supabase API does: RLS and the grants apply. One transaction, rolled
 * back if [fn] throws.
 */
export function as(db, uid, fn) {
  return db.transaction(async (tx) => {
    await tx.exec('set local role authenticated');
    await tx.query(`select set_config('request.jwt.claim.sub', $1, true)`, [uid]);
    return fn(tx);
  });
}

/** Rows of [sql], as the database owner (no RLS). */
export async function rows(db, sql, params = []) {
  return (await db.query(sql, params)).rows;
}

/** Fails unless [promise] is refused with SQLSTATE [code]. */
export async function refused(promise, code) {
  await assert.rejects(promise, (e) => {
    assert.equal(e.code, code, `expected ${code}, got ${e.code}: ${e.message}`);
    return true;
  });
}

/** A fixed uuid for a short name: uuid('u1'), uuid('i1'). */
export function uuid(name) {
  const hex = Buffer.from(name).toString('hex').padStart(32, '0').slice(-32);
  return `${hex.slice(0, 8)}-${hex.slice(8, 12)}-${hex.slice(12, 16)}-${hex.slice(16, 20)}-${hex.slice(20)}`;
}
