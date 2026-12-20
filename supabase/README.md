# Tend server (v0.2 and later)

The server side of Tend: Postgres tables, rules and functions for Supabase.

> **18 Dec 2026: no PowerSync.** Sync is Tend's own `push` and `pull` functions (tech spec section 9); there is nothing else to host. The design is in [tech spec](../docs/tend-tech-spec.md) sections 5 and 9; the build status is in [delivery](../docs/tend-delivery.md) section 8.
>
> **No database has run these files yet**, so they are edited in place rather than followed by new migration files. That changes once the dev project exists (delivery step 20): from then on, every change is a new file.

## Files

| File | What it holds |
| ---- | ------------- |
| `migrations/20261207000100_core_tables.sql` | The v0.1 tables with Postgres types (tech spec 4.3) |
| `migrations/20261207000200_social_tables.sql` | Profiles, item members, pairings, pairing members, invites, and the derived `item_access` table |
| `migrations/20261207000300_rules.sql` | Triggers (append-only, void, pause end, idempotency, fixed identity), derived access (refreshed by changing only what differs), the functions the app calls, row-level security and grants |
| `migrations/20261207000500_push_pull.sql` | `push` and `pull`, and how rows travel: JSON as text, instants as TX14 text |
| `migrations/20261207000400_sync.sql` | Change tracking for sync: `sync_xid` on every synced table, `sync_removals` and its triggers, and the 90-day pruning with `sync_retention` (tech spec 9.4) |

The migrations are plain SQL, run in file-name order. They use `auth.uid()`, which Supabase provides (hosted or self-hosted); nothing else is Supabase-only.

## Tests

`tests/` runs the migrations on real Postgres in [PGlite](https://pglite.dev) (Postgres compiled to WebAssembly, in Node) and tests them as signed-in users (tech spec TX88). It needs Node 20 or later and nothing else: no Docker, no Supabase.

```sh
cd supabase/tests
npm ci      # once
npm test
```

`tool/check.sh` runs them too. The files: `rls.test.mjs` (who reads and writes what, table by table), `rules.test.mjs` (the triggers and the functions the app calls), `sync.test.mjs` (change tracking), `push_pull.test.mjs`, and `vectors.test.mjs` (the contract scenarios in `sync-vectors/`). `fixtures.mjs` builds a small world: an owner, a Shared member, a Together partner and a stranger.

Each test gets a fresh database; `as(db, uid, fn)` runs `fn` in one transaction as that user, through the `authenticated` role, so RLS and the grants apply. `db.mjs` stands in for what Supabase adds (its roles and `auth.uid()`).

## Setting up a project (dev first)

1. Create a Supabase project. Turn on email sign-in with a one-time code (Authentication, then Email: send a code rather than a link).
2. Run the migrations in order, in the SQL editor or with `supabase db push`.
3. Put the Supabase URL and its anon key in the app's env file (TX63). Never commit the service-role key.

## Rules for the app's upload code

The app's outbox uploads local changes through `push`, one local transaction per call (tech spec 9.3). The server expects:

- **Append-only tables** (`entries`, `item_versions`, `item_events`, `occurrence_overrides`): upload a PUT as a plain insert. Never upsert; an update is refused. A repeated entry (same `id` or `idempotency_key`) is silently skipped.
- **An item before anything that refers to it.** Rows on an item are accepted only once the item is on the server. The queue keeps the order of local writes, so this holds as long as an item is saved before its version.
- **Purge** calls `purge_item(item_id)` rather than uploading each delete.
- **Leaving, invites and joining** go through `create_invite`, `invite_preview`, `accept_invite`, `leave_pairing` and `leave_item`, never by writing the membership tables.
- **Together join order:** the invited person's app creates its own copy of the item, waits for it to upload, then calls `accept_invite(token, copy_id)`.

## Functions

| Function | Who | Does |
| -------- | --- | ---- |
| `create_invite(item_id, kind, goal)` | The item's creator | Makes a 7-day invite; for `together`, starts the pairing with the goal; sets the item's mode. Returns the token |
| `invite_preview(token)` | Anyone with the token, signed in or not | State (`open`, `used`, `expired`, `own`, `unknown`), inviter's name, the item, its schedule and the goal |
| `push(changes)` | Anyone signed in, as themselves (RLS applies) | Applies one local transaction's changes, all or none (tech spec 9.3). A refusal names its change in the hint, `change <n>` |
| `pull(cursor, limit)` | Anyone signed in | The next page of what changed for them since `cursor` (null: everything), with the privacy rules applied (tech spec 9.4) |
| `accept_invite(token, item_id)` | The invited person | Joins the pairing with their copy, or the Shared item |
| `leave_pairing(pairing_id)` | A member | Ends the pairing; both copies become just-me and keep their history (SO10) |
| `leave_item(item_id)` | A Shared member | Leaves; the creator purges instead (L3) |
| `purge_item(item_id)` | The creator | Deletes the item and all its rows (L3, TX23) |

## Not tested yet

No Postgres is available on the office PC, so these files have not been run. Run them first against a local Postgres or a dev project, before the sync spike.
