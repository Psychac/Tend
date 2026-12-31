# Tend technical specification

The target technical design for Tend: constraints, stack, architecture, data model and schema, sync, notifications, security, build and testing.

- **Behaviour** (what is computed and why) is [tend-domain-spec.md](tend-domain-spec.md). This document never redefines it; it says how to build it. If they disagree, the domain spec wins on behaviour and this one wins on implementation.
- **Scope** is [tend-product.md](tend-product.md), **screens** are [tend-ux-spec.md](tend-ux-spec.md), **stages and status** are [tend-delivery.md](tend-delivery.md).
- This is a **target-state** spec. It describes what the system must be, not what has been built; progress is tracked only in the delivery doc.

Rules in this document have IDs (`[TX1]`) so they can be tested and cited. Domain rule IDs (`[E3]`, `[SY2]`) are cited, not restated. Decisions carry a status: **Decided**, **Assumed** (build it, keep it easy to change) or **Open**. All decisions are listed in section 15.

What changed when is in git history and [tend-build-log.md](tend-build-log.md).

---

## 1. Constraints and goals

**Product constraints that shape the design**

| Constraint                                          | Consequence                                                  |
| --------------------------------------------------- | ------------------------------------------------------------ |
| Solo use needs no network or account, ever          | Local database is the primary store; sync is an add-on       |
| Reminders must fire offline with the app closed     | The OS schedules them; the app plans them (section 8)        |
| One-tap done from notification and widget           | Writes must work from a background isolate without the UI    |
| History is never silently rewritten (domain X1, X5) | Append-only storage, enforced on device and server           |
| Results must be reproducible (domain X7, E10)       | Deterministic pure domain; no clock, locale or I/O inside it |
| Everything configurable (domain X8)                 | Settings are data, versioned with the item or per user       |
| Two-person trial first, then anyone                 | Cheap to run; no per-user server logic beyond sync           |

**Non-functional targets** (measure in the stack spike, section 13)

| Target                         | Budget                                                      |
| ------------------------------ | ----------------------------------------------------------- |
| Cold start to a usable Today   | Under 1.5 s on a mid-range Android phone                    |
| Today recompute after a write  | Under 50 ms for 300 items and 50,000 entries                |
| Mark done (tap to persisted)   | Under 100 ms, with no network                               |
| Notification Done (app killed) | Entry persisted without opening the UI                      |
| Battery                        | No wake-ups beyond scheduled alarms and one periodic worker |
| APK size                       | Under 40 MB                                                 |

## 2. Stack

| Concern            | Choice                                                                                                                                                                  | Status                                  |
| ------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------- |
| App                | **Flutter (Dart)**, Android only in v1                                                                                                                                  | Decided                                 |
| Domain             | Pure Dart package, no Flutter imports                                                                                                                                   | Decided                                 |
| Local database     | SQLite through **`sqlite_async`** (with the `sqlite3` package's bundled SQLite), from v0.2. v0.1 used PowerSync's Flutter SDK local-only; its data is moved once (TX87) | Decided 18 Dec 2026                     |
| Backend (v0.2+)    | **Supabase** only (Postgres, Auth). Sync is our own push and pull (section 9); no sync service                                                                          | Decided 18 Dec 2026                     |
| Local reminders    | `flutter_local_notifications` with a Done action                                                                                                                        | Assumed                                 |
| Background work    | Android WorkManager (via `workmanager`) for the periodic top-up and sync                                                                                                | Assumed                                 |
| Server push        | Firebase Cloud Messaging (`firebase_messaging`)                                                                                                                         | Assumed                                 |
| Home-screen widget | `home_widget` plus Kotlin                                                                                                                                               | Assumed; a Should, never blocks a stage |
| State management   | Riverpod                                                                                                                                                                | Assumed                                 |
| Time zones         | `timezone` package (IANA database)                                                                                                                                      | Decided                                 |
| Secure storage     | `flutter_secure_storage` (Android Keystore) for tokens                                                                                                                  | Assumed                                 |
| IDs                | UUID v4 generated on device                                                                                                                                             | Decided                                 |

**Why Flutter.** One codebase for Android now and iOS and PC later; strong local-notification and SQLite support. Expo was dropped because the model rewrite makes reuse of the old TypeScript domain worthless.

| Option considered   | Why not chosen (for now)                                                     |
| ------------------- | ---------------------------------------------------------------------------- |
| PWA                 | No widgets, weak iOS push, no offline reminders while closed, no health data |
| Expo (React Native) | See above                                                                    |
| Capacitor           | UI is being redesigned; PowerSync support newer                              |
| Tauri               | Mobile ecosystem younger; PowerSync alpha                                    |

The earlier TypeScript web app (`packages/domain`, `application`, `contracts`, `infrastructure`, `apps/web`) is outside v1. It was removed from the v1 branch on 30 Nov 2026 (it remains on `main` and in history), is not ported, and is not a behaviour reference.

## 3. Architecture

### 3.1 Layers and packages

```
app/                       Flutter app: screens, state, notifications, widget
  └── depends on
packages/tend_data/        Dart package: schema, repositories, outbox, sync engine, caches
  └── depends on
packages/tend_domain/      Pure Dart: model, scheduling, evaluation, views, planning
packages/tend_engagement/  (later) optional gamification; reads entries only
```

- [TX1] Dependencies point **inward only**. `tend_domain` imports nothing from Flutter, the database, the network or the platform. Its tests run with plain `dart test`.
- [TX2] The domain defines the repository **interfaces** it needs (read definitions and entries, append entries); `tend_data` implements them. The app talks to repositories and use cases, never to SQL.
- [TX3] `tend_engagement` is a separate package so layers 1 to 3 build without it (domain A1). It subscribes to entry events and derived results and never writes entries or definitions.
- [TX67] **The look lives in one place.** Every colour, type size, spacing step, radius and duration the app uses comes from `app/lib/ui/kit/tokens.dart`, which mirrors UX spec section 8. The palette keys (domain AP1) map to drawn values only there, and the icon keys only in `item_icon_paths.dart` beside it; `app/tool/widget_icons.dart` makes the Android widget's copies from that file. Screens follow the design files in `docs/design/screens/` (UX spec section 9); when a design file and a screen disagree, change the screen, or change the design file first and then the screen.

### 3.2 `tend_domain` modules

One module per concern in the domain spec; each is pure functions plus value types.

| Module      | Responsibility                                                                                   | Domain spec |
| ----------- | ------------------------------------------------------------------------------------------------ | ----------- |
| `core`      | `LocalDate`, ids, `Clock` interface, settings resolution (ST1)                                   | 4.5, 4.6    |
| `model`     | Item, version, schedule, track, target, policy, entry, pause, override, sub-item, meter, session | 4 to 6, 9   |
| `validate`  | Validity rules for definitions and writes (one function, used by UI and importer)                | 5.2, 6, 7   |
| `schedule`  | Occurrence generation for every schedule kind                                                    | 6           |
| `measure`   | Day and period progress folds (`add`, `set`, `complete`, `reading`)                              | 5.2         |
| `evaluate`  | Period result, streak, strength, severity, profile derivation                                    | 7, 4.3      |
| `views`     | Today, Everything, status line, display adaptation, year grid, review                            | 11          |
| `analytics` | Completion rate, averages, distributions, focus time                                             | 11.4        |
| `planning`  | Reminder planner, calendar projection                                                            | 10          |
| `social`    | Turns, group results, pairing progress, fairness                                                 | 12          |
| `export`    | Export and import format                                                                         | 13.2        |
| `presets`   | Preset catalogue (data)                                                                          | 11.2        |

Writes are also pure: `intent + context -> entries to append` (for example `markDone(item, today, now, deviceId)` resolves `forPeriod`, `occurredOn` (T1) and the idempotency key, and returns the entry). Repositories only persist.

### 3.3 The evaluation contract

- [TX4] The single entry point is a pure function:

```
Evaluation evaluate({
  required List<ItemDefinition> items,   // items with all versions, pauses, overrides, sub-items
  required EntryLog entries,             // effective view built from the append-only entries
  required Settings settings,            // already resolved per ST1
  required LocalDate today,
  Instant? asOf,                         // E10: ignore entries recorded after this
})
```

- [TX5] **Determinism.** No `DateTime.now()`, randomness, locale, platform time zone or I/O inside `tend_domain`. Time arrives as `Clock`, `today` and `asOf`. The same inputs give identical results on any device (X7).
- [TX6] **Ordering.** Entries are ordered `(recordedAt, id)` everywhere (SY6; the device stopped breaking ties in v0.3, fix list SH1, since `shared_entries` leaves it out). Server receive time is never an input.
- [TX7] Results are values; the UI never recomputes domain logic. Display strings come from `views`, which already follow the plain-words rules in the UX spec.

### 3.4 Data flow

```
UI intent -> use case (domain write fn) -> repository.append(entry)
                                              │
local DB watch query fires  <──────────────────┘   (also fires on sync arrivals)
        │
        v
 EvaluationService (reads items + entries) -> evaluate(...) -> view models -> UI
                                                      │
                                                      └-> cache writes (rebuildable)
```

- [TX8] State is **derived from the database**, not held in memory as a second source of truth. UI state holds only transient things (selected tab, open sheet, draft form).
- [TX9] Evaluation runs on the main isolate while a recompute stays under about 8 ms, and moves to a background isolate (`Isolate.run`) above that. The threshold is decided from spike measurements.
- [TX10] A day-rollover timer (at the next `dayStartHour` in the device zone) and app-resume both force a recompute, so Today never shows yesterday.

## 4. Data model and storage

### 4.1 Principles

- [TX11] **Two kinds of data.** _Judgement-affecting_ data (schedule, tracks, targets, policy, anything that changes how a period is judged) lives in **append-only versions** (domain V1 to V3). _Presentational_ metadata (name, notes, category, tags, reminders, colour) is mutable, last-write-wins, and never changes a past result.
- [TX12] **Append-only tables** are never updated or deleted by normal operation: `entries`, `item_versions`, `occurrence_overrides`, `item_events`. The only exceptions are the user's explicit purge (domain L3), the one-time local-to-account id rewrite (section 9.3), a pulled entry replacing a local one with the same idempotency key, which rewrites the `voids` and `supersedes` that named it (section 9.4), and the one-time device-id migration that rewrites old entries' `device_id` (data migration 2). Queued uploads in `sync_outbox` are rewritten with them (`rewriteQueuedEntries`).
- [TX13] **Derived data is never source of truth.** Caches are local-only, keyed by a content watermark, and may be dropped and rebuilt at any time (domain AN1, AN2).
- [TX14] **Dates and instants.** A date is text `YYYY-MM-DD` (a `LocalDate`, never converted by zone). An instant is ISO-8601 UTC text with millisecond precision and a `Z` suffix (`2026-11-19T08:30:00.123Z`), so text order equals time order. Postgres stores `date` and `timestamptz`; the round trip is checked in the sync spike.
- [TX15] **IDs** are UUID v4 text generated on the device. Rows never need server-assigned ids.
- [TX16] **Booleans** are integer 0 or 1; **JSON** is text; **amounts** are real. Client columns are only text, integer and real, so a row travels as JSON without conversion. Local tables are **STRICT** (SQLite refuses a value of the wrong type), and columns are **NOT NULL** unless the domain leaves them empty, as on the server. `entries.idempotency_key` has a real unique index, behind the store's own check (TX32).
- [TX17] **Integrity is enforced in code, not by foreign keys**, because pulled rows from other people can arrive before what they point at, and a purge removes rows on several phones at different times. `tend_domain.validate` runs before every write; repositories reject writes that fail it; the server re-checks the rules that matter (section 5).
- [TX18] **Reserved tables** (features not yet shipped) are named here but not created until their stage. Adding a column or table never needs a hand-written migration (TX21); semantic changes use the data-migration step in 4.5.

### 4.2 Table inventory

`Stage` is when the table is first created. `Mutability`: **append** (insert only), **LWW** (last write wins), **set-once** (a field may go from null to a value once), **cache** (local-only, rebuildable).

| Table                                 | Holds                                                  | Domain        | Mutability              | Stage     |
| ------------------------------------- | ------------------------------------------------------ | ------------- | ----------------------- | --------- |
| `items`                               | Identity and presentational metadata                   | 4.1           | LWW (metadata only)     | v0.1      |
| `item_versions`                       | Schedule, tracks, targets, policy, kind-specific data  | 4.2           | append                  | v0.1      |
| `entries`                             | Everything the person did                              | 5.1, 5.2      | append                  | v0.1      |
| `item_events`                         | Archive, restore, goal status changes                  | 4.4, PG5      | append                  | v0.1      |
| `pauses`                              | Pause ranges, per item or all items                    | L2            | end-earlier (`to_date`) | v0.1      |
| `occurrence_overrides`                | Move one occurrence                                    | 6.5           | append                  | v0.1      |
| `settings`                            | User-level settings, key and value                     | 4.5, 4.6      | LWW per key             | v0.1      |
| `categories`, `tags`, `item_tags`     | Organization                                           | 4.1           | LWW                     | v0.1      |
| `reminders`                           | Reminder rules                                         | 10.1          | LWW                     | v0.1      |
| `period_cache`                        | Cached period results                                  | AN1           | cache                   | v0.1      |
| `local_state`                         | Device id, schema version, sync cursor                 | n/a           | local-only              | v0.1      |
| `scheduled_notifications`             | What the OS currently has scheduled (reconcile source) | 10.1          | local-only              | v0.1      |
| `sub_items`                           | Checklist items, routine items, milestones             | 5.7, 8.4, 8.5 | LWW with soft-remove    | v2        |
| `meters`                              | Usage meters                                           | 6.2           | LWW                     | v2        |
| `timer_sessions`                      | Timers and focus sessions                              | 9             | LWW (single writer)     | v2        |
| `calendar_blocks`                     | Planned time blocks                                    | 10.2          | LWW                     | v2        |
| `profiles`, `item_members`, `invites` | People and membership                                  | 12            | LWW                     | v0.2      |
| `pairings`, `pairing_members`         | Together links                                         | 12.3          | LWW                     | v0.2      |
| `cheers`                              | Cheers between pairing members                         | SO11          | append                  | v0.2      |
| `metric_cache`                        | Analytics snapshots                                    | AN1           | cache                   | v2        |
| `ledger`, `rewards`, `achievements`   | Engagement                                             | 14            | append / LWW            | extension |

### 4.3 Core table columns

Types are shown as Postgres types on the server; on the client every id, date, instant and enum is `text`, and numbers are `integer` or `real`.

**`items`**

| Column          | Type        | Notes                                               |
| --------------- | ----------- | --------------------------------------------------- |
| `id`            | uuid        |                                                     |
| `structure`     | text        | `simple`, `routine`, `goal`; fixed at creation (U1) |
| `name`, `notes` | text        | metadata                                            |
| `category_id`   | uuid null   |                                                     |
| `colour`        | text        | palette key (domain AP1); unknown keys kept (AP3)   |
| `icon`          | text        | icon key (domain AP1); unknown keys kept (AP3)      |
| `timezone`      | text        | IANA name, fixed at creation (T5)                   |
| `mode`          | text        | `just_me`, `shared`, `together` (12.1)              |
| `created_by`    | uuid        | user id                                             |
| `created_at`    | timestamptz |                                                     |
| `preset_id`     | text null   |                                                     |

There is no `archived_at`: archive state is derived from `item_events` so the archived intervals are known (4.4).

**`item_versions`** (immutable)

| Column                     | Type       | Notes                                                                                |
| -------------------------- | ---------- | ------------------------------------------------------------------------------------ |
| `id`                       | uuid       |                                                                                      |
| `item_id`                  | uuid       |                                                                                      |
| `effective_from`           | date       | V1 to V3                                                                             |
| `schedule`                 | jsonb      | `Schedule` union (5.1), including modifiers and slots                                |
| `tracks`                   | jsonb      | `Track[]` (4.3): measurement, target, input method, minimum target                   |
| `policy`                   | jsonb      | behaviour policy, partial policy, grace, miss tolerance, switches (U3), consequences |
| `extra`                    | jsonb null | kind-specific: task rules, chore interval, goal metric and links                     |
| `created_at`, `created_by` |            |                                                                                      |

JSON shapes are defined by the domain spec types and validated by `tend_domain.validate`; the database does not query inside them.

**`entries`** (append-only)

| Column                         | Type             | Notes                                                           |
| ------------------------------ | ---------------- | --------------------------------------------------------------- |
| `id`                           | uuid             |                                                                 |
| `item_id`                      | uuid             |                                                                 |
| `user_id`                      | uuid             | writer                                                          |
| `device_id`                    | uuid             | which device wrote it (not a tie-break since SH1)              |
| `track_id`                     | text null        |                                                                 |
| `sub_item_id`                  | uuid null        | checklist, routine item or milestone                            |
| `meter_id`                     | uuid null        | for `reading`                                                   |
| `op`                           | text             | `add set reading complete skip fail snooze cancel trigger void` |
| `amount`                       | double null      | in the track's unit, or the rating                              |
| `occurred_on`                  | date             | tracking date (T1), computed once at write                      |
| `occurred_at`                  | timestamptz null | if a time of day is known                                       |
| `recorded_at`                  | timestamptz      | when written                                                    |
| `tz`                           | text             | writer's device zone, display only                              |
| `source`                       | text             | `manual increment timer calendar import integration`            |
| `for_period`                   | date null        | FP1                                                             |
| `level`                        | text null        | `full` or `minimum`                                             |
| `slot`                         | text null        | 5.4                                                             |
| `line_id`                      | text null        | domain VR7: the line of a list it was for                       |
| `visibility`                   | text             | `private` (default) or `shared` (PV1)                           |
| `voids`, `supersedes`          | uuid null        | E5, E6                                                          |
| `timer_session_id`, `block_id` | uuid null        | refs                                                            |
| `idempotency_key`              | text             | unique (E8)                                                     |
| `note`                         | text null        | private unless shared                                           |
| `performed_by`                 | text null        | CH3: who did it, free text ("the plumber"); display only        |
| `duration_seconds`             | integer null     | CH3: how long it took; never counts toward a target             |
| `cost`                         | double null      | CH3: what it cost; zero or more; private, like `note` (PV1)     |

**`item_events`** (append-only): `id`, `item_id`, `kind` (`archive restore achieved abandoned paused resumed`), `on_date`, `recorded_at`, `user_id`. Archived intervals come from consecutive `archive` and `restore` events; periods closed during one are `skipped(archived)` (L1).

**`pauses`**: `id`, `item_id` (null means all items), `from_date`, `to_date` (null while open), `created_at`, `created_by`. `to_date` may only move **earlier** (domain spec L4): from null to a date, or from a date to an earlier one; a later end is ignored, so ends from two devices settle on the earliest.

**`occurrence_overrides`**: `id`, `item_id`, `original_period_start`, `action` (`move`), `new_date`, `created_at`, `created_by`.

**`settings`**: `user_id`, `key`, `value` (json text), `updated_at`. Primary key `(user_id, key)`. Keys are the names in domain spec 4.6.

### 4.4 Derived state that needs history

- **Archive state** of an item = the latest `archive` or `restore` event.
- **Pause coverage** of a period = any `pauses` row whose range includes the period's last day (L2).
- **Effective entries** = entries minus those named by a `void` entry (E5). Built once per recompute by the repository as an `EntryLog`.
- **Current profile and switches** come from the version in effect (4.3, U2).
- **Meters**: the latest effective `reading` for a meter by `(occurred_on, recorded_at)`.

### 4.5 Indexes, caches and migrations

**Indexes (local and server):** `entries(item_id, occurred_on)`, `entries(item_id, recorded_at)`, `entries(user_id, recorded_at)`, unique `entries(idempotency_key)`, `entries(voids)`, `item_versions(item_id, effective_from)`, `item_events(item_id, recorded_at)`, `pauses(item_id)`, `items(created_by)`.

**Caches**

- [TX19] `period_cache(item_id, version_id, period_start, watermark, result)`. The `watermark` is computed from the content: `count(entries) || max(recorded_at) || max(id)` for the item (with `voids` folded in), so no triggers are needed and a sync arrival invalidates correctly.
- [TX20] Only **closed** periods are cached. Open and upcoming periods are always computed. A cache miss recomputes; a corrupt cache is dropped on start.

**Migrations**

- [TX21] The client schema is declared once in Dart (`tendSchema`, in `tend_data`'s own table and column types). At open, a **schema step** creates missing tables and indexes and adds missing columns (`ALTER TABLE ... ADD COLUMN`), comparing the declaration with `PRAGMA table_info`; it never drops or renames. `local_state.schema_version` records the app's data version; a **data migration** (an ordered list of Dart functions, run once at startup inside a transaction) handles renames and semantic changes. Each migration is tested against a fixture of the previous version's data.
- [TX22] Entries and versions written by older app versions must remain readable by newer ones. New optional columns default sensibly; unknown enum values are preserved and shown as "unsupported" rather than dropped.
- [TX87] **The one-time move from v0.1.** v0.1 kept its data in a PowerSync database (`tend.db`); v0.2 uses a plain SQLite file (`tend.sqlite`). Every entry point (the app, a reminder's Done, the top-up task, a push) opens the database through one function (`SqliteStore.open`). Right after the schema step, in one write transaction on the new file (so only one isolate ever does it), if there is no `moved_from_v01` mark and `tend.db` exists, it reads the old file through PowerSync's own views, never its internal tables, copies every table, `local_state` included (so the device id is kept), checks the row counts and sets the mark; then the old file is renamed to `tend.db.v01`. All of this happens before the device id is read and before anything else runs. `period_cache` is not copied: it is a cache, rebuilt from the rows (TX13). The move is skipped, and the old file left alone, if the new file already holds the person's things, so the two are never mixed. If any step fails, nothing is deleted or half copied, the app shows that it could not read the data and writes nothing, and its Try again (or the next start) runs the move again. A failed rename is tried again at the next start.
  - **No PowerSync library (decided 21 Dec 2026).** PowerSync keeps each table as JSON rows in `ps_data__<table>` (`ps_data_local__<table>` for local-only ones) and stores a view per table that reads each column with `json_extract`. The views are ordinary SQL in the file, so the app's own SQLite reads them; the `powersync` package is not needed in v0.2 at all. The test fixture is a real v0.1.0 database, written by v0.1.0's own controller and store over powersync 2.6.3 (`tool/v01_fixture/make.sh`).
  - **Removing the old file (0.3.0).** A start that finds the move already done by an earlier one deletes `tend.db.v01` (and its write-ahead log), so a phone that goes straight from 0.1.0 to 0.3.0 keeps it for one start. Without the mark of the move it is left alone. Erasing the phone (TX86) deletes the v0.1 files as well.

### 4.6 Delete and purge

- [TX23] Archive is a soft state (`item_events`). Purge (L3) deletes an item and all its rows in one transaction, after explicit confirmation. On shared items only the creator may purge (L3, 12.2); other members leave (`item_members.left_at`).
- [TX24] A purge is the only operation that deletes entries. It is recorded locally in an audit line (no content) so a restored backup is not mistaken for corruption.

## 5. Server schema (Postgres, v0.2+)

The server holds the same tables with Postgres types, plus membership and pairing tables, plus the sync columns and tables of 9.4 (`sync_xid`, `sync_removals`). Server logic stays in **plain Postgres** (tables, RLS, functions, triggers, and the `push` and `pull` functions); nothing that exists only on hosted Supabase except `auth.uid()`, which self-hosted Supabase also has. The exceptions are sending push (TX45a) and scheduling the retention job (9.4), and sync works without either.

**Membership and social tables**

| Table             | Columns                                                                                           |
| ----------------- | ------------------------------------------------------------------------------------------------- |
| `profiles`        | `id` (auth user id), `display_name`, `push_token`, `created_at`                                   |
| `item_members`    | `item_id`, `user_id`, `role` (`creator`, `member`), `joined_at`, `left_at`                        |
| `pairings`        | `id`, `style` (`collaborate`, `compete`), `goal` json, `round` json, `created_at`                 |
| `pairing_members` | `pairing_id`, `user_id`, `item_id`, `joined_at`, `left_at`                                        |
| `invites`         | `token`, `kind` (`together`, `shared`), `item_id`, `created_by`, `expires_at` (7 days), `used_by` |
| `cheers`          | `id`, `pairing_id`, `from_user_id`, `to_user_id`, `sent_at`                                       |

**Server-side rules**

- [TX25] **Append-only enforced on the server.** A trigger rejects `UPDATE` and `DELETE` on `entries`, `item_versions`, `occurrence_overrides` and `item_events`, except through a `purge_item` function (security definer) that only the creator can call.
- [TX26] **Entry insert checks (RLS plus trigger):** `user_id = auth.uid()`; the user is a member of `item_id`; for a `void`, the voided entry has the same `user_id` and is not itself a `void` (SY3, E5); `idempotency_key` unique (duplicate insert is a no-op, not an error).
- [TX27] **Reads (RLS):** a user reads items they belong to, and a partner's item linked through a pairing (read-only). A user always reads their own entries. For others' entries on a shared item, `note`, `cost` (CH3), rating amounts and any entry with `visibility = 'private'` are **never returned** (PV1, PV2). The server never reads a version's tracks, so it cannot tell a rating; a rating is kept from others by the phone writing it `private` unless the person shares it (RT4, v2).
- [TX28] The server never computes outcomes. `received_at` is stored for diagnostics only and is not an input to any domain result (TX6).
- [TX29] Pauses: a trigger enforces that `to_date` only moves earlier (L4). Anyone who may write the item may end its pauses (L2c).
- [TX90] **Reminders belong to a person** (v0.3, decided 26 Dec 2026). On a Shared item each member has their own rows, and nobody else reads, edits or deletes them. The owner is `reminders.created_by`, a column only the server has: it defaults to `auth.uid()` on insert and `pull` leaves it out, so the phone's table is unchanged and 0.2 phones keep working. `accept_invite` for Shared copies the inviter's reminders as they are then (time, lead, repeat; none if they are off) as the joiner's own; someone joining again keeps the ones they had.
- [TX29a] Cheers: insert only, `from_user_id = auth.uid()`, both users are current members of the pairing; read by those two users only. In the `pull` scope (9.4) of each of the two.

**What each person may read** is decided in one place, the `pull` function (9.4), not in a sync service's rules. RLS still guards every direct API call (`push` runs as the caller, so RLS applies to it).

## 6. Repository and use-case layer (`tend_data`)

- [TX30] Repository interfaces (defined in `tend_domain`): `ItemRepository`, `EntryRepository` (append, watch, effective log), `SettingsRepository`, `PauseRepository`, `ReminderRepository`. Implementations use the small `TendDatabase` interface, over `sqlite_async` on the phone and plain SQLite in tests.
- [TX31] **Writes are transactions.** A use case that writes more than one row (for example "undo" is one `void` entry; "edit schedule" is one new version; "purge" is many deletes) is one SQLite transaction.
- [TX32] Writes are idempotent by `idempotency_key`. A Done from a reminder or the widget names its occurrence and time of day, and is refused when that is already done, so a double tap, a retry, or the reminder and its repeat count once. After an Undo it counts again.
- [TX33] Watch queries return **raw rows**; mapping to domain objects happens once, in the repository, so no screen touches JSON columns.
- [TX34] The database is opened from the UI isolate and from background isolates (notification actions, WorkManager). Concurrent access relies on SQLite's locking; writes are short and retried on `SQLITE_BUSY` with bounded backoff.

## 7. Time handling

- [TX35] The `timezone` database is initialized once at startup, in the app, never inside `tend_domain` (which receives an `IanaZone` resolver). Old or unknown names resolve through an alias table; an unknown zone falls back to UTC and shows a notice.
- [TX36] `occurred_on` is computed at write time as `date(localTime(instant, item.timezone) - dayStartHour)` (T1) and stored. It is never recomputed, so changing the zone, day start or week start never re-buckets history (T2).
- [TX37] The device clock is trusted for `recorded_at`. Entries more than `futureTolerance` (domain spec E7, default 5 minutes, user setting) in the future are rejected on write (a guard against accidental clock errors, not a security feature). Sorting never depends on the server clock.
- [TX38] DST: periods are dates, durations are instants (T4). Reminder times are planned as local wall-clock times in the item zone and re-planned on a zone or DST change broadcast.

## 8. Notifications and background work

Behaviour is domain spec section 10.1; this section is how it is made reliable on Android.

**Planner and executor**

- [TX39] `tend_domain.planning` is pure: `planReminders(items, entries, settings, now, horizon) -> List<PlannedNotification>`. Each has a stable **notification key** (item, occurrence, slot) and a deterministic numeric id derived from it.
- [TX40] An adapter **reconciles** the plan with the OS: it diffs against `scheduled_notifications` and schedules, updates or cancels only what changed. The OS is never the source of truth. The record outlives its item, and an erase (TX86): its rows go when their reminders are cancelled.
- [TX41] **Rolling horizon.** Schedule every occurrence of each item within 7 days, and at most 48 notifications in total (nearest first), staying under Android's per-app alarm limits. A periodic WorkManager task and every app open top the horizon up. Each app start also sets every planned reminder again, recorded or not, since Android drops alarms without saying so (a force stop, a restore to a new phone). Planning days ahead, not only the next occurrence, is what keeps reminders coming on phones that will not start the app in the background (decided 5 Dec 2026, after HyperOS blocked the top-up task while Autostart was off).
- [TX42] Re-plan after any change to definitions, entries, pauses, overrides or settings, after a device reboot, and after a time-zone or time change.
- [TX43] Suppression: with `onlyIfUnmet`, a planned notification for a completed or skipped occurrence is cancelled at the next plan (RM2). One that has already appeared is taken off the phone the same way, and otherwise stays, with its repeats still planned (RM6). An ignored or dismissed notification never writes an entry (RM4).

**Android specifics (verify in the stack spike)**

- Exact reminder times need `SCHEDULE_EXACT_ALARM` (or `USE_EXACT_ALARM`); for the sideloaded APK this is acceptable, for a store build it needs review. Fall back to inexact windows if the permission is denied, and say so in the UI.
- A boot receiver re-plans after reboot. Battery-optimisation or OEM task-killers can still delay alarms; the first-run checklist explains how to exempt the app. On Xiaomi (HyperOS) that means **Autostart** on, **Battery saver: No restrictions**, and **Floating notifications** on for Tend: without Autostart no background task runs at all, and floating notifications start off. The checklist reads what the phone reports each time the app comes back: exact alarms, Android's battery flag (which HyperOS 3 sets for "No restrictions"), Autostart (Xiaomi's app op 10008, by reflection) and, on other phones, whether the reminders channel may pop up. HyperOS does not tell apps about Floating notifications, so that one is ticked by hand, as is anything a phone will not say.
- Notification permission (Android 13+) is requested when the first reminder is set, not at launch.

**Done action**

- [TX44] The Done action runs in a **background isolate**, opens the database itself, calls the same domain write function as the UI, appends the entry, re-plans, and cancels the notification. It must work with the app killed. With the app open it runs there too, and tells the app to read the database again. Background jobs write and plan **one at a time**, each from what is stored by then, since each plans in an isolate of its own.
- [TX45] Server push (v0.2+) is a **hint to sync**, never data. On receipt the app syncs; a newly arrived completion entry causes the next plan to cancel the matching reminder (v0.3: clearing another member's reminder). A done on a Shared item clears the reminder and shows nothing; a Together partner's done or a cheer shows one line, after reminders are planned. A shared entry wakes the other people in a Together pairing and, from v0.3, the other active members of a Shared item, never the writer (`entries_push`). So does a pause on a Shared item, or its end (`pauses_push`).
- [TX45a] Push is sent by one small server function (a Supabase Edge Function calling FCM, **Decided** 21 Dec 2026, section 15 decision 12), called by a database trigger when a partner's entry on a Together item or a cheer is inserted. It holds the FCM credentials, which is why it cannot be plain Postgres. It never sends for a missed period or broken streak. A self-hosted server needs its own copy of it, or goes without push (section 14).

## 9. Sync (v0.2 and later)

**Decided 18 Dec 2026: no sync service.** The app talks to Supabase (Postgres through its API, and Auth) and nothing else. There is no PowerSync service to host or pay for. All sync logic is plain Postgres functions on the server and Dart in `tend_data` on the phone, and both are tested in the repo (section 12). The cost is that the sync engine is ours: this section is its design.

### 9.1 Model

Local-first. The phone's database is the working copy. Every change to a synced table is also written to a local **outbox**, which an uploader sends to the server in order (**push**). A downloader asks the server for everything the person may read that changed since its last cursor (**pull**). Solo use never touches either.

```
local write ──> table row + outbox row (one transaction)
                              │
                     push(changes) ──> Postgres: RLS + triggers (TX25 to TX29)
                                              │ every row stamped with its transaction (sync_xid)
local tables <── apply page ── pull(cursor) <──┘
   (skips rows with unsent changes)
```

- [TX46] **Uploads.** A change to a synced table writes an outbox row in the same local transaction (TX81). The uploader sends one local transaction per `push` call, in outbox order, so what the person did together arrives together. A failed push is retried with backoff. A change the server refuses for good is quarantined and shown, never silently dropped (TX85).
- [TX47] **Offline writes are durable.** An outbox row stays until the server acknowledges it, across app restarts, crashes and days offline.
- [TX48] **Sync status** (off, offline, syncing, up to date, needs attention) is a value the UI can show. Solo use never depends on it.
- [TX68] **Downloads.** `pull(cursor)` returns every row the person may read that changed since `cursor`, and every removal they must apply, in pages. The phone applies each page in one transaction and saves the next cursor in that same transaction, so a crash mid-pull repeats a page and never skips one.
- [TX69] **Unsent local changes win.** A pulled row never overwrites a local row that has an unsent outbox change. Once the change is acknowledged, the next pull brings the server's copy, which replaces the local one. That copy can differ, for example a pause end the server kept earlier (L4) or an item mode set by `create_invite`.
- [TX70] **Sync runs only when signed in.** Before a phone's first sign-in no outbox rows are written. Signing in starts sync with an upload of everything (TX49). Once signed in, the phone keeps its account through a sign-out (TX86), and keeps recording changes in the outbox, which go up when the person signs back in.

### 9.2 Local tables for sync

Synced tables are the v0.1 tables in 4.2 (except the local-only ones), plus received-only tables that hold other people's rows. Keeping those apart means Today, Everything, reminders and export see only the person's own items, as in v0.1.

| Table                                                        | Holds                                                                                                                                                                         | Written by                            |
| ------------------------------------------------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------- |
| `sync_outbox`                                                | Unsent changes: `seq` (integer, increasing), `tx_id`, `table_name`, `row_id`, `op`, `data` (JSON), `created_at`, `attempts`, `last_error`, `state` (`pending`, `quarantined`) | The store, in the write's transaction |
| `partner_items`                                              | A partner's Together copy, without `notes`                                                                                                                                    | Pull only                             |
| `partner_item_versions`                                      | Its versions: `schedule` and `tracks`, without `policy` and `extra`                                                                                                           | Pull only                             |
| `shared_entries`                                             | Other people's shared entries on items the person can read, with the TX27 columns only                                                                                        | Pull only                             |
| `people`                                                     | `id` and `display_name` of the person and of everyone they share something with                                                                                               | Pull only                             |
| `item_access`, `item_members`, `pairings`, `pairing_members` | Membership as the server derives it (section 5)                                                                                                                               | Pull only                             |

`op` is `put` (a new row, every column), `patch` (only the columns that changed), `delete`, or `call` (a server function with arguments, used for `purge_item`). `local_state` gains `account_id`, `sync_cursor`, `sync_lease` and `sync_requested`.

- [TX71] `shared_entries` never holds the person's own entries. A pair's total is the person's own entries plus `shared_entries`, so a completion made offline counts at once, before any upload.

### 9.3 Upload: `push`

`push(changes jsonb)` is one Postgres function, **security invoker**, so RLS and the triggers of section 5 apply exactly as for a direct API write. It takes the changes of one local transaction, in order, and applies them in one server transaction: all or none.

| Change                        | On the server                                                                                                                                                          |
| ----------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `put` on an append-only table | Insert. A repeat (same `id`, or same `idempotency_key` for entries) is skipped, not an error (TX26), so a replayed push is harmless                                    |
| `put` on an LWW table         | Insert, or on an existing `id` update every column                                                                                                                     |
| `patch`                       | Update only the named columns (field-level last write wins, SY4). A `pauses` patch goes through the end-only-earlier trigger (TX29)                                    |
| `delete`                      | Delete by `id` (LWW tables only; append-only tables refuse it)                                                                                                         |
| `call purge_item`             | `purge_item(item_id)` (TX23). An item the server never had is already purged, not an error. A local purge drops the item's unsent changes and records this call (TX81) |

- [TX72] **Order.** The uploader sends transactions strictly in outbox order and never sends one while an earlier one is waiting for a retry. Parents therefore always reach the server before what points at them (an item before its versions and entries; an entry before its `void`).
- [TX73] **Size.** At most 500 changes per call. A larger local transaction (the first upload after sign-in, an import) is split into several calls in order. Each part is idempotent, so a part that is retried after the server had applied it does no harm.
- **Refusals** carry the SQLSTATE (TX85 sorts it into transient or permanent) and name the refused change in their hint, `change <n>`, counted from 0. A delete is sent with `"data": null`.
- [TX74] **Acknowledgement.** When `push` succeeds, its outbox rows are deleted in one local transaction. When the phone does not know whether a push landed (timeout, lost connection), it sends it again. Idempotency (the table above, TX26) makes that safe.

### 9.4 Download: `pull`

**Change tracking on the server**

- [TX75] Every synced server table has a `sync_xid xid8` column, set by a trigger to `pg_current_xact_id()` on every insert and update, with an index. A value from the phone is ignored.
- [TX76] **Removals** are recorded in `sync_removals (id, sync_xid, table_name, row_id, item_id, audience uuid[], created_at)`: by a delete trigger on each LWW table a person may delete from, on `item_access` and on `person_links` (as table `people`, row the person), and as one `item_purged` row written by `purge_item`. `audience` is everyone who could read the row when it was removed, because after a purge their access is gone too. Inside a purge, the item's own rows record nothing more; its access rows still do, after the `item_purged` row.
- [TX77] `refresh_item_access` and `refresh_person_links` change only the rows that differ. Deleting and re-inserting every row, as the draft does, would look like a revoke and a grant on every refresh.

**The cursor**

- [TX78] The cursor is a transaction id. A pull reads `horizon = pg_snapshot_xmin(pg_current_snapshot())`: every transaction below it has finished. It returns the rows and removals with `cursor <= sync_xid < horizon`, and the next cursor is `horizon`. Rows of transactions still running at that moment have `sync_xid >= horizon` and come with a later pull. So no row is ever skipped, no clock is involved, and repeats never happen except after a crash (TX68). A transaction left open on the server delays sync but never loses rows; the server sets `idle_in_transaction_session_timeout` to keep that short.
- [TX79] **Pages.** At most 1,000 rows per page, ordered by `(sync_xid, table, id)`. The page cursor is `{from, horizon, after}`. The stored cursor becomes `horizon` only with the last page.
- Instants in a pull are written as TX14 text (`to_char(... at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"')`) and dates as `YYYY-MM-DD`, never Postgres's default output.
- **JSON columns travel as JSON text both ways** (TX16): `push` reads `schedule`, `tracks`, `policy`, `extra`, `rule`, `repeat`, `snooze`, `value` and `goal` with `(data->>'column')::jsonb`, and `pull` writes them back with `::text`. The text that comes back may differ in key order and spacing from what was sent (`jsonb` keeps neither); the phone compares parsed values, never the text. A pull page is an ordered list: removals of one transaction come before its rows, so a revoke followed by a grant ends granted.

`pull(cursor, limit)` takes the stored cursor (null for everything) and an optional page size, at most 1,000 (smaller pages are for tests). It returns `{changes, cursor, done}`, or `{reset: true}`.

**What each person receives.** `pull` is **security definer**: it is the one read path for other people's rows, so it applies the privacy rules itself (TX27, TX53) and is tested column by column (section 12).

| Local table                                                                      | Rows                                                                      | Columns                                                                                    |
| -------------------------------------------------------------------------------- | ------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------ |
| `items`                                                                          | Access `own` or `member`                                                  | All                                                                                        |
| `item_versions`, `item_events`, `occurrence_overrides`, `item_tags`              | Of those items                                                            | All                                                                                        |
| `reminders`                                                                      | The person's own, of those items (TX90)                                   | All but `created_by`                                                                       |
| `entries`                                                                        | `user_id` is the person, of items with access `own` or `member`           | All                                                                                        |
| `pauses`                                                                         | On an item, everyone's, for its creator and members (L2c); of everything, the person's own| All                                                                                        |
| `settings`                                                                       | The person's own; and `weekStart` and `weekStartChanges` of whoever made an item they are a member of (SC1a)| All                                                                                        |
| `categories`, `tags`                                                             | The person's own                                                          | All                                                                                        |
| `shared_entries`                                                                 | Any readable item, `visibility = 'shared'`, `user_id` not the person      | TX27's shared columns (no `note`, `cost`, `device_id`, `performed_by`, `duration_seconds`) |
| `partner_items`, `partner_item_versions`                                         | Access `partner`                                                          | Without `notes`; versions without `policy` and `extra`                                     |
| `item_access`                                                                    | The person's own rows                                                     | All                                                                                        |
| `item_members`                                                                   | Of readable items                                                         | All                                                                                        |
| `pairings`, `pairing_members`                                                    | Pairings the person is or was in                                          | All                                                                                        |
| `people`                                                                         | The person and their `person_links`                                       | `id`, `display_name` (never `push_token`)                                                  |

- [TX80] **Access changes.** A change to one of the person's own `item_access` rows changes what they may read. A **grant** (a new row, or a changed `access`) makes the same pull return every row of that item for the new scope, whatever the cursor, so joining fills in history. A **revoke** (a removal of the row) makes the phone forget the item: it deletes everything it holds for it, in every table, with its unsent changes (the server would refuse them), as a purge does but without the audit line. That is what a pull from zero would leave, since the person's own entries and pauses come only with access; the server keeps them, so a member who leaves still shows in the item's history (SO2). `person_links` works the same way for `people`.
- **Applying a page** (one local transaction): upsert each row by `id` unless it has an unsent outbox change (TX69). Apply each removal. For `item_purged`, delete the item and all its rows from every table, drop its unsent outbox rows (the server would refuse them), and write the purge audit line (TX24). Then save the cursor. The store's write rules are not re-run on pulled rows, because the server already enforced them. A pulled row that conflicts with a local append-only row is logged as a diagnostic, and the server's copy is kept. A pulled entry whose idempotency key is held by a different local entry (one occurrence done on two phones of one person; the server kept the first upload) replaces it: local `voids` and `supersedes` naming the old id, in `entries` and in unsent or quarantined outbox rows, are rewritten to the new id, and those outbox rows are sent again.
- **Retention and reset.** Removals older than 90 days are deleted by a daily job (`prune_sync_removals`, scheduled with `pg_cron`; without it nothing is pruned and no phone needs a reset), which also records in `sync_retention` the newest transaction it forgot. A cursor at or below that transaction gets `reset` back; a pull from zero, and each later page of it, never does. The phone then pulls everything from zero and deletes local synced rows that did not come back and have no unsent change (mark and sweep). Only a phone offline for 90 days ever sees this.

### 9.5 The store and the screens

- [TX81] **Capture in the store.** Outbox rows are written by `TendDataStore` in the same transaction as the change: a `put` for each insert, a `patch` with only the changed columns for each update, a `delete` for each removal, and a `call` for a purge. Never by SQLite triggers, so rows written by the pull are never echoed back.
- [TX82] **Saves apply the screen's own change.** `save` applies the difference between the state the screen loaded (`base`) and the state it wants (`next`), checked against the database as it is now. It no longer compares the database with `next`. Rows that a pull added in between are kept. Before this rule a save tried to delete them, and on append-only tables it was refused (TX12). In a changed row only the changed columns are written. The controller sends each change with the state it was made from, one write at a time, in order; after a failed save, the next one sends the whole change since the last good one.
- [TX83] **Arrivals refresh the screens.** After a pull page changes anything, the store emits a change event naming the tables touched. The controller reloads, and reminders are re-planned (TX42, TX45). State stays derived from the database (TX8).

### 9.6 When sync runs

- **Triggers:** app start and resume; 2 s after the last local write; an FCM data message (TX45), in a background isolate if the app is closed; the periodic WorkManager task (TX41); the network coming back; and every 2 minutes while the app is open, as a backstop for a lost push.
- **How the app runs them** (`SyncScheduler`, `app/lib/sync/`): start, resume and the network coming back run a round at once; a write runs one 2 s after the last of a run of writes, and at once if the app goes to the background with one waiting; the backstop runs 2 minutes after the last round while the app is in the foreground. After a failure the engine's wait (TX85) holds back writes and the backstop, not the other triggers. A trigger during a round runs one more round after it. A round that finds the lease held by another isolate tries again 15 s later, and the app then reloads, since that isolate's pull is not heard here. A round that pulled rows reloads the app (TX83). The periodic task runs a round before planning reminders, so what it pulled is planned. Each isolate has its own engine (lease owner `app-…` or `top-up-…`) and its own `Account`, which refreshes the session only under the lease (9.9). Trace lines with no content: `adb logcat -s flutter`, `tend/sync:` and `tend/top-up:`.
- A sync **round** first pushes every pending transaction, then pulls until done. Pushing first means the pull already carries the server's answer to the person's own changes.
- [TX84] **One round at a time per phone.** The UI isolate and background isolates share the database (TX34), so a round first takes a lease in `local_state` (owner and expiry, 60 s, renewed every page) in a write transaction. An isolate that finds a live lease sets `sync_requested` and stops. The holder runs another round while `sync_requested` is set.

### 9.7 Failures

- [TX85] **Transient** failures (no network, timeout, HTTP 5xx, SQLSTATE `40001`, `40P01`, `57014`, an expired session that a refresh fixes) are retried after 2 s, doubling to 5 minutes, with the outbox order kept (TX72). **Permanent** refusals (SQLSTATE classes `22`, `23`, `42` and `P0`, and PostgREST's `PGRST1xx` request errors; a `42` other than `42501` means the app and the schema disagree, which a retry cannot fix; anything else, including PostgREST's `PGRST3xx` token errors, is transient) stop that round's uploads but not its pull, which may resolve them (a purge, or a duplicate entry replaced as in 9.4), and are retried once on the next round. If refused again, the transaction's outbox rows become `quarantined` and later transactions go ahead (anything that needed the refused rows is then refused and quarantined too). Settings shows "Some changes couldn't be shared", with what they were in plain words, **Try again** and **Keep on this phone only**. The local data is never rolled back. Kept changes stay in the outbox as `kept`: never sent or counted, but the rows still win over pulled copies (TX69) and survive a reset, until the person changes the row again, when the new change replaces the kept one and is sent.
- A pull that fails changes nothing (TX68) and is retried with the same backoff.

### 9.8 Conflict rules

The rules are domain spec 12.4, tested as in section 12.

| Situation                                              | Rule                                                                                                  |
| ------------------------------------------------------ | ----------------------------------------------------------------------------------------------------- |
| Same shared occurrence completed offline by two people | Both entries kept; it counts once; credit to the earlier `recorded_at` (SY2)                          |
| Undo                                                   | A `void` retracts only the voider's own entry (SY3, TX26)                                             |
| Two edits to a shared definition                       | Last write wins per field, as a new version (SY4)                                                     |
| Together copies                                        | No conflict possible: each person writes only to their own copy                                       |
| Clock skew                                             | Order `(recorded_at, id)` (SY6, TX6)                                                                  |
| Period boundaries                                      | Item zone (SY5, T5)                                                                                   |
| Pause end set twice                                    | L4: the end only moves earlier; the earliest wins (TX29)                                              |
| Item metadata edited on two phones                     | Only changed columns are sent (`patch`); per column, the later upload wins                            |
| Server changes a row the phone also changed            | The phone's change wins until it is uploaded; then the server's row returns on the next pull (TX69)   |
| Item purged while another phone has unsent rows for it | Those rows are dropped on arrival of the purge (9.4); history of a purged item is gone by design (L3) |

### 9.9 Accounts and the local-to-account move

- Sign-in is not needed for solo use and is never asked at first launch. It starts at the first "+ Add someone" or when an invite is opened.
- **Method (decided 7 Dec 2026): email one-time code**, avoiding deep-link dependence on a sideloaded APK. The name, address and time of a code sent are kept on the phone until it is used, dropped, or an hour old, because Android may close Tend while the person is in their email (seen 30 Dec 2026): the next start opens on the code. A second code within a minute is refused by the server, and the screen says how long to wait.
- [TX49] On first sign-in the local user id is **replaced by the account id** in one local transaction: every `user_id` and `created_by` on local rows is rewritten (the one allowed mutation of append-only rows, TX12), then sync is enabled. There must be no duplicates and no merging of two accounts. A second device signing in to an account that already has data simply pulls; its own local rows, if any, are uploaded by id so duplicates cannot occur.
- **The move, step by step** (one local transaction from step 3 on):
  1. Verify the code; Supabase returns the session.
  2. Create or update `profiles` (display name) through the API, once step 3 is done. If that fails, sign-in goes on, and the name is sent at a later start.
  3. Rewrite `user_id` and `created_by` on every local row, and `settings` ids (`<user_id>:<key>`), to the account id; should two rows of one setting result (a restored backup), the newest stays. Drop `period_cache` (TX13). Set `local_state.account_id`.
  4. Write one outbox `put` for every synced row. First, as one transaction, what belongs to no item: categories, tags, pauses of everything, settings. Then one transaction for each item, so one the server refuses (TX85) keeps back only itself (each sent in parts of 500, TX46), parents first: the item, its tags, versions, events, overrides, pauses, reminders, then entries by `recorded_at` with every entry after the entry it voids or supersedes.
  5. Start a sync round (9.6).

  Steps 3 and 4 are `TendDataStore.moveToAccount`; it answers `moved`, or `alreadyThis` (and changes nothing) when the phone already holds this account. From the move on, the app writes as the account id, not `local`.

  A code works once, so a sign-in that Android cuts off after step 1 is finished at the next start: a kept session with no `account_id` goes on from step 3.

- [TX86] **One phone, one account.** Signing out stops sync and keeps the data and any unsent changes; signing back in to the same account carries on. Signing in to a **different** account while the phone holds another account's data is refused (`moveToAccount` throws `TX86` and writes nothing), with a way out: export, then erase this phone's data (`TendDataStore.erase`, which keeps only the device id, the data version and the record of scheduled reminders, by which they are cancelled; unsent changes are lost, so the app asks first). Two accounts are never merged.
- Auth tokens live in secure storage, never in the database or logs. The app uses the pure-Dart `supabase` client with automatic refresh turned off, and keeps the session itself as one JSON value in `flutter_secure_storage` (`Account`, `app/lib/sync/account.dart`). Background isolates read the same session; only the holder of the sync lease (TX84) refreshes it, so two isolates never spend the same refresh token: the engine's `beforeRound` hook runs `Account.ready()` inside the lease, which refreshes a session ending within 5 minutes and keeps the new one before the round starts. A failure there is the round's failure (offline, retried as TX85). A refresh the server refuses (the session was ended elsewhere) forgets the kept session, so the person is asked to sign in again; no network keeps it for next time.

### 9.10 Invites and other server calls (Assumed)

An invite is a row in `invites`. The owner shares a link to a static page with the APK download, a one-page install guide and the invite code; the app accepts the code pasted or by opening the link. Target: a friend joins in under 5 minutes, unaided.

- `create_invite`, `invite_preview`, `accept_invite`, `leave_pairing` and `leave_item` are called directly and need the network. The screen says so when there is none; they never go through the outbox.
- Before `accept_invite` for Together, the app creates its own copy, runs a sync round until the copy's outbox rows are acknowledged, then calls `accept_invite(token, copy_id)` (as the server expects, `supabase/README.md`). The copy is remembered with the invite, so trying again after a failure never makes a second one.
- `create_invite` needs the item on the server, so the app runs a sync round until nothing of the item is unsent first. Every call goes after a sync round, which also refreshes the session under the lease (9.9); in one isolate these rounds and the scheduler's never overlap (`SyncScheduler.roundNow`). After a call, a round pulls what it changed.
- A **pair's goal** is `pairings.goal = {"perMonth": n}`: sessions between the two in a calendar month (SO8). A session is a day on which one of them did their copy (an effective completion), counted once per person per day. The pace compares the total with an even spread over the month: ahead or behind by a whole session or more. A pair without a readable goal still shows each person's count.
- In the app (`app/lib/social/`): `SocialModel` reads the received tables (`TendDataStore.loadSocial`, domain `SocialData`, `togetherView`, `lately`) and makes the calls through `SocialServer` (Supabase, or none in a build without a server). Invites opened and not answered yet are kept on the phone with the copy made for each, and the People tab's dot is new activity since it was last looked at. `FakeSocial` plays the server and the other person, for tests and for Chrome, where it opens with an invite from Sam to look at.

## 10. Export and import

- [TX50] Export is JSON with a `formatVersion`, containing **sources only** (domain XP1): items with all versions, entries, events, pauses, overrides, sub-items, meters, sessions, reminders, categories, tags, settings and the preset ids used. Derived values and caches are never exported.
- [TX51] It is valid with zero items, written with stable key order so exports diff cleanly, and has an integrity block (counts and a hash) so a truncated file is detected.
- [TX52] Import is idempotent: rows whose `id` or `idempotency_key` already exist are skipped, except that a pause already present takes the file's end when it is earlier (L4); the report says how many were added and skipped, and how many pauses ended sooner (XP3). Every row brought in becomes the person's own, whoever the file names, since the server takes only a person's own rows. Unknown `formatVersion` is rejected with a clear message; older versions are converted only if a converter exists (XP4).
- Export is also the manual backup, and it can be restored on a fresh install.

## 11. Security and privacy

- [TX53] Privacy fields are enforced twice: by the repository on device (a private entry is never put in a shared export or shared bucket) and by RLS and the `pull` function on the server (TX27, 9.4).
- [TX54] The local database is in the app's private storage. **Cloud auto-backup is disabled** for the database (Assumed), because export and sync already cover recovery and the data is personal. Revisit if users expect restore-on-new-phone.
- [TX55] No analytics or advertising SDKs in v1. Diagnostics are a local error log with no content; crash reporting, if added, is opt-in and strips payloads.
- [TX56] Secrets (Supabase keys, FCM config, signing keystore) are not in the repository. The build reads them from a local env file via `--dart-define-from-file`; the anon key is public by design and protected by RLS.
- The hosted operator can read synced data until encryption exists (later). Partners are told.
- Database encryption at rest (for example SQLCipher, which `sqlite3` can bundle instead of plain SQLite) is planned for later, not v1.

## 12. Testing

**Domain tests (`tend_domain`)**

- [TX57] Every domain rule ID has at least one test with the ID in its name (domain Q1). A script (`tool/check_rule_tests.dart`) lists rule IDs in the domain spec and fails the build if any lacks a test, once the corresponding feature is in scope for the build. Rules not yet in scope are listed with a reason in `tool/rule_tests_exempt.txt`; an exemption for a rule that has a test also fails, so the list only shrinks.
- [TX58] **Pure by construction:** tests need no clock, database, platform or network (Q2). A fake `Clock` and a fixed `today` are the only time sources.
- [TX59] **Property tests** (Q3): entry order does not change results; `void` then re-add restores results; `asOf` before an entry's `recorded_at` ignores it; evaluation is idempotent.
- [TX60] **Golden tests** for every worked example (domain 16) and every edge-case row (domain 15); **boundary tests** for day start, week start, DST, month ends and leap days (Q5).
- [TX61] **Reference vectors:** a shared set of JSON scenarios (`definitions + entries + settings + today -> expected results`) lives in the repo, in `reference-vectors/`, one file per case. Inputs use the export file's `data` block (XP), read with `readExportData`; the expected results cover every period (with each track's value), the item view and the Today rows. The same vectors run in `tend_domain` and, if a server-side check is ever written, against it, so two implementations cannot drift. The cases are built in `tend_domain`'s `test/vectors/scenarios.dart` and written by `test/vectors/make.dart`; a test fails while the files and the scenarios disagree. The folder's README defines the format.

**Data and sync tests**

- Repository tests against a real SQLite database: transactions, idempotency, append-only enforcement, watermarks and cache invalidation.
- [TX62] **Sync simulation harness:** two or more device databases (real SQLite, as the store tests use) and `FakeSyncServer`, an in-memory server with the same contract as `push` and `pull`, that can partition, reorder, duplicate, delay and drop calls, and kill a phone mid-round. Every row of 9.8 is a test, plus: offline double completion, replayed and half-applied pushes, a crash between applying a page and saving the cursor, unsent changes winning over pulled rows (TX69), a save from a stale screen (TX82), grant and revoke (TX80), purge on one phone, quarantine (TX85), reset after the retention window, and the id rewrite on sign-in with no duplicates.
- [TX88] **Server tests** run the migrations on real Postgres in **PGlite** (Postgres compiled to WebAssembly, in Node: `supabase/tests`, part of `tool/check.sh`, nothing to install or host) and check, as different users through the `authenticated` role: RLS, every trigger of section 5, `push` (each change kind, replay, refusal codes) and `pull` (each row of the table in 9.4, **column by column for privacy**, grant and revoke, purge, paging, a transaction still open at the horizon). They use Node's own test runner. Supabase's part (its roles and `auth.uid()`) is stood in for in `supabase/tests/db.mjs`; the dev project (step 20) runs the same migrations before release, which checks that stand-in.
- [TX89] **Contract scenarios.** A set of JSON scenarios (`sync-vectors/`: users, pushes, expected pulls) runs against both `FakeSyncServer` and the real functions, so the fake cannot drift from the server (like TX61).
- Migration tests per TX21; server migrations and RLS tested against a local Postgres with policies exercised as different users.

**App tests**

- Widget tests for each screen's states (empty, loading, error, offline, done) and for plain-words rules (no internal terms shown).
- **Manual checklist per stage:** add from a preset in under 10 seconds; done in one tap from Today and from the notification with the app killed; undo toast; airplane mode and everything solo works; export opens as valid JSON.

**Performance tests:** benchmarks for Today recompute with 300 items and 50,000 entries, run on a fixture database as part of `tool/check.sh`, failing on a regression beyond a set margin (budgets in section 1).

**Checks that must pass:** `dart format --set-exit-if-changed`, `dart analyze`, `dart test`, `flutter analyze`, `flutter test`, and the rule-ID coverage script.

## 13. Spikes (each is a gate)

**Stack spike, before v0.1 is declared done**

1. The domain package passes its tests and runs inside the app on a phone.
2. PowerSync works local-only on a phone (v0.1 only; v0.2 replaced it, TX87); schema, watch queries and background-isolate access (TX34) behave.
3. A reminder fires with the app killed, and its Done button appends an entry (TX44).
4. Exact-alarm behaviour, reboot re-plan and the 48-notification horizon (TX41) are confirmed on at least two OEMs.
5. Budgets in section 1 are measured on a mid-range phone, and TX9's threshold is set.
6. A home-screen widget shows Today (a Should; it never blocks).
7. Minimum Android version is chosen (section 15).

**Sync spike, before v0.2**

1. Two phones sync a Together item through `push` and `pull`; the partner's phone holds no private column (check the database file, not the screen).
2. A server push reaches the other phone and triggers a sync round, with the app open and with it closed (TX45).
3. Items created with no account move into a new account on sign-in with no duplicates (TX49).
4. Postgres `timestamptz` and `date` round-trip through `push` and `pull` as the text formats in TX14.
5. Free-tier limits and pausing of the hosted backend are checked (a free Supabase project pauses after a week without use).
6. The v0.1 data on a phone moves to the new database on upgrade, with nothing lost (TX87), on the friend's phone's data shape.
7. A phone offline for a week, with completions on both sides, syncs to the same totals on both phones; killing the app mid-round loses nothing.

## 14. Build, environments and release

- [TX63] **Environments:** Supabase projects (for now one, serving both `dev` and `prod`: decided 23 Dec 2026), selected by a `--dart-define-from-file` env file (`app/env/<name>.json`, ignored by git; `app/env/example.json` shows the shape: `TEND_ENV`, `TEND_SUPABASE_URL`, `TEND_SUPABASE_ANON_KEY`, and the optional `TEND_INVITE_SITE`, where invite links point, an https address that defaults to the Firebase Hosting site: QS94). All server addresses and keys live in one `TendConfig` value read at startup (self-hosting groundwork); every isolate reads the same build-time values. Without an env file the build has no server and is solo only. A wrong file stops the app at launch: half a config, an address that is not a project address over https (http only for this computer, never in prod), or a secret key.
- [TX64] The Flutter and Dart SDK versions are pinned in the repo. There is no CI, by the owner's choice: a pre-push hook (`.githooks/pre-push`, installed with `sh tool/install_hooks.sh`) makes sure every branch being pushed has passed every check from section 12 (`tool/check.sh`). The checks run side by side, except the speed test, which measures time. Code that has passed is noted in the clone by its git tree, so pushing it again does not run them again; any change does. Several branches go in one push. One that has not passed and is not checked out is refused, since only the code in the working folder can be tested.
- [TX65] Release: `flutter build apk --release`, signed with a keystore kept outside the repo; the version name follows the stage (`0.1.0`, `0.2.0`, ...) with an incrementing build number. Each release is a tagged commit.
- [TX66] Distribution is a signed APK plus a static page (download, one-page install guide, invite code). App stores, iOS and PC come later; store builds need the exact-alarm and backup policies revisited.

**Later (designed, not built)**

- **Self-hosting:** a "Use your own server" link at sign-in; invite links carry the server address. Android push needs the app's Firebase credentials, so a self-hosted server needs a push relay run by the owner or goes without push. Google sign-in needs an OAuth client per server, so email codes are the easier path. With no sync service, a self-hosted server is Supabase's Docker stack alone (or plain Postgres plus GoTrue and PostgREST); realistic for technical users only.
- **Encryption at rest and end-to-end**, **iOS**, **PC and web builds**, **Health Connect**, **location reminders**, and the **engagement** package.

## 15. Decisions and open questions

| #   | Decision                                                                                         | Status                                                                                                                                                                                                                                                                                    |
| --- | ------------------------------------------------------------------------------------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1   | Flutter (Dart), Android only in v1                                                               | Decided                                                                                                                                                                                                                                                                                   |
| 2   | Pure Dart domain package; evaluation is a pure function (TX1, TX4, TX5)                          | Decided                                                                                                                                                                                                                                                                                   |
| 3   | Local store: PowerSync SQLite in v0.1; `sqlite_async` from v0.2, with a one-time move (TX87)     | Decided 18 Dec 2026                                                                                                                                                                                                                                                                       |
| 4   | Sync: Supabase only, with our own outbox, `push` and `pull` (section 9); no PowerSync service    | Decided 18 Dec 2026 (the owner does not want a separate sync service to host)                                                                                                                                                                                                             |
| 5   | Append-only entries, versions, overrides and events, enforced on device and server (TX12, TX25)  | Decided                                                                                                                                                                                                                                                                                   |
| 6   | Instants as ISO UTC text, dates as `YYYY-MM-DD` (TX14)                                           | Decided; verify round trip                                                                                                                                                                                                                                                                |
| 7   | Integrity in code, not foreign keys (TX17)                                                       | Decided                                                                                                                                                                                                                                                                                   |
| 8   | Archive state derived from `item_events`                                                         | Decided                                                                                                                                                                                                                                                                                   |
| 9   | `pauses.to_date` only moves earlier (L4)                                                         | Decided                                                                                                                                                                                                                                                                                   |
| 10  | Notifications: plan in the domain, reconcile in an adapter, rolling horizon of 48 (TX39 to TX41) | Assumed                                                                                                                                                                                                                                                                                   |
| 11  | Sign-in by email one-time code                                                                   | Decided 7 Dec 2026                                                                                                                                                                                                                                                                        |
| 12  | Push via Firebase Cloud Messaging as a sync hint                                                 | Decided 21 Dec 2026: a Supabase Edge Function sends it through FCM                                                                                                                                                                                                                        |
| 13  | State management: Riverpod                                                                       | Assumed                                                                                                                                                                                                                                                                                   |
| 14  | Cloud auto-backup disabled for the database                                                      | Assumed                                                                                                                                                                                                                                                                                   |
| 15  | No analytics SDKs in v1                                                                          | Decided                                                                                                                                                                                                                                                                                   |
| 16 | One Supabase project for both `dev` and `prod`, config by env file (TX63) | Decided 23 Dec 2026 |
| 17  | **Minimum Android version**                                                                      | **Decided 5 Dec 2026: Android 8.0 (API 26).** Notification channels, where reminder importance and floating notifications live, start there; Flutter needs 24, WorkManager 23. Exact alarms (31) and the notification permission (33) are asked for only where they exist.                |
| 18  | **Evaluation isolate threshold** (TX9)                                                           | Open: set from spike measurements                                                                                                                                                                                                                                                         |
| 19  | **Server-side validation depth** (how much of the domain rules the server re-checks beyond TX26) | Open: start with TX26 only                                                                                                                                                                                                                                                                |
| 20  | **Backend for self-hosting**                                                                     | Decided 18 Dec 2026: Supabase alone; nothing else to host (section 14). Rechecked 21 Dec 2026: Vercel (no database or sign-in; Hobby is non-commercial only) and an Oracle free VM (owner patches, backs up and runs Postgres in 1 GB; idle free VMs are reclaimed) were both turned down |

## 16. Domain-spec clarifications (applied)

Deriving the schema exposed seven places where the domain spec was silent or needed a small clarification. All were applied in domain spec v3.1 (20 Nov 2026), and the schema above follows them.

| #   | Clarification                                                                                                                                            | Domain rule |
| --- | -------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------- |
| F1  | Goal status changes are item events, not entries                                                                                                         | L5, PG5     |
| F2  | Archive and restore are events, not a flag                                                                                                               | L1          |
| F3  | A pause's end only moves earlier; the earliest wins (domain spec v3.2)                                                                                   | L4          |
| F4  | The sign-in `user_id` rewrite is one of only two mutations of entries (the other is purge)                                                               | E11         |
| F5  | Only a shared item's creator may purge; members leave                                                                                                    | L3          |
| F6  | Entries on shared items are shared by default; notes and rating amounts always stay private; members see who, when, operation, period and numeric amount | PV1, PV2    |
| F7  | A small clock tolerance (default 5 minutes) is allowed for future dates                                                                                  | E7          |

**Implementation note for F6.** The `entries.visibility` column is written by the domain write function, not defaulted by the database: `private` on a `just_me` item, `shared` on a `shared` or `together` item, and always `private` for `note` content and rating amounts (TX27, TX53).
