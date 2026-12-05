# Tend delivery plan and status

What ships when, how each stage is judged, and where we are. Update this file whenever something moves.

- Scope and reasons: [tend-product.md](tend-product.md). Behaviour: [tend-domain-spec.md](tend-domain-spec.md). Build details: [tend-tech-spec.md](tend-tech-spec.md). Screens: [tend-ux-spec.md](tend-ux-spec.md).

As of 5 Dec 2026, branch `feat/tend-v1-mobile`.

---

## 1. Stages

v1 is for two people, the owner and one friend, both on Android, installed as an APK. It ships in three stages, and **each stage must pass its gate before the next ships to the phones**. Work on the next stage starts as soon as the current one is finalized (built and installed); it does not wait for the trial (decided 5 Dec 2026, see "Branches" below). Sync is the heavy part, so it waits, and the easy sync case (Together) comes before the hard one (Shared).

| Stage             | Ships                                                                                                       | Backend                         | Tests bet |
| ----------------- | ----------------------------------------------------------------------------------------------------------- | ------------------------------- | --------- |
| **v0.1 Solo**     | Items, schedules, presets, Today, Everything, reminders with Done, streaks, export                          | None. Fully offline, no account | B1, B2    |
| **v0.2 Together** | Sign-in, invites, People tab, one habit kept together (each person's own copy, linked), cheers, server push | Hosted Supabase + PowerSync     | B4        |
| **v0.3 Shared**   | "One of us does it": one item, any member marks it done (Anyone only)                                       | Same                            | B3        |

Do not add v0.2 code paths to v0.1 screens, except the groundwork in tech spec 7.1.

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
| v0.3  | An offline double completion reconciles to one. All sync conflict tests pass (tech spec 7.5). Reminders clear by push. 2 weeks of use |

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
| Sign-in method                                 | Email one-time code                              |
| Import data from the old Tend                  | Not in v1; start fresh, keep the old export      |
| App name                                       | "Tend"                                           |
| Week start                                     | Monday                                           |
| Default grace days                             | 0 daily, 1 weekly or longer, 3 monthly or longer |
| Push transport                                 | Firebase Cloud Messaging                         |
| Rank the four goals when they conflict         | Unranked (tend-product.md)                       |

## 7. Status: v0.1 Solo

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

### Pending for v0.1

**Rebuild the app in the new look (can be done here; next)**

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
5. Run it in the browser (`flutter run -d web-server`) for the owner to look at.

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
- **Real storage.** `PowerSyncStore` wraps `TendDataStore`. Note `save` takes the whole next state, so for a large history it should pass only a changed slice; measure on the phone (spike item 5).
- **Reminders.** The plan is reconciled with the OS after every change (TX40, TX42), a week ahead (TX41, changed 5 Dec: every occurrence in 7 days, not only the next). Notification permission is asked when the first reminder is due to be scheduled. Exact alarms through `USE_EXACT_ALARM`. A Done button that works with the app closed (TX44). An hourly WorkManager top-up. Each reminder line names the schedule and time; it has Done and "In 1 hour" buttons, and a tap opens the item. One plain sentence before Android asks to notify. A Reminders switch in Settings turns them all off.

**Released: Tend 0.1.0, 5 Dec 2026** ([GitHub release](https://github.com/Psychac/Tend/releases/tag/v0.1.0), tag `v0.1.0` on `feat/tend-v1-mobile`). APKs: `tend-0.1.0-arm64.apk` and `tend-0.1.0-armv7.apk`.

Making a release (no CI, by the owner's choice; done on the home PC):

1. Bump `version` in `app/pubspec.yaml` (name and build number; the build number must go up for Android to update).
2. `flutter build apk --release --split-per-abi` from `app/`. It signs with the release key named in `app/android/key.properties` (git-ignored). The key is `D:\Android\keys\tend-release.jks`, alias `tend`, certificate `CN=Tend`; the owner keeps the key and its password backed up. Without them no update can be installed over this release.
3. Check the signature: `apksigner verify --print-certs` should show `CN=Tend`.
4. `gh release create vX.Y.Z --draft ...` with the arm64 and armv7 APKs renamed `tend-X.Y.Z-<abi>.apk`, check the draft, then publish. The repository is public, so published APKs are public.

Builds signed with the debug key (everything before 0.1.0) cannot be updated to a release build: uninstall once, then bring in a backup.

What the phone taught us:

- Test reminders in a **release build** (`flutter run --release`). HyperOS killed the debug build's background process before it could record Done.
- Release builds shrink resources and code, so the status icon and the notifications plugin need keep rules (`res/raw/keep.xml`, `proguard-rules.pro`).
- On HyperOS, background work needs **Autostart** on for Tend. Without it the top-up task never ran and was dropped; alarms and the Done button still worked. **Floating notifications** are off until turned on. Both go in the first-run checklist and the install guide.

Still to do on Android:

- Confirm the top-up task runs with the app closed, now that Autostart is on.
- Try on the phone: the Settings Reminders switch (When in the day and the checklist pages are checked).
- Spike item 4: a second phone maker. Item 6: place the widget on the phone and try Done with the app closed.
- Data saved by older test builds in shared preferences is not carried into the PowerSync database. Nobody relies on it yet; add a one-time move only if the owner wants it.

**Can be done here (not started)**

- Default grace is not a user setting in domain spec 4.6 (grace is derived per period, or set per item under More options), so it is left out unless the spec adds it.
- Single config value for the Supabase and PowerSync addresses (not needed until v0.2).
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

Not started. See section 2. Reminders and real storage now work on a phone; the trial can begin once the APK, the install guide and the first-run checklist are ready.

### Suggested order from here

1. Here: look at the new screens in Chrome (including file export and import), then decide the open items above (Custom editor).
2. Home PC: finish the stack spike (the top-up check, budgets, minimum Android version), then the first-run checklist, the rest of reminders, and the APK with its install guide.
3. First install on the friend's phone; start the 2-week trial.
