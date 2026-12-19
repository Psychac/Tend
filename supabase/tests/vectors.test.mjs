// The contract scenarios of sync-vectors/ (tech spec TX89), against the real
// push and pull. The same files run against FakeSyncServer in
// packages/tend_data/test/sync_vectors_test.dart, so the fake cannot drift
// from the server. The format is in sync-vectors/README.md; this follows the
// Dart runner rule for rule.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, readdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { as, freshDb, uuid } from './db.mjs';

const dir = join(dirname(fileURLToPath(import.meta.url)), '..', '..', 'sync-vectors');
const templates = JSON.parse(readFileSync(join(dir, 'templates.json'), 'utf8'));
const files = readdirSync(dir)
  .filter((f) => f.endsWith('.json') && f !== 'templates.json')
  .sort();

test('there are scenarios to run', () => assert.ok(files.length > 0));

for (const file of files) {
  const scenario = JSON.parse(readFileSync(join(dir, file), 'utf8'));
  const name = file.replace(/\.json$/, '');
  test(`${JSON.stringify(scenario.rules)} ${name}: ${scenario.title}`, () => run(scenario));
}

/** On the real server, `@name` is a UUID, the same one everywhere in a file. */
const alias = (name) => uuid(name);

async function run(scenario) {
  const db = await freshDb();
  const saved = {};
  const cursors = {};

  const resolve = (v) => {
    if (typeof v === 'string') {
      if (v.startsWith('$') && v.slice(1) in saved) return saved[v.slice(1)];
      return v.replace(/@([A-Za-z0-9_]+)/g, (_, n) => alias(n));
    }
    if (Array.isArray(v)) return v.map(resolve);
    if (v && typeof v === 'object') {
      return Object.fromEntries(Object.entries(v).map(([k, x]) => [k, resolve(x)]));
    }
    return v;
  };

  const data = (raw, id) => {
    if (raw == null) return null;
    const { $template, ...rest } = raw;
    return resolve({
      ...($template ? templates[$template] : {}),
      ...rest,
      ...($template ? { id } : {}),
    });
  };

  for (const [user, displayName] of Object.entries(scenario.profiles ?? {})) {
    await db.query('insert into profiles (id, display_name) values ($1, $2)', [
      alias(user),
      displayName,
    ]);
  }

  for (const [n, step] of scenario.steps.entries()) {
    const who = resolve(step.as);
    const at = `step ${n + 1} (${Object.keys(step).find((k) => k !== 'as')})`;

    if (step.push) {
      const changes = step.push.map((c) => {
        const id = resolve(c.id);
        return { table: c.table, id, op: c.op, data: data(c.data, id) };
      });
      let error;
      try {
        await as(db, who, (tx) => tx.query('select push($1)', [JSON.stringify(changes)]));
      } catch (e) {
        error = e;
      }
      if (step.refused == null) {
        assert.equal(error, undefined, `${at}: push refused: ${error?.code} ${error?.message}`);
      } else {
        assert.ok(error, `${at}: expected the push to be refused`);
        assert.equal(error.code, step.refused, `${at}: ${error.message}`);
        if (step.change != null) assert.equal(error.hint, `change ${step.change}`, at);
      }
    } else if (step.call) {
      const args = resolve(step.args ?? {});
      const result = await as(db, who, async (tx) => {
        switch (step.call) {
          case 'create_invite':
            return (await tx.query('select create_invite($1, $2, $3) r', [
              args.item_id,
              args.kind,
              args.goal == null ? null : JSON.stringify(args.goal),
            ])).rows[0].r;
          case 'accept_invite':
            return (await tx.query('select accept_invite($1, $2) r', [
              args.token,
              args.item_id ?? null,
            ])).rows[0].r.pairing_id;
          case 'leave_pairing':
            await tx.query('select leave_pairing($1)', [args.pairing_id]);
            return null;
          default:
            assert.fail(`${at}: unknown function ${step.call}`);
        }
      });
      if (step.save) saved[step.save] = result;
    } else if (step.pull) {
      const pulled = [];
      let cursor = step.pull === 'start' ? null : cursors[who];
      for (let pages = 0; ; pages++) {
        assert.ok(pages < 100, `${at}: pull never finished`);
        const page = await as(db, who, async (tx) =>
          (await tx.query('select pull($1) p', [cursor ?? null])).rows[0].p);
        assert.ok(!page.reset, `${at}: unexpected reset`);
        pulled.push(...page.changes);
        cursor = page.cursor;
        if (page.done) break;
      }
      cursors[who] = cursor;
      if (step.expect) check(at, pulled, resolve(step.expect));
    } else {
      assert.fail(`${at}: unknown step ${JSON.stringify(step)}`);
    }
  }
}

/** Compares what a pull returned with `expect` (see the README). */
function check(at, pulled, want) {
  const rows = {};
  const removals = [];
  for (const c of pulled) {
    if (c.remove) removals.push(c);
    else (rows[c.table] ??= {})[c.row.id] = c.row;
  }
  const ids = () => JSON.stringify(Object.fromEntries(
    Object.entries(rows).map(([t, r]) => [t, Object.keys(r)])));

  const wantRows = want.rows ?? {};
  assert.deepEqual(
    Object.keys(rows).sort(),
    Object.keys(wantRows).sort(),
    `${at}: tables with rows (got ${ids()})`,
  );
  for (const [table, list] of Object.entries(wantRows)) {
    const got = { ...rows[table] };
    assert.equal(Object.keys(got).length, list.length,
      `${at}: ${table} rows (got ${Object.keys(got)})`);
    for (const e of list) {
      const match = e.id != null ? got[e.id] : Object.values(got).find((r) => fits(r, e));
      assert.ok(match, `${at}: ${table} has no row like ${JSON.stringify(e)}`);
      for (const [k, v] of Object.entries(e)) {
        assert.ok(fitsValue(match, k, v),
          `${at}: ${table}/${match.id}.${k} is ${JSON.stringify(match[k])}, expected ${JSON.stringify(v)}`);
      }
      delete got[match.id];
    }
  }

  const wantRemovals = want.removals ?? [];
  assert.equal(removals.length, wantRemovals.length,
    `${at}: removals (got ${JSON.stringify(removals)})`);
  for (const e of wantRemovals) {
    assert.ok(
      removals.some((r) => r.table === e.table && r.id === e.id &&
        (!('item_id' in e) || r.item_id === e.item_id)),
      `${at}: no removal like ${JSON.stringify(e)} (got ${JSON.stringify(removals)})`,
    );
  }
}

const fits = (row, e) => Object.entries(e).every(([k, v]) => fitsValue(row, k, v));

function fitsValue(row, k, v) {
  if (v === '<absent>') return !(k in row);
  if (v === '<present>') return row[k] != null;
  if (typeof v === 'number') return typeof row[k] === 'number' && row[k] === v;
  const want = jsonText(v);
  if (want !== undefined && typeof row[k] === 'string') {
    return canonical(want) === canonical(jsonText(row[k]));
  }
  return k in row && JSON.stringify(row[k]) === JSON.stringify(v);
}

/** The object or list in [s] if it is JSON text, so it compares by meaning:
 *  Postgres changes key order and spacing (README). */
function jsonText(s) {
  if (typeof s !== 'string' || !/^[[{]/.test(s)) return undefined;
  try {
    return JSON.parse(s);
  } catch {
    return undefined;
  }
}

/** JSON with keys sorted at every level. */
function canonical(v) {
  if (Array.isArray(v)) return `[${v.map(canonical).join(',')}]`;
  if (v && typeof v === 'object') {
    return `{${Object.keys(v).sort().map((k) => `${JSON.stringify(k)}:${canonical(v[k])}`).join(',')}}`;
  }
  return JSON.stringify(v);
}
