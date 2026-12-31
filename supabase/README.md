# Tend server

The server side of Tend: Postgres tables, rules and functions for Supabase.

Sync is Tend's own `push` and `pull` functions; there is nothing else to host. The design is in the [tech spec](../docs/tend-tech-spec.md), sections 5 and 9, and the status in [delivery](../docs/tend-delivery.md).

**Every migration here has run on the hosted project, so none is ever edited.** A schema change is a new migration file.

## Files

| File | What it holds |
| ---- | ------------- |
| `migrations/20261207000100_core_tables.sql` | The v0.1 tables with Postgres types (tech spec 4.3) |
| `migrations/20261207000200_social_tables.sql` | Profiles, item members, pairings, pairing members, invites, and the derived `item_access` table |
| `migrations/20261207000300_rules.sql` | Triggers (append-only, void, pause end, idempotency, fixed identity), derived access (refreshed by changing only what differs), the functions the app calls, row-level security and grants |
| `migrations/20261207000500_push_pull.sql` | `push` and `pull`, and how rows travel: JSON as text, instants as TX14 text |
| `migrations/20261207000400_sync.sql` | Change tracking for sync: `sync_xid` on every synced table, `sync_removals` and its triggers, and the 90-day pruning with `sync_retention` (tech spec 9.4) |
| `migrations/20261223000100_cheers_and_push.sql` | The `cheers` table and its rules (SO11, TX29a), cheers in `push` and `pull`, and the push trigger: `push_settings` and `queue_push`, through `pg_net` (TX45a) |
| `migrations/20261226000100_shared_push.sql` | v0.3: a shared entry on a Shared item wakes its other members (TX45). Run on the hosted project by 30 Dec 2026 |
| `migrations/20261227000100_own_reminders.sql` | v0.3: each person's reminders on a Shared item are their own, and joining copies the inviter's (TX90). Run on the hosted project by 30 Dec 2026. Safe with 0.2.0 phones |
| `migrations/20261228000100_removal_retention.sql` | The daily job, through `pg_cron`, that forgets removals older than 90 days (tech spec 9.4, v0.2 step 13). Run on the hosted project 28 Dec 2026; see "Removal retention" below. Independent of the app version |
| `migrations/20261229000100_entry_line.sql` | v1.x: the server keeps which line of an alternating list an entry was for. Run on the hosted project by 30 Dec 2026 |
| `migrations/20261230000100_invite_turns.sql` | v1.x: `invite_preview` also says whether the item is taken in turns (SO3). Run on the hosted project 30 Dec 2026 |
| `migrations/20261231000100_pair_again.sql` | v1.x: once a pair ends, either copy can be used for Together again (SO10). **Not run on the hosted project yet.** Safe to run twice, and at any time |
| `migrations/20261231000200_shared_pause_and_week.sql` | v1.x: a pause on a Shared item is for everyone on it (L2c), and members are sent the creator's week start (SC1a). **Not run on the hosted project yet.** Safe to run twice, and at any time |
| `functions/push/index.ts` | The Edge Function that sends an FCM "sync now" message to one phone (TX45, TX45a) |

The migrations are plain SQL, run in file-name order. They use `auth.uid()`, which Supabase provides (hosted or self-hosted); nothing else is Supabase-only. Push uses `pg_net` where it exists and is skipped where it does not, so sync works without it. The retention job does the same with `pg_cron`.

## Tests

`tests/` runs the migrations on real Postgres in [PGlite](https://pglite.dev) (Postgres compiled to WebAssembly, in Node) and tests them as signed-in users (tech spec TX88). It needs Node 20 or later and nothing else: no Docker, no Supabase.

```sh
cd supabase/tests
npm ci      # once
npm test
```

`tool/check.sh` runs them too. The files: `rls.test.mjs` (who reads and writes what, table by table), `rules.test.mjs` (the triggers and the functions the app calls), `sync.test.mjs` (change tracking), `push_pull.test.mjs`, `cheers_push.test.mjs` (cheers, and when a push is asked for, with `pg_net` stubbed), `push_function.test.mjs` (the Edge Function against a fake Google), `retention.test.mjs` (the daily pruning job, with `pg_cron` stubbed), and `vectors.test.mjs` (the contract scenarios in `sync-vectors/`). `fixtures.mjs` builds a small world: an owner, a Shared member, a Together partner and a stranger.

Each test gets a fresh database; `as(db, uid, fn)` runs `fn` in one transaction as that user, through the `authenticated` role, so RLS and the grants apply. `db.mjs` stands in for what Supabase adds (its roles and `auth.uid()`).

## Setting up a project (dev first)

1. Create a Supabase project. Note its URL and anon (publishable) key.
2. **Sign-in by code, not link.** Supabase lets you edit the email templates only once custom SMTP is set up (found 22 Dec 2026), so do item 3 first. Then Authentication, then Email templates: put `{{ .Token }}` in **both** the "Magic link or OTP" and the "Confirm sign up" templates, for example `<p>Your Tend code: {{ .Token }}</p>`, and remove the link from both (a link left in still signs people in). The app takes a code of 6 to 10 digits; Supabase's default length is now 8 (found 22 Dec 2026).
3. **Email delivery: custom SMTP (required).** Without it the templates cannot be edited, and the built-in email reaches only the organization's team, 2 emails an hour. With no domain of your own, use a Gmail account: a Google app password (2-Step Verification on), host `smtp.gmail.com`, port 587, the Gmail address as sender and username, the app password only in the Supabase SMTP settings. With a domain, Resend or Brevo. Custom SMTP reaches anyone, 30 emails an hour by default (Authentication, then Rate Limits). Per person, a new code can be requested once every 60 seconds; codes last 1 hour.
4. Run the migrations in order, in the SQL editor or with `supabase db push`.
5. Put the Supabase URL and its anon key in the app's env file (TX63). Never commit the service-role key.
6. **Free-plan pause.** A free project pauses after a week without activity; sync then stops until someone presses Restore in the dashboard. Daily use keeps it awake; in quiet weeks, open the app or the dashboard.

**Free-plan limits that matter (checked 21 Dec 2026):** 2 active projects, 500 MB database, 5 GB egress, 50,000 monthly users, 500,000 Edge Function calls a month (256 MB, 2 s CPU per call, 150 s wall clock). A free Edge Function cannot serve HTML (it is sent as plain text without a paid custom domain), so the invite page needs a static host.

## Push (step 21)

A cheer, or a partner's shared entry on a Together item, makes the database ask the `push` Edge Function to wake the other phone (TX45a). The message only says "sync now" (TX45); the phone pulls and shows what arrived. Set up once per project, all in the dashboard:

1. **Run the migration** `20261223000100_cheers_and_push.sql` in the SQL editor. It turns on `pg_net`.
2. **Make the shared secret**, in the SQL editor, replacing `<ref>` with the project's ref:
   ```sql
   insert into push_settings (function_url, secret) values (
     'https://<ref>.supabase.co/functions/v1/push',
     replace(gen_random_uuid()::text, '-', '') || replace(gen_random_uuid()::text, '-', ''));
   select secret from push_settings;
   ```
   Copy the secret it shows straight into the next step; it never goes in the repo or a chat.
3. **Secrets** (Edge Functions, then Secrets): `PUSH_SECRET`, the value from step 2, and `FCM_SERVICE_ACCOUNT`, the whole Firebase service-account JSON (Firebase, Project settings, Service accounts; kept outside the repo, next to the release key).
4. **Deploy the function** (Edge Functions, Deploy a new function, Via editor): name it `push` and paste `functions/push/index.ts`. Then, in its details, turn **Verify JWT off**: the database sends `PUSH_SECRET` instead of a user's token.
5. **Check:** after a cheer or a partner's entry, Edge Functions, `push`, Logs shows a 200; the database's side is in `net._http_response`.

The app registers its FCM token in `profiles.push_token` at every start while signed in; a person without one gets no push and still syncs at start, on resume and every 2 minutes in the foreground.

## Removal retention (step 13)

A removed row leaves a line in `sync_removals` so every phone hears of it. A daily job forgets lines older than 90 days; a phone away for longer pulls everything afresh (tech spec 9.4). Once per project:

1. **Run the migration** `20261228000100_removal_retention.sql` in the SQL editor. It turns on `pg_cron` and schedules the job for 21:30 UTC (03:00 in India).
2. **Check it is there.** This should return one row, with `active` true:
   ```sql
   select jobname, schedule, active from cron.job where jobname = 'tend-prune-sync-removals';
   ```
3. **Check it ran**, the next day. `status` should be `succeeded`:
   ```sql
   select d.status, d.return_message, d.start_time
   from cron.job_run_details d join cron.job j using (jobid)
   where j.jobname = 'tend-prune-sync-removals' order by d.start_time desc limit 5;
   ```

A paused free project runs no jobs; the next run after it wakes catches up.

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
| `invite_preview(token)` | Anyone with the token, signed in or not | State (`open`, `used`, `expired`, `own`, `unknown`), inviter's name, the item, its schedule, the goal, and whether it is taken in turns |
| `push(changes)` | Anyone signed in, as themselves (RLS applies) | Applies one local transaction's changes, all or none (tech spec 9.3). A refusal names its change in the hint, `change <n>` |
| `pull(cursor, limit)` | Anyone signed in | The next page of what changed for them since `cursor` (null: everything), with the privacy rules applied (tech spec 9.4) |
| `accept_invite(token, item_id)` | The invited person | Joins the pairing with their copy, or the Shared item |
| `leave_pairing(pairing_id)` | A member | Ends the pairing; both copies become just-me and keep their history (SO10) |
| `leave_item(item_id)` | A Shared member | Leaves; the creator purges instead (L3) |
| `purge_item(item_id)` | The creator | Deletes the item and all its rows (L3, TX23) |

## How it is tested

The migrations and functions run in PGlite (`npm test`, and in `tool/check.sh`), where `tests/db.mjs` stands in for Supabase's own roles and `auth` schema. New migrations are pasted into the hosted project's SQL editor in file-name order. What only two real phones can show is in the [phone checklist](../docs/tend-phone-checklist.md).
