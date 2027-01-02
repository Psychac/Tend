# Tend domain specification

**Status:** current. Version 3.23, 2 January 2027; what each version changed is in 18.6. This is the authority on what Tend computes and why. The code follows it; what is built and what is not is in [tend-delivery.md](tend-delivery.md).

Built from [reference/habit-apps-research.md](reference/habit-apps-research.md), the source of truth for the model, and aligned with [tend-product.md](tend-product.md).

---

## 1. About this document

### 1.1 What it covers

This document defines the behaviour of the system independent of storage, platform and screens: what an item is, what a person records, how schedules produce expectations, how results, streaks and strength are derived, and how people share items.

| Question                                              | Document                               |
| ----------------------------------------------------- | -------------------------------------- |
| What are we building and why?                         | [tend-product.md](tend-product.md)     |
| What does the app compute?                            | **this document**                      |
| How is it built (stack, schema, sync, notifications)? | [tend-tech-spec.md](tend-tech-spec.md) |
| What do screens look like?                            | [tend-ux-spec.md](tend-ux-spec.md)     |
| What ships when?                                      | [tend-delivery.md](tend-delivery.md)   |

### 1.2 Conventions

- Rules carry stable IDs such as `[E3]`. One rule maps to at least one test (Q1). **Section numbers may change; rule IDs do not.** Appendix A maps ID prefixes to sections.
- Every default value is a setting (X8). Where a default is stated, it is the value used when nothing else is configured (ST1).
- Type sketches show shape only. Implementations may name things differently as long as the behaviour is the same.
- Features are marked **specified**, **reserved** (named so the model leaves room, not designed) or **extension** (designed, not scheduled). The maturity of each area is in 3.3.

### 1.3 Glossary

| Term           | Meaning                                                                                                                                               |
| -------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Item**       | The thing a person tracks: "Take meds", "Clean the fridge", "Call the dentist". The product plan calls it an item; the research called it an activity |
| **Structure**  | How an item was created: `simple`, `routine` or `goal`. Fixed at creation                                                                             |
| **Profile**    | Habit, task, chore, routine or goal: the behaviour an item has. **Derived**, never chosen (4.3)                                                       |
| **Version**    | An immutable definition of an item (schedule, tracks, policy) that applies from a date                                                                |
| **Schedule**   | When something is expected                                                                                                                            |
| **Track**      | One measured quantity of an item: a measurement type plus an optional target                                                                          |
| **Target**     | What counts as success for a track in a period                                                                                                        |
| **Period**     | The span in which one expectation is judged (a day, a week, an interval)                                                                              |
| **Occurrence** | One expected instance: a period with its resolved target                                                                                              |
| **Entry**      | One recorded fact about what a person did. Append-only                                                                                                |
| **Sub-item**   | A checklist item, routine step or goal milestone                                                                                                      |
| **Meter**      | A running reading such as an odometer or hour counter                                                                                                 |
| **Event**      | A lifecycle record: archive, restore, goal status                                                                                                     |
| **Pause**      | A date range in which missed periods are excused                                                                                                      |
| **Override**   | A plan change for one occurrence: move it                                                                                                             |

---

## 2. Principles

1. **[X1] Entries are truth.** Everything a person did is an append-only entry. Everything else (due, done, missed, streak, strength, progress, status text) is derived from definitions, entries and today. Derived values are never the source of anything. Caches may exist but are rebuildable.
2. **[X2] Separate what the research separates.** Definition is not history. Schedule is not target. Measurement is not input method. Plan (calendar) is not actual (entry) is not notification (reminder). Streak is not strength. Tracking is not gamification.
3. **[X3] Events are more fundamental than the period that displays them.** A weekly view is a view over daily facts.
4. **[X4] Behaviours keep their own rules.** Habit, task, chore, routine and goal behave differently and share infrastructure. The engine has separate evaluation strategies for them, but the person never has to choose one (X9).
5. **[X5] Edits never rewrite history.** Definitions are versioned; entries are immutable; corrections are new entries.
6. **[X6] Missing is not failing.** Ignoring a reminder, or not opening the app, never produces a failure by itself.
7. **[X7] Local-first and deterministic.** The same entries, definitions, `today` and settings give the same results on any device.
8. **[X8] Configurable by design.** Anything that can reasonably be a setting is a setting, with a sensible default (4.6). Defaults are chosen for the common case and are never hard-coded rules.
9. **[X9] One item, no forced classification.** A person creates an item, not a "habit" or a "task". The app works out the profile from how the item is set up (4.3); the person can override it under More options.
10. **[X10] Powerful model, calm interface.** Everything configurable is in the model; the interface shows smart defaults first, a few options second, and the rest behind More options. A new person should not need Settings in their first week.

**Naming.** The research uses "goal" for two things. Here the measurable success condition of a track is a **target**; **goal** (the profile) is a long-term outcome.

---

## 3. Architecture and scope

### 3.1 Layers

Four layers, each depending only on those above it.

| Layer                       | Contents                                                                                             |
| --------------------------- | ---------------------------------------------------------------------------------------------------- |
| 1. Core                     | Item and its profiles (habit, task, chore, routine, goal); category, tag                             |
| 2. Shared infrastructure    | Entry log, measurement, scheduling, sub-items and checklists, timers, reminders, calendar projection |
| 3. Evaluation and analytics | Period evaluation, streak, strength, metrics, caches, views                                          |
| 4. Engagement (extension)   | Scoring, progression, rewards, achievements, challenges                                              |

- **[A1]** Layers 1 to 3 work with layer 4 absent. Layer 4 only reads entries and derived results; it never writes to them.

### 3.2 Scope boundaries

- **[SP1]** **Dependencies** (tasks and routine ordering), **priority** and **calendar blocks** are in the model but **off and hidden by default** (`features`, 4.6). Tend is not a project manager or a calendar replacement; these exist for people who turn them on.
- **[SP2]** Cost recorded on a chore completion is reference only. Tend does no accounting.
- **[SP3]** Asset inventory is parked. Upkeep items attached to a thing stay in scope.
- **[SP4]** Engagement (section 14) is an extension, not part of v1 or v2.

### 3.3 Maturity of each area

| Area                                                                         | Status                                                                 |
| ---------------------------------------------------------------------------- | ---------------------------------------------------------------------- |
| Items, versions, entries, scheduling, evaluation, profiles (sections 4 to 8) | Specified                                                              |
| Timers, reminders, calendar, views, analytics, privacy, export (9 to 11, 13) | Specified                                                              |
| Social (12) | Specified. Built: Anyone, Take turns, collaborate. Not built: Everyone, compete |
| Minimum version (5.5)                                                        | Specified; ships in v2 (MV5)                                           |
| Usage, trigger and any-of schedules (6.2)                                    | Specified; usage schedules reach the UI at v2; `Condition` is reserved |
| Engagement (14)                                                              | Extension; not scheduled                                               |
| Goal hierarchies, strict per-slot rules beyond 6.4                           | Reserved                                                               |

---

## 4. The item

### 4.1 Item

```
Item {
  id
  structure       // simple | routine | goal; fixed at creation (U1)
  name, notes?, categoryId?, tags[]
  colour, icon    // how it looks (AP1)
  timezone        // IANA zone, fixed at creation (T5)
  mode            // just_me | shared | together (12.1)
  members[]       // for shared items
  presetId?
  createdBy, createdAt
  versions[]      // append-only, ordered by effectiveFrom (4.2)
  events[]        // append-only lifecycle events (4.4)
}
profile           // derived: habit | task | chore | routine | goal (4.3)
```

`structure` never changes. `profile` is derived from the current version and may change when a new version changes the schedule; history is not rewritten.

- **[AP1]** Every item has a **colour** and an **icon**, which the person picks. `colour` is a key from a fixed palette (`rose`, `blue`, `amber`, `violet`, `green`, `teal`, `coral`, `prussian`, `absinthe`, `rosewood`) and `icon` is a key from a fixed icon set. Both are keys, not raw values, so a palette or icon redesign changes how every item looks without touching data. The keys and how they are drawn are in [tend-ux-spec.md](tend-ux-spec.md) section 8.
- **[AP2]** A new item takes its colour and icon from its preset (PR1). With no preset, the icon comes from the words in the name: each icon has words and phrases that suggest it ("guitar", "social media"). The longest phrase wins, then the last word ("Walk the dog" is the dog), and what follows "before", "after", "with" and the like counts only when nothing before it matches ("Read before bed" is the book). With no match it is a plain dot. The colour is the palette key used least among the person's active items. The person can change either at any time.
- **[AP3]** An unknown key (for example from a newer app's export) is kept as it is and drawn with the fallback (`teal`, the plain dot). It is never rewritten or refused.

### 4.2 Versions

```
ItemVersion {
  id, effectiveFrom: LocalDate
  tracks[]        // measurement and target pairs (5.3)
  schedule        // section 6
  policy          // behaviour, partial policy, grace, streak, switches, consequences (section 7)
  extra           // profile-specific data: task rules, chore interval, routine steps, goal links
}
```

- **[V1]** Editing a definition appends a version. Old versions are never changed.
- **[V2]** **A period is judged under the version in effect on the period's first day.** A new version applies to periods that start on or after its `effectiveFrom`. A period already open finishes under the version it started with.
- **[V3]** The default `effectiveFrom` is the start of the next period ("from next week" for a weekly habit, "from today" for a daily one). The person may choose the start of the **current** open period, which re-evaluates that period only. Closed periods are never re-judged by an edit.
- **[V3b]** While an edit waits to start, the edit screen shows it and a further edit changes it and starts with it, so changing one's mind before it starts works, and nothing it said is lost.
- **[V3a]** When the new schedule has longer, calendar-fixed periods (a week or month quota, or `Every` with an anchor) and its period around the default start began earlier, the new version starts at the end of that period instead, and the old schedule runs until then. Example: daily edited to "3 times a week" on Wednesday 25 Nov keeps the daily expectation through Sunday 29 Nov; the weekly quota starts Monday 30 Nov. No day is left without an expectation.
- **[V4]** Entries store the unit they were recorded in. A unit change mid-history is a new track; amounts are never silently converted.

Presentational data (name, notes, colour, icon, category, tags, reminders) is not versioned. Changing it never changes a past result.

### 4.3 Profiles

- **[U1]** There is **one entity**. The person never picks "task", "chore" or "habit": those labels are never shown. They do choose the behaviour, in plain words (U3, U6). Besides the normal path (`structure: simple`) there are two creation paths that the person describes rather than classifies: **Group steps** (`structure: routine`) and **Goal** (`structure: goal`).
- **[U2]** For `structure: simple` the profile is derived from the current schedule. Three switches carry the behaviour; a profile is their default bundle.

| Setup                                                                                         | Profile                                     | A miss is judged as                    | Streak and strength   | Calendar projection                    |
| --------------------------------------------------------------------------------------------- | ------------------------------------------- | -------------------------------------- | --------------------- | -------------------------------------- |
| `OneTime`                                                                                     | task                                        | overdue only (`onMiss: overdue`)       | no                    | manual                                 |
| `AfterCompletion`, `Usage` or `Triggered`                                                     | chore                                       | overdue only                           | no                    | manual                                 |
| `AnyOf`                                                                                       | follows its members (state-based, so chore) | overdue only                           | no                    | manual                                 |
| Calendar schedule recurring at least every `habitMaxPeriodDays` (default 7), or `PeriodQuota` | habit                                       | `failed` or `partial` (`onMiss: fail`) | yes (`trackStreak`)   | automatic if a slot or estimate exists |
| Calendar schedule recurring less often                                                        | recurring task                              | overdue only                           | no                    | manual                                 |
| `AsNeeded`                                                                                    | habit without periods (HB3)                 | never                                  | none; days since last | none                                   |
| Any `avoid*` policy                                                                           | habit                                       | per 7.3                                | per K7                | none                                   |

- **[U3]** `onMiss` (`fail` or `overdue`), `trackStreak` (on or off) and `habitMaxPeriodDays` are settings. A preset may set them and the person can change them under More options. On screen the two switches are one choice, **"If you miss one"**: "It counts as missed" (`onMiss: fail`, streak on) or "It waits until you do it" (`onMiss: overdue`, no streak). The default (U2) is selected to start with. The choice is not offered for `OneTime`, `AfterCompletion` or `AsNeeded`, which always wait (TK2, CH1, HB3). Example: "Change bedsheets weekly" is a habit by the default rule, and its preset sets `onMiss: overdue` so a missed week is overdue, not failed.
- **[U4]** `onMiss: overdue` uses the overdue and severity rules (S4, S4a, TK6) and never produces `failed`. `onMiss: fail` uses the period evaluation in 7.3.
- **[U5]** The profile can change when a new version changes the schedule. History keeps the profile it was judged under (V2).
- **[U6]** A version **stores** its `onMiss` and `trackStreak` when it is saved: the person's choice, or the default (U2) as it resolves at that moment. They are never worked out again later, so a change to the default rule or to `habitMaxPeriodDays` never re-judges a saved version. Data saved before this rule gets the default written in once, when it is loaded or imported. Example: "Pay rent, last day of the month" is saved as "waits until you do it"; if the habit cut-off later changes, its past months keep how they were judged. Changing the choice is an edit (V3): it applies from the next period.

Section 8 describes the rules of each profile.

### 4.4 Lifecycle

```
active ──archive──> archived ──restore──> active
                        │
                        └──purge (explicit, irreversible)──> (gone)
```

- **[L1]** **Archive and restore are events**, not a flag, so the archived intervals are known. Archiving hides the item, stops reminders and stops new entries; all history stays. Periods that closed while archived are `skipped(reason: archived)`, not misses.
- **[L2]** A **pause** is a range `{from, to?}` on one item or on all items (vacation). An open-ended pause has no `to`. A period whose **last day** falls in a pause and that is not otherwise met is `skipped(reason: pause)`. Entries made during a pause are accepted and count.
- **[L2a]** A period with no fixed last day (a chore not yet done), and anything with `onMiss: overdue` past its last day (a one-off, a recurring task), is judged by today instead: a pause hides it only while the pause lasts, and once the pause ends it is due or overdue again. A thing that is never failed (TK2, CH1) is never lost to a pause. What decides this is the version's stored `onMiss` (U6), not the kind of schedule: something set to fail on a miss keeps L2, so a pause over its last day skips it. Example: "Monthly expense report" due on the 15th, waits until done, paused 10 to 20 Nov: hidden until 20 Nov, overdue from 21 Nov.
- **[L2b]** **Paused days and lateness.** For something overdue, `pauseLateness` (stored on the version, under More options as **"While paused"**) says whether days inside a pause count as days late (S4a): `waits` (default, "Waits for me") leaves them out; `keepsDeadline` ("Keeps its deadline") counts every day from the real due date. Either way the pause hides it while it lasts (L2a). It applies to any pause, including one that starts after the item is already overdue. Example: a one-off due 8 Nov, pause 6 to 9 Nov, today 12 Nov: `waits` is 3 days late, `keepsDeadline` 4 days. Paying rent is a natural `keepsDeadline`.
- **[L2c]** **On a Shared item a pause is for everyone on it**, as a skip and an archive are, whoever paused it, and anyone on it can resume it (L4). Nobody is reminded and nobody's turn is missed meanwhile. A pause of all items, and one on a Together copy, stays the person's own.
- **[L3]** **Purge** is separate from archive, needs explicit confirmation, and is the only way history is destroyed. On a shared item only its creator may purge; other members leave instead (12.2).
- **[L4]** A pause's end **only moves earlier**. Resuming sets the end to the day before resuming, whether the pause was open-ended or dated (paused until 10 Dec, resumed on 2 Dec: the end becomes 1 Dec). An end is never moved later or removed; to pause for longer, add a new pause. When two devices end the same pause on different days, the **earliest end wins**, so any sync order gives the same result. Ending a pause that has not started yet makes its end fall before its start, so it covers no days; the row stays, showing it was planned and called off.
- **[L5]** Goals have status events too: `achieved`, `abandoned`, `paused`, `resumed` (PG5). Events are append-only and carry a date and the user who recorded them.

### 4.5 Time and calendar

| Setting        | Default | Meaning                                                                       |
| -------------- | ------- | ----------------------------------------------------------------------------- |
| `homeTimezone` | device  | Default zone for new items. Each item keeps its own (T5)                      |
| `dayStartHour` | 0       | The tracking day rolls over at this local hour (for example 4 for night owls) |
| `weekStart`    | Monday  | First day of a week period                                                    |

- **[T1]** `occurredOn` (the tracking date) of an instant is `date(localTime(instant, item.timezone) − dayStartHour)`. It is computed **once, at write time**, and stored on the entry.
- **[T1a]** A time of day before `dayStartHour` comes at the **end** of the tracking day, after midnight. Example: with a day that starts at 4 am, Monday's 00:30 is 00:30 on Tuesday's date.
- **[T2]** Changing `dayStartHour`, `weekStart` or a zone affects only future entries and future period boundaries. Stored `occurredOn` values are never re-bucketed.
- **[T2a]** A change of `weekStart` is stored with the date it takes effect. The week in progress keeps its start and is stretched until the day before the first week on the new start (8 to 13 days, same target); past weeks never move. Example: Monday to Sunday on Wednesday 25 Nov: the week of Monday 23 Nov runs to Saturday 5 Dec, then weeks start on Sunday 6 Dec. Changing again before it takes effect replaces the pending change.
- **[T3]** A period closes at the next day start after its last day, plus grace (P1).
- **[T4]** Durations are measured in instants, so daylight saving never changes a duration.
- **[T5]** **Each item has its own timezone**, fixed at creation and defaulting to `homeTimezone`. Periods, `occurredOn` and "today" for that item are computed in it, so every member of a shared item sees the same period boundaries. Each entry still records the zone of the device it was written on (`tz`) for display. Changing an item's zone is a new version that applies to future periods only (T2).

### 4.6 Settings

Every default in this specification is a setting. Settings that change how a period is judged live **inside the item version**, so changing them is versioned and never rewrites history (V1 to V3). Settings about the user live at user level and affect the future only (T2).

| Setting                                                     | Lives in            | Default                                           | Rule       |
| ----------------------------------------------------------- | ------------------- | ------------------------------------------------- | ---------- |
| `homeTimezone`, `dayStartHour`, `weekStart`                 | user                | device / 0 / Monday                               | 4.5        |
| `futureTolerance`                                           | user                | 5 minutes                                         | E7         |
| `graceDays`                                                 | version             | 0 (1-day periods), 1 (7 to 27 days), 3 (28+ days) | P1         |
| `partialPolicy`                                             | version             | neutral                                           | K3         |
| `missTolerance`                                             | version             | 1 (never miss twice)                              | K4         |
| `slotEvaluation`                                            | version             | total                                             | S8         |
| `limitResolution`                                           | version             | confirm                                           | 7.3        |
| `strengthHalfLife`                                          | version / user      | 14 day periods, 5 week periods                    | H2         |
| `minimumWeight`                                             | version             | 0.5                                               | MV3        |
| `habitMaxPeriodDays`, `trackStreak`, `onMiss`               | version             | 7, derived, derived                               | U2, U3     |
| `consequences`                                              | item / user default | none (user default off)                           | CQ2        |
| `severityBasis` and thresholds                              | item / user         | days late; 1, 3, 7, 14                            | S4a        |
| `pauseLateness`                                             | version             | waits                                             | L2b        |
| `overduePolicy`                                             | task                | collapse                                          | TK6        |
| `blocking`                                                  | task                | soft                                              | TK4        |
| `orderEnforcement`                                          | routine             | soft                                              | R5         |
| `oneOffLeadDays`                                            | user                | 7                                                 | DV1        |
| `reminders` on/off, `defaultReminderTime`                   | user                | on, 09:00                                         | 10.1       |
| `morningTime`, `afternoonTime`, `eveningTime`               | user                | 08:00, 13:00, 19:00                               | 6.4        |
| `afternoonStartHour`, `eveningStartHour`                    | user                | 12, 17                                            | DV1        |
| `dueSoonDays`                                               | user                | 7                                                 | CH2        |
| `snoozeMinutes`                                             | user                | 60                                                | RM3        |
| `undoSeconds`                                               | user                | 5                                                 | UX spec    |
| `clock24`                                                   | user                | false (12-hour clock)                             | UX spec    |
| `maxCountAmount`, `maxQuantityAmount`, `maxDurationSeconds` | user                | 10,000; 1,000,000; 86,400 (24 hours)              | E4         |
| `suggestRaiseAfter`, `suggestRaiseAfterWeekly`              | user                | 21 in a row, 6 in a row                           | DV4b       |
| `suggestShrinkAfter`                                        | user                | 3 of the last 5                                   | DV4b       |
| `suggestRaiseBy`                                            | user                | 10%                                               | DV4a       |
| `raiseNotNow`, `shrinkNotNow`, `rhythmNotNow`               | user                | none                                              | DV4a, DV4c, DV4d |
| `features`: `dependencies`, `calendarBlocks`, `priority`    | user                | off (hidden)                                      | SP1        |
| `maxConcurrentTimers`, `maxTimerSession`                    | user                | 1, 12 hours                                       | TM5, TM6   |
| `gamification` on/off                                       | user                | off                                               | section 14 |
| `backfillMultiplier`, `maxBackfillDays`                     | gamification        | 0.5, none                                         | GM4        |

- **[ST1]** **Resolution order:** item version, then category default, then user default, then app default. The first one set wins.
- **[ST2]** Settings are data, not code: they are part of export and import, and the evaluation function takes them as inputs (Q2), so results stay reproducible.

---

## 5. Entries and measurement

### 5.1 Entry

```
Entry {
  id, userId, deviceId, itemId
  trackId?, subItemId?, meterId?
  op            // add | set | reading | complete | skip | fail | snooze | cancel | trigger | void
  amount?       // for add, set and reading, in the track's unit (or a rating)
  slot?         // which time-of-day slot this was for (6.4)
  lineId?       // which line of its list was done (VR7)
  forPeriod?    // start date of the period it counts for (FP1)
  level?        // full | minimum (5.5); default full
  visibility    // private | shared (PV1)
  occurredOn    // tracking date (T1)
  occurredAt?   // instant, if a time of day is known
  recordedAt    // instant written
  tz, source    // source: manual | increment | timer | calendar | import | integration
  refs { timerSessionId?, blockId?, voids?, supersedes?, idempotencyKey }
  note?
}
```

### 5.2 Operations and rules

| Op         | Meaning                                                                                                             |
| ---------- | ------------------------------------------------------------------------------------------------------------------- |
| `add`      | Adds `amount` to the day's progress for the track                                                                   |
| `set`      | Replaces the day's progress with `amount`; `set 0` clears                                                           |
| `complete` | One action that meets the whole target of the period it falls in ("complete all")                                   |
| `skip`     | Intentionally not expected this period. Neutral                                                                     |
| `fail`     | The person states they did not do it. A deliberate resolution                                                       |
| `reading`  | Records an absolute meter value (odometer, hours) for usage schedules (6.2)                                         |
| `snooze`   | Hides the occurrence or its reminder until a date. No effect on evaluation                                          |
| `cancel`   | This occurrence is not expected (same effect as an `exclude` override). The period is `skipped(cancelled)`, neutral |
| `trigger`  | An event happened that opens an occurrence (6.2)                                                                    |
| `void`     | Retracts the entry named in `refs.voids`                                                                            |

- **[E1]** **Day progress** for a track on a date is a left fold over that day's effective `add` and `set` entries ordered by `(recordedAt, id)` (SY6): `add` increments, `set` replaces. `set` always applies to the **day** it carries, never to a whole week.
- **[E2]** **Period progress** is the sum of day progress over the period's days, or the count of days with progress above zero when the target aggregates by distinct days (5.4).
- **[E3]** `complete` makes the period count as meeting its target regardless of numeric progress. Numeric entries on the same period are still recorded.
- **[E4]** `amount` must be zero or more. To remove progress, `void` the entry or `set` a lower value. `add` never takes a negative. One `add` or `set` carries at most `maxCountAmount` for a count (default 10,000), `maxQuantityAmount` for a quantity (default 1,000,000) and `maxDurationSeconds` for a duration (default 86,400, 24 hours); more is refused as a likely typo, not counted. A rating is bounded by its scale (RT1).
- **[E5]** An entry is **effective** unless a `void` names it. A `void` cannot itself be voided; to undo a void, write a new entry.
- **[E6]** **Corrections.** An edit is a `void` plus a new entry whose `refs.supersedes` points at the old one. Entries are never mutated.
- **[E7]** **Retrospective logging.** `occurredOn` may be any past date. `recordedAt` always records when the entry was really made. An entry is "backfilled" when the tracking date of its `recordedAt` is after `occurredOn`. A future `occurredOn` is rejected for habits, chores and routines (an instant up to `futureTolerance` ahead of the device clock is accepted, to allow for clock error). Tasks get future dates only through the schedule, not through entries.
- **[E8]** `idempotencyKey` makes a double tap or a retried sync write one entry.
- **[E9]** **Resolution precedence** within a period: a met target always wins over `skip` and `fail`. Otherwise the latest effective `skip` or `fail` wins. A resolution entry applies to the period containing its `occurredOn`, or to `forPeriod` if set.
- **[E10]** **Reproducibility.** Every derived value can be computed "as of" an instant by ignoring entries with a later `recordedAt`, so past results can be explained and tested.
- **[E11]** **The only mutations of entries** are purge (L3) and the one-time rewrite of `userId` when a local-only user creates an account, which replaces the local id by the account id on that user's rows and changes nothing else. Normal operation never updates or deletes an entry.
- **[E12]** **Notes.** A person can write one note for each day they did an item: the `note` of their entry that day (the last that counts as done, or the one that already has a note), at most 1,000 characters. It is private (PV1), and goes with the entry when that is undone. Writing, changing or removing one is a `void` plus a copy that `supersedes` the entry (E6) with only the note changed. The copy **keeps the original's `recordedAt`**, unlike any other correction, because nothing about what was done has changed: credit (SY2), fold order (SY6) and other people's "Lately" stay as they were. Its `idempotencyKey` is made from the entry it replaces, so notes written offline on two phones leave one entry (E8). Read as of a moment before the note (E10), only the original counts.

### 5.3 Tracks and measurement

```
Track {
  id, label?, required: bool
  measurement { type, unit?, step?, scale? }
  target?                      // 5.4; absent for counters and unrated tracks
  minimumTarget?               // 5.5
  inputMethod                  // preference only (5.6)
}
```

| Type       | Stored as               | Example                   |
| ---------- | ----------------------- | ------------------------- |
| `boolean`  | complete or not         | Meditate                  |
| `count`    | whole number            | Cigarettes, workouts      |
| `duration` | seconds                 | Read 30 minutes           |
| `quantity` | number plus custom unit | 8 glasses, 5 km, 12 pages |
| `rating`   | whole number on a scale | Mood 1 to 5               |

- **[M1]** A boolean track is a count track with target 1 whose natural entry is `complete`.
- **[M2]** An item version holds a **list of tracks**, so one item can carry several independent targets or units ("30 minutes **and** 10 pages"). The first release shows one track in the UI; the model needs no change to add more.
- **[M3]** All required tracks must be met for the period to be met. Optional tracks are recorded and shown but never affect the result.

**Rating tracks** record how something was (mood, energy).

- **[RT1]** `scale { min, max, labels? }`, default 1 to 5. A rating is a `set` entry with `amount` in range; out of range is rejected.
- **[RT2]** The day's rating is the **latest effective** `set` that day. Several ratings per day are allowed (history keeps them all); `average` is available as an analytics view.
- **[RT3]** A rating track has no target by default, so its periods are `tracked` (neutral). An optional target (`atLeast` or `atMost`, aggregation `latest` or `average`) makes it evaluable.
- **[RT4]** Ratings are private unless explicitly marked shared (PV1).

### 5.4 Target

```
Target {
  comparator    // atLeast | atMost
  value
  aggregation   // sum | distinctDays (| latest | average for ratings)
  dayOverrides? // { weekday: value }
}
```

- **[G1]** `atLeast` is the normal "do this much" target. `atMost` is a limit (avoid habits, 8.1).
- **[G2]** `distinctDays` counts days with progress, so "gym on 3 different days" is not satisfied by three entries on one day.
- **[G3]** `dayOverrides` makes the target vary by weekday (45 minutes on Saturday, 20 on weekdays). The target is **resolved when the occurrence is generated** (S7), so the occurrence carries its own value.
- **[G3a]** A weekday with no override uses `value`. An override is on weekday 1 to 7 and follows the same checks as `value`: never negative, and with `perSlot` a multiple of the number of slots (S9). An `atLeast` override is never 0: a rest day is a day left out of the schedule. An `atMost` one can be ("none on weekdays, 2 on Saturday"). Example: a run every day with `value` 5 km and overrides Tuesday 6 and Saturday 10.
- **[G3b]** Weekday targets are offered on daily and picked-weekday schedules, for counts, amounts and time. A period longer than a day, such as "3 times a week", has one target. Changing them is an ordinary edit (V1 to V3): closed periods keep the target they had.
- **[G3c]** On an item with a list (VR4) each line can have a target of its own (`lineValues`), above 0 for an at-least target. A line without one has the base value. Not on a quota, whose target is how many times.
- **[G4]** A target never has a different period from the schedule. It always belongs to the period the schedule produces (6.3).

### 5.5 Minimum version

A smaller version of a target that still counts (the "two-minute rule").

- **[MV1]** A track may define `minimumTarget` (same comparator, smaller value) and an optional `minimumLabel`. An entry carries `level: full | minimum`.
- **[MV2]** A period met only at the minimum is `completed` with `reason: minimum`. It **counts fully** for the streak.
- **[MV3]** For strength, a minimum-level period counts at `minimumWeight` (default 0.5): `r = ratio × weight`, where the ratio is that of the minimum target.
- **[MV4]** Level is per entry. When both levels exist in a period, the full target is checked first; if it is not met, the minimum is checked.
- **[MV5]** Minimum version is **not in v1**; it ships in v2 (decided 23 Nov 2026). The model carries the fields from the start.
- **[MV6]** Only **at-least** tracks (counts, amounts, durations) can have a minimum. Check habits, rating tracks and avoid or limit habits cannot.
- **[MV7]** If a full entry follows a minimum entry in the same period, both stay (E5, append-only) and the period is `completed` at full level (MV4).
- **[MV8]** Reminders always ask for the full habit; a minimum never changes reminder behaviour. A minimum period is shown as a lighter cell in the grid and a "min" mark in history, never as a failure.

### 5.6 Input method

`increment(step)`, `manual`, `completeAll`, `timer`.

- **[I1]** Input method decides **how the UI records**, never how results are evaluated. The same duration habit can be logged by timer or by typing; both produce `add` entries, with `source` recording which.
- **[I2]** `increment(step)` writes `add step`. `manual` writes `add` or `set` as the person chose. `completeAll` writes `complete`. `timer` writes `add` from a stopped session (section 9).

### 5.7 Sub-items and checklists

A **sub-item** is a checklist item, a routine step or a goal milestone. Checklists are one piece of infrastructure used by every profile.

```
SubItem { id, itemId, text, order, optional?: bool, removedAt? }
```

- **[C1]** Checking a sub-item is an entry with `op: complete` and `subItemId`.
- **[C2]** For a recurring item the checklist **resets each period**: a sub-item is checked for a period if an effective `complete` entry with that `subItemId` falls in it.
- **[C3]** A target may take its progress from the checklist (`source: checklist`): progress is sub-items checked, and the target is all required ones by default. This gives partial completion (checked out of total).
- **[C4]** Task subtasks are sub-items. A subtask can later be promoted to its own item, which keeps its entries.
- **[C5]** A removed sub-item is soft-removed: it stays in history and stops being required from the next version or period.

### 5.8 Which period an entry counts for

- **[FP1]** An entry counts for the period named by `forPeriod` (the period's start date) if set, otherwise for the period containing `occurredOn`. All folds in E1 and E2 are applied per `(period, day)`, where the day is `occurredOn`.
- **[FP2]** **Done early or late** is explicit: the person logs against the next open period ("done early") or a past one, which sets `forPeriod`. Nothing is attached to a future period automatically. A chore due on the 1st and done on the 28th before is therefore recorded for the period due on the 1st.
- **[FP3]** An entry whose `forPeriod` matches no period (the schedule changed) is kept, ignored by evaluation and surfaced as a warning.
- **[FP4]** "Missed" is never stored. It is derived after grace. The person's explicit "I did not do it" is a `fail` entry.

---

## 6. Scheduling

A schedule answers **when is this expected**. A target answers **what counts as success**. Neither contains the other.

### 6.1 Schedule kinds

| Kind                       | Expectation                                                                        |
| -------------------------- | ---------------------------------------------------------------------------------- |
| `Every(n, unit, anchor)`   | Every n days, weeks, months or years from an anchor date. Daily is `Every(1, day)` |
| `Weekdays(set)`            | On the chosen weekdays                                                             |
| `MonthDays(set)`           | Chosen days of the month, including "last"                                         |
| `NthWeekday(n, weekday)`   | For example the second Tuesday, or the last Friday                                 |
| `YearDates(set)`           | Chosen month and day pairs                                                         |
| `SpecificDates(list)`      | An explicit list                                                                   |
| `PeriodQuota(period)`      | Anywhere in a week or month, no fixed day (3 times a week)                         |
| `AfterCompletion(n, unit)` | n units after it was last done                                                     |
| `OneTime(dueOn?)`          | A single occurrence, optionally due on a date                                      |
| `AsNeeded`                 | No expectation; just log when it happens                                           |

Common modifiers on every kind: `startOn`, `endOn?`, `excludedDates[]`, `slots[]` (6.4).

- **[S1]** Month arithmetic keeps the anchor day and clamps to month end (31 Jan, 28 Feb, 29 Feb in leap years). Yearly 29 Feb falls on 28 Feb in common years.
- **[S2]** `PeriodQuota(week)` with a count target of 3 means "three completions this week". The four daily and weekly combinations map exactly: daily-once is `Every(1, day)` with value 1, daily-many is value n, weekly-once is `PeriodQuota(week)` with value 1, weekly-many is value n.

### 6.2 State-based schedules

| Kind                      | Meaning                                                                                         |
| ------------------------- | ----------------------------------------------------------------------------------------------- |
| `Usage(meterId, every n)` | Due after the meter advances n units since the last completion ("every 10,000 km")              |
| `Triggered(eventName)`    | A `trigger` entry opens an occurrence that is due immediately ("after a storm", "after a trip") |
| `AnyOf(schedules[])`      | Due when the first of several schedules is due ("10,000 km or 12 months, whichever first")      |
| `Condition(expression)`   | Due when a derived value crosses a threshold. **Reserved**, not designed                        |

- **[UC1]** A **meter** is `{ id, unit, shared? }`. A `reading` entry records its absolute value.
- **[UC2]** Completing a usage item records the meter value at that moment in `amount`. `dueAtReading = thatAmount + n`.
- **[UC3]** Status is derived: `untilDue = dueAtReading − latestReading`, shown as distance or hours left. A projected due date from the recent rate of use is **display only**.
- **[UC4]** A usage item has the chore profile (4.3): overdue only, no streak.
- **[UC5]** `Condition(expression)` is **reserved**: not designed yet.
- **[UC6]** Reminders (10.1) accept non-time triggers: `onTrigger`, `whenUntilDue(lessThan)`. This leaves room for habit stacking later.

### 6.3 Periods and occurrences

An **occurrence** is one expected instance, generated deterministically from a version and a date range. Occurrences are derived, not stored.

```
Occurrence { itemId, versionId, periodStart, periodEnd, dueOn, target (resolved) }
```

| Schedule                                                                             | Period of one occurrence                                                                       |
| ------------------------------------------------------------------------------------ | ---------------------------------------------------------------------------------------------- |
| `Every(1, day)`, `Weekdays`, `MonthDays`, `NthWeekday`, `YearDates`, `SpecificDates` | One day                                                                                        |
| `Every(n, unit)` for n above 1 or a longer unit                                      | The n-unit span ending the day before the next occurrence                                      |
| `PeriodQuota(week or month)`                                                         | The week or month                                                                              |
| `AfterCompletion`                                                                    | From the day it becomes due (last effective completion plus n units) until the next occurrence |
| `OneTime`                                                                            | From `startOn` to `dueOn` (or open-ended)                                                      |

- **[S3]** `dueOn` is the day the thing is expected: the period start for chore-like occurrences, the period end for quotas, `dueOn` for one-time.
- **[S4]** A period is **overdue** when it is open, not met and `dueOn` is before today.
- **[S4a]** **Overdue severity** is derived from how overdue a period is: `none`, `mild`, `elevated`, `high`, `critical`. `severityBasis` is `daysLate` (default thresholds 1, 3, 7, 14 days) or `occurrences` (1, 2, 4, 8 missed occurrences). Thresholds are configurable per item, category and user (ST1). Severity changes only display, sort order and optional reminder escalation; it never changes a period state, a streak or strength. A collapsed row (TK6) shows "overdue ×N, since <date>" at the highest severity it covers.
- **[S5]** An entry on a day that belongs to no period (a Tuesday for a Monday, Wednesday, Friday habit) is **unscheduled activity**: kept in history and totals, ignored by period results. To count it, move an occurrence (6.5).
- **[S6]** `AfterCompletion` periods chain from **effective** completions. Backfilling or voiding an entry therefore recomputes later periods. This is intended and deterministic.
- **[S7]** `occurrences(version, from, to)` is a pure function of the schedule and the date range. Target resolution (`dayOverrides`) happens here.

### 6.4 Slots and times of day

`slots` is a list of `morning | afternoon | evening | HH:mm`. A named one stands for the time in the `morningTime`, `afternoonTime` and `eveningTime` settings (default 08:00, 13:00 and 19:00, 4.6): when it is reminded and where it sorts among set times.

Several slots are allowed only where a day can hold them: daily (`Every(1, day)`), picked weekdays, month days, nth weekdays, yearly and specific dates. A period is judged slot by slot only then, and only with an at-least target to share; otherwise it is judged on its total, and Today shows one row. Evaluation and Today use the same rule.

- **[S8]** `slotEvaluation` is `total` (default) or `perSlot`. With `total`, slots are **planning data** (reminders, calendar) and evaluation counts total progress: "medication twice daily" is `Every(1, day)` with a count target of 2 and slots `[morning, evening]`, and two doses in the morning still meet it.
- **[S9]** With `perSlot`, each slot is its own requirement. It is valid only when the target value is a multiple of the number of slots; each slot needs `value ÷ slots`. An entry counts toward the slot written on it; the app fills the slot in from the time of day and the person can change it. Entries with no slot count toward totals but toward no slot. The period `ratio` is slots met ÷ slots; the period is `completed` only when every slot is met, and `partial` at close if some are.

- **[CU1]** **A cue in the person's own words.** A schedule can say what it comes right after ("after breakfast", "before bed", "after the gym"), 1 to 60 letters, in `cue`. It is shown wherever its time of day is. `slots` then hold the part of the day the cue belongs to (breakfast and waking up: morning; lunch: afternoon; dinner and bed: evening), so it sorts and reminds like one; a cue that could be any time has none and is anytime. A cue changes no period and no result.

### 6.5 Occurrence overrides

```
OccurrenceOverride { itemId, originalPeriodStart, action: move(newDate) | exclude }
```

Append-only. `move` shifts one occurrence ("do Wednesday's session on Thursday"); `exclude` removes it from expectation without skipping. An override changes the plan, never an entry. For one-off removals the UI writes a `cancel` entry instead (5.2), which syncs and undoes like any other entry.

### 6.6 Variations

```
Schedule { ..., variations?: {
  by: weekday | list,
  lines[]: { id, name?, slots? },          // weekday: id is "1" (Monday) to "7"
  start?: { on, lineId },          // list: Next up, from this date
  onMissed?: again | carryOn       // list: again when left out
} }
Target   { ..., lineValues?: { lineId: value } }
Entry    { ..., lineId? }
```

An item can differ from one time to the next, by weekday or by a list that alternates. How much it asks for is on the target (`dayOverrides`, G3; `lineValues`, G3c); what it is called is here. When in the day it is due is here too (VR9).

**By weekday**

- **[VR1]** A weekday can have a **name** of its own ("Long run" on Saturday, "Legs" on Monday). A day without one goes by the item's name alone. It is still one item: a name never changes a result, a streak or the history.
- **[VR2]** The occurrence **carries** its name, as it carries its target (S7), and for a list its line. Today, reminders, the widget and the item page read it from there, so they always agree. A moved occurrence keeps its name.
- **[VR3]** Names are refused on a schedule that is not daily or picked weekdays (G3b), for a weekday outside 1 to 7, and when empty. Changing them is an ordinary edit (V1 to V3).

**A list that alternates**

- **[VR4]** An item can have a list of 2 to 12 **lines** that take turns ("Deep clean", "Quick clean"), on any schedule that comes round again: not a one-off or "Just log". Each line has an id that never changes, and a name, an amount of its own (G3c), or both. An item varies by weekday or by a list, never both.
- **[VR5]** **What comes next follows what was last done.** The line up is the one after the line last done; before anything is done it is the start's. A skipped, unfinished, missed or undone one stays up. "Done" is a completed period; on "N times a week" it is each session, so the list moves on within the week. A period still to come shows the line it has if everything before it is done.
- **[VR6]** With `carryOn` the list follows the **dates alone**: each date is one line on from the one before, whatever happened on it, a pause included. Bins work like this. It is refused where there are no dates to follow (a quota, "from the last time").
- **[VR7]** An entry records the line it was for, and **what was recorded wins**: that period is for that line, whatever was up, so adding an old completion later can change what is next but never the target of a period already logged. If a period's entries disagree, the latest counts. An entry with no line (an older version, an import) counts for the line that was up.
- **[VR8]** **Next up** is the list's `start`: from the date `on`, that line is up. Work done before `on` does not move it on. Set while today is open, it starts today; after today is done, it starts after it; one still waiting from an earlier day takes it too. An edit that changes the lines, their order or the schedule saves a new start with the line that is up, so Next up does not jump. A line's name is read from the newest version that has it, so a rename reaches history and a removed line keeps its name there.
- **[VR8a]** An edit that changes the list and not the rhythm starts with the period **today is in** (the choice V3 allows), so a list given to a weekly clean shows this week. If that period is already judged and the amounts changed too, it starts with the next one.

**Times that differ**

- **[VR9]** A weekday or a line can have **times of day of its own** (`slots`), in place of the item's; empty means anytime, left out means the item's. The occurrence carries them. They follow the checks of 6.4, and are refused on "N times a week". Something only ticked asks for as many ticks as that day has times, and a day with one is a plain tick. S9 looks at the times and the target of the same day or line; if any does not divide evenly, the item is judged on its total.
- **[VR10]** **Reminders follow them.** On, off, lead and repeat stay one choice for the item. Each of a day's own times is reminded at with the reminder the person has, and an anytime day at `defaultReminderTime`. Off stays off, so an item that is usually anytime, and so has no reminder, gets none from one day's time.

---

## 7. Evaluation

### 7.1 Behaviour policy

Chosen per version for habits and routines.

| Policy            | Target    | Success                                                                                              |
| ----------------- | --------- | ---------------------------------------------------------------------------------------------------- |
| `build` (default) | `atLeast` | Reach the target                                                                                     |
| `avoidCounter`    | none      | No pass or fail; the person logs occurrences and sees counts and time since last                     |
| `avoidLimit`      | `atMost`  | Stay at or under the limit. Shown as an **allowance counting down** (7.3); never completes by itself if nothing was logged |

### 7.2 Period result

```
PeriodResult { state, progress, target, ratio, reason? }
states: upcoming | open | completed | partial | failed | skipped | tracked | unconfirmed
```

| State         | Meaning                                                                                                   |
| ------------- | --------------------------------------------------------------------------------------------------------- |
| `upcoming`    | Period not yet started                                                                                    |
| `open`        | Started, not met, not yet closed                                                                          |
| `completed`   | Target met (for limits: stayed within it)                                                                 |
| `partial`     | Closed with some progress but under target                                                                |
| `failed`      | Closed with none, or limit exceeded, or an explicit `fail`                                                |
| `skipped`     | Intentionally not expected. `reason`: user, pause, archived, cancelled                                    |
| `tracked`     | `avoidCounter` and untargeted ratings: no evaluation, progress still reported                             |
| `unconfirmed` | `avoidLimit` only: the period closed with nothing logged. Neutral: never counts as success or failure |

`ratio` is `min(progress ÷ target, 1)`, used for strength and display.

### 7.3 Evaluation algorithm

For one occurrence, one required track, effective entries `E` and today `d`:

1. `progress` comes from `E` per E1 and E2. If a `complete` entry exists, the target is met (E3).
2. **build.** Met gives `completed`. Else a resolution (E9): `skip` gives `skipped(user)`, `fail` gives `failed`. Else a covering pause gives `skipped(pause)`. Else if `d` is after `periodEnd + grace`: progress above zero gives `partial`, zero gives `failed`. Else `open` (or `upcoming` before `periodStart`).
3. **avoidLimit.** The period starts with an **allowance** equal to the limit. `remaining = limit − progress`; the person logs what they used and the app shows `remaining`. **A period is judged when it ends**, because more can be used until then.
   - `remaining < 0`: `failed` immediately (reverses if entries are voided or lowered).
   - `remaining >= 0` while the period lasts: `open`, also at 0.
   - Ended, not over, **with something logged**: `completed`. There is nothing to confirm.
   - Ended with **nothing logged**: `open` for one more day, in which the person can say (AV5), then `unconfirmed`. **There is never an automatic success**, so streaks cannot grow while the app is unused. A past day can still be confirmed later by backfill (E7).
   - A `complete` entry says "none": `completed` at any time, unless the limit is passed.
   - **Limit 0** is the same, with any entry a slip, except that there is no extra day: it is `unconfirmed` as soon as it ends, and nothing asks (AV3).
   - A resolution or pause applies as in step 2.
   - `limitResolution: auto` is the opt-in alternative: an unconfirmed closed period counts as `completed`.
4. **avoidCounter.** Always `tracked`.
5. **Several required tracks.** `completed` only if all are; `failed` only if all failed or none progressed; otherwise `partial`.

- **[P1]** **Grace** (`graceDays`) is how long after `periodEnd` a period stays open for late logging. Default 0 for one-day periods, 1 for 7 to 27 days, 3 for 28 days or more. Overridable per version. A limit has 1 and something to stop has 0, whatever the length (AV5).
- **[P2]** A period met early is `completed` immediately; later entries still record but do not change the state.
- **[P3]** **Overdue** (S4) is a display flag, separate from the state. A one-time task never reaches `failed` (8.2). Severity (S4a) is display only.

### 7.4 Streak

- **[K1]** A streak counts **consecutive periods**, never calendar days (so Monday, Wednesday, Friday and "3 per week" both work).
- **[K2]** `completed` extends it. `failed` breaks it. `skipped`, `tracked` and `unconfirmed` are neutral: ignored, neither extending nor breaking. `partial` follows `partialPolicy`.
- **[K3]** `partialPolicy` is `neutral` (default; neither extends nor breaks), `miss` (breaks) or `done` (extends).
- **[K4]** `missTolerance` (default **1**, "never miss twice") is the number of consecutive `failed` or `miss` periods forgiven before the streak ends. Set 0 for a strict streak.
- **[K5]** A streak is shown as the current run (`current`) and the longest ever (`best`). `current` ends at the latest closed period; an `open` period never breaks it.
- **[K6]** Streaks are shown only for habits and routines, never for tasks, chores or goals.
- **[K7]** `avoidCounter` has no streak and shows "days since last" instead. `avoidLimit` streaks count consecutive `completed` periods.
- **[K8]** **Forgiven misses.** A miss the streak went on over (K4) is a *forgiven* one: the calendar draws it as a link between the days around it, so the picture and the number agree. Misses in a run that ended the streak, and misses while there is none, are not forgiven. Only things due by the day have them; a missed week has no one day to draw.
- **[K9]** **Where a streak stands.** *None* (nothing counted yet), *going*, *at risk* (running, with no miss left to forgive, so the one open now decides) or *ended* (its best is kept, and no new one has started). Beside it, how much of the last while was kept: the last 30 days, 8 weeks or 6 months that were judged, in times when not every day counts ("Monday and Thursday"), and everything there is so far while it is younger than that. Skipped and paused ones are not judged.

### 7.5 Habit strength

A separate measure of accumulated consistency. It does not replace the streak.

```
S₀ = 0
for each closed, non-neutral period in order:
    r = ratio                        // partial progress earns fractional credit
    S = S · α + r · (1 − α)
α = 0.5 ^ (1 / H)                    // H = half-life, in periods
```

- **[H1]** Neutral periods (`skipped`, `tracked`, `unconfirmed`) do not update the score. Missed periods lower it, but several misses do not erase a long history.
- **[H2]** `H` defaults to 14 for day periods and 5 for week periods, and is configurable per habit, per user and per app default (ST1). The result is between 0 and 1 and is shown as a percentage.
- **[H3]** Strength is a pure function of period results, so it is reproducible from entries (E10).
- **[H4]** This follows the _idea_ documented for Loop Habit Tracker (exponential smoothing). Loop's GPL-3.0 source is **not** copied; the formula above is this project's own specification and must be implemented from this text.

### 7.6 Strength and consequences

- **[CQ1]** **Strength is an indicator, not a penalty.** It always falls when periods are missed (7.5). It is never a "consequence".
- **[CQ2]** **Consequences** are things that happen _to the person_ because of a miss. They are opt-in per item, with a user-level default for new items that starts **off**:

```
consequences { strictStreak?: bool,      // sets missTolerance to 0
               pointsPenalty?: int,      // needs engagement (14)
               notifyPartner?: bool,     // needs social (12)
               stake?: { ... } }         // agreed with a partner; needs social
```

- **[CQ3]** With no consequences set, a miss costs nothing: skips and pauses are neutral, and a missed period only affects the displayed state, the streak (per `missTolerance`) and strength.

---

## 8. Profiles

Each profile is the same item with different rules switched on (4.3). A profile uses the entry log, tracks, schedule and evaluation above; this section says what is specific to each.

### 8.1 Habit

A behaviour to cultivate or avoid. It uses any schedule, a behaviour policy (7.1), streak and strength.

- **[HB1]** A habit evaluates every period; none is skipped unless a person or a pause says so.
- **[HB2]** Doing and avoiding are separate habits: this specification does not model one habit with both directions (Habitica-style). The same effect comes from scoring rules (GM6).
- **[HB3]** `AsNeeded` habits (journal whenever I feel like it) have no periods, no failures and no streak; they show history, count per week and time since last.

**Avoid habits** (positive-direction "avoid" items such as smoking or junk food):

- **[AV1]** Something to stop (limit 0) shows the **days so far**: since the latest slip, or since the item's first day with none. The longest run and "27 of the last 28 days" come from the same slips. The count runs by itself; no entry is needed for a good day.
- **[AV2]** A limit above 0 is "at most N". The counter policy (`avoidCounter`) is "just show me the numbers".
- **[AV3]** With limit 0 any entry is a slip. The day is `completed` only when the person confirms it (7.3), which no screen asks for: its unconfirmed days are not shown, since AV1 says how it is going.
- **[AV4]** **The kind of an item**, do, limit or stop, is read from its target alone: `atMost` with a value above 0 on any day is a limit, `atMost` 0 on every day is something to stop. A partner's phone gets an item's tracks but not its policy (TX27). The kind is chosen once: changing it would turn past successes into slips.
- **[AV5]** On a limit or something to stop, an `add` or `set` above 0 is a **use**, not a completion, and "none" is a `complete`. A use never makes the item done today, never fills a day as done and is never told to others as something done. "Last time" and "days since" look at uses only. A limit with nothing logged asks about the period just ended for one day.
- **[AV6]** **Typed as a name.** For a new item, "max 2 coffees a day", "coffee, at most 3 a week", "max 1 hour of games" and "no smoking" are read as a limit or something to stop: the kind, the name without those words, how much, of what, and a day, week or month (a day when it is not said). It only fills in the add screen, and what the person then changes stays changed. Not read as one: a name ("Call Max", "No. 5 bus pass"), a one-off ("Stop the newspaper"), and "no" on some days only ("No meat on Mondays"), which is a schedule.
- **[AV6a]** **A whole setup typed as a name.** The same field reads how often, the time of day or a cue (CU1), an end, an amount and a reminder's lead: "Gym every mon, wed and fri at 7:10", "Antibiotics every 8 hours for 7 days". Only the words it understood leave the name. "On Friday" is this Friday, "every Friday" repeats, and a day of the month with no "every" comes round only for something that does (rent). "Every 3 weeks" counts from when it was last done; "every week" keeps its day. A name Tend knows (a preset's, or close to one) fills in its usual schedule; for any other, how often is asked, never guessed. What the person does last wins: words typed after a change by hand replace it.
- **[AV7]** **On Today** each has one row in a group of its own, last, from the start of the day to its end, whatever was logged. It is nothing to do: never overdue, never done, and not counted in what is left. The row acts on the period today is in, and so does every use or slip logged from it, even when today is over its limit and an earlier day still waits for an answer. A paused one, and a day a limit leaves out, have no row.
- **[AV8]** **How each day went.** A day of a limit is **kept**, **over**, or **not known** (nothing logged, and not said to be none); today says nothing until it is over the limit. Every day of a week's or a month's limit says how the whole went. Of something to stop only the slips are marked. The **average** is over the days that ended in the last 28 (12 weeks, 12 months), leaving out the ones not known.

State transitions of a **period** (the only moving part):

```
upcoming ──start──> open ──target met──────────────> completed
                      │   ──close, progress>0────> partial
                      │   ──close, none / fail───> failed
                      └─── skip / pause / archive > skipped
 (limit)  open ──over limit──> failed        open ──close within limit, confirmed──> completed
                                              open ──close, unconfirmed──────────────> unconfirmed
```

Late entries inside grace, backfilled entries, `void`s and `set`s all re-run the algorithm; the state follows the effective entries, never the other way round.

### 8.2 Task

An obligation to complete. Missing a deadline has no streak consequence.

```
extra { dueOn?, remindAt?, priority?, subtasks (sub-items), dependsOn[], recurrence? }
```

- **[TK1]** A task is **open**, **completed** (a `complete` entry) or **skipped** (dropped, a `skip` entry). `overdue` is derived (due date before today, still open).
- **[TK2]** A task never becomes `failed` and never touches streak or strength (K6).
- **[TK3]** **Subtasks** are sub-items (C4). Completing the last required subtask does not auto-complete the task; it prompts. Completing the task with open subtasks is allowed.
- **[TK4]** **Dependencies:** `dependsOn[]` references other tasks. The graph must be acyclic (rejected on save). A task with an open dependency is `blocked` (derived). `blocking` is `soft` (default: shown and warned, completion still permitted) or `hard` (completion refused until dependencies are done), per task.
- **[TK5]** **Recurring tasks** use the richer schedule kinds (`MonthDays`, `NthWeekday`, `YearDates`, `Every`, `AfterCompletion`). Each occurrence is its own completable instance.
- **[TK6]** `overduePolicy` per task: `collapse` (default) shows one row for all overdue occurrences, with count, since-date and the severity of S4a; `accumulate` shows every overdue occurrence as its own row. A daily task ignored for 40 days is one row ("overdue ×40") at high severity, not forty rows.
- **[TK7]** Tasks are time-boxed on the calendar by the person (manual blocks, 10.2); they are not auto-scheduled.

|                     | Habit                       | Recurring task                                    |
| ------------------- | --------------------------- | ------------------------------------------------- |
| Streak and strength | Yes                         | No                                                |
| A miss means        | `failed`, affects analytics | Still due, overdue                                |
| Schedule richness   | Common cases                | Full recurrence set                               |
| Calendar            | Can auto-project            | Manual                                            |
| Example             | Read daily                  | Submit the expense report on the last working day |

### 8.3 Chore

A maintenance item: **state-based** (how long since it was last done), not period-based.

```
extra { interval: (n, unit), warnBefore (days), seasonal?, lastDone (derived) }
```

- **[CH1]** `dueOn = lastDoneOn + interval` (or `startOn` if never done). For a chore that is counted, measured or timed, `lastDoneOn` is the day its target was reached. An edit never forgets when it was last done: the new version takes over the waiting period, and a shorter interval makes it due no earlier than the day of the edit, unless it was already due. A chore never closes a period and never becomes `failed`.
- **[CH1a]** **Last done before it was added.** A new chore can be told when it was last done. It then starts on that day with a done entry on it, so the first one is that day plus the interval, and not today.
- **[CH2]** Status is derived from today: `ok`, then `dueSoon` (within the version's `warnBefore`, else the `dueSoonDays` setting, default 7), then `due` (today), then `overdue` (N days). Overdue grows without limit; severity (S4a) rises with how late it is but never produces a failure.
- **[CH3]** A **maintenance record** is an ordinary entry (`complete`) with optional structured metadata: `performedBy?`, `durationSeconds?`, `cost?`, `note`. Metadata never affects evaluation.
- **[CH4]** `skip` means "not needed this time": the next due is computed from the skip date. `postpone(until)` is an occurrence override (6.5). Neither is a miss.
- **[CH5]** Backfilling a record in the past recomputes `lastDone` and everything after it (S6).
- **[CH6]** No streak, no strength. Analytics show intervals actually kept against planned.

|                 | Chore                        | Recurring task          |
| --------------- | ---------------------------- | ----------------------- |
| Next due from   | The last time it was done    | A calendar rule         |
| Several overdue | No, just "overdue by N days" | Possibly (TK6)          |
| Records         | Maintenance history          | Completion per instance |

### 8.4 Routine

An organized collection of steps done together.

```
extra {
  steps[]: { subItemId, order, kind: inline | linked, title?, linkedItemId?,
             required: bool, estimateSeconds?, after[]? }
  mode: ordered | anyOrder
  window?: { start, end }       // time of day
}
```

- **[R1]** An **inline** step is completed by an entry on the routine with that step's `subItemId`. A **linked** step points at another item (a habit) and counts as done when that item meets its target for the routine's day. There is one source of truth: checking a linked step writes an entry on the **linked** item, with a reference back to the routine.
- **[R2]** The routine has a schedule and periods like a habit. Its per-period state uses 7.2 with `ratio = requiredStepsDone ÷ requiredSteps` (optionally weighted by `estimateSeconds`), so partial completion is natural.
- **[R3]** `completed` needs all required steps; optional steps never affect state.
- **[R4]** Routines get streak and strength through the same engine, with the routine's period as the unit.
- **[R5]** **Order:** `after[]` forms an acyclic graph (rejected otherwise). `orderEnforcement` is `none`, `soft` (default: the UI shows the order and warns when out of order, never blocks) or `hard`. `mode: ordered` uses `order` as an implicit `after` chain.
- **[R6]** Removing or archiving a linked item makes the step `detached`; it stops being required from the next period (a new routine version), and history is unchanged.
- **[R7]** The same habit may be linked in several routines; one completion of it counts for all of them that day.
- **[R8]** A timer-assisted run (step by step, with estimates) is an input method over the same entries, not a new entity.

### 8.5 Goal

A longer-term desired outcome. It owns no daily entries; it **reads** other items' entries.

```
extra {
  targetDate?, why?
  progress: milestones | metric | linked
  milestones[]: sub-items with { due?, doneOn? }
  metric? { sources[], aggregation: sum | count | completionRate | streak, value, since }
  links[]: { itemId, role: supports | measures }
}
status (derived from events): active | achieved | abandoned | paused
```

- **[PG1]** **Progress is derived**: `milestones` is done ÷ total; `metric` is the aggregation over linked entries since `since`, divided by `value`, clamped to 0 to 1; `linked` is the average of the linked items' completion rates.
- **[PG2]** `since` bounds history so old entries do not count unless the person chooses so.
- **[PG3]** **Achieved** is an explicit person action. When a metric reaches its value the app **offers** "Mark as achieved?"; it never completes the goal itself.
- **[PG4]** A goal never fails. Past `targetDate` and not achieved it shows `pastTarget`, derived, with no state change.
- **[PG5]** `abandoned`, `paused` and `resumed` retain history and links. Status changes are **item events** (L5), so they are reproducible (E10).
- **[PG6]** Reserved: `parentGoalId` for hierarchies.

---

## 9. Timers and focus

```
TimerSession { id, itemId?, kind: stopwatch | countdown | pomodoro,
               state: running | paused | stopped | abandoned,
               segments[{start, end}], label? }
```

```
running ⇄ paused ──stop──> stopped
   └───────────────────────> abandoned (discarded, no entry)
```

- **[TM1]** Stopping a session writes `add` entries for the **focus time only** (breaks excluded) with `source: timer` and `refs.timerSessionId`. A session may split into several entries.
- **[TM2]** A session crossing the day start is split into one entry per tracking day.
- **[TM3]** A session without an `itemId` (focus on something unplanned) is a **focus session** with a free label. It still counts in focus analytics and can be assigned to an item afterwards.
- **[TM4]** The pomodoro pattern (focus, short break, long break counts) is session configuration. One engine serves studying, coding, reading and project work.
- **[TM5]** `maxConcurrentTimers` defaults to 1: starting a second session stops the first. Raise it to allow several.
- **[TM6]** A session left running is offered for recovery or discard on the next launch, capped at `maxTimerSession` (default 12 hours), and never silently turned into time.

---

## 10. Reminders and calendar

### 10.1 Reminders

```
Reminder { itemId, rule: atTime | atSlot(offset?) | relativeToDue(offset) | dayBefore | onTrigger | whenUntilDue(lessThan),
           repeat?, onlyIfUnmet: true, snooze? }
Notification { reminderId, occurrenceKey, scheduledFor, state: scheduled | delivered | actedOn | dismissed | suppressed }
```

- **[RM1]** Reminders are generated from occurrences and re-planned whenever versions, entries, pauses, overrides or settings change. With the user setting `reminders` off, nothing is planned; items, results and Today are unchanged. An item with no time of day is reminded at `defaultReminderTime`.
- The add screen's choice (UX spec 3.5) makes these rules: with times of day, one `atSlot` per slot, at it or 15 or 60 minutes before (`offset`); anytime, one `relativeToDue` from `defaultReminderTime`; "the day before", one `dayBefore` with no time, planned at the first time of day or `defaultReminderTime` as they are when planning (QS92). "If I don't do it" is the `repeat`. A new item with a time is reminded at it; an anytime item is not, until asked.
- **[RM1a]** A reminder can come any number of minutes, hours or days before (up to 30 days), not only the usual leads. Once the item is overdue it comes round each day at that time of day, like any other.
- **[RM2]** With `onlyIfUnmet`, a reminder is `suppressed` if the period is already `completed` or `skipped`.
- **[RM3]** Notification actions: done, add progress, snooze, skip. They write ordinary entries. A snooze holds the reminder for the `snoozeMinutes` setting (default 60), and its button says so.
- **[RM5]** **Reminders follow a shared item's times.** A reminder belongs to one person and names its time of day, and any member may change the item's times. On a shared item, a time the person's reminders do not name is reminded at too, with the lead, repeat and snooze of the reminder they have. So is each time given to one that was anytime; one made anytime has a single reminder, at `defaultReminderTime`. Off stays off.
- **[RM6]** **A reminder that has appeared stays until what it is for is done.** It leaves the phone when its occurrence is done, skipped, paused, archived or over, or its time of day is done; changing something else never removes it. Its repeats keep coming until then. A reminder set after its time has passed starts at the next one, not with a repeat.
- **[RM7]** **A limit or something to stop** is never due, so its reminder is one a day at a time of its own (an `atTime`, or `relativeToDue` for the default time), off until asked for. It says how the item will stand then if nothing more is logged: what is left, or the days so far. It has no actions, since there is nothing to do. It is silent over the limit, on the day of a slip, once "none" is said, on a day with no limit and in a pause. One that has appeared leaves the phone when the day ends or another use is logged.
- **[RM4]** **An ignored or dismissed notification has no effect on results** (X6).

### 10.2 Calendar projection

```
CalendarBlock { id, itemId, occurrenceKey?, start, end, origin: auto | manual,
                state: planned | moved | cancelled }
```

- **[CL1]** A block is a **plan**. It never creates an entry, and the absence of an entry for a block is not a failure.
- **[CL2]** Habits and routines with slots or an estimate can **auto-project** blocks, derived from the schedule and stored only when the person moves or cancels one. Tasks and chores are blocked manually. One task may have several blocks.
- **[CL3]** "Log from block" is a convenience that writes an ordinary entry with `refs.blockId`; the block itself is unchanged.
- **[CL4]** A habit can exist with no calendar time. Overlapping blocks are allowed with a warning.

---

## 11. Views, presets and analytics

Everything here is computed, never stored (X1).

### 11.1 Today, Everything and the status line

- **[DV1]** **Today:** every open occurrence whose period has opened, one row each. Order: overdue (by severity) first, then Morning, Afternoon, Evening, then Anytime. A named slot shows in its own group; a set time is Morning before `afternoonStartHour` (default 12:00), Afternoon before `eveningStartHour` (default 17:00), Evening after. A one-off shows from its start date, or from `oneOffLeadDays` (default 7) before its due date.
- **[DV1a]** **Done today stays on Today.** Something done today, with nothing of it left open, stays on Today until the day ends, shown as done in its part of the day (the slot of the entry, else the item's first slot, else Anytime). This lets Today fill as the day goes and fold a finished group (UX spec 3.1). "Done today" means an entry that counts (E5), marking it done or adding to it, with today as its tracking date; something logged for another day, skipped or undone does not count. Tapping a done row undoes the latest of those entries; on a shared item, the latest of the person's own (SY3), so a row only someone else did cannot be undone here. It changes only what Today shows; nothing is evaluated differently.
- **[DV1b]** **Sections.** The Today screen shows the rows of DV1 in four sections, by what they need of the person now. **Now:** late, or due today and its time has come. **Later today:** due today, its time not yet here; a part of the day starts when the settings say (DV1), a clock time counts as now from an hour before. **Any day:** can pass today without being late, because it is a one-off due on a later day, or a quota ("3 times a week") with more days left than times left. **Watched:** limits and things to stop (AV7). Only Now and Later are counted as what today needs. Where an item is ticked for one time of day, or once of a quota, that row stays, done, in its place (DV1a), and being done never changes its section.
- **[DV2]** **Everything:** active items by next due. `AsNeeded` items last, by latest log. Finished one-offs, done or skipped, leave and appear under a Done filter; a skipped one shows as "Skipped". Skip includes cancel and "not done", which a task treats as a skip (TK1, TK2); a pause does not finish it (L2a), and undoing the skip brings it back. Overdue items come first, the longest overdue at the top; `AsNeeded` items never logged come after logged ones, by name.
  The screen groups them (**DV2a**): due today or late, this week, later, paused, and finished or archived.
- **[DV3]** **Status line** per item, by what the item is:

| Item is            | Shown as                                        |
| ------------------ | ----------------------------------------------- |
| Frequent           | Streak, strength, small grid                    |
| Infrequent         | "Next: Sun 23 Nov, last done 12 Oct"            |
| Usage-based        | Distance or hours until due                     |
| Count or quantity  | "3 of 8 glasses", "2 of 3 this week"            |
| Rating             | Today's rating and a trend                      |
| To avoid           | Days since the last slip, or the allowance left |
| No schedule        | "Last: 4 days ago", how often                   |
| Shared or together | Who did it, or the partner's progress           |

### 11.2 Presets

- **[PR1]** A **preset** is a bundle of defaults (name, schedule, measurement, the switches from U3, slots, colour and icon) selected by `presetId`. It is data, not code, and the add flow can fill a whole item from one line of text or one preset. Editing the item afterwards never changes the preset.

### 11.3 Small wins, suggestions, grid and review

- **[DV4]** **Small wins** are milestones derived from entries, for items that keep a streak (K6). Nothing is stored, so an undo takes one back, and logging a past day can move one to another day. Three kinds:
  - **First full week**, once: everything due in a week done, with no miss between. That is as many periods in a row as a week holds: 7 for every day, 3 for Monday, Wednesday and Friday, and one completed week for "3 times a week". A skip is neutral (K2). Items due once a week or less have none.
  - **Tenth time**, once: the tenth completed period, misses or not.
  - **Best streak beaten**, once for each streak: it passes the best streak before it, if that was 3 or more. An item's first streak beats nothing.
  - **A limit** has the first and the third, reached the day after the period that earned them ends, or when "none" is said. Ten days within a limit is not doing something ten times.
  - **Something to stop** has its own: 7, 30 and 100 days without, and passing the longest run before, if that was 3 or more. Each can be reached again after a slip.
  - The message after Done names what that entry earned, one at most: best streak first, then first full week, then tenth time.
- **[DV4b]** **Suggestions** are shown, never applied: raise an easy target (completed in full for `suggestRaiseAfter` periods in a row, default 21), or shrink an often-missed one (missed or partial in `suggestShrinkAfter`, default 3 of the last 5). What comes round once a week or less often ("N times a week" or a month, one weekday, every 7 days or more, up to 4 dates a month) is raised after `suggestRaiseAfterWeekly` in a row instead, default 6, as 21 weeks is too long to wait. The thresholds are settings, and 0 turns an offer off; `suggestRaiseAfter` at 0 turns off every raise.
- **[DV4a]** **Growing a target** is the "raise" suggestion of DV4b, so a habit can start small and build up. It is for at-least counts, amounts and time. The offer adds `suggestRaiseBy` (default 10%) of the target, rounded to whole steps of the track, and one step at least. With weekday targets (G3) or a list (G3c) every amount goes up by the same proportion, enough that the largest gains a step, and is rounded the same way; none goes down. The person accepts, adjusts or ignores it. Accepting is an ordinary edit from the next period (V1 to V3), so what is done today stays done. After an accept or an ignore, the count towards `suggestRaiseAfter` starts again. A target never rises by itself or on a fixed calendar, so a bad week or an illness never makes the habit harder. "In a row" is completed periods with the same target and schedule, skips neutral (K2), and no miss forgiven. An ignored offer is the person's own setting (`raiseNotNow`, a day by item), so on a shared item one does not answer for the other; it can also be put off for good. It is made only for items that keep a streak (K6), and never for a limit, for a count that is one per time of day, for "N times a week" at 7, or for anything counted in a unit of medicine (pills, mg, drops).
- **[DV4c]** **An easier target** is the "shrink" suggestion of DV4b, for the same items as DV4a and never for medicine either. It offers what usually gets done: the middle one of the latest 5 judged periods' shares of their target, among those where something was done, down to whole steps and one step at least. If most reach 6 of 8 glasses, it offers 6. A period with nothing done says it was missed, not that the target is too high, so at least 3 of the 5 must have something done; an item done in full or not at all gets no offer. Several amounts (G3, G3c) all go down by the same share. Skipped periods are passed over. Accepting is an ordinary edit from when any edit starts (V3), so today can already be met; past periods stay as they were judged. After an accept or a "Not now" (`shrinkNotNow`) it looks only at the periods that follow. Turning down one kind of offer never turns down the other.
- **[DV4d]** **The real rhythm** of a chore that goes from its last time (S6). When it is always done sooner or later than it asks, it offers to ask for that instead: the middle one of its latest 5 gaps between two days done, said in days, in weeks where that is within two days, or in months. It needs at least 4 gaps, all but one of them on the same side of what is asked, and a difference of a quarter or more. Only for what is ticked done, not for an amount, and never for medicine (known by its icon). Accepting is an ordinary edit of how often, and the next one is counted from the last time done. After a "Keep it as it is" (`rhythmNotNow`) or a change it looks only at the times that follow.
- **[DV5]** **Year grid:** one cell per day showing the period state of that day, for habits.
- **[DV6]** **Weekly review:** the last whole week, by the person's own week start. For each item that asked for something in it: how many times it was done and whether all of them were in time. With it, the week's small wins (DV4) and one suggestion at most (DV4b, DV4d). Limits and things to stop are not counted, only their small wins. A week that asked for nothing has no review.

### 11.4 Analytics

| Metric                    | Definition                                                                    |
| ------------------------- | ----------------------------------------------------------------------------- |
| Completion rate           | `completed ÷ (completed + partial + failed)` over a window (neutral excluded) |
| Current and best streak   | 7.4                                                                           |
| Strength                  | 7.5                                                                           |
| Total progress            | Sum of day progress over a window, including unscheduled days                 |
| Average per period        | Total ÷ non-neutral periods                                                   |
| Best weekday, time of day | From the `occurredOn` and `occurredAt` distributions                          |
| Focus time                | From timer entries, per item and per day                                      |
| Days since last           | From the latest effective entry (counters, chores, `AsNeeded`)                |

- **[AN1]** **Period caches** and **metric snapshots** are keyed by `(itemId, versionId, periodStart, logWatermark)`. They are rebuildable and never authoritative; a cache miss recomputes (X1).
- **[AN2]** Edits, voids and backfills advance the watermark and invalidate only the affected periods.

---

## 12. Social

Entries carry `userId`, so several users' entries can feed one derived result. Social is optional: the core loop never depends on another person.

### 12.1 Modes

```
mode: just_me | shared | together
Pairing { id, memberItemIds[], goal?, style: collaborate | compete, round? }
```

- **[SO1]** Every item has exactly one mode. An item is never both together and shared.
- **[SO2]** Sharing is per item. A member can leave quietly; others see "left". There are no permanent leaderboards and no broken-streak announcements.

### 12.2 Shared: one item, several people ("one of us does it")

`assignment` decides who is expected:

| Assignment         | Done when                                                    | Reminders to                |
| ------------------ | ------------------------------------------------------------ | --------------------------- |
| `anyone` (default) | The first member's effective entry meets the occurrence      | Everyone                    |
| `takeTurns`        | The member whose turn it is marks it; then the turn moves on | The person whose turn it is |
| `everyone`         | Each member has done their part ("2 of 3 done")              | Members who haven't         |

Hidden options: `alwaysSame(member)`, `leastRecent`, `random`.

- **[SO3]** **Turn** is derived, never stored: the next member in rotation after **whoever did it last**. The rotation is the order people joined in; someone who left is passed over. A `skip` or a miss keeps the turn. Someone else completing it on your turn counts, and the turn goes on **from them**: with two people it stays yours, with three it goes to whoever comes after the one who did it.
  - "Did it last" is the member credited (SY2) with the latest completed occurrence by day, so an earlier day filled in late changes nothing. An "n times a week" item, or one with no schedule, passes the turn on each time.
  - Reminders go only to the person whose turn it is. Days ahead are planned as if each turn gets done; a done, a change of turn or a new day plans them again.
  - No turns on a one-off, or while fewer than two people are on it.
- **[SO3a]** **What is stored is only where the turns start**: `extra.turns = { first, on, at }` on the item's version. The newest `at` over **all** versions counts, not the version in effect, so a change works at once and an edit made from an older screen cannot undo it. `first: null` means anyone does it again. Only what is done on `on` or later and recorded from `at` moves the turn on. The person who invites goes first; later, any member can give the turn to anyone, or change between Anyone and Take turns. Such a version starts with the one it was made from, so no day is judged differently.
- **[SO4]** For `everyone`, the occurrence has one expectation per member. If the period closes with some done, it is `partial`, not `failed`. The **group streak** counts full periods only, and a partial period pauses it (`partialPolicy` is forced to `neutral`).
- **Reminders on a shared item are per person** (decided 26 Dec 2026): a member who joins starts with a copy of the inviter's, and from then on each person's are their own to change or turn off.
- **[SO5]** Built: `anyone` and `takeTurns`. `everyone` is specified so the model does not change.
- **[SO6]** Fairness over time is a derived view: completions per member over a window.

### 12.3 Together: each person has a copy ("we each do it")

- **[SO7]** Two items, one per person, each with its own schedule, entries and versions, linked by a pairing. The pairing links people and the goal, **not** schedules.
- **[SO7a]** **The pair's streak** counts the weeks both kept, since the week the second of them joined. Each is judged on their own schedule, their own misses forgiven (K4). A week only one of them kept pauses it, and a week neither kept ends it. The week in progress counts once both have kept it, and cannot end it. Neither is told when it ends.
- **[SO8]** **Collaborate** (default): a shared goal ("24 sessions between us this month") derived from both members' entries, with cheers and nudges.
- **[SO9]** **Compete** (opt-in): rounds that reset weekly, scored on each person's **completion rate against their own target**, not raw totals. Targets lock at round start, which V2 already guarantees.
- **[SO10]** **Leaving** turns each copy into a `just_me` item; everyone keeps their history and sync stops. Either copy can then be used for Together again, one pair at a time.
- **[SO11]** **A cheer** is a message from one member of a pairing to another: `Cheer { id, pairingId, fromUserId, toUserId, sentAt }`. It is its own record, never an entry, so it never changes a result, a streak or the pair's total. Both members see it (in recent activity), it starts a push to the receiver, and there is no reply or count of cheers. Leaving a pairing (SO10) keeps past cheers but no new ones can be sent.

### 12.4 Merging and conflict rules

- **[SC1]** For a shared item a period is met when any member's effective entries meet it. Duplicate completions of the same occurrence are all kept and counted once.
- **[SC1a]** A Shared item's weeks start as they do for **whoever made it**, changes included (T2a), so everyone agrees on what is done. Someone else's own **Week starts on** still orders their screens and judges their own items.
- **[SY1]** Entries are a grow-only set (E5, E8). Merging devices cannot lose or duplicate an entry.
- **[SY2]** Two members completing the same occurrence offline: both entries stay; it counts once, **credited to the earlier `recordedAt`**. In general a completed period is credited to the member whose entry, in SY6 order, first made it met: on a counted item, the one who reached the target. A void only retracts the same member's entry when entries are folded, too (SY3).
- **[SY3]** A `void` may only retract an entry written by the **same user**.
- **[SY4]** **Definition edits:** last write wins per field, applied as a new version (V1).
- **[SY5]** Period boundaries use the item's timezone (T5).
- **[SY6]** Order for `set` and for credit ties: `(recordedAt, id)`. A tie is broken by the entry id, which every member's phone holds, never by the device: another member's entry arrives without its device (PV2), so a device tie-break would order the same entries differently on each phone.

---

## 13. Privacy, export and import

### 13.1 Privacy

- **[PV1]** Every entry has `visibility: private | shared`. On a `just_me` item entries are private. On a `shared` or `together` item entries are `shared` by default, because the person chose to share the item. **Notes, the cost of a maintenance record (CH3) and the amounts of rating tracks are always private** unless that entry is explicitly marked shared. Self-tracking items (mood, energy) are never shared unless marked.
- **[PV2]** A member of a shared or together item sees, for other members' shared entries: who, when (`occurredOn`, `occurredAt`), the operation, the period and the numeric amount of non-rating tracks. They never see private entries, notes, costs or rating amounts, and never see a member's other items.
- **[PV3]** Solo items need no account and no network. Turning on an account syncs entries and keeps their ids (E11).

### 13.2 Export and import

- **[XP1]** Export is available at any time and contains **sources only**: items with all versions, events and settings, entries, overrides, pauses, meters, timer sessions, sub-items, presets used, and user settings. Derived values are never exported (X1).
- **[XP2]** The file carries a `formatVersion`. It is valid with zero items.
- **[XP3]** Import is idempotent: an entry already present (same `id` or `idempotencyKey`) is skipped. The one merge is a pause already present: if the file has an earlier end for it, that end is taken (L4: the earliest end wins); a later or missing end changes nothing. What is added belongs to the person importing it.
- **[XP4]** Files from the previous model are not supported; nothing from it has shipped. A converter may be offered later if it proves useful.

---

## 14. Engagement (extension)

**Scope.** Designed, **not part of v1 or v2** (SP4). The product plan lists points, rewards and penalties as "to evaluate" and says to avoid currencies, shops and lives. Nothing here is built until that evaluation is done.

It is enabled per user and off by default. When off, **nothing in layers 1 to 3 changes**.

```
ActivityEvent { entryId, itemId, kind, periodResult?, backfilled, occurredOn }
```

| Component          | Responsibility                                                          |
| ------------------ | ----------------------------------------------------------------------- |
| Scoring engine     | Maps events to points under rules (difficulty, streak multiplier, caps) |
| Progression engine | Experience and levels from the ledger                                   |
| Reward economy     | User-defined rewards with a cost in a currency                          |
| Achievement engine | Rules over derived metrics ("30-day streak", "100 km total")            |
| Challenge engine   | Shared objectives (consumes social, section 12)                         |

- **[GM1]** Layer 4 **subscribes** to entry events and derived results. It never edits entries or definitions.
- **[GM2]** The ledger is append-only and idempotent per `entryId`. A `void` writes a compensating ledger line; a negative balance is allowed (no hidden clawback loops).
- **[GM3]** An achievement rule may emit a reward.
- **[GM4]** Per-item daily caps and a `backfilled` flag let the rules down-weight backfilled and `set`-edited progress, so the economy cannot be inflated by retro entries. Backfilled entries earn `backfillMultiplier` of the normal reward (default 0.5, range 0 to 1), and nothing beyond `maxBackfillDays` late if that is set (default none). The entry still counts fully for streaks and stats.
- **[GM5]** Enabling the layer later may offer **retroactive** scoring from history, as an explicit one-time action.
- **[GM6]** Positive and negative scoring (Habitica-style) is expressed as scoring rules on `avoid*` habits, not as a model property.

---

## 15. Edge cases

| Case                                           | Rule                                                                                               |
| ---------------------------------------------- | -------------------------------------------------------------------------------------------------- |
| Edit a target mid-week                         | V2, V3: applies from the next period unless the person restarts the current one                    |
| Change the schedule kind (daily to weekly)     | New version; old periods keep the old schedule; the streak spans the change period by period       |
| Same-day concurrent `set` on two devices       | E1 order `(recordedAt, id)`: the later wins, both stay in history                                 |
| Double tap on increment                        | E8 idempotency                                                                                     |
| Entry before `startOn`                         | Allowed, kept in totals, not evaluated                                                             |
| Entry on an archived item                      | Rejected; restore first                                                                            |
| `skip` entered, then target met                | E9: met wins                                                                                       |
| `fail` entered, then target met                | Met wins; the `fail` stays in history                                                              |
| Void a `complete` that closed a period         | The period re-evaluates; streak and strength follow                                                |
| Resolution entry whose period no longer exists | Ignored in evaluation, surfaced as a warning (FP3)                                                 |
| `AfterCompletion` backfill                     | S6 recomputes the chain                                                                            |
| Month-end schedules                            | S1 clamping                                                                                        |
| Day start changed                              | T2: past entries keep their `occurredOn`                                                           |
| Time-zone travel                               | The item zone (T5) decides the period; the entry's `tz` is display only, so nothing is re-bucketed |
| Dependency or routine-order cycle              | Rejected at save                                                                                   |
| Linked item archived or purged                 | R6: the step becomes detached                                                                      |
| Limit habit never logged or confirmed          | Closes `unconfirmed` (neutral); never an automatic success                                         |
| Units change                                   | V4: new track, no silent conversion                                                                |
| Pause covering the period end, but target met  | Met wins; a pause only excuses                                                                     |
| Negative or huge `amount`                      | Rejected (E4); the upper bound per measurement type is a setting (4.6)                             |
| Pause resumed on two devices                   | L4: the earliest end wins                                                                          |
| Another member tries to void your entry        | Rejected (SY3)                                                                                     |
| Local user creates an account                  | E11: `userId` rewritten once, nothing else changes                                                 |
| Purge on a shared item by a non-creator        | Rejected; they leave instead (L3)                                                                  |
| Entry dated in the future                      | Rejected beyond `futureTolerance` (E7)                                                             |

---

## 16. Worked examples

| Example                                 | Definition                                                                                               | Result                                                                                                                                                                                                                                            |
| --------------------------------------- | -------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Reading Mon/Wed/Fri, 30 min**         | `Weekdays{Mon,Wed,Fri}`, duration `atLeast 30m`, `build`                                                 | Monday: 20 plus 15 minutes by timer gives progress 35, so `completed`. Tuesday reading is unscheduled (S5)                                                                                                                                        |
| **Gym 3× a week**                       | `PeriodQuota(week)`, count `atLeast 3`, `distinctDays`                                                   | A week with entries Monday and Wednesday closes `partial` (ratio 0.67). With the neutral policy the streak is unchanged and strength rises by the partial credit                                                                                  |
| **Water, 8 glasses**                    | `Every(1, day)`, quantity `atLeast 8`, `increment(1)`                                                    | Eight `add 1` entries give `completed`. A later `set 6` that day returns it to `open` while within grace and today                                                                                                                                |
| **Meds twice daily**                    | `Every(1, day)`, count `atLeast 2`, slots `[morning, evening]`                                           | Two entries any time that day give `completed`. One entry at day close gives `partial`. With `slotEvaluation: perSlot`, two entries both labelled morning meet only the morning slot, so the day closes `partial`                                 |
| **Cigarettes, limit 3**                 | `avoidLimit`, count `atMost 3`                                                                           | The day starts with 3 left. Each use counts down: 2, 1, 0. At 0 it is still `open`, and `completed` once the day is over. A 4th gives `failed` immediately; voiding it puts the day back within the limit. Nothing logged: `open` for one more day, then `unconfirmed`, streak unchanged |
| **Cigarettes, counter**                 | `avoidCounter`                                                                                           | Always `tracked`; shows the count and days since last                                                                                                                                                                                             |
| **Change the air filter**               | Chore, interval 90 days                                                                                  | Done 1 Mar, due 30 May. `dueSoon` from 23 May. A backfilled record moves the date                                                                                                                                                                 |
| **Car service, 10,000 km or 12 months** | `AnyOf(Usage(odometer, 10000), Every(12, month))`                                                        | Chore profile. Status shows km left and the date, whichever comes first. A completion records the odometer reading                                                                                                                                |
| **Monthly expense report**              | Task, `MonthDays{last}`, `collapse`                                                                      | A missed month shows one overdue row; completing it never touches a streak                                                                                                                                                                        |
| **Morning routine**                     | Routine, steps: stretch (inline), meditate (linked habit), journal (inline); all required except journal | Logging the meditate habit elsewhere also checks the routine step. Two of three required done at close gives `partial`, ratio 0.67                                                                                                                |
| **Mood**                                | Rating track 1 to 5, no target                                                                           | Periods are `tracked`; the latest rating each day is shown with a trend; private by default                                                                                                                                                       |
| **Half-marathon by March**              | Goal, `metric sum` of running distance since 1 Nov, value 150 km                                         | Progress is derived from entries on the linked run habit; at 150 km the app offers "Mark as achieved?"                                                                                                                                            |

---

## 17. Test strategy

- **[Q1]** Every rule ID in this document has at least one test; the ID appears in the test name.
- **[Q2]** Evaluation is pure: `(definitions, entries, settings, today) → results`. Tests need no clock or database.
- **[Q3]** Property tests: the result is independent of entry order for entries with distinct `(recordedAt, id)`; voiding then re-adding an entry restores the same results; `asOf` before an entry's `recordedAt` ignores it (E10).
- **[Q4]** Golden tests for each worked example in section 16 and each row in section 15.
- **[Q5]** Boundary tests: day start at 4am, week start Sunday, DST transitions, month-end clamps, leap day.

---

## 18. Decision log

Decisions made while building this model, in the order they were settled. All are confirmed unless noted.

**Standing rule from the owner:** anything that can reasonably be configurable should be (X8).

### 18.1 Questions from the research

| #   | Decision                                                                | Rules           |
| --- | ----------------------------------------------------------------------- | --------------- |
| 1   | An item can carry several tracks (targets); the first release shows one | M2, M3          |
| 2   | Targets can vary by weekday                                             | G3              |
| 3   | A partly met period follows a configurable policy; default neutral      | K3              |
| 4   | Routine step order is soft by default                                   | R5              |
| 5   | Definitions are versioned; past results are never re-judged             | V1 to V3        |
| 6   | Avoid habits support both a counter and a limit                         | 7.1, AV1 to AV3 |
| 7   | Achievements may emit rewards                                           | GM3             |
| 8   | Several units are allowed; a unit change is a new track                 | M2, V4          |
| 9   | Several sessions per day are allowed and add up                         | E1, E2          |
| 10  | One checklist infrastructure for every profile                          | C1 to C5        |

### 18.2 Decisions made in this specification

| #   | Decision                                                                | Rules    |
| --- | ----------------------------------------------------------------------- | -------- |
| 11  | One running timer by default                                            | TM5      |
| 12  | "Never miss twice" is the default streak                                | K4       |
| 13  | A goal is achieved only by the person's action                          | PG3      |
| 14  | Doing and avoiding are separate habits                                  | HB2      |
| 15  | Slots are planning data by default; per-slot checking is an option      | S8, S9   |
| 16  | Entries on unscheduled days are kept but not judged                     | S5       |
| 17  | Limit habits use an allowance countdown and never succeed automatically | 7.3, AV3 |
| 18  | Backfilled entries earn reduced rewards (default half)                  | GM4      |
| 19  | Task blocking is soft by default                                        | TK4      |
| 20  | Missed recurring tasks collapse to one row, with overdue severity       | TK6, S4a |
| 21  | Day starts at 00:00 and weeks at Monday                                 | 4.5      |
| 22  | Strength half-life is 14 day periods or 5 week periods, configurable    | H2       |
| 37  | Targets grow by an offer the person accepts, never by themselves        | DV4a     |

### 18.3 Alignment with the product plan

| #   | Decision                                                                                                                            | Rules                     |
| --- | ----------------------------------------------------------------------------------------------------------------------------------- | ------------------------- |
| 23  | One item; its profile label is never chosen, but its behaviour on a miss is, and is stored with the version                         | U1 to U6                  |
| 24  | Dependencies, priority and calendar blocks exist but are off and hidden                                                             | SP1                       |
| 25  | Engagement is an extension, not v1 or v2                                                                                            | SP4, 14                   |
| 26  | Strength always falls on a miss; consequences are separate and opt-in                                                               | CQ1 to CQ3                |
| 27  | An entry may name its period; early and late logging is explicit; `snooze` and `cancel` exist                                       | FP1 to FP4                |
| 28  | Each item has its own fixed time zone                                                                                               | T5                        |
| 29  | Rating measure, minimum version, usage and trigger schedules, social model, privacy, export and derived views are part of the model | 5.3, 5.5, 6.2, 12, 13, 11 |

### 18.4 Clarifications from deriving the schema (20 Nov 2026)

These were found while writing [tend-tech-spec.md](tend-tech-spec.md) and are applied here. They are the newest decisions and the most likely to need a second look.

| #   | Decision                                                                                                                 | Rules    |
| --- | ------------------------------------------------------------------------------------------------------------------------ | -------- |
| 30  | Archive and goal status are events, not flags                                                                            | L1, L5   |
| 31  | A pause's end only moves earlier; the earliest wins                                                                      | L4       |
| 32  | Purge and the one-time sign-in id rewrite are the only mutations of entries                                              | E11, L3  |
| 33  | Only a shared item's creator may purge it                                                                                | L3       |
| 34  | Entries on shared items are shared by default; notes and rating amounts always stay private; what members see is defined | PV1, PV2 |
| 35  | A small clock tolerance (default 5 minutes) is allowed for future dates                                                  | E7       |
| 36  | A cheer is its own record, never an entry, and never changes a result (6 Dec 2026)                                       | SO11     |

### 18.5 Decided for variations (29 Dec 2026)

| # | Decision | Rules |
| --- | --- | --- |
| 38 | After a missed one the same line stays up; a list can carry on by date instead (bins) | VR5, VR6 |
| 39 | On "N times a week" a list moves on with each session, not each week | VR5 |
| 40 | After doing a different line, the next is the one after what was done | VR5, VR7 |
| 41 | A weekday can have a name of its own | VR1 |

### 18.6 What each version changed

- 3.23: the real rhythm of a chore, DV4d; the weekly review looks at the last whole week, DV6; the streak of a pair, SO7a; the sections of Everything, DV2a.
- 3.22: the sections of Today, DV1b; forgiven misses and where a streak stands, K8 and K9; a cue, CU1; a setup typed as a name, AV6a; when a chore was last done, CH1a; any lead, RM1a.
- 3.21: a Shared item changed between anytime and set times is reminded of at the times it has now, RM5.
- 3.20: a time of day before the day starts is after midnight, at the end of the day, T1a.
- 3.19: on a Shared item a pause is for everyone, L2c, and weeks start as its maker's do, SC1a; a chore keeps when it was last done through an edit, CH1.
- 3.18: ten colours, the icon set grows, and AP2 picks one from the words in a name.
- 3.17: Take turns, SO3 made exact and SO3a.
- 3.16: an easier target, DV4c, and a raise sooner for what comes round weekly, DV4b.
- 3.15: growing targets, DV4a, and V3b.
- 3.14: AV8, RM7 and the small wins of limits and things to stop, DV4.
- 3.13: limits and things to stop, AV4 to AV7.
- 3.12: SY6 ties broken by entry id, not device.
- 3.11: SY2 credit is whoever first made a period met; folding honours SY3.
- 3.10: a cheer is its own record, never an entry, SO11.
- 3.9: DV1a, done today stays on Today.
- 3.8: every item has a colour and an icon the person picks, AP1 to AP3.
- 3.7: one entry's amount has an upper bound per measurement type, a setting, E4.
- 3.6: a skipped one-off is finished and moves to Done, DV2.
- 3.5: anything that waits to be done comes back after a pause, whatever its schedule, L2a; the person chooses whether paused days count as late, L2b.
- 3.4: the person chooses what a miss does, and a version stores it, U3 and U6.
- 3.3, from the v0.1 review: a week start change stretches the current week, T2a; an edit starts on the new schedule's own period boundary, V3a; a one-off due in a pause comes back after it, L2a; U2 judges calendar kinds by how often they recur.
- 3.2: a pause can end early, L4 and XP3.

---

## 19. Related documents

- [tend-product.md](tend-product.md): vision, scope and the decisions log for the product.
- [tend-tech-spec.md](tend-tech-spec.md): how this specification is implemented (schema, sync, notifications, testing).
- [tend-ux-spec.md](tend-ux-spec.md): how results are shown, in plain words.
- [tend-delivery.md](tend-delivery.md): stages, gates and status.
- [reference/habit-apps-research.md](reference/habit-apps-research.md): the six-app teardown this model is built from.

---

## 20. Open questions and reserved features

| Topic                                             | State                                                                                                 |
| ------------------------------------------------- | ----------------------------------------------------------------------------------------------------- |
| Minimum version in v1                             | Not in v1; ships in v2 (MV5)                                                                          |
| `Condition` schedules                             | Reserved (6.2); to be designed when needed                                                            |
| Social not built yet | Everyone (SO4) and compete scoring (SO9) wait for a real use |
| Engagement economy                                | Extension; the evaluation must happen before any design is built (14)                                 |
| Suggestion thresholds and profile switch defaults | Defaults in 4.6 are starting values; tune from real use (DV4b, U2)                                    |
| Goal hierarchies                                  | Reserved (PG6)                                                                                        |
| Strict per-slot rules beyond 6.4                  | Reserved                                                                                              |
| Variations beyond VR1 to VR10 | Not designed: weekdays and a list on one item; whole weeks that alternate; "the first weekend of the month" (a separate monthly item does this); reminders on for some days and off for others; steps that differ; a pick by date, season or person |

---

## Appendix A. Rule ID index

Rule IDs are stable; section numbers are not. Use this table to find a rule.

| Prefix | Topic                                        | Section      |
| ------ | -------------------------------------------- | ------------ |
| X      | Principles                                   | 2            |
| A      | Layers                                       | 3.1          |
| SP     | Scope boundaries                             | 3.2          |
| AP     | Appearance: colour and icon                  | 4.1          |
| V      | Versions                                     | 4.2          |
| U      | Profile derivation                           | 4.3          |
| L      | Lifecycle, pause, purge, events              | 4.4          |
| T      | Time zones and day boundaries                | 4.5          |
| ST     | Settings resolution                          | 4.6          |
| E      | Entries                                      | 5.2          |
| M      | Tracks                                       | 5.3          |
| RT     | Rating tracks                                | 5.3          |
| G      | Targets                                      | 5.4          |
| MV     | Minimum version                              | 5.5          |
| I      | Input methods                                | 5.6          |
| C      | Sub-items and checklists                     | 5.7          |
| FP     | Which period an entry counts for             | 5.8          |
| S      | Schedules, periods, slots                    | 6            |
| UC     | Usage schedules and meters                   | 6.2          |
| VR     | Variations                                   | 6.6          |
| P      | Evaluation: grace, early completion, overdue | 7.3          |
| K      | Streaks                                      | 7.4          |
| H      | Habit strength                               | 7.5          |
| CQ     | Consequences                                 | 7.6          |
| HB, AV | Habits and avoid habits                      | 8.1          |
| TK     | Tasks                                        | 8.2          |
| CH     | Chores                                       | 8.3          |
| R      | Routines                                     | 8.4          |
| PG     | Goals                                        | 8.5          |
| TM     | Timers                                       | 9            |
| RM     | Reminders                                    | 10.1         |
| CL     | Calendar                                     | 10.2         |
| DV, PR | Views, presets, suggestions                  | 11           |
| AN     | Analytics caches                             | 11.4         |
| SO     | Social modes                                 | 12.1 to 12.3 |
| SC, SY | Merge and conflict rules                     | 12.4         |
| PV     | Privacy                                      | 13.1         |
| XP     | Export and import                            | 13.2         |
| GM     | Engagement                                   | 14           |
| Q      | Tests                                        | 17           |
