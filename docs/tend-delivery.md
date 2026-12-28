# Tend delivery plan and status

What ships when, how each stage is judged, and where we are. Update this file whenever something moves.

- Scope and reasons: [tend-product.md](tend-product.md). Behaviour: [tend-domain-spec.md](tend-domain-spec.md). Build details: [tend-tech-spec.md](tend-tech-spec.md). Screens: [tend-ux-spec.md](tend-ux-spec.md).

As of 24 Dec 2026. v0.1 Solo is **done** (released as Tend 0.1.0 on 5 Dec 2026, branch `feat/tend-v1-mobile`); its trial gate was skipped when 0.2.0 went on the phones. v0.2 Together is **finalized** (released as Tend 0.2.0 on 23 Dec 2026, branch `feat/tend-v0.2`); both people are using it and its gate is running (section 8). v0.3 Shared starts on `feat/tend-v0.3` (section 9).

---

## 1. Stages

v1 is for two people, the owner and one friend, both on Android, installed as an APK. It ships in three stages, and **each stage must pass its gate before the next ships to the phones**. Work on the next stage starts as soon as the current one is finalized (built and installed); it does not wait for the trial (decided 5 Dec 2026, see "Branches" below). Sync is the heavy part, so it waits, and the easy sync case (Together) comes before the hard one (Shared).

| Stage             | Ships                                                                                                       | Backend                         | Tests bet |
| ----------------- | ----------------------------------------------------------------------------------------------------------- | ------------------------------- | --------- |
| **v0.1 Solo**     | Items, schedules, presets, Today, Everything, reminders with Done, streaks, export                          | None. Fully offline, no account | B1, B2    |
| **v0.2 Together** | Sign-in, invites, People tab, one habit kept together (each person's own copy, linked), cheers, server push | Hosted Supabase (own sync)      | B4        |
| **v0.3 Shared**   | "One of us does it": one item, any member marks it done (Anyone only)                                       | Same                            | B3        |

Do not add v0.2 code paths to v0.1 screens, except the groundwork (ids made on the device, `createdBy` on every item, the tab bar taking a list of tabs).

**Bets:**

- **B1:** Tend takes recurring things off our minds.
- **B2:** Logging is effortless enough to keep doing.
- **B3:** Sharing removes "did you do X?" coordination.
- **B4:** Doing a habit together makes us more consistent.

**Build order:** 1. Stack spike. 2. v0.1. 3. Sync spike (two-phone sync, push, local-to-account move). 4. v0.2. 5. v0.3 (including the offline double-completion test). 6. Review. Spike definitions are in tech spec section 8. Building overlaps the trials: the sync spike and v0.2 are built while the v0.1 trial runs, and v0.3 while the v0.2 trial runs.

**Branches:** each stage has its own branch. When a stage is finalized, the next stage's branch is cut from it and new work goes there. A bug fix for an earlier stage is made on that stage's branch, released to the phones from there, and then merged forward into every later stage's branch (v0.1 → v0.2 → v0.3), never the other way. Merge forward soon after each fix, so the branches do not drift apart.

## 2. Stage gates

Pass or fail per stage. A gate decides when the next stage is installed on the phones, not when work on it starts. If a trial fails a gate or hits the stop rule, work on the next stage pauses until the cause is understood.

| Stage | Done when                                                                                                                             |
| ----- | ------------------------------------------------------------------------------------------------------------------------------------- |
| v0.1  | Both people use it daily for 2 weeks (**ASSUMED** duration). No lost completions. Each has 10 or more items                           |
| v0.2  | The friend joins in under 5 minutes unaided. The Together habit syncs both ways. Push arrives. 2 weeks of use                         |
| v0.3  | An offline double completion reconciles to one. All sync conflict tests pass (tech spec 9.2, TX62). Reminders clear by push. 2 weeks of use |

**Success criteria across stages:** daily use on at least 5 days a week; at least 10 items each with no other reminder app; add in under 10 seconds; 1-tap done; the friend joins in under 5 minutes unaided; no "did you do X?" messages; Together on-time rate at least the solo rate; recovery after a miss; no lost or duplicated completions.

**Stop rule:** if either person stops logging for 3 days in a stage, pause features and find out why.

Long-term targets to validate once there are more users are in [tend-product.md](tend-product.md) section 3.

## 3. Not in v1 (do not build)

The domain spec models most of these so the model never has to change; the **UI and code for them are not built in v1**. If a task seems to need one, stop and ask.

- Take turns, Everyone, and other rotation options
- Compete mode
- Strength score display, minimum version (two-minute rule), milestones, difficulty suggestions
- Ratings (mood, energy), "at most" amounts and limit habits, habits to avoid, insights
- Consequences (strict streaks, stakes, partner told)
- Usage-based, event or condition schedules in the UI
- Free-text parsing beyond the simple patterns in UX spec 3.3
- Checklists, notes, meters, cost on completion
- Weekly review
- Task dependencies, priority and calendar blocks (off and hidden even in the model, domain spec SP1)
- Gamification: points, rewards, levels, currency (domain spec section 14)
- PC or web build, calendar views, keyboard shortcuts
- iOS, app stores
- Self-hosting or "use your own server", encryption
- Health Connect, location reminders, habit stacking
- Asset inventory, finances, public feeds or leaderboards

## 4. Roadmap after v1

The order is indicative; trial results decide it.

| Phase | Likely contents                                                                                                                                                                                                                                                                                   |
| ----- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| v1.x  | Take turns and Everyone for Shared; compete rounds for Together; widget if not yet shipped                                                                                                                                                                                                        |
| v2    | Strength score, minimum version, milestones, difficulty suggestions, ratings (mood, energy), limit and avoid habits, usage-based schedules in the UI, fuller schedule text parsing, details (checklist, notes, meter, cost), weekly review, consequences, PC web build with calendar and keyboard |
| Later | iOS and app stores; self-hosting; encryption; Health Connect / Apple Health; location reminders; habit stacking; insights; gamification if evaluated                                                                                                                                              |

## 5. Risks

| Risk                                                                | Mitigation                                                                                                         |
| ------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------ |
| Offline sync conflicts lose or duplicate completions                | Derived occurrences; conflict rules as tests; Shared last                                                          |
| Our own sync engine has a bug that loses or leaks data              | Outbox rows kept until acknowledged; the simulation harness and contract scenarios (tech spec TX62, TX89); `pull` privacy tested column by column (TX88); export before the first sync |
| APK install friction blocks the friend                              | One-page guide; first install on a call                                                                            |
| Widgets need native code                                            | Widget is a Should                                                                                                 |
| Hosted backend limits or pausing                                    | Check free-tier terms in the sync spike                                                                            |
| Scope creep from a rich domain model                                | The Not-in-v1 list; the scope test in tend-product.md                                                              |
| The model is far larger than v1                                     | Build the v1 subset of the domain spec and keep the rest reserved; do not build model features the UI cannot reach |
| Two-person bias                                                     | Capture the friend's needs before v0.2                                                                             |
| Feature rules confuse (streak vs strength, minimum version weights) | One main progress number per item; add rules only after v1                                                         |
| Long Today lists recreate mental load                               | Watch in the trial; consider caps or a "this week" bucket in v2                                                    |

## 6. Open decisions (build the ASSUMED default until told otherwise)

| Decision                                       | Default to build                                 |
| ---------------------------------------------- | ------------------------------------------------ |
| Is there a real shared chore or bill for v0.3? | Assume yes; v0.3 waits if not                    |
| First Together habit                           | Any; not a code decision                         |
| Days of use per stage                          | 2 weeks                                          |
| Minimum version in v1                          | Not in v1 (domain spec MV5)                      |
| Take turns                                     | Not in v1                                        |
| Sign-in method                                 | Email one-time code (decided 7 Dec 2026)         |
| Import data from the old Tend                  | Not in v1; start fresh, keep the old export      |
| App name                                       | "Tend"                                           |
| Week start                                     | Monday                                           |
| Default grace days                             | 0 daily, 1 weekly or longer, 3 monthly or longer |
| Push transport                                 | Firebase Cloud Messaging                         |
| Rank the four goals when they conflict         | Unranked (tend-product.md)                       |

## 7. Status: v0.1 Solo (done)

**Done: finalized 5 Dec 2026 as Tend 0.1.0** (tag `v0.1.0` on `feat/tend-v1-mobile`). Everything v0.1 ships is built, the stack spike passed on the owner's phone, and the APKs are released. `feat/tend-v0.2` was cut from it, so new work goes there; v0.1 fixes go on `feat/tend-v1-mobile` and are merged forward (section 1). What is left for v0.1 is the trial (see "Stage gate for v0.1") and a few small checks that do not block it (see "Still to do on Android").

The rest of this section is the record of how v0.1 was built.

**Stack:** Flutter (Dart), chosen 17 Nov 2026.

**Where things are**

- `packages/tend_domain`: pure Dart, no Flutter, no clock and no time zone database. The domain spec v3 as code, 774 tests (rule IDs in the test names, 6 skipped with a reason), including golden tests for every worked example and edge case, property tests over random histories, and the reference vectors. Modules: model, validate, measure, schedule (occurrences), evaluate, views, write use-cases, planning (reminders), export.
- `packages/tend_data`: the v0.1 local schema, declared once as a PowerSync `Schema`, and `TendDataStore`, which loads and saves the same `TendBackup` the app and export use and enforces what the schema cannot (append-only tables, pause ends that only move earlier, unique idempotency keys, references, valid definitions, fixed item identity, purge with an audit line), all in one transaction. It runs over a tiny `TendDatabase` interface: `PowerSyncTendDatabase` on the phone (on the `powersync` 2.x package, since `powersync_core` is discontinued), plain SQLite in the tests. It also keeps the record of what the OS was told to schedule (TX40). 127 tests.
- `app/`: the Flutter app, on the v3 domain. 147 tests. On a phone it stores its data in a local PowerSync database (`PowerSyncStore`, wrapping `TendDataStore`); in the browser it keeps the export file in shared preferences (`PrefsStore`). Reminders are in `app/lib/state/` (`reminders.dart` plans and reconciles, `notifications.dart` is the Android side, `top_up.dart` the hourly background task).
- The old TypeScript packages, `apps/web`, its end-to-end tests, the pnpm, ESLint and Prettier setup and the pre-push hook that ran them were removed from this branch on 30 Nov 2026. They remain on `main` and in history.
- `reference-vectors/`: 20 JSON scenarios (input as an export file's `data` block, expected results for every period, the item view and Today rows) so another implementation can check itself against the rules. Its README defines the format.
- `tool/check.sh`: every check that must pass before a push (format, analyze with infos fatal, and tests for the domain, data and app packages, then the rule-ID check). `tool/check_rule_tests.dart` fails on a domain rule that no test names and no exemption in `tool/rule_tests_exempt.txt` covers. On 4 Dec 2026: 206 rules, 112 named in tests, 94 exempt with a reason.

**Verification so far (4 Dec 2026):** `dart test` (both packages), `flutter test` and the rule-ID check pass. The owner ran the rebuilt app in Chrome (served with `flutter run -d web-server`, since the company browser policy blocks `-d chrome`) and found it fine, before the Settings, Import, log-for-another-day and dated-pause screens were added and before the fix-list work changed the UI (Just once, Everything filters, item Export, "If you miss one", "While paused", amount entry). Those have widget tests but have not been looked at in a browser. Since 5 Dec 2026 it also runs on the owner's Android phone; see "Android" under Pending for what was checked there.

### The domain rebuild

The earlier model (windows, `windowKey`, one schedule per item, no versions) was replaced in seven stages, each its own commit: **A** model and codecs, **B** validate and measure, **C** scheduling, **D** evaluation, **E** views and writes, **F** reminders and export, **G** the app switched over and the old model deleted. Habit strength (spec 7.5 to 7.6) and the minimum version (MV) are deferred; their fields are carried so the model needs no change later.

How the spec was filled where it was silent (change any of these in one place):

- A weekly or monthly quota counts the period an item is created in (its first version starts at that period's start).
- A multi-day period (a weekly quota, a chore) is reminded on its due day; an overdue unmet item is reminded again each day at its time; a week still open in its grace day gets a last-chance reminder.
- A `fail` entry on a task or chore is treated as dropping it (skipped), since they are never failed (TK2, CH1).
- Completing an overdue task writes `forPeriod`, so it counts (FP2).
- An item due several times a day that is only checked counts to the number of slots, one tap per slot, judged per slot (spec section 16, S9).
- Reminder `repeat` is `{everyMinutes, times}` and `snooze` is `{minutes}`; a snooze is a `snooze` entry whose time is when the reminder returns.
- A `defaultReminderTime` setting (09:00) is used when a reminder needs a time and the item has no slot.
- A chore is "due soon" from `warnBefore` days before it is due, read from the version's extra; the default is 7 days (from the air-filter worked example, spec section 16).

### Done

**Domain (`tend_domain`)**

- One `Item` with append-only versions (schedule, tracks, policy), entries with ops (add, set, complete, skip, fail, snooze, cancel, void, and the v2 ones), pauses, occurrence overrides, lifecycle events, reminders, categories, tags and user settings.
- All calendar schedule kinds (every, weekdays, month days, nth weekday, year dates, specific dates, quota, after completion, one-off, as needed); usage, triggered and any-of are modelled but generate nothing until v2.
- Versioning: a period is judged under the version in effect on its first day; edits start next period by default; closed periods are never re-judged.
- Evaluation: build habits, avoid limits and counters, several tracks, per-slot evaluation, grace, skip, fail, pause and archive; tasks and chores go overdue with severity and never fail; never-miss-twice streaks with a tolerance setting.
- Views: Today (groups, per-slot rows, collapsed overdue, one-off lead time), Everything, item view, status lines, plain-words schedule sentences, 20 presets as data.
- Writes as pure functions returning the rows to append: done, set, skip, fail, snooze, undo, correct, archive, pause, resume, create and edit.
- Reminder planner (next occurrence per reminder in a rolling horizon, stable keys and ids, suppression, DST-safe times, diff against the OS) and export and import (sorted keys, integrity block, idempotent import with a report, shareable export without notes or ratings).
- What a miss does is stored on each version (`onMiss`, U6) and a "While paused" choice decides whether paused days count as late (L2a, L2b). Chores have ok, due soon, due and overdue (CH2). Entries for days no longer on the schedule are counted and reported (FP3). Entries carry who did it, how long and cost (CH3; no UI until v2). One entry's amount has an upper bound from settings (E4). A track gets a new id when its type or unit changes, so old amounts are never re-read in the new unit (V4).
- `nextDayStart`: the first instant of the next tracking date, following the zone, the day start hour and clock changes.

**App (`app/`)**

- Today, Everything and You tabs, with "+" on the first two.
- Today: groups, one-tap done, undo toast (about 5 seconds, no confirm dialogs), count items add one per tap, long-press amount entry, row menu with Skip, Pause and Open, "All done for today" state, first-run preset chips.
- Everything: list by next due, search, and All, Due now, Done and Archived filters. Archived items can be restored from their page.
- Item detail: schedule sentence, status line, next 5 dates, 4-week grid for items with a streak (starting on the week-start day), best streak, Edit, Pause or Resume, Archive with undo, Export (that item alone, importable).
- Add and edit: name field, preset chips that filter as you type, exactly 3 schedule suggestions plus Just once (optional due date) and Custom, live next-dates preview, a visible Time of day row, Save. More options holds count target and unit, grace days, "If you miss one" and "While paused". Editing appends a version only when what the item expects changed.
- Custom schedule sheet: Every N units (fixed dates or from when last done), On days, N times a week or month, Just log.
- Add screen: a typed schedule field ("every 3 days", "every 2 weeks", "3 times a week", "every Monday", "daily") that is read into the schedule and echoed back as the preview sentence; anything else is ignored and the quick picks stay.
- Today row menu: Enter an amount (counts), Skip, I did it on another day, Pause, Edit, Open. A quiet line at the bottom of Today names what is paused, and an "All done" screen mentions it too.
- I did it on another day: from the item page or the Today row menu. Pick a day in the last 60; it counts for the period that day falls in (so a missed daily becomes done and today is untouched), asks how many for counted items, and offers Undo.
- Pause: until I resume, or until a day. Resume ends either kind early; the item is paused through yesterday (spec L4: an end only moves earlier). Both offer Undo.
- You: item count, Export everything (saves `tend-export-<date>.json`: a browser download on the web, the system save dialog on Android), Copy export (clipboard fallback), Import (choose a file, or paste an export; reports added and already here; takes an earlier pause end from the file, so a pause ended sooner elsewhere ends sooner here; refuses a damaged, newer or non-Tend file), Settings (week start, day start, how early one-offs appear, default reminder time; the screen says changes apply from now on), About.
- Amount entry takes whole numbers for "times", refuses amounts over the E4 bound and says when it cannot read the text. A second tap on the same row within 400 ms writes nothing, and an entry whose idempotency key is already stored is dropped.
- Data persists between sessions. A timer turns the day at the next day start (and is set again after a zone or settings change); the zone is re-read and screens refresh when the app resumes. A damaged save is refused on load (integrity check) rather than half read.
- Groundwork: ids are UUIDs generated on the device and every item carries `createdBy`.

**Docs and repo**

- Old web-app docs live in `docs/archive/web-pwa/`, marked superseded.
- The docs set is now: product, domain spec, tech spec, UX spec, delivery (this file), fix list, plus `design/`, `reference/` and `archive/`.
- Fix list from the 26 Nov review ([tend-fix-list.md](tend-fix-list.md)): all 20 bugs, 7 gaps, 8 smaller issues and 3 doc conflicts are fixed or decided, including the planner items (F9 to F11) that notifications depend on. The rules found with no test (sections 7 and 8) are tested or exempt with a reason. Only ST1 (category-level default settings) is open; the owner decided on 1 Dec 2026 that it waits.
- `tool/check.sh` runs from the pre-push hook (`.githooks/pre-push`; install it in each clone with `sh tool/install_hooks.sh`).
- **Redesign (4 to 5 Dec 2026).** The owner found the built app ugly and hard to follow. Three looks were drawn; the owner chose the "tiles" look (A, refined) and approved designs for every screen, People included. The specs now describe it: UX spec version 2 (screens, visual identity in section 8, design files in section 9), domain spec 3.8 (each item has a colour and an icon the person picks, AP1 to AP3), and tech spec TX67 plus the `colour` and `icon` columns. The design files are in `docs/design/screens/`, with a README on viewing, changing and building from them.

### Finishing v0.1 (5 to 6 Dec 2026)

**Rebuild the app in the new look (done)**

1. ~~Domain and data: add `colour` and `icon` to the item.~~ **Done 5 Dec 2026.**
   - The model, codecs, schema, export and reference vectors carry both keys.
   - Presets set the defaults (AP2), and unknown keys are kept (AP3).
   - All 23 presets have a colour and an icon. Three are new: Vitamins, Call a parent and Birthdays.
   - The controller's add and edit take a colour and an icon; More options offers the picker (step 4).
   - The AP1 to AP3 exemptions are now tests (`appearance_test.dart`).
2. ~~`tokens.dart` and the theme from UX spec section 8.~~ **Done 5 Dec 2026.**
   - Manrope replaces Fraunces and Figtree. The colours, type scale, spacing, radii and motion values are in place.
   - The item palette and the 17 line icons are drawn from their keys (`LineIcon`).
   - The look is light only, so the dark theme is gone.
   - The screens still use the old layouts, now in the new colours and type, until step 4. Older token names stay as aliases until then.
3. ~~Shared widgets.~~ **Done 5 Dec 2026.**
   - New in `app/lib/ui/kit.dart`: tile and tile grid, icon square, group header and folded group, day ring, progress bar, bottom sheet with its header and rows, stepper, floating add button, and the tab bar (it takes a list of tabs, so People can join in v0.2).
   - Restyled in `widgets.dart`: main button, chip (with the dashed "Custom…" kind), screen title, group label and row line. The Undo message is restyled through the theme.
   - The shell already uses the new tab bar and add button.
   - `kit_test.dart` covers them.
4. ~~Screens, each against its design file.~~ **Done 5 Dec 2026.**
   - Today: tiles in folding groups with the day ring, first run, all done, and a paused line. Tapping a done tile undoes it. A long press opens the actions sheet, which has amount entry, skip, log another day, pause, edit and open.
   - Log another day is its own screen (a 60-day calendar), and pause is a sheet with quick dates.
   - Everything has sections and search; "Add it" appears when a search finds nothing.
   - Item pages: habit (streak numbers and the 5-week calendar), chore (status, done before), and archived. Edit, pause, log another day, export and archive are in the ⋯ menu.
   - Add reads as one sentence with tappable words. How often has six kinds. More options has colour and icon, how it is counted (just done, count, amount or time), if you miss one, extra days, and while paused.
   - You (with This week), Settings and Bring in a backup. Backup files are now named `tend-backup-<date>.json`.
   - Domain spec 3.9 adds DV1a: a thing done today stays on Today as a done tile, as the UX spec and designs show. It is tested in `views_test.dart`.
   - Left out or changed, to match the specs: swipe on Today rows (in neither the spec nor the designs); the "Just log" kind in How often (not one of the spec's six kinds); and the old 3, 5 and 6 am day starts and 14-day one-off lead (the spec lists midnight, 2 am and 4 am, and on the day, 3 days or a week). A value saved earlier still shows as its own chip.
   - Not built yet: the When in the day screen (`AddTime.dc.html`) and the Reminders switch need notifications (Android), so time of day stays as chips with a time picker for specific times. "Last saved" on Save a backup needs the app to record when a backup was saved; nothing stores that yet.
   - "This month" on the item page and the This week numbers on You are worked out in the app. The domain has no rule for them, and the weekly review (DV6) replaces This week after v1.
5. ~~Run it in the browser for the owner to look at.~~ Replaced by running the release build on the owner's phone (Android, below).

The People screens are designed but wait for v0.2.

**Android (home PC), started 5 Dec 2026**

The home PC has the Android toolchain (Flutter 3.50.2, SDK at `D:\Android\Sdk`). The test phone is the owner's: a Xiaomi on Android 16 (HyperOS), over wireless debugging.

Stack spike (tech spec section 13), on that phone:

| # | Item | Status |
| - | ---- | ------ |
| 1 | Domain runs on a phone | Done |
| 2 | PowerSync local-only | Done: `tend.db` in private storage, data kept between launches, opened from background isolates while the app is open without a lock error |
| 3 | Reminder fires with the app killed; Done records an entry | Done, in a release build: on the minute, Done written in about 0.4 s, tomorrow's reminder planned again |
| 4 | Exact alarms, reboot, 48-alarm horizon, two OEMs | Exact alarms and reboot done. 32 alarms seen scheduled on the phone, under the 48 cap. One OEM so far |
| 5 | Budgets measured | Measured 5 Dec (below). All pass with typical data; with 300 items and 50,000 entries everything passes except reading the data at start (1.9 s against 1.5 s) |
| 6 | Home-screen widget (Should) | Built 5 Dec: `TodayWidget` (home_widget), up to five due rows with a Done each, written in the background. To try on the phone |
| 7 | Minimum Android version | Android 8.0 (API 26), set in `build.gradle.kts` (tech spec 15, item 17) |

Budgets (spike item 5), measured 5 Dec 2026 on the owner's Xiaomi (POCO 24069PC21I, Android 16) with a release build. The benchmark is `app/lib/bench_main.dart` (build it with `-t lib/bench_main.dart`; it uses its own database files). "Heavy" is the spec's 300 items and 50,000 entries; "typical" is 20 items and 5,000 entries over ten months.

| Budget | Heavy | Typical | Verdict |
| ------ | ----- | ------- | ------- |
| Cold start to usable Today, under 1.5 s | First frame 0.35 to 0.43 s (0.95 s on the very first launch), plus 2.0 s to read and show the data | Plus 0.21 s | Passes typical, misses heavy |
| Today recompute, under 50 ms | 484 ms | 37 ms | Misses heavy |
| Mark done to persisted, under 100 ms | 2,167 ms | 221 ms | Misses both |
| Notification Done, app killed | Persisted (spike item 3) | | Passes |
| Battery | Only the planned reminder alarms (32) and one WorkManager job | | Passes |
| APK size, under 40 MB | 20.9 MB for arm64 (`--split-per-abi`); 53 MB for the all-ABI APK | | Passes with split APKs |

Fixed the same day, and measured again on the phone:

| Measure | Heavy, before → after | Typical, before → after |
| ------- | --------------------- | ----------------------- |
| Today recompute (budget 50 ms) | 484 → 15 ms | 37 → 0.6 ms |
| Today after a write | 487 → 18 ms | 38 → 4.8 ms |
| Mark done to persisted (budget 100 ms) | 2,167 → 17 ms | 221 → 6.6 ms |
| Everything | 441 → 10 ms | 34 → 0.5 ms |

- **Writes.** `TendDataStore.appendEntries` adds entries without reading the data back, checking the same rules on the new rows only. The controller uses it whenever a write adds only entries (done, skip, snooze, undo, and the notification and widget buttons); anything else, and the first write after a failed save, still saves everything.
- **Today.** The controller keeps each item's view and rebuilds only items whose row, versions, events or entries changed; a new day, settings, pauses or overrides clear them all. A view keeps its folded entry log, so Today does not fold it again.
- **TX9.** With typical data a recompute is well under 8 ms, so evaluation stays on the main isolate. With 300 items it is 15 to 18 ms; move the first build to `Isolate.run` only if that ever shows as jank.
- **Still slow with heavy data: reading at start** (1.4 s for 50,000 entries, so about 1.9 s before Today shows, against 1.5 s). Typical data reads in 0.14 s. Fix when someone has that much history: read only recent entries first, or use `period_cache`.


Built:

- **When in the day.** Its own screen (AddTime.dc.html), opened from Specific times and the Reminder rows: parts of the day, specific times picked on the clock (tap a time to change it, − and + nudge by 15 minutes), and Remind me with When (at the time, 15 min or 1 hour before, the day before) and If I don't do it, with a preview. A new item with a time is reminded at it; an anytime item only when asked.
- **First-run checklist.** "Make sure reminders arrive", offered once the first time a reminder is scheduled, and from Settings. On Xiaomi: Autostart, Battery saver No restrictions, Floating notifications; elsewhere battery and pop on screen; plus exact alarms. Each step opens its settings page (a `MainActivity` channel, falling back to App info). What the phone reports ticks itself; the rest are ticked by hand.
- **Export and import on the phone.** Checked by the owner on 5 Dec: the Android save dialog and file picker work.
- **Hourly top-up, app closed.** Confirmed 6 Dec with Autostart on: it ran at 12:56 with Tend closed, in about 0.3 s (21 reminders already in place), and rescheduled itself for the next hour.
- **Real storage.** `PowerSyncStore` wraps `TendDataStore`. Note `save` takes the whole next state, so for a large history it should pass only a changed slice; measure on the phone (spike item 5).
- **Reminders.** The plan is reconciled with the OS after every change (TX40, TX42), a week ahead (TX41, changed 5 Dec: every occurrence in 7 days, not only the next). Notification permission is asked when the first reminder is due to be scheduled. Exact alarms through `USE_EXACT_ALARM`. A Done button that works with the app closed (TX44). An hourly WorkManager top-up. Each reminder line names the schedule and time; it has Done and "In 1 hour" buttons, and a tap opens the item. One plain sentence before Android asks to notify. A Reminders switch in Settings turns them all off.

**Released: Tend 0.1.0, 5 Dec 2026** ([GitHub release](https://github.com/Psychac/Tend/releases/tag/v0.1.0), tag `v0.1.0` on `feat/tend-v1-mobile`). APKs: `tend-0.1.0-arm64.apk` and `tend-0.1.0-armv7.apk`.

Making a release (no CI, by the owner's choice; done on the home PC):

1. Bump `version` in `app/pubspec.yaml` (name and build number; the build number must go up for Android to update).
2. `flutter build apk --release --split-per-abi --dart-define-from-file=env/dev.json` from `app/` (from 0.2.0: without the env file the build is solo only, with no sign-in or sync). `app/android/app/google-services.json` must be there too, or the build has no push. It signs with the release key named in `app/android/key.properties` (git-ignored). The key is `D:\Android\keys\tend-release.jks`, alias `tend`, certificate `CN=Tend`; the owner keeps the key and its password backed up. Without them no update can be installed over this release.
3. Check the signature: `apksigner verify --print-certs` should show `CN=Tend`.
4. `gh release create vX.Y.Z --draft ...` with the arm64 and armv7 APKs renamed `tend-X.Y.Z-<abi>.apk`, **and the same two again as `tend-arm64.apk` and `tend-armv7.apk`**: the invite page links to `releases/latest/download/tend-arm64.apk`, so it always offers the newest release. Check the draft, then publish. The repository is public, so published APKs are public.
5. The invite page (`site/`, https://tend-6035a.web.app) changes only when its files do: `npx firebase-tools deploy --only hosting` from the repo root, after `npx firebase-tools login` once per PC.

Builds signed with the debug key (everything before 0.1.0) cannot be updated to a release build: uninstall once, then bring in a backup.

What the phone taught us:

- Test reminders in a **release build** (`flutter run --release`). HyperOS killed the debug build's background process before it could record Done.
- Release builds shrink resources and code, so the status icon and the notifications plugin need keep rules (`res/raw/keep.xml`, `proguard-rules.pro`).
- On HyperOS, background work needs **Autostart** on for Tend. Without it the top-up task never ran and was dropped; alarms and the Done button still worked. **Floating notifications** are off until turned on. Both go in the first-run checklist and the install guide.

Still to do on Android (small checks; none blocks the trial or v0.2):

- Try on the phone: the Settings Reminders switch (When in the day and the checklist pages are checked).
- Spike item 4: a second phone maker. Item 6: place the widget on the phone and try Done with the app closed.
- Data saved by older test builds in shared preferences is not carried into the PowerSync database. Nobody relies on it yet; add a one-time move only if the owner wants it.

**Left for later (not started, not needed for v0.1)**

- Default grace is not a user setting in domain spec 4.6 (grace is derived per period, or set per item under More options), so it is left out unless the spec adds it.
- Single config value for the Supabase and PowerSync addresses: moved to the v0.2 plan and done there without PowerSync (section 8, step 14).
- The app does not yet use `period_cache`. Item views are now cached between changes, but a cold start still evaluates every item; revisit with a large history (see Budgets).
- The E4 amount bounds are user settings but the Settings screen does not show them. Add them if the defaults turn out to be wrong.

**Process**

- No CI, by the owner's choice. The checks run in the pre-push hook.
- The branch is pushed to `origin` (4 Dec 2026), so the home PC can pull it.

### Assumptions made that the owner has not confirmed

- A window that is already met counts as done even while it is still open (for example 3 of 3 weekly sessions on day 4).
- "From when I last did it" items never become missed: they stay overdue, with the days late growing, until done (domain spec CH1). This replaces the earlier model's assumption.
- A fixed-date item stays due, and shows under "Needs attention", from its due date until the day before the next one, unless done.
- "Today" uses the device time zone; each item keeps its own zone for its day boundaries.
- Presets and default grace days are as in UX spec 3.4 and domain spec P1.
- "I did it on another day" allows the last 60 days and records the entry for the period that day falls in, not for the open one.
- Resuming on the day a pause started leaves it covering no days, so the item is expected again today.
- Import never overwrites the person's own settings with a file's.

### Stage gate for v0.1

The 2-week trial (section 2) starts on the day both phones have 0.1.0 installed; write that date here. The APK and the first-run checklist are ready. Still needed before the friend installs: the one-page install guide (Autostart, battery and floating notifications on HyperOS; "install unknown apps" for the browser it is downloaded with).

- Trial started: _never_. 0.2.0 was installed on both phones by 24 Dec 2026, before this trial ran, so the gate was skipped. The v0.2 gate's 2 weeks of use (section 8) is the first trial on two phones.
- Each person's item count, days used, any lost completion and any 3-day gap (stop rule): record here as the trial runs.
- v0.2 is installed on the phones only after this gate passes.

**7 Dec 2026: the owner moved on to v0.2.** Still open for v0.1 and not blocking v0.2 work: the install guide, the Reminders switch on the phone, a second phone maker (spike item 4), the widget on the phone (spike item 6), and the 2-week trial. Fixes found there are made on `feat/tend-v1-mobile` and merged forward.

## 8. Status: v0.2 Together (finalized)

Branch `feat/tend-v0.2`, cut from `feat/tend-v1-mobile` on 7 Dec 2026.

**Decided 7 Dec 2026**

- **One Supabase project for dev and prod** (decided 23 Dec 2026, replacing TX63's two): the project made in step 20 serves the trial. `app/env/dev.json` is the env file for releases too; a second project is made only if testing ever needs data apart from the two people's real use.

- Sign-in by email one-time code (tech spec 9.3).
- A cheer is its own record, never an entry, so it never changes a result; it reaches both members and starts a push to the receiver (decided 6 Dec 2026; domain SO11, tech spec `cheers` table and TX29a). Not built yet: step 21. SO11 stays exempt from rule tests until then.
- Add someone shows Friendly race, Take turns and Both of us as **Coming later**; only Team up (v0.2) and Anyone (v0.3) can be chosen (UX spec 3.9).
- The server sends push from a Supabase Edge Function calling FCM (decided 21 Dec 2026). Free-plan limits checked: 500,000 calls a month, 2 s CPU per call, well above Tend's need. A free Edge Function cannot serve HTML, so the invite page needs a static host; which one is decided in step 21.
- Two tracks in parallel: here, the People screens (against a fake store) and the server schema as SQL migrations; the owner sets up the Supabase and Firebase projects; the sync spike runs on two phones at the home PC.

**Decided 18 Dec 2026: no PowerSync.** The owner does not want a separate sync service to host. Sync is Tend's own: an outbox and a `push` function for uploads, a `pull` function with a transaction-id cursor for downloads, all in Supabase (tech spec section 9). The local database moves from PowerSync to `sqlite_async`, with a one-time move of v0.1 data (TX87). The drafted `supabase/powersync/sync-rules.yaml` is replaced by `pull`, and the `powersync` publication is dropped.

**Hand-off to the home PC (21 Dec 2026).** Steps 1 to 12 and 14 to 19 are built and pass `tool/check.sh` here (domain 801, data 418, app 252, server 75 tests). None of v0.2 has run on a phone or against a real Supabase project yet. In order:

1. Push `feat/tend-v0.2` from the office PC and pull it at home. Run `bash tool/check.sh` once there.
2. **Step 20.** Create the dev Supabase project following [supabase/README.md](../supabase/README.md) "Setting up a project". Two traps found on 21 Dec: the email templates must carry `{{ .Token }}` (the app takes a 6-digit code, not a link), and Supabase's built-in email reaches only the organization's team members, 2 emails an hour. Add the friend to the team for the trial or set up custom SMTP. Then the Firebase project for Android, with `google-services.json` kept out of git like the env files.
3. **Phone checks of built steps**, on the owner's phone with `--dart-define-from-file=env/dev.json`:
   - step 4: **export first**, then install the v0.2 build over 0.1.0 with real data. Every item, entry and reminder arrives, `tend.db` is renamed `tend.db.v01`, and the next start does nothing.
   - steps 2 and 15 to 19: the app runs on `sqlite_async`; sign in by code; the local-to-account move; syncing seen in the trace log (start, resume, after a write, network back, the hourly task); People tab, invite by code, Together on an item.
4. **Step 21.** FCM sender as a Supabase Edge Function (decided 21 Dec). The invite page needs a static host, because free Edge Functions cannot serve HTML: Firebase Hosting is suggested, since that project exists anyway; Vercel Hobby also works but only while Tend is non-commercial.
5. Steps 22 (two-phone spike) and 23 (release 0.2.0). Step 13 may follow 0.2.0.

**Home PC, 22 Dec 2026: first run on a phone and a real project.** `tool/check.sh` passes at home. The dev project is made, custom SMTP set up (Gmail app password; Supabase now allows editing the email templates only with custom SMTP), templates carry the code. On the owner's phone, installed over the old build with its data:

- Step 4 works: "v0.1 data moved" once, and not again at the next start.
- Steps 15 and 16 work: sign-in by emailed code, then the local-to-account move uploaded everything in one push (39 changes) and pulled 46 rows back; later rounds find nothing new. Step 17's start, resume, try-again and backstop triggers are seen in the trace log.

Four bugs found and fixed, each with a test: the release manifest had no `INTERNET` permission (Flutter's template grants it only to debug builds), so the server's address did not resolve; Supabase's codes are now 8 digits by default and the app took only 6 (it now takes 6 to 10); every entry since v0.1 carried the placeholder device id `this-device`, which the server's uuid column refuses, so data version 2 replaces it with the phone's own id, in queued uploads too, and new entries use it; a network failure at sign-in showed as "Couldn't send a code" rather than offline. Sign-in and push refusals now log the server's reason (`tend/account:`, `tend/sync: push failed`).

The owner's phone had a debug-signed build, not the released 0.1.0, so test builds for it are signed with the debug key: `--android-project-arg=tendDebugKey=true`. Real releases still use the release key.

**Home PC, 23 Dec 2026: step 21 built, push working on one phone.** Firebase project `tend` made (Analytics off), Android app `app.tend.tend` registered, service-account key kept next to the release key and in the Edge Function's secrets. Server: `cheers` (SO11, TX29a), the push trigger through `pg_net` and the `push` Edge Function (migration `20261223000100`). App: Cheer button beside Done, cheers in Lately, FCM token on the profile while signed in, push runs a round. On the owner's phone, a push queued with `select queue_push(id) from profiles` (SQL editor) reached the app open and, swiped away, a background isolate that synced in under 2 s. A force-stopped app gets no push (Android's rule) until it is opened again.

Still to check on a phone: People tab, invite by code and Together (needs a second account), a cheer and a partner's entry arriving as a notification, the hourly task's round, network-back. Still to build in step 21: the invite page with the APK and install guide.

Notes: `tool/v01_fixture/make.sh` remakes the v0.1 test file from the `v0.1.0` tag; it needs Flutter with Dart 3.14 or later and network access, and is not part of the checks. One `tend_data` test run here took 3 min 22 s once and about 70 ms on every rerun; if it recurs, look for a lock wait in the two-opener test.

**Plan** (rewritten 18 Dec 2026 for sync without PowerSync; tech spec section 9)

"Here" is the office PC: no Postgres and no phone, so everything here is tested with `dart test` over SQLite and the fake server. "Home PC" has the phones. Steps in one group can mostly run in parallel; the groups are in order.

*A. Phone storage without PowerSync* (first: everything else builds on it, and it needs no server)

| # | Step | Where | Done when | Status |
| - | ---- | ----- | --------- | ------ |
| 1 | Replace PowerSync's schema types with Tend's own `Table` and `Column`; add the schema step (create missing tables and indexes, add missing columns) (TX21) | Here | The existing store tests pass on the new types; a test adds a column to an old database | Done 18 Dec: real tables, STRICT, NOT NULL where the domain requires a value, unique idempotency key (TX16) |
| 2 | `SqliteTendDatabase` over `sqlite_async`; `PowerSyncStore` becomes `SqliteStore`, opening `tend.sqlite` | Here | `tend_data` no longer imports `powersync`; app tests pass | Done 18 Dec: neither `tend_data` nor the app depends on `powersync` (step 4 turned out not to need it). 147 `tend_data` tests, 174 app tests. Not yet run on a phone |
| 3 | Saves apply only the screen's own change, from `base` to `next` (TX82); the store emits change events and the controller reloads on them (TX83) | Here | A test saves from a stale state after rows were added underneath and keeps them | TX82 done 18 Dec: store rebases the change column by column; controller writes one at a time with the state each change came from. It also fixes a v0.1 bug: a Done pressed on a reminder while the app was open made the app's next full save fail. TX83 moves to step 7, since only a pull in the same isolate can raise those events (another isolate's writes are picked up on resume, as before) |
| 4 | One-time move of v0.1 data (TX87). Until it exists, a phone upgraded from 0.1.0 starts empty (its `tend.db` is left untouched); export first | Here, then Home PC | A phone on 0.1.0 with real data upgrades with every row, the device id and the scheduled reminders kept | Built 21 Dec, here: `tend_data`'s `moveFromV01`, run by `TendDataStore.open` in its own transaction after the schema step, and `SqliteStore.open`, which reads `tend.db` and renames it to `tend.db.v01`; a failed move blocks writes and Try again repeats it. No `powersync` package: PowerSync's views are plain SQL that the app's SQLite reads (TX87). Tested on a real v0.1.0 file written by v0.1.0's own code over powersync 2.6.3 (`tool/v01_fixture/make.sh`): every row, the device id and the scheduled reminders arrive, what v0.1 read back is what v0.2 reads back, runs once, two openers at once, never mixed into a database that has things, a failure writes nothing. 8 `tend_data` tests, 4 app tests. Not yet: an upgrade on the phone with the real 0.1.0 data (Home PC); export first anyway |

*B. Sync engine in `tend_data`* (pure Dart, against a fake server)

| # | Step | Where | Done when | Status |
| - | ---- | ----- | --------- | ------ |
| 5 | Local sync tables (9.2) and outbox capture in the store, off while signed out (TX70, TX81) | Here | Each write kind produces the right outbox rows in its own transaction; pulled rows produce none | Done 18 Dec: `sync_outbox` and the eight received-only tables; the store records put, patch (changed columns only), delete and the purge call in the write's transaction, only while `account_id` is set. A purge drops the item's unsent changes. "Pulled rows produce none" is checked in step 7, when the pull exists |
| 6 | `SyncServer` interface (`push`, `pull`) and `FakeSyncServer` with the server's rules and the privacy columns; contract scenario format (TX89) | Here | Scenarios run against the fake | Done 18 Dec: `SyncServer` and its wire types in `tend_data`; `FakeSyncServer` in `package:tend_data/testing.dart` (transaction ids and the horizon, RLS and trigger rules, derived access, invites and pairings, grants, revokes, purges, paging, reset); 12 scenarios in `sync-vectors/` with their format in its README |
| 7 | Uploader (TX46, TX72 to TX74, TX85), downloader (TX68, TX69, TX78 to TX80, purge, reset), rounds with the lease (TX84), sync status (TX48) | Here | Unit tests per rule | Built 18 Dec: `SyncEngine` in `tend_data`. A round takes the lease, pushes each local transaction oldest first (in parts of 500), then pulls page by page, each page with its cursor in one transaction. Offline waits 2 s doubling to 5 min; a first refusal stops the round, a second quarantines the transaction and the rest go on, with "try again" and "keep on this phone". Pulls skip rows with unsent changes, drop received rows on revoke or a changed kind of access, purge items with their audit line, let a pulled entry replace a local one with the same idempotency key, and reset by mark and sweep. Status (off, offline, syncing, up to date, needs attention) and change events per page (TX83). 22 tests on two phones against the fake, including "pulled rows produce no outbox rows". The app does not run it yet (step 13) |
| 8 | Simulation harness (TX62): every conflict row of 9.8 and every case listed in TX62 | Here | All pass, with reorder, duplicate, drop and kill turned on | Done 18 Dec: `test/sync_sim.dart` (a network that partitions, drops requests and responses, duplicates and delays calls, so pushes land out of order; a database that kills the phone at a chosen statement; phones on one clock) and `test/sync_sim_test.dart`: 17 cases, once without faults and on 6 seeds with them, plus 25 random runs with kills that must end with every phone holding what a new phone pulls (400 seeds passed once; `TEND_SIM_RUNS` sets the count). The TX49 case waits for step 16. It found three things, now fixed and in the tech spec: leaving a shared item left the item on the phone (a revoke now forgets the item, and a person's entries and pauses come only with access, 9.4, TX80); a paged pull from zero was answered with a reset; and a void of an entry the server had dropped as a duplicate was quarantined (a pulled duplicate now rewrites what named the local copy, and a refusal no longer stops the pull, TX85). SY2's counting once and SY4's "as a new version" are domain rules, still to come |

*C. Server*

| # | Step | Where | Done when | Status |
| - | ---- | ----- | --------- | ------ |
| 9 | Schema, RLS and triggers (tech spec 5) | Here | Drafted 7 Dec in `supabase/` | Drafted 7 Dec. 18 Dec: all four files apply on Postgres 17 (PGlite, in Node); RLS not yet tried as a signed-in user |
| 10 | Sync in the draft schema, edited in place (no database has run the files, so no new migration file until the dev project exists): `sync_xid` columns and stamping triggers, `sync_removals` and its triggers, `refresh_item_access` and `refresh_person_links` changing only what differs (TX75 to TX77); remove the `powersync` publication and `sync-rules.yaml` | Here | Applies on a Postgres; the triggers behave | Built 18 Dec: `20261207000400_sync.sql` (stamping on insert and update whatever the writer sends; removals with their audience; one `item_purged` per purge, as the contract scenario expects; `sync_retention` so `pull` knows which cursors need a reset), diff-only refreshes in the rules file, PowerSync leftovers gone. Checked on PGlite: stamps, unchanged access rows left alone on a refresh, removals on delete, leave and purge, pruning |
| 11 | `push` (9.3) and `pull` (9.4) in the same draft files: scopes, privacy columns, grants and revokes, pages, TX14 text, `reset` | Here | Reviewed; contract scenarios written for them | Built 18 Dec: `20261207000500_push_pull.sql`. `push` runs each change as the caller (RLS and triggers judge it), all or none, naming a refused change in the hint; `pull` gathers the person's scope per the 9.4 table with each row's grant, pages by `(xid, table, id)`, removals first, resets old cursors. All 12 contract scenarios pass against it, and 9 more tests cover paging, the cursor, reset, TX14 text and limits. Found on the way: an upsert of a new item failed RLS (the read policy now names the creator); a delete's `"data": null`; JSON text comes back reordered (compared by meaning now, in both runners). Not testable on PGlite: a transaction open at the horizon (one connection), left to the fake's tests and step 22 |
| 12 | Server tests (TX88) and the contract scenarios against the real functions (TX89) | Here: Postgres in PGlite (`supabase/tests`, run by `check.sh`) | All pass as two different users | Done 20 Dec: 75 tests. RLS and grants table by table for an owner, a Shared member, a Together partner and a stranger (`rls.test.mjs`); every trigger of section 5 and the invite, leave and purge functions (`rules.test.mjs`); change tracking; `push` and `pull`; the 12 contract scenarios. Weakened policies and triggers were each caught by a test. The rule-ID check now reads these tests too (SO1, SO2, SO10 are tested on the server). Left for the dev project (step 22): a transaction open at the horizon, which PGlite's single connection cannot make |
| 13 | Removal retention job (90 days) | Home PC | Runs on the dev project | Built 28 Dec: `20261228000100_removal_retention.sql` schedules `prune_sync_removals()` daily through `pg_cron`; tests in `retention.test.mjs`. Left: run it on the hosted project and see one run succeed (`supabase/README.md`, Removal retention) |

*D. App*

| # | Step | Where | Done when | Status |
| - | ---- | ----- | --------- | ------ |
| 14 | `TendConfig` with the dev and prod Supabase address and anon key from an env file (TX63) | Here | Read at startup; nothing in the repo | Done 20 Dec: `app/lib/state/config.dart`, read first in `main`. `app/env/example.json` shows the shape; real files are ignored by git. No env file means no server (solo only). It refuses half a config, a non-project or plain-http address (http only for this computer, never prod), and either kind of secret key. 9 tests; checked that a real `--dart-define-from-file` reaches it |
| 15 | `SupabaseSyncServer` (the two calls, SQLSTATE to transient or permanent) and sign-in by email code with the session in secure storage, refreshed only under the lease (9.9) | Here, then Home PC | Signs in on a phone; a round runs | Built 20 Dec, here: `app/lib/sync/`. `SupabaseSyncServer` calls `push` and `pull` through the `supabase` client and sorts failures by TX85 (a refusal keeps the change number from its hint). `Account` sends the code, verifies it, keeps the session in secure storage, creates or renames the profile, and `ready()` refreshes the session before a round; the engine gained a `beforeRound` hook that runs it inside the lease. 15 app tests against a fake of Supabase's HTTP API with the real client, and 2 engine tests. Not yet: a sign-in on a phone against the real project (Home PC), and the app does not start rounds yet (step 17) |
| 16 | Local-to-account move (TX49) and one phone, one account (TX86) | Here | Harness tests: no duplicates, second phone pulls, other account refused | Done 20 Dec: `TendDataStore.moveToAccount` rewrites every row's person and the settings ids to the account in one transaction and queues every row to upload, parents first, entries after what they void or supersede; signing in again to the same account changes nothing; another account is refused (TX86) until `erase`. 10 store tests, and 3 harness cases on 7 runs each (the skipped TX49 case): a phone used alone uploads everything once, a second phone adds its own rows and pulls the account's, and changes made while away go up after signing back in. Left for step 17: the app still writes as `local`; on sign-in it must call the move, then make its controller write as the account id |
| 17 | Sync triggers (9.6): start, resume, after writes, network back, while open, the WorkManager task | Here, then Home PC | Seen in the trace log on a phone | Built 20 Dec, here: `SyncScheduler` turns the app's lifecycle, local writes (a `WriteWatchingStore` around the app's store), the network (`connectivity_plus`) and a backstop into engine rounds, following the engine's backoff; `AppSync` starts it in `main.dart` when the build has a server, and a pull reloads the controller. The hourly WorkManager task syncs before it plans reminders. The controller writes as the account once the phone has one. 14 scheduler tests on fake time. FCM (TX45) is left for later. Not yet: seen on a phone (Home PC); the sign-in screen, the move and the controller rebuild came in step 19 |
| 18 | Social model in the app (profiles, members, pairings, invites) over the received tables, with a fake for tests and Chrome | Here | Tests over the fake | Done 20 Dec: domain `social.dart` (people, pairings, members, partners' copies and shared entries as received; `togetherView` with the month's sessions, goal and pace, SO7, SO8; `lately`), 14 tests; `TendDataStore.loadSocial`, and a harness case where a pairing reaches both phones; in the app, `SocialModel` (Together items, people, lately, waiting invites, the tab's dot; invite, open, not now, join with the person's own copy, leave), `SupabaseSocialServer` for the five calls with refusals in plain kinds, and `FakeSocial` for tests and Chrome. 18 model tests and one scheduler test (`roundNow`). Shared items (v0.3) are only read as members; who did it and turns (SO3, SC1) come with them. The goal's shape (`perMonth`) is decided here: tech spec 9.10 |
| 19 | Screens from the design files: People tab, Add someone, Invite accept, Together item, Together tiles on Today, sign-in, and the sync status and "couldn't be shared" line in Settings (TX85) | Here | Widget tests per state | Built 20 Dec, here: `app/lib/ui/people/`. The People tab (fourth tab, with a dot for what is new; only when the app has a social model): waiting invites with Not now and Look, Doing it together cards with the two-colour bar, Lately, Your people with Invite, and Have an invite code?. Add someone (four steps; the goal suggested from the schedule, `suggestedPairGoal`), sign-in by email code (`AccountControls`: verify, the move of step 16, the controller switched to the account, a round), Invite accept (asking and joined). The item page of a Together item: the chip, both schedules, the month card with pace, this week side by side, the privacy note, and Leave in the ⋯ menu; + Add someone on an item done alone. Today's Together tiles show the partner's initials and "14 of 24 with Sam", and Done says what Sam will see. Settings has an Account card: sign in, the sync status (TX48), the refused changes with Try again and Keep on this phone (TX85), and Sign out (TX86). 13 widget tests over `FakeSocial` and `FakeAccountControls`. Decisions in UX 3.9: email code only, the invite shared as a code, Shared greyed. Not yet: Cheer (needs FCM, step 21), seen on a phone |

*E. Phones and release*

| # | Step | Where | Done when | Status |
| - | ---- | ----- | --------- | ------ |
| 20 | Owner: create the dev Supabase project (email code sign-in on; run the migrations) and the Firebase project. No PowerSync project | Owner | URL and anon key in the env file | Started 21 Dec: dev project created and all five migrations applied without errors (SQL editor); `app/env/dev.json` made at home. 22 Dec: custom SMTP and the code templates done; sign-in and sync work on the owner's phone. 23 Dec: Firebase project made (push works, step 21). Done |
| 21 | Push (FCM) sender (decision 12) and receiving it as a sync hint (TX45); cheers; the invite page with the APK and install guide | Home PC | A done on one phone shows on the other within a minute, app closed | Push and cheers built 23 Dec; push reaches the owner's phone open and closed. Invite page deployed 23 Dec (step 23). Left: a done on one phone shown on the other with the app closed, checked in step 22 |
| 22 | Sync spike items 1 to 7 (tech spec 13) on two phones | Home PC | All pass | Not started. Both phones have 0.2.0 now, so it can run during the gate. Record each item here |
| 23 | Release 0.2.0: both people export first; the friend installs it on a call | Home PC | Both phones synced; the v0.2 gate starts | Built 23 Dec: 0.2.0 (version code 2002) signed with the release key (same certificate as 0.1.0, checked), published as [Tend 0.2.0](https://github.com/Psychac/Tend/releases/tag/v0.2.0) (tag `v0.2.0`); the invite page deployed to https://tend-6035a.web.app and its download links checked. The two-phone check (step 22) was left for the friend's install call, by the owner's choice. By 24 Dec: the friend installed it and both people are using it. Done |

Suggested order here: 1, 2, 3 (small, unblock everything), then 5 to 8 (the core of the risk), then 10 and 11 (both edits to the draft schema), then 14 to 19. Step 4 can wait until the phone is at hand. In v0.3, 0.3.0 removes the old `tend.db.v01` file (TX87).

### Finalized 24 Dec 2026

Tend 0.2.0 (tag `v0.2.0` on `feat/tend-v0.2`) is on both phones. `feat/tend-v0.3` was cut from `feat/tend-v0.2` on 24 Dec (0.2.0 plus this status update), so new work goes there. v0.2 fixes go on `feat/tend-v0.2`, ship as 0.2.x and are merged forward (section 1).

Still open for v0.2, none of them blocking v0.3 work:

- Step 22, the two-phone sync spike.
- Step 4 on the phones: check that each phone's 0.1.0 data arrived in full (items, entries, reminders) and that `tend.db` was renamed `tend.db.v01`.
- Step 13, the 90-day removal retention job: built 28 Dec 2026; run its migration on the hosted project and check one run (`supabase/README.md`, Removal retention).

### Stage gate for v0.2

Done when (section 2): the friend joins in under 5 minutes unaided, the Together habit syncs both ways, push arrives, and 2 weeks of use.

- Trial started: by 24 Dec 2026 (both phones on 0.2.0). Earliest pass: about 7 Jan 2027.
- Friend's join time, unaided or not: _record_.
- Together habit syncing both ways: _record_.
- Push arriving on both phones, app open and closed: _record_.
- Each person's item count, days used, any lost or duplicated completion and any 3-day gap (stop rule): record here as the trial runs.
- v0.3 is installed on the phones only after this gate passes.

## 9. Status: v0.3 Shared

Branch `feat/tend-v0.3`, cut from `feat/tend-v0.2` (0.2.0 plus status docs) on 24 Dec 2026. Not planned yet. Known so far:

- Gate (section 2): an offline double completion reconciles to one, all sync conflict tests pass (tech spec 9.2, TX62), reminders clear by push, and 2 weeks of use.
- 0.3.0 removes the old `tend.db.v01` file (TX87).
- Anyone becomes selectable in Add someone (UX spec 3.9).
