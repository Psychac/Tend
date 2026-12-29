# Tend technical specification

The target technical design for Tend: constraints, stack, architecture, data model and schema, sync, notifications, security, build and testing.

- **Behaviour** (what is computed and why) is [tend-domain-spec.md](tend-domain-spec.md). This document never redefines it; it says how to build it. If they disagree, the domain spec wins on behaviour and this one wins on implementation.
- **Scope** is [tend-product.md](tend-product.md), **screens** are [tend-ux-spec.md](tend-ux-spec.md), **stages and status** are [tend-delivery.md](tend-delivery.md).
- This is a **target-state** spec. It describes what the system must be, not what has been built; progress is tracked only in the delivery doc.

Rules in this document have IDs (`[TX1]`) so they can be tested and cited. Domain rule IDs (`[E3]`, `[SY2]`) are cited, not restated. Decisions carry a status: **Decided**, **Assumed** (build it, keep it easy to change) or **Open**. All decisions are listed in section 15.

Last updated: 5 Dec 2026 (item `colour` and `icon` columns; TX67, the look in one tokens file following the design files).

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

| Concern            | Choice                                                                   | Status                                         |
| ------------------ | ------------------------------------------------------------------------ | ---------------------------------------------- |
| App                | **Flutter (Dart)**, Android only in v1                                   | Decided                                        |
| Domain             | Pure Dart package, no Flutter imports                                    | Decided                                        |
| Local database     | SQLite through **PowerSync's Flutter SDK**, local-only in v0.1           | Decided (verify in the spike)                  |
| Backend (v0.2+)    | **Supabase** (Postgres, Auth) plus **PowerSync** service                 | Assumed; re-evaluate with self-hosting in mind |
| Local reminders    | `flutter_local_notifications` with a Done action                         | Assumed                                        |
| Background work    | Android WorkManager (via `workmanager`) for the periodic top-up and sync | Assumed                                        |
| Server push        | Firebase Cloud Messaging (`firebase_messaging`)                          | Assumed                                        |
| Home-screen widget | `home_widget` plus Kotlin                                                | Assumed; a Should, never blocks a stage        |
| State management   | Riverpod                                                                 | Assumed                                        |
| Time zones         | `timezone` package (IANA database)                                       | Decided                                        |
| Secure storage     | `flutter_secure_storage` (Android Keystore) for tokens                   | Assumed                                        |
| IDs                | UUID v4 generated on device                                              | Decided                                        |

**Why Flutter.** One codebase for Android now and iOS and PC later; strong local-notification and PowerSync support. Expo was dropped because the model rewrite makes reuse of the old TypeScript domain worthless.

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
packages/tend_data/        Flutter package: schema, repositories, sync, caches
  └── depends on
packages/tend_domain/      Pure Dart: model, scheduling, evaluation, views, planning
packages/tend_engagement/  (later) optional gamification; reads entries only
```

- [TX1] Dependencies point **inward only**. `tend_domain` imports nothing from Flutter, the database, the network or the platform. Its tests run with plain `dart test`.
- [TX2] The domain defines the repository **interfaces** it needs (read definitions and entries, append entries); `tend_data` implements them. The app talks to repositories and use cases, never to SQL.
- [TX3] `tend_engagement` is a separate package so layers 1 to 3 build without it (domain A1). It subscribes to entry events and derived results and never writes entries or definitions.
- [TX67] **The look lives in one place.** Every colour, type size, spacing step, radius and duration the app uses comes from `app/lib/ui/tokens.dart`, which mirrors UX spec section 8. The palette keys and icon keys (domain AP1) map to drawn values only there. Screens follow the design files in `docs/design/screens/` (UX spec section 9); when a design file and a screen disagree, change the screen, or change the design file first and then the screen.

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
- [TX6] **Ordering.** Entries are ordered `(recordedAt, deviceId, id)` everywhere (SY6). Server receive time is never an input.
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
- [TX12] **Append-only tables** are never updated or deleted by normal operation: `entries`, `item_versions`, `occurrence_overrides`, `item_events`. The only exceptions are the user's explicit purge (domain L3) and the one-time local-to-account id rewrite (section 9.3).
- [TX13] **Derived data is never source of truth.** Caches are local-only, keyed by a content watermark, and may be dropped and rebuilt at any time (domain AN1, AN2).
- [TX14] **Dates and instants.** A date is text `YYYY-MM-DD` (a `LocalDate`, never converted by zone). An instant is ISO-8601 UTC text with millisecond precision and a `Z` suffix (`2026-11-19T08:30:00.123Z`), so text order equals time order. Postgres stores `date` and `timestamptz`; the round trip is checked in the sync spike.
- [TX15] **IDs** are UUID v4 text generated on the device. Rows never need server-assigned ids.
- [TX16] **Booleans** are integer 0 or 1; **JSON** is text; **amounts** are real. PowerSync client schemas allow only text, integer and real columns.
- [TX17] **Integrity is enforced in code, not by foreign keys** (PowerSync tables are views over JSON rows and do not enforce them). `tend_domain.validate` runs before every write; repositories reject writes that fail it; the server re-checks the rules that matter (section 9.4).
- [TX18] **Reserved tables** (features not yet shipped) are named here but not created until their stage. Adding a column never needs a SQL migration; semantic changes use the data-migration step in 4.5.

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
| `device_id`                    | uuid             | tie-break (SY6)                                                 |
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

- [TX21] The PowerSync client schema is declarative, so adding a column or table needs no SQL migration. `local_state.schema_version` records the app's data version; a **data migration** (an ordered list of Dart functions, run once at startup inside a transaction) handles renames and semantic changes. Each migration is tested against a fixture of the previous version's data.
- [TX22] Entries and versions written by older app versions must remain readable by newer ones. New optional columns default sensibly; unknown enum values are preserved and shown as "unsupported" rather than dropped.

### 4.6 Delete and purge

- [TX23] Archive is a soft state (`item_events`). Purge (L3) deletes an item and all its rows in one transaction, after explicit confirmation. On shared items only the creator may purge (L3, 12.2); other members leave (`item_members.left_at`).
- [TX24] A purge is the only operation that deletes entries. It is recorded locally in an audit line (no content) so a restored backup is not mistaken for corruption.

## 5. Server schema (Postgres, v0.2+)

The server holds the same tables with Postgres types, plus membership and pairing tables. Server logic stays in **plain Postgres** (tables, RLS, functions, triggers) and PowerSync sync rules; nothing that exists only on hosted Supabase.

**Membership and social tables**

| Table             | Columns                                                                                           |
| ----------------- | ------------------------------------------------------------------------------------------------- |
| `profiles`        | `id` (auth user id), `display_name`, `push_token`, `created_at`                                   |
| `item_members`    | `item_id`, `user_id`, `role` (`creator`, `member`), `joined_at`, `left_at`                        |
| `pairings`        | `id`, `style` (`collaborate`, `compete`), `goal` json, `round` json, `created_at`                 |
| `pairing_members` | `pairing_id`, `user_id`, `item_id`, `joined_at`, `left_at`                                        |
| `invites`         | `token`, `kind` (`together`, `shared`), `item_id`, `created_by`, `expires_at` (7 days), `used_by` |

**Server-side rules**

- [TX25] **Append-only enforced on the server.** A trigger rejects `UPDATE` and `DELETE` on `entries`, `item_versions`, `occurrence_overrides` and `item_events`, except through a `purge_item` function (security definer) that only the creator can call.
- [TX26] **Entry insert checks (RLS plus trigger):** `user_id = auth.uid()`; the user is a member of `item_id`; for a `void`, the voided entry has the same `user_id` and is not itself a `void` (SY3, E5); `idempotency_key` unique (duplicate insert is a no-op, not an error).
- [TX27] **Reads (RLS):** a user reads items they belong to, and a partner's item linked through a pairing (read-only). A user always reads their own entries. For others' entries on a shared item, `note`, `cost` (CH3), rating amounts and any entry with `visibility = 'private'` are **never returned** (PV1, PV2).
- [TX28] The server never computes outcomes. `received_at` is stored for diagnostics only and is not an input to any domain result (TX6).
- [TX29] Pauses: a trigger enforces that `to_date` only moves earlier (L4).

**PowerSync sync rules (sketch; finalize in the sync spike).** Three buckets per user:

| Bucket           | Contents                                                                                                                                                        |
| ---------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `own`            | The user's own rows in every table: all columns, all entries, settings                                                                                          |
| `member_items`   | Items, versions, events, pauses, overrides and `item_members` of items the user belongs to                                                                      |
| `member_entries` | Entries of those items, selecting only columns safe to share (no `note`; rating and private entries excluded); and a partner's linked-item entries for pairings |

## 6. Repository and use-case layer (`tend_data`)

- [TX30] Repository interfaces (defined in `tend_domain`): `ItemRepository`, `EntryRepository` (append, watch, effective log), `SettingsRepository`, `PauseRepository`, `ReminderRepository`. Implementations use PowerSync's SQLite API.
- [TX31] **Writes are transactions.** A use case that writes more than one row (for example "undo" is one `void` entry; "edit schedule" is one new version; "purge" is many deletes) is one SQLite transaction.
- [TX32] Writes are idempotent by `idempotency_key`. The key for a notification Done is derived from the notification id and the occurrence key, so a double tap or a retry writes one entry.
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
- [TX40] An adapter **reconciles** the plan with the OS: it diffs against `scheduled_notifications` and schedules, updates or cancels only what changed. The OS is never the source of truth.
- [TX41] **Rolling horizon.** Schedule every occurrence of each item within 7 days, and at most 48 notifications in total (nearest first), staying under Android's per-app alarm limits. A periodic WorkManager task and every app open top the horizon up. Planning days ahead, not only the next occurrence, is what keeps reminders coming on phones that will not start the app in the background (decided 5 Dec 2026, after HyperOS blocked the top-up task while Autostart was off).
- [TX42] Re-plan after any change to definitions, entries, pauses, overrides or settings, after a device reboot, and after a time-zone or time change.
- [TX43] Suppression: with `onlyIfUnmet`, a planned notification for a completed or skipped occurrence is cancelled at the next plan (RM2). An ignored or dismissed notification never writes an entry (RM4).

**Android specifics (verify in the stack spike)**

- Exact reminder times need `SCHEDULE_EXACT_ALARM` (or `USE_EXACT_ALARM`); for the sideloaded APK this is acceptable, for a store build it needs review. Fall back to inexact windows if the permission is denied, and say so in the UI.
- A boot receiver re-plans after reboot. Battery-optimisation or OEM task-killers can still delay alarms; the first-run checklist explains how to exempt the app. On Xiaomi (HyperOS) that means **Autostart** on, **Battery saver: No restrictions**, and **Floating notifications** on for Tend: without Autostart no background task runs at all, and floating notifications start off.
- Notification permission (Android 13+) is requested when the first reminder is set, not at launch.

**Done action**

- [TX44] The Done action runs in a **background isolate**, opens the database itself, calls the same domain write function as the UI, appends the entry, re-plans, and cancels the notification. It must work with the app killed.
- [TX45] Server push (v0.2+) is a **hint to sync**, never data. On receipt the app syncs; a newly arrived completion entry causes the next plan to cancel the matching reminder (v0.3: clearing another member's reminder).

## 9. Sync (v0.2 and later)

### 9.1 Model

Local-first. The device database is the working copy; PowerSync streams the sync-rule buckets down and uploads the local write queue through a connector.

- [TX46] The upload connector sends rows to Supabase by table. Inserts to append-only tables are plain inserts (idempotent by `id`). LWW tables upsert by primary key. A failed upload is retried with exponential backoff; a row that fails validation permanently is quarantined locally and surfaced, never silently dropped.
- [TX47] Offline writes are durable: they are in the SQLite write queue until acknowledged, across app restarts.
- [TX48] Sync status (offline, syncing, up to date, error) is a value the UI can show; solo use never depends on it.

### 9.2 Conflict rules

The rules are domain spec 12.4, tested as in section 12.

| Situation                                              | Rule                                                                         |
| ------------------------------------------------------ | ---------------------------------------------------------------------------- |
| Same shared occurrence completed offline by two people | Both entries kept; it counts once; credit to the earlier `recorded_at` (SY2) |
| Undo                                                   | A `void` retracts only the voider's own entry (SY3, TX26)                    |
| Two edits to a shared definition                       | Last write wins per field, as a new version (SY4)                            |
| Together copies                                        | No conflict possible: each person writes only to their own copy              |
| Clock skew                                             | Order `(recorded_at, device_id, id)` (SY6, TX6)                              |
| Period boundaries                                      | Item zone (SY5, T5)                                                          |
| Pause end set twice                                    | L4: the end only moves earlier; the earliest wins (TX29)                     |

### 9.3 Accounts and the local-to-account move

- Sign-in is not needed for solo use and is never asked at first launch. It starts at the first "+ Add someone" or when an invite is opened.
- **Method (Assumed): email one-time code**, avoiding deep-link dependence on a sideloaded APK. The owner may choose Google sign-in instead.
- [TX49] On first sign-in the local user id is **replaced by the account id** in one local transaction: every `user_id` and `created_by` on local rows is rewritten (the one allowed mutation of append-only rows, TX12), then sync is enabled. There must be no duplicates and no merging of two accounts. A second device signing in to an account that already has data simply pulls; its own local rows, if any, are uploaded by id so duplicates cannot occur.
- Auth tokens live in secure storage, never in the database or logs.

### 9.4 Invites (Assumed)

An invite is a row in `invites`. The owner shares a link to a static page with the APK download, a one-page install guide and the invite code; the app accepts the code pasted or by opening the link. Target: a friend joins in under 5 minutes, unaided.

## 10. Export and import

- [TX50] Export is JSON with a `formatVersion`, containing **sources only** (domain XP1): items with all versions, entries, events, pauses, overrides, sub-items, meters, sessions, reminders, categories, tags, settings and the preset ids used. Derived values and caches are never exported.
- [TX51] It is valid with zero items, written with stable key order so exports diff cleanly, and has an integrity block (counts and a hash) so a truncated file is detected.
- [TX52] Import is idempotent: rows whose `id` or `idempotency_key` already exist are skipped, except that a pause already present takes the file's end when it is earlier (L4); the report says how many were added and skipped, and how many pauses ended sooner (XP3). Unknown `formatVersion` is rejected with a clear message; older versions are converted only if a converter exists (XP4).
- Export is also the manual backup, and it can be restored on a fresh install.

## 11. Security and privacy

- [TX53] Privacy fields are enforced twice: by the repository on device (a private entry is never put in a shared export or shared bucket) and by RLS and sync rules on the server (TX27).
- [TX54] The local database is in the app's private storage. **Cloud auto-backup is disabled** for the database (Assumed), because export and sync already cover recovery and the data is personal. Revisit if users expect restore-on-new-phone.
- [TX55] No analytics or advertising SDKs in v1. Diagnostics are a local error log with no content; crash reporting, if added, is opt-in and strips payloads.
- [TX56] Secrets (Supabase keys, FCM config, signing keystore) are not in the repository. The build reads them from a local env file via `--dart-define-from-file`; the anon key is public by design and protected by RLS.
- The hosted operator can read synced data until encryption exists (later). Partners are told.
- Database encryption at rest (for example SQLCipher) is planned for later, not v1; whether PowerSync supports it is checked then.

## 12. Testing

**Domain tests (`tend_domain`)**

- [TX57] Every domain rule ID has at least one test with the ID in its name (domain Q1). A script (`tool/check_rule_tests.dart`) lists rule IDs in the domain spec and fails the build if any lacks a test, once the corresponding feature is in scope for the build. Rules not yet in scope are listed with a reason in `tool/rule_tests_exempt.txt`; an exemption for a rule that has a test also fails, so the list only shrinks.
- [TX58] **Pure by construction:** tests need no clock, database, platform or network (Q2). A fake `Clock` and a fixed `today` are the only time sources.
- [TX59] **Property tests** (Q3): entry order does not change results; `void` then re-add restores results; `asOf` before an entry's `recorded_at` ignores it; evaluation is idempotent.
- [TX60] **Golden tests** for every worked example (domain 16) and every edge-case row (domain 15); **boundary tests** for day start, week start, DST, month ends and leap days (Q5).
- [TX61] **Reference vectors:** a shared set of JSON scenarios (`definitions + entries + settings + today -> expected results`) lives in the repo, in `reference-vectors/`, one file per case. Inputs use the export file's `data` block (XP), read with `readExportData`; the expected results cover every period (with each track's value), the item view and the Today rows. The same vectors run in `tend_domain` and, if a server-side check is ever written, against it, so two implementations cannot drift. The cases are built in `tend_domain`'s `test/vectors/scenarios.dart` and written by `test/vectors/make.dart`; a test fails while the files and the scenarios disagree. The folder's README defines the format.

**Data and sync tests**

- Repository tests against a real SQLite database: transactions, idempotency, append-only enforcement, watermarks and cache invalidation.
- [TX62] **Sync simulation harness:** two in-memory device databases and a fake server that can partition, reorder, duplicate and delay messages. Every row of 9.2 is a test, plus: offline double completion, replayed upload, id rewrite on sign-in with no duplicates, and a purge on one device.
- Migration tests per TX21; server migrations and RLS tested against a local Postgres with policies exercised as different users.

**App tests**

- Widget tests for each screen's states (empty, loading, error, offline, done) and for plain-words rules (no internal terms shown).
- **Manual checklist per stage:** add from a preset in under 10 seconds; done in one tap from Today and from the notification with the app killed; undo toast; airplane mode and everything solo works; export opens as valid JSON.

**Performance tests:** benchmarks for Today recompute with 300 items and 50,000 entries, run in CI on a fixture database, failing on a regression beyond a set margin (budgets in section 1).

**Checks that must pass:** `dart format --set-exit-if-changed`, `dart analyze`, `dart test`, `flutter analyze`, `flutter test`, and the rule-ID coverage script.

## 13. Spikes (each is a gate)

**Stack spike, before v0.1 is declared done**

1. The domain package passes its tests and runs inside the app on a phone.
2. PowerSync works local-only on a phone; schema, watch queries and background-isolate access (TX34) behave.
3. A reminder fires with the app killed, and its Done button appends an entry (TX44).
4. Exact-alarm behaviour, reboot re-plan and the 48-notification horizon (TX41) are confirmed on at least two OEMs.
5. Budgets in section 1 are measured on a mid-range phone, and TX9's threshold is set.
6. A home-screen widget shows Today (a Should; it never blocks).
7. Minimum Android version is chosen (section 15).

**Sync spike, before v0.2**

1. Two phones sync a Together item; the finalized sync rules (section 5) hide private columns from the partner.
2. A server push reaches the other phone and triggers a sync (TX45).
3. Items created with no account move into a new account on sign-in with no duplicates (TX49).
4. Postgres `timestamptz` and `date` round-trip through PowerSync as the text formats in TX14.
5. Free-tier limits and pausing of the hosted backend are checked; self-hosting realism is assessed (section 14).

## 14. Build, environments and release

- [TX63] **Environments:** `dev` and `prod` Supabase projects, selected by a `--dart-define-from-file` env file. All server addresses and keys live in one `TendConfig` value read at startup (self-hosting groundwork).
- [TX64] The Flutter and Dart SDK versions are pinned in the repo and in CI; a pre-push hook (`.githooks/pre-push`, installed with `sh tool/install_hooks.sh`) makes sure every branch being pushed has passed every check from section 12 (`tool/check.sh`). The checks run side by side, except the speed test, which measures time. Code that has passed is noted in the clone by its git tree, so pushing it again does not run them again; any change does. Several branches go in one push. One that has not passed and is not checked out is refused, since only the code in the working folder can be tested.
- [TX65] Release: `flutter build apk --release`, signed with a keystore kept outside the repo; the version name follows the stage (`0.1.0`, `0.2.0`, ...) with an incrementing build number. Each release is a tagged commit.
- [TX66] Distribution is a signed APK plus a static page (download, one-page install guide, invite code). App stores, iOS and PC come later; store builds need the exact-alarm and backup policies revisited.

**Later (designed, not built)**

- **Self-hosting:** a "Use your own server" link at sign-in; invite links carry the server address. Android push needs the app's Firebase credentials, so a self-hosted server needs a push relay run by the owner or goes without push. Google sign-in needs an OAuth client per server, so email codes are the easier path. Supabase's Docker stack plus PowerSync's open edition is realistic for technical users only.
- **Encryption at rest and end-to-end**, **iOS**, **PC and web builds**, **Health Connect**, **location reminders**, and the **engagement** package.

## 15. Decisions and open questions

| #   | Decision                                                                                         | Status                                                                                                  |
| --- | ------------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------- |
| 1   | Flutter (Dart), Android only in v1                                                               | Decided                                                                                                 |
| 2   | Pure Dart domain package; evaluation is a pure function (TX1, TX4, TX5)                          | Decided                                                                                                 |
| 3   | PowerSync SQLite as the local store from v0.1                                                    | Decided; verify in the stack spike                                                                      |
| 4   | Supabase + PowerSync for sync                                                                    | Assumed; re-evaluate with self-hosting                                                                  |
| 5   | Append-only entries, versions, overrides and events, enforced on device and server (TX12, TX25)  | Decided                                                                                                 |
| 6   | Instants as ISO UTC text, dates as `YYYY-MM-DD` (TX14)                                           | Decided; verify round trip                                                                              |
| 7   | Integrity in code, not foreign keys (TX17)                                                       | Decided                                                                                                 |
| 8   | Archive state derived from `item_events`                                                         | Decided                                                                                                 |
| 9   | `pauses.to_date` only moves earlier (L4)                                                         | Decided                                                                                                 |
| 10  | Notifications: plan in the domain, reconcile in an adapter, rolling horizon of 48 (TX39 to TX41) | Assumed                                                                                                 |
| 11  | Sign-in by email one-time code                                                                   | Assumed                                                                                                 |
| 12  | Push via Firebase Cloud Messaging as a sync hint                                                 | Assumed                                                                                                 |
| 13  | State management: Riverpod                                                                       | Assumed                                                                                                 |
| 14  | Cloud auto-backup disabled for the database                                                      | Assumed                                                                                                 |
| 15  | No analytics SDKs in v1                                                                          | Decided                                                                                                 |
| 16  | `dev` and `prod` Supabase projects, config by env file                                           | Assumed                                                                                                 |
| 17  | **Minimum Android version**                                                                      | **Decided 5 Dec 2026: Android 8.0 (API 26).** Notification channels, where reminder importance and floating notifications live, start there; Flutter needs 24, WorkManager 23. Exact alarms (31) and the notification permission (33) are asked for only where they exist. |
| 18  | **Evaluation isolate threshold** (TX9)                                                           | Open: set from spike measurements                                                                       |
| 19  | **Server-side validation depth** (how much of the domain rules the server re-checks beyond TX26) | Open: start with TX26 only                                                                              |
| 20  | **Backend for self-hosting** (confirm Supabase + PowerSync vs alternatives)                      | Open                                                                                                    |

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
