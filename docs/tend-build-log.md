# Tend build log

How each stage was built: decisions made along the way, step tables, what was measured and what the phones taught us. This is a record; current status, open items and gates are in [tend-delivery.md](tend-delivery.md). Code comments that cite "delivery step N" refer to the v0.2 step table here (section 2); "v0.3 step N" refers to section 4.

---

## 1. v0.1 Solo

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

- Old web-app docs were moved to `docs/archive/web-pwa/` (the archive was removed on 24 Dec 2026; it is in git history).
- The docs set is now: product, domain spec, tech spec, UX spec, delivery (this file), fix list, plus `design/`, `reference/` and `archive/` (later replaced by this build log).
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
   - New in `app/lib/ui/kit/kit.dart`: tile and tile grid, icon square, group header and folded group, day ring, progress bar, bottom sheet with its header and rows, stepper, floating add button, and the tab bar (it takes a list of tabs, so People can join in v0.2).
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

Budgets (spike item 5), measured 5 Dec 2026 on the owner's Xiaomi (POCO 24069PC21I, Android 16) with a release build. The benchmark is `app/lib/bench/bench_main.dart` (build it with `-t lib/bench/bench_main.dart`; it uses its own database files). "Heavy" is the spec's 300 items and 50,000 entries; "typical" is 20 items and 5,000 entries over ten months.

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
- Single config value for the Supabase and PowerSync addresses: moved to the v0.2 plan and done there without PowerSync (section 2, step 14).
- The app does not yet use `period_cache`. Item views are now cached between changes, but a cold start still evaluates every item; revisit with a large history (see Budgets).
- The E4 amount bounds are user settings but the Settings screen does not show them. Add them if the defaults turn out to be wrong.

**Process**

- No CI, by the owner's choice. The checks run in the pre-push hook.
- The branch is pushed to `origin` (4 Dec 2026), so the home PC can pull it.

## 2. v0.2 Together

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
| 4 | One-time move of v0.1 data (TX87). Until it exists, a phone upgraded from 0.1.0 starts empty (its `tend.db` is left untouched); export first | Here, then Home PC | A phone on 0.1.0 with real data upgrades with every row, the device id and the scheduled reminders kept | Built 21 Dec, here: `tend_data`'s `moveFromV01`, run by `TendDataStore.open` in its own transaction after the schema step, and `SqliteStore.open`, which reads `tend.db` and renames it to `tend.db.v01`; a failed move blocks writes and Try again repeats it. No `powersync` package: PowerSync's views are plain SQL that the app's SQLite reads (TX87). Tested on a real v0.1.0 file written by v0.1.0's own code over powersync 2.6.3 (`tool/v01_fixture/make.sh`): every row, the device id and the scheduled reminders arrive, what v0.1 read back is what v0.2 reads back, runs once, two openers at once, never mixed into a database that has things, a failure writes nothing. 8 `tend_data` tests, 4 app tests. On the owner's phone: moved 22 Dec; the owner checked 30 Dec that all items, their history and their reminders are there (checklist 1.1). The friend's phone never ran 0.1.0 |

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
| 13 | Removal retention job (90 days) | Home PC | Runs on the dev project | Built 28 Dec: `20261228000100_removal_retention.sql` schedules `prune_sync_removals()` daily through `pg_cron`; tests in `retention.test.mjs`. Migration run on the hosted project 28 Dec (owner). First nightly run succeeded 29 Dec, 03:00 India time. Done |

*D. App*

| # | Step | Where | Done when | Status |
| - | ---- | ----- | --------- | ------ |
| 14 | `TendConfig` with the dev and prod Supabase address and anon key from an env file (TX63) | Here | Read at startup; nothing in the repo | Done 20 Dec: `app/lib/platform/config.dart`, read first in `main`. `app/env/example.json` shows the shape; real files are ignored by git. No env file means no server (solo only). It refuses half a config, a non-project or plain-http address (http only for this computer, never prod), and either kind of secret key. 9 tests; checked that a real `--dart-define-from-file` reaches it |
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

## 3. v0.1 review fix list (26 Nov 2026)

Moved here from [tend-fix-list.md](tend-fix-list.md) on 24 Dec 2026, once everything but ST1 was fixed or decided. ST1 stays open in the fix list. Section numbers below are the fix list's original ones.

Bugs and gaps found by reviewing the built v0.1 code against the domain spec, tech spec and UX spec on 26 Nov 2026. Each item says what is wrong, where, how to see it, what the spec expects and how to fix it. Work them roughly in order; tick the status column when an item is fixed **and** has a test named after its rule.

- Behaviour: [tend-domain-spec.md](tend-domain-spec.md). Build: [tend-tech-spec.md](tend-tech-spec.md). Screens: [tend-ux-spec.md](tend-ux-spec.md). Status: [tend-delivery.md](tend-delivery.md).
- "Confirmed" means a throwaway test reproduced it. "Read" means found by reading the code only.
- The spec is the authority. Where code and spec disagree, the code changes. Where two docs disagree, section 6 asks the owner.

At review time all existing tests passed (546 domain, 119 data, 81 app) and the analyzer was clean, so none of these are covered by current tests.

---

### 1. Data loss and wrong results (fix first)

| ID  | Item                                                          | Status |
| --- | ------------------------------------------------------------- | ------ |
| F1  | Adding before storage has loaded overwrites saved data        | Fixed  |
| F2  | Doing a chore early does not move its due date                | Fixed  |
| F3  | A chore due inside a pause vanishes for good (one-off: D3)    | Fixed  |
| F4  | Cancelling or failing a chore makes it vanish for good        | Fixed  |
| F5  | Changing week start re-judges closed weeks                    | Fixed  |
| F6  | Correcting an undone entry brings it back                     | Fixed  |
| F7  | An Android export would be refused by the web app as damaged  | Fixed  |
| F8  | Entries in the same millisecond swap order after a round trip | Fixed  |

#### F1. Adding before storage has loaded overwrites saved data

- **Where:** [app/lib/main.dart](../app/lib/main.dart) (`runApp` before `controller.load()`), [app/lib/state/controller.dart](../app/lib/state/controller.dart) (`load`, `_commit`), [app/lib/ui/shell.dart](../app/lib/ui/shell.dart) ("+" shown while `loaded == false`).
- **Scenario:** storage holds 2 items. Tap "+" and save a preset before the load finishes. Afterwards storage and screen hold 1 item; the 2 are gone. Confirmed.
- **Worse case:** a damaged save makes `PrefsStore.load` throw. Nothing catches it, `loaded` stays false, Today shows a skeleton forever, and the first add overwrites the damaged save with no message.
- **Expected:** no write can happen before a successful load. A failed load shows a clear error and never overwrites what is stored (delivery: "a damaged save is refused on load rather than half read").
- **Fix:** the controller refuses writes until loaded (throw or no-op), "+" hidden or disabled until loaded, `load` catches errors into a `loadFailed` state the shell shows, and writes stay blocked after a failed load.
- **Done:** the controller refuses writes until storage is read (`canWrite`), a failed read sets `loadFailed` and never overwrites; the shell shows a banner with Try again, Today shows a message instead of first-run chips, and "+", Export, Import and Settings are hidden until the read succeeds. Tests: `F1 …` in app `controller_test.dart` and `app_test.dart`.

#### F2. Doing a chore early does not move its due date

- **Rule:** S6, CH1 (`dueOn = lastDoneOn + interval`), CH5; worked example "Change air filter".
- **Where:** `_afterCompletion` in [occurrences.dart](../packages/tend_domain/lib/src/occurrences.dart). For each period it takes the first completion **on or after** the due date, so a completion before the due date never restarts the interval.
- **Scenario:** every 90 days, done 1 Mar and again 20 May. Shows due 30 May; expected due 18 Aug. Every 7 days, done 1 Nov and 6 Nov: on 9 Nov it shows overdue since 8 Nov; expected due 13 Nov. Confirmed (two reviewers).
- **Fix:** the chain uses the latest completion inside the current period (on or after that period's start), not the first one on or after its due date. A completion closes the period and the next period's due is that completion + interval.
- **Done:** `_afterCompletion` follows later completions inside the period to the latest one. Tests: `S6 CH1 …` in `occurrences_test.dart`.

#### F3. A chore or one-off due inside a pause vanishes for good

- **Rule:** L2, CH1.
- **Where:** [evaluate.dart](../packages/tend_domain/lib/src/evaluate.dart) pause check uses `lastDay = end ?? start`. An open-ended chore period has no end, so its due date stands in, and a pause covering that day skips the whole period.
- **Scenario:** every 7 days, done 1 Nov (due 8 Nov), paused 6 to 9 Nov. On 15 Nov: period `skipped(pause)`, no current period, no next due, nothing on Today. Same for a one-off due inside a pause. Confirmed.
- **Expected:** once the pause ends, the chore is due again (from the day after the pause), not lost.
- **Fix:** an open-ended period is only skipped by a pause that is still covering today; when the pause ended, the period stays open and is due from the day after the pause ends.
- **Done (chores):** an open-ended period has no last day, so today stands in while it is open: a pause hides it only while the pause lasts. A one-off whose fixed due date falls in a pause is still `skipped` by L2's wording; see D3. Tests: `a chore due inside a pause` in `evaluate_test.dart`.

#### F4. Cancelling or failing a chore makes it vanish for good

- **Rule:** CH1, CH4, 5.2 (cancel); delivery decision "a fail on a task or chore is treated as dropping it (skipped)".
- **Where:** `_chainDates` in [evaluate.dart](../packages/tend_domain/lib/src/evaluate.dart) restarts the interval only on `complete` and `skip`.
- **Scenario:** every 7 days, then a `cancel` (or `fail`) on 8 Nov. On 30 Nov: period skipped, no current, no next due. Confirmed.
- **Fix:** `cancel` and `fail` restart the chain the same way `skip` does.
- **Done:** cancel and fail anchor the chain like skip. Tests: `CH4 a cancel/fail restarts …` in `evaluate_test.dart`.

#### F5. Changing week start re-judges closed weeks

- **Rule:** T2 (settings changes affect only future period boundaries), V3 (closed periods are never re-judged). Settings screen copy: "changes apply from now on".
- **Where:** [evaluate.dart](../packages/tend_domain/lib/src/evaluate.dart) and [views.dart](../packages/tend_domain/lib/src/views.dart) pass the **current** `weekStart` to `occurrences()` for the whole history. Same likely for `dayStartHour`.
- **Scenario:** weekly quota of 3, created Mon 2 Nov, done Mon 2, Wed 4, Sun 8 Nov. Week start Monday: week of 2 Nov completed. Switch to Sunday: that week disappears and the next becomes partial; best streak changes. Confirmed (two reviewers).
- **Fix:** read the setting as it was in effect on each period's first day. Settings rows already carry when they were set; build a "week start at date" lookup (and day start) and use it per period. A change takes effect from the next full period.

- **Done (decided: stretch the current week):** spec rule T2a. `WeekGrid` holds dated week-start changes (stored as the `weekStartChanges` setting); quota periods use it, so closed weeks never move and the week in progress runs on to the first week on the new start. `dayStartHour` needs nothing more: entries keep the date they were given (T1). Tests: `week_grid_test.dart`, and `T2a …` in app `controller_test.dart`.

#### F6. Correcting an undone entry brings it back

- **Rule:** E5, E6.
- **Where:** `correctEntry` in [write.dart](../packages/tend_domain/lib/src/write.dart).
- **Scenario:** add 3, undo, correct to 5: the item now counts add 5. Confirmed.
- **Fix:** refuse a correction of an entry that is voided (no entry in effect), with a named issue.
- **Done:** `correctEntry` refuses an entry not in effect. Validation also refuses a second undo of the same entry (part of G3). Tests in `write_test.dart`.

#### F7. An Android export would be refused by the web app as damaged

- **Rule:** TX51, XP3.
- **Where:** [export.dart](../packages/tend_domain/lib/src/export.dart) checks the integrity code against the file decoded and **re-encoded**; amounts are doubles, written as `1.0` on the Dart VM, which JavaScript decodes and re-encodes as `1`.
- **Scenario:** a file exported on Android with any whole-number amount, imported in the web build: "The file looks truncated or damaged". Simulated on the VM.
- **Fix:** write whole-number doubles as integers in the canonical encoding (so both platforms produce the same bytes), and check the integrity code against a canonical form that normalises numbers the same way on both.
- **Done:** the canonical form writes whole doubles as ints (up to 2^53); import also accepts the older CRC over `1.0`, so existing saves and files still load. Tests: `whole numbers read the same on the phone and the web` in `export_test.dart`.

#### F8. Entries in the same millisecond swap order after a round trip

- **Rule:** TX14 (timestamps stored to milliseconds), XP3 (export, import, export is identical).
- **Where:** `Entry.compareForFold` in [entry.dart](../packages/tend_domain/lib/src/entry.dart) sorts on microseconds; storage keeps milliseconds.
- **Scenario:** `set 5` (+100 µs) then `add 1` (+900 µs) in one millisecond, ids ordered the other way: after export and import, progress goes from 6 to 5. Confirmed.
- **Fix:** truncate `recordedAt` (and other stored instants) to milliseconds when rows are built, so memory and storage agree.
- **Done:** fold order compares `recordedAt` to the millisecond, and `WriteContext.now` is taken to the millisecond. Test: `E1 TX14 the fold order survives a round trip` in `model_test.dart`.

---

### 2. Reminder planner (fix before building notifications)

| ID  | Item                                                           | Status |
| --- | -------------------------------------------------------------- | ------ |
| F9  | With `onlyIfUnmet: false` a done period is carried to today    | Fixed  |
| F10 | "Day before" reminder fires on the due day and every day after | Fixed  |
| F11 | Planner plans per reminder, not per item                       | Fixed  |

#### F9. With `onlyIfUnmet: false` a done period is carried to today

- **Rule:** RM1, TX39 (stable key).
- **Where:** [planning.dart](../packages/tend_domain/lib/src/planning.dart), the past-period filter and the catch-up step.
- **Scenario:** daily at 09:00, done 15 Nov, planned at 16 Nov 07:00: key `i1|2026-11-15|…`, expected `…|2026-11-16|…`. A Done from that notification would record against yesterday, and the key changes daily so the OS notification is cancelled and rescheduled. Confirmed.
- **Fix:** only open (unmet, not past) periods are candidates for catch-up; a closed or completed past period is never carried forward.
- **Done:** only an open, unmet period is carried forward to today; a completed or skipped one kept by `onlyIfUnmet: false` is reminded only at its own time. Test: `RM1 TX39 a done day is not carried to today …` in `planning_test.dart`.

#### F10. "Day before" reminder fires on the due day and every day after

- **Where:** [planning.dart](../packages/tend_domain/lib/src/planning.dart), relative-to-due offset handling.
- **Scenario:** one-off due 16 Nov, "day before at 20:00", planned 16 Nov 07:00: planned for 16 Nov 20:00, and again each day after. Its key uses the item's start date, not the due date. Confirmed.
- **Fix:** a relative reminder whose fire time is already past is dropped (not caught up); the occurrence key uses the due date.
- **Done:** a `dayBefore` reminder whose day has passed plans nothing. The occurrence key stays the period start (for a one-off, its start day): that is the occurrence's identity everywhere (`forPeriod`, 6.5), so it is kept on purpose. Tests: `a day-before reminder …` in `planning_test.dart`.

#### F11. Planner plans per reminder, not per item

- **Rule:** TX41 ("next occurrence per item").
- **Where:** [planning.dart](../packages/tend_domain/lib/src/planning.dart).
- **Scenario:** an item with several reminders can produce more notifications than TX41 allows. Read.
- **Fix:** check TX41's exact wording and limits; plan the next occurrence per item, then that occurrence's reminders.
- **Done:** the planner picks the item's next occurrence (the one its earliest reminder is for) and plans only that occurrence's reminders; later ones come with the top-up (TX41). Test: `TX41 only the next occurrence per item …` in `planning_test.dart`.

---

### 3. Smaller logic bugs

| ID  | Item                                                                  | Status |
| --- | --------------------------------------------------------------------- | ------ |
| F12 | Item page next dates ignore week start, completions and moves         | Fixed  |
| F13 | A moved occurrence is lost if its original date is outside the range  | Fixed  |
| F14 | Today hides a week still open in its grace day                        | Fixed  |
| F15 | A week that closes while archived is judged failed, not skipped       | Fixed  |
| F16 | Daily changed to N times a week mid-week leaves a gap                 | Fixed  |
| F17 | Custom → Use this with no change resets the anchor and adds a version | Fixed  |
| F18 | "I did it on another day" shows a wrong refusal message               | Fixed  |
| F19 | Gym preset counts taps, not days                                      | Fixed  |
| F20 | Everything: paused next date inside the pause; overdue sort order     | Fixed  |

- **F12** ([views.dart](../packages/tend_domain/lib/src/views.dart) `nextDates`). Rules: DV2. It calls `occurrences()` without week start, completions or overrides, unlike `_nextDue`. Weekly quota with Sunday start lists Sundays; a chore's list is empty while its next due is shown. Confirmed. **Fix:** share one code path with `_nextDue`. **Done:** nextDates and next due share one path with evaluation (week start history, overrides, the chore chain) and project a chore ahead from its due date. The views had their own copy of the chain dates without cancel and fail (missed by F4); it now uses the shared `chainDates`. Tests: `DV2 F12 …` in `views_test.dart`.
- **F13** ([occurrences.dart](../packages/tend_domain/lib/src/occurrences.dart) override application). Rules: 6.5, S7. Wed 25 Nov moved to Thu 26 Nov, query 26..26 returns nothing. Confirmed. **Fix:** generate from the earlier of the range start and the earliest original date of any override moved into the range. **Done:** generation starts at the earliest original date of an occurrence moved into the range. Test: `6.5 S7 an occurrence moved in from before the range is found`.
- **F14** ([views.dart](../packages/tend_domain/lib/src/views.dart) `current = open.last`). Rule: DV1 ("every open occurrence whose period has opened, one row each"). On a weekly quota's grace Monday only the new week shows, and a Done on the collapsed overdue row writes to the new week. Confirmed. **Fix:** a row per open period; a Done on a row writes for that row's period. **Done:** each open period gets its own Today row whose view acts on that period, so Done, skip and the status line apply to it; a period past its end but in grace shows under overdue. Items whose misses only go overdue (task, chore, `onMiss: overdue`) stay one row (TK6) and Done goes to the oldest overdue period; their today period stays hidden behind that row, as before. Tests: `DV1 F14 …`, `TK6 F14 …` in `views_test.dart`.
- **F15** ([evaluate.dart](../packages/tend_domain/lib/src/evaluate.dart) archive check). Rule: L1 ("periods that closed while archived are skipped(archived)"). Weekly quota 2 to 8 Nov with 1 grace day, archived 9 Nov: week failed. Confirmed. **Fix:** compare the archive with the day the period closes after grace. **Done:** an archive covering the period's last open day (end plus grace) counts as closed while archived. Tests: `L1 a week archived during its grace day …` in `evaluate_test.dart`.
- **F16** ([occurrences.dart](../packages/tend_domain/lib/src/occurrences.dart) `defaultEffectiveFrom`). Rule: V3; edge case "daily to weekly" in section 15. A daily item edited to a weekly quota on Wed 25 Nov: nothing expected 25 to 29 Nov, and entries then count for nothing. Confirmed. **Fix:** when the new version's period grid does not line up, the new version starts at the next period boundary of the new grid, and the old version runs until then. **Done (decided: the old schedule runs to the end of the new schedule's period):** spec rule V3a; `defaultEffectiveFrom(next:)` aligns week and month quotas and anchored `Every`. Tests: `V3 daily to …` in `write_test.dart`.
- **F17** ([custom_schedule_sheet.dart](../app/lib/ui/screens/custom_schedule_sheet.dart) `Every(_every, _unit, widget.today)`). Rules: V1, V3; delivery "Editing appends a version only when what the item expects changed". "Every 2 weeks from 17 Nov": Edit, Custom, Use this, Save on 26 Nov adds a version and moves next dates from 1 Dec to 10 Dec. Confirmed. **Fix:** keep the existing anchor when n and unit are unchanged. **Done:** the sheet keeps the item's own `Every` (with its anchor) when n and unit are unchanged. Test: `F17 …` in app `app_test.dart`.
- **F18** ([feedback.dart](../app/lib/ui/feedback.dart), `markDoneOn` in the controller). An "every Monday" item: picking Tue 24 says "That day is before this started." Every refusal shows that text. Confirmed. **Fix:** return the reason from the controller and show the right message (for example "It wasn't due that day"). **Done:** `whyNotLoggable` gives the reason (domain `notLoggableReason`; UI words in `notLoggableText`) (not yet, before it started, not due that day). Tests in app `features_test.dart`.
- **F19** ([presets.dart](../packages/tend_domain/lib/src/presets.dart)). Worked example 16 uses distinct days; UX 3.4 lists the gym as a check. Two taps on Monday count 2 of 3. Read. **Fix:** match UX 3.4 and section 16 (check measure, quota counted on distinct days). **Done:** the gym preset counts `distinctDays`. The add/edit screen kept rebuilding quota tracks from the count alone, which dropped that on edit; it now keeps the loaded track when the count is unchanged. Ordinary "N times a week" items still sum (S2). Tests: `G2 the gym preset counts days, not taps`, and the rename test in `app_test.dart`.
- **F20** ([views.dart](../packages/tend_domain/lib/src/views.dart) `_nextDue` takes `pauses` but never uses them; sort uses the newest open period). Rule: DV2. Under an open-ended pause, Everything shows "next due 8 Nov", inside the pause. Confirmed. **Fix:** a paused item shows "Paused" (or the first due date after a dated pause) and overdue items sort by the oldest overdue period. **Done:** next dates skip days in a pause and an open-ended pause shows none; Everything sorts overdue items by their oldest overdue date. Tests: `DV2 F20 …` in `views_test.dart`.

---

### 4. Gaps against the spec

| ID  | Item                                                                     | Status |
| --- | ------------------------------------------------------------------------ | ------ |
| G1  | No way to create a one-off ("Just once")                                 | Fixed  |
| G2  | Shareable export includes notes                                          | Fixed  |
| G3  | Double tap writes two entries; double undo accepted                      | Fixed  |
| G4  | Chore states ok, dueSoon, due and warnBefore missing; FP3 warning        | Fixed  |
| G5  | Item Export, Everything filters and Done filter missing; "entries" shown | Fixed  |
| G6  | Store skips entry validation; import skips version validation            | Fixed  |
| G7  | A partial import can be refused whole                                    | Fixed  |

- **G1** UX 3.3: "Just once" is a quick pick with an optional due date. Neither the quick picks nor the Custom sheet offer it, yet Settings offers "One-off things show up". **Fix:** add the quick pick and a date field; the domain side (one-off lead time) exists. **Done:** a "Just once" chip next to the three quick picks, with an optional due date (UX 3.3). The sentence reads "Just once, by Tue 1 Dec" (part of N6). Tests: `G1 …` in app `app_test.dart`.
- **G2** Rule PV1 (notes always private), TX53. `includePrivate: false` keeps entry `note` and item `notes`. Confirmed. **Fix:** strip both in the shareable export; add a test. **Done:** the shareable export blanks entry notes, item notes and the amounts of rating tracks. Tests: `PV1 …` in `export_test.dart`.
- **G3** (domain half done: a second undo of the same entry is refused at write time. The store still accepts it on purpose, since two phones can each undo offline once sync exists.) Rules E8, TX32. The app never passes an idempotency key, so each tap makes a fresh one; `undoEntry` takes no key; validation accepts a second void of an entry that is already voided (confirmed). **Fix:** refuse voiding an already-void entry in the domain and in `TendDataStore`; derive a key per row tap (item, period, slot, tap time to the second) so a double tap is one entry; give undo a key. **Done:** app half: a second tap on the same row within 400 ms writes nothing (a deliberate "+1" later still counts), and the controller drops any entry whose idempotency key is already stored. Test: `E8 G3 …` in app `controller_test.dart`.
- **G4** Rule CH2: no `ok` / `dueSoon` / `due` chore status and no `warnBefore` anywhere; a test group is labelled CH2 but does not test them. Rule FP3: an entry whose period no longer exists is ignored but no warning is surfaced. **Fix:** add the status and the setting, show "due soon" in the status line, surface FP3 in the item view. **Done:** chores have `ChoreStatus` ok / dueSoon / due / overdue; `warnBefore` is read from the version's extra, default 7 days (ASSUMED, from the air-filter example). The status line says "Due soon, Sat 30 May" or "Due today". FP3: the item view counts logs for days no longer on the schedule and the item page says so. Tests: `chore status (CH2)` and `FP3 …` in `views_test.dart`.
- **G5** UX 3.2: item detail has Edit, Pause, Archive and **Export**; Everything has search **and simple filters**, with done one-offs under a **Done** filter. The Import report says "Added 2 things and 5 entries", but UX section 7 never shows "entry". **Fix:** add the item export, the filters, and plain words in the report ("5 times logged"). **Done:** the item page has Export (that item alone, importable like any export); Everything has All, Due now, Done and Archived filters; the import report says "times done" and "The rest was already here". Tests: `G5 …` in app tests.
- **G6** `TendDataStore._check` does not run `validateEntry`, so a future-dated entry (E7) or an out-of-range rating (RT1) saves. `importData` never calls `validateVersion` although its doc comment says it does. **Fix:** run both. **Done:** the store runs `validateEntry` on new entries against the version in effect on their day (E5 and E8 stay with its own whole-state checks; two undos of one entry stay allowed for offline sync). With no zone database, "today" is the date in UTC+14. Import refuses a file with a version that is not valid. Tests: `… G6 …` in `store_test.dart` and `export_test.dart`.
- **G7** Import skips an entry whose idempotency key is already here (with a different id), then adds a void from the file that points at the skipped id, and the store refuses the whole import. Becomes likely once notification Done keys exist. Read. **Fix:** map the skipped id to the local one and retarget (or drop) voids that point at it. **Done:** an undo or correction in the file that names an entry skipped for its key is retargeted to the entry here; an undo of something already undone here is dropped. Tests: `an undo for an entry that is here under another id` in `export_test.dart`, `G7 …` in `store_test.dart`.

---

### 5. Smaller issues

| ID  | Item                                                                                   | Status |
| --- | -------------------------------------------------------------------------------------- | ------ |
| N1  | Import screen `setState` after `await` without a `mounted` check                       | Fixed  |
| N2  | Amount entry accepts 1e300 and decimals for "times"; ignores unreadable text silently  | Fixed  |
| N3  | Device time zone read only at launch; rows tap with the occurrence from the last build | Fixed  |
| N4  | 4-week grid always starts Monday                                                       | Fixed  |
| N5  | Archived item: "bring it back from the undo message", but no way back after the toast  | Fixed  |
| N6  | Sentences show ISO dates and drop the day for "every year" / "every N months"          | Fixed  |
| N7  | Typed "daily" stored as seven weekdays, not every 1 day (S2)                           | Fixed  |
| N8  | Database migrations do not receive the transaction                                     | Fixed  |

- **N1** [import_screen.dart](../app/lib/ui/screens/import_screen.dart): add `if (!mounted) return;` after each await. **Done:** a `mounted` check after each await on the import screen.
- **N2** [feedback.dart](../app/lib/ui/feedback.dart), [today_screen.dart](../app/lib/ui/screens/today_screen.dart): whole numbers only for "times", a sane upper bound, and a message for unreadable text. **Done:** the amount sheet explains what is wrong: not a number, not more than 0, whole numbers only for counts, more than 100,000. A decimal comma is accepted. Tests: `amount_test.dart`.
- **N3** [main.dart](../app/lib/main.dart), [controller.dart](../app/lib/state/controller.dart): re-read the zone on resume; resolve the row's period at tap time, not from the last build. **Done:** coming back to the app reads the device zone again (`setTimezone`); Done and skip re-read a view built before the day turned, keeping the row's period only if still open. Tests: `N3 …` in app `controller_test.dart`.
- **N4** [item_detail_screen.dart](../app/lib/ui/screens/item_detail_screen.dart): start the grid and labels from the week-start setting. **Done:** the grid starts on the week-start day, with labels in that order. Test: `N4 …` in `app_test.dart`.
- **N5** Either keep archived items reachable (an "Archived" filter in Everything with Restore), or change the copy. **Done:** archived items appear under Everything's Archived filter and their page offers Restore (done with G5).
- **N6** [sentence.dart](../packages/tend_domain/lib/src/sentence.dart): "Just once, by Tue 1 Dec"; "Every year on 14 Mar"; "Every 2 months on the 31st". **Done:** "Every year on 14 Mar", "Every 2 months on the 31st"; the one-off part came with G1. Tests in `views_test.dart`.
- **N7** [typed_schedule.dart](../packages/tend_domain/lib/src/typed_schedule.dart): map "daily" to `Every(1, day)`. **Done:** typed "daily" and the "Every day" quick pick both store `Every(1, day)`, as the presets do. Opening Custom from "Every day" now starts on days.
- **N8** [migrations.dart](../packages/tend_data/lib/src/migrations.dart): pass the transaction handle to `DataMigration.run`. **Done:** `DataMigration.run` and `saveVersion` receive the transaction's `SqlRunner`; the store records the version through it. Test: `N8 …` in `schema_test.dart`.

---

### 6. For the owner to decide (docs disagree)

| ID  | Question                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                    | Status  |
| --- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------- |
| D1  | "Monthly expense report": worked example 16 says it is a task (one collapsed overdue row, no streak), but rule U2 makes a month-days schedule a habit. The Decided: task. U2 now judges calendar kinds by how often they recur (`approxRecurrenceDays`); tests `U2 calendar days are judged by how often they recur`. Follow-up (27 Nov): the person chooses what a miss does under More options ("If you miss one"), and each version stores it (new rule U6), so a later rule change never re-judges history; older data is filled in once on load or import. Now in the app: More options, "If you miss one".                                                                                                                            | Decided |
| D3  | A one-off (or task) whose fixed due date falls inside a pause is `skipped(pause)` under L2, so it disappears. For a chore that was a bug (F3); for a one-off, should it instead stay due after the pause ends, as a task never fails (TK2)? Decided: due again after the pause. New rule L2a; tests `a one-off due inside a pause (L2a)`. Follow-up (27 Nov): L2a now keys on the stored `onMiss` (U6), not the schedule kind, so a recurring task that waits also comes back, and a one-off set to fail is skipped as L2 says. New rule L2b: "While paused" chooses whether paused days count as late (default: they do not). Tests `a repeating task due inside a pause (L2a)` and `L2b …`. Now in the app: More options, "While paused". | Decided |
| D2  | Pause ends: tech spec 4.3 says the end is set once and resuming twice does nothing; domain spec L4 lets an end move earlier again. The code follows L4 (domain spec wins on behaviour); the tech spec needs a matching edit. Done: tech spec 4.2, 4.3, TX29, decision 9 and the 9.2 conflict table now say `to_date` only moves earlier. Left for the sync work: tech spec 4.3 says a later end is ignored, but the store rejects it with an L4 error; a synced pause row with a later end must be dropped quietly.                                                                                                                                                                                                                         | Decided |

---

### 7. Rules with no test

The week-start or day-start change (T2), a chore done early (S6) and moved occurrences with a narrow range now have tests from F5, F2 and F13.

| Rule | What the test checks                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                       | Status |
| ---- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------ |
| T4   | Reminder repeats and offsets stay the same number of minutes apart across a clock change. Tests `T4 …` in `planning_test.dart`                                                                                                                                                                                                                                                                                                                                                                                             | Tested |
| V4   | Was a bug: every track had the id `main`, so a unit change re-read old amounts in the new unit (3 glasses became 3 litres). Now `alignTracks` gives a track a new id when its type or unit changes; a target change keeps it. Tests `V4 …` in `write_test.dart` and `controller_test.dart`                                                                                                                                                                                                                                 | Fixed  |
| P3   | Was a bug: a stored `onMiss: fail` (from a preset or an import) made a one-off fail when missed, and a chore or "Just log" resolve to fail. `profileFor` now always makes these wait (U3). Also tested: overdue is a flag on an open period, and severity changes neither state nor streak. Tests `P3 …` in `evaluate_test.dart`                                                                                                                                                                                           | Fixed  |
| CH3  | The model had only `note`. Added `performedBy`, `durationSeconds` and `cost` to entries (domain, `entries` table, export; no UI until v2 details); negatives refused; a correction keeps them. Tests `CH3 …` in `evaluate_test.dart` (details never change a result, and a record's duration never counts toward a duration target) and `write_test.dart`; the export round trip covers them                                                                                                                               | Tested |
| CH6  | Was a bug: a stored `trackStreak: true` gave a chore or a one-off a streak. `profileFor` now never tracks a streak, and never fails, for one-offs, chores (including usage, triggered and any-of schedules) and "Just log". New `keptIntervals`: each gap between a chore's anchors that ends in a completion, against the interval planned by the version in effect (skips restart it, undone entries ignored, months by the calendar); no UI until insights. Strength is v2 and untested. Tests in `intervals_test.dart` | Fixed  |
| DV2  | Was a bug: a skipped, cancelled or "not done" one-off was never finished, so it stayed in the active list forever with no next date. It now leaves with the finished ones and shows under Done as "Skipped"; undoing brings it back; a pause does not drop it. Sorting (overdue first by oldest date, then next due, "Just log" last by latest log, never-logged by name) was right and is now labelled. Tests `DV2 …` in `views_test.dart`. Spec DV2 (3.6) and UX 3.2 now say finished means done or skipped              | Fixed  |
| HB1  | A month with nothing logged judges every day, each failed, none missing; a day is skipped only for the person's skip or a pause; the same for weekly quotas and chosen weekdays. No code change needed. Tests `HB1 …` in `evaluate_test.dart`                                                                                                                                                                                                                                                                              | Tested |
| AV2  | Was a gap: a limit saved with an "at least" target was silently judged as "at most", and a build habit with an "at most" target counted as met with nothing logged. `validateVersion` now refuses both (AV2); optional tracks are not checked (M3), and a counter takes any target or none. A counter is tracked whatever is logged, even with a target, and keeps no streak. Tests `AV2 …` in `occurrences_test.dart` and `evaluate_test.dart`; limit behaviour itself was already tested under 7.3, AV1, AV3 and K7      | Fixed  |

---

### 8. Rules with no test, found 30 Nov 2026

A scan of every rule ID against the test names (domain Q1, tech TX57) after sections 6 and 7 were closed. At that point 93 of 196 domain rules and 43 of 66 tech rules were named in no test. Most belong to stages after v0.1 and get tests when built; the rest are below.

**Gaps (v0.1 scope)**

| ID   | What is wrong                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                   | Status   |
| ---- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------- |
| ST1  | Settings resolve item version, then category default, then user, then app. No category-level defaults exist in the code (categories hold only name, colour and order). Owner decided (1 Dec 2026): ST1 waits; exempt in `tool/rule_tests_exempt.txt`.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                           | Deferred |
| TX64 | Was drift: the TypeScript pre-push hook was removed and nothing checked the code. Now `tool/check.sh` runs format, analyze (infos fatal) and tests for the three Dart packages plus the TX57 check; `.githooks/pre-push` calls it and `sh tool/install_hooks.sh` installs it. All Dart code was formatted once (`a01708a`) so the format check can be enforced                                                                                                                                                                                                                                                                                                                                                                                                                                                  | Fixed    |
| TX57 | Added `tool/check_rule_tests.dart`: reads rule IDs from the domain spec and test and group names from all three packages; fails on a rule with neither a test nor an exemption with a reason in `tool/rule_tests_exempt.txt`, and on a stale or unknown exemption. At first run: 206 rules, 102 tested, 104 exempt (it also found the principles X1 to X10, which the hand scan missed)                                                                                                                                                                                                                                                                                                                                                                                                                         | Fixed    |
| Q4   | Added `golden_test.dart`: one test per worked example (16) and edge case (15), written from the spec's wording; 35 run, 7 skipped with the reason (any-of schedules, routines, goals, dependencies, accounts, and the E4 upper bound, since built). The store test for a purge by a non-creator is labelled Q4. Found one gap, fixed: another member could void your entry (SY3); `validateEntry` now refuses it                                                                                                                                                                                                                                                                                                                                                                                                | Fixed    |
| E4   | Edge case 15 asked for a sane upper bound per measurement type; E4 named none and the code had none. Owner chose (1 Dec 2026) user settings `maxCountAmount` 10,000, `maxQuantityAmount` 1,000,000 and `maxDurationSeconds` 86,400 (24 hours); `validateEntry` refuses a larger `add` or `set`; ratings keep their scale (RT1). Spec E4 and 4.6 updated (3.7). Tests `E4 …` in `validate_test.dart`; the golden test now runs                                                                                                                                                                                                                                                                                                                                                                                   | Fixed    |
| TX59 | Q3 had two fixed examples on one day's progress. Added `property_test.dart`: six properties on random histories (adds, sets, completes, skips, fails, voids over three weeks; fixed seeds) for six kinds of item (daily, weekly quota, weekdays overdue, limit, chore, one-off), 40 histories each, comparing every field of every period: entry order never changes results, status line or streak; voiding then re-adding the latest entry restores the result, as does any add or complete on a day with no set (a set replaces its day, E1, so re-adding before it would rightly count on top); `asOf` gives the same as dropping later entries (E10); evaluating twice is identical (Q2); entries delivered twice change nothing (E8, SY1). Breaking the fold order fails 6 of them. No code change needed | Tested   |
| TX61 | No shared scenarios existed. Added `reference-vectors/`: 20 JSON cases (every worked example of domain 16 that is built, the evaluation rows of 15, pauses with both "While paused" choices, week start Sunday with a 4 am day start, and asOf). Inputs are the export file's `data` block, read by a new `readExportData` that import now uses too; expected results cover every period with each track's value, the item view and the Today rows. `vectors_test.dart` runs each file and checks the files match `test/vectors/scenarios.dart` (`dart run test/vectors/make.dart` rewrites them). Changing one expected value, or making `set` add instead of replace, fails the test. The folder README defines the format for another implementation                                                         | Fixed    |
| TX10 | The controller polled once a minute, and nothing tested that a new day is picked up. Added `nextDayStart` (domain `time.dart`): the first instant of the next tracking date, following the zone, the day start hour and daylight-saving jumps (a skipped start hour turns the day at the jump). The controller now sets one timer for that instant, and sets it again after each turn, on a zone change, on a settings change and on app resume. Tests: `time_test.dart` (fixed cases plus a sweep over a week across a clock change), three fake-time controller tests (midnight each night, a new zone, a later day start), and an app test that coming back the next morning shows the new day. Removing the timer or the resume refresh fails all four                                                      | Fixed    |

**Built and tested, but no test carries the rule ID (relabel only)**

Done 1 Dec 2026. Relabelled: V3a (the two edits to a longer calendar period), I2 (the step and typed-amount tests), PR1 (the preset tests) and Q5 (day start at 4, Sunday weeks, DST, month-end clamps and 29 February). Three needed a new test, since no existing one checked what the rule says: I1 (tapping twice and typing 2 give the same result, recorded differently), I2 (`completeAll` writes `complete`) and TK5 (each month of the expense report is completed on its own). TX6 and TX36 are tech rules, which the TX57 check does not cover; their behaviour is tested as E1, SY6 and T1.

**Statements, not behaviour (nothing to test)**

HB2, SP1 to SP4, A1, Q1, TX1, TX4, TX7, TX8, TX11, TX15, TX33, TX55, TX58. TX2 and TX30 (repository interfaces in the domain) are worth a look when PowerSync storage is built.

**Later stages (test when built)**

- v0.2 and v0.3, accounts, sync and sharing: SY1 to SY6, SO1 to SO10, SC1, PV2, PV3, TX25 to TX29, TX45 to TX49, TX62, TX63.
- Needs the Android build: TX9, TX34, TX42, TX44, TX54, TX56, TX65, TX66.
- Caches, not built: AN1, AN2, TX13, TX19, TX20.

## 4. v0.3 Shared

Branch `feat/tend-v0.3`, cut from `feat/tend-v0.2` on 24 Dec 2026. Status, scope and the decisions of 26 Dec are in [tend-delivery.md](tend-delivery.md) section 9.

### Plan (26 Dec 2026)

Code comments cite these as "v0.3 step N". Groups are in order; steps inside a group mostly run in parallel. "Here" is any PC with `dart test`; "Phones" is the home PC with both phones.

*A. Judging and moving shared entries* (first: testable without screens)

| # | Step | Where | Done when | Status |
| - | ---- | ----- | --------- | ------ |
| 1 | A shared item is judged on every member's effective entries: a period is met once (SC1), credit goes to the earlier `recordedAt` with SY6's tie order (SY2), each period says who did it, and a per-member count over a window (SO6) | Here | Domain tests name SC1, SY2, SO6; a just-me item's results are unchanged | Done 26 Dec: `EvaluatedPeriod.creditedTo` on shared items only (`shared_item.dart`: `creditFor`, `doneCounts`); the fold ignores a void of another person's entry (SY3). `shared_item_test.dart` |
| 2 | Reference vectors for shared items (TX61), including an offline double completion counted once with the right credit | Here | Vectors written by `make.dart` and passing | Done 26 Dec: `shared-double-completion-offline`, `shared-count-together`, `shared-undo-only-own`; periods carry `creditedTo` and shared items `doneCounts` (README). The 20 earlier files are unchanged |
| 3 | Other members' shared entries reach item views, Today and reminder planning for shared items | Here | A store test: the other member's done makes my item done and suppresses its reminder (RM2) | Done 26 Dec: the store reads `othersEntries()` apart from `load()`, so they are never saved, exported or uploaded; the controller's `judgedEntries` (own plus others' on shared items, `entriesToJudge`) feed reads and `replan`. Undo offers only my own entry. Tests: `tend_data` `shared_entries_test.dart`, app `shared_item_test.dart`. Found SH1 (fix list) |
| 4 | Sync harness: the merged result counts once; every 9.8 row has a test (TX62) | Here | Sim tests assert results, not only rows | Done 26 Dec: every 9.8 row and TX62 case already had a test. Added, under every fault run: an offline double completion reconciling to one with the same credit on every phone; a same-millisecond tie between two people credited the same everywhere (fails under the old device tie-break); a member's undo reopening the occurrence on every phone. Found SH1 (fixed, below) and SH2 (fix list) |
| 5 | `entries_push` also wakes active members of a shared item, never the writer; server tests for push and member writes | Here | Server tests pass | Done 26 Dec: migration `20261226000100_shared_push.sql` (run on the hosted project by 30 Dec, owner). `cheers_push.test.mjs`: a member is woken, never the writer, and not after leaving. Member writes were already covered in `rls.test.mjs` |

*B. Screens*

| # | Step | Where | Done when | Status |
| - | ---- | ----- | --------- | ------ |
| 6 | Add someone: "One of us does it", then Who does it? with only Anyone selectable; invite page wording | Here | Widget tests; Take turns and Both of us greyed | Done 27 Dec: `AddSomeoneScreen` takes an `InviteKind`; step 2 is the goal or Who does it?; a shared invite carries no goal. Invite page wording covers both ways (needs `firebase deploy`, step 14). UX 3.9 "In v0.3". Tests in `people_screens_test.dart` |
| 7 | Accepting a shared invite: shows the item, joins, the item arrives by sync; the creator's reminder time is copied | Here | App test over the fake server | Done 27 Dec: `accept_invite` copies the inviter's reminders as the joiner's own, and reminders got an owner on the server (TX90, migration `20261227000100_own_reminders.sql`, run on the hosted project by 30 Dec, owner). Accept screen and waiting card worded for Shared. Tests: `rls.test.mjs`, sync vector `reminders-on-a-shared-item-are-each-persons-own`, `social_model_test.dart`, `people_screens_test.dart` |
| 8 | Today tile: the other person's initials, "Done by Sam", Undo says "Sam will see it"; another member's entry cannot be undone (SY3) | Here | Widget tests | Done 27 Dec: `sharedView` and `creditOfEntry` in `tend_domain`, wording in `shared_words.dart` (UX 3.1). A tap undoes only the person's own entry; before this, tapping a tile Sam did would have said "not done" and changed nothing. The home-screen widget still says just "Done". Tests in `people_screens_test.dart`, `shared_item_test.dart`, `social_test.dart` |
| 9 | Shared item page: "Shared with Sam · anyone", who did it, history with names; Leave (member) or Delete for both (creator); either member edits (SY4) | Here | Widget tests | Done 27 Dec: `shared_section.dart` (chip, Who did it, leave, delete), `whoDidIt` in `tend_domain`, and purge from the app for the first time (`TendStore.purgeItem`, `TendController.purge`; only offered on a shared item). A reminder follows when the other member changes the item's times (RM5). Tests in `people_screens_test.dart`, `shared_item_test.dart`, `planning_test.dart` |
| 10 | People tab Shared section and Lately lines for shared items | Here | Widget tests | Done 27 Dec: `SocialModel.sharedItems`, `sharedState` in `shared_words.dart` (UX 3.9). Lately already covered shared items; what a push shows as new is now matched by item id (`LatelyLine.itemId`), since a rename by either member (SY4) would have shown old lines again. Tests in `people_screens_test.dart`, `shared_words_test.dart`, `lately_text_test.dart` |
| 11 | When a push-started sync brings another member's done, reminders are planned again and mine is cancelled, silently | Here | App test | Done 27 Dec: `pushRound` in `push.dart`, taken out of `pushInBackground` so it can be tested. It showed "Sam did Bins" for a Shared item; now only Together dones and cheers are said. Reminders are planned before the line is shown, so a line that fails leaves no reminder behind. `push_round_test.dart` runs two phones on the app's own database and the real sync engine over `FakeSyncServer`. Found SH3 (fix list): a reminder that has appeared goes at the next plan, done or not |

*C. Release*

| # | Step | Where | Done when | Status |
| - | ---- | ----- | --------- | ------ |
| 12 | 0.3.0 deletes `tend.db.v01` (TX87) | Here | Store test | Done 27 Dec: `deleteRetiredV01File`, at the first start after the one that moved the data. Erasing the phone now deletes the v0.1 files too; before, they stayed, and an unrenamed `tend.db` could have been moved back in. Tests in `v01_upgrade_test.dart` |
| 13 | Two-phone session: offline double completion; a done on one phone clears the other's reminder with the app closed. Needs v0.2 step 22 first | Phones | Recorded below | |
| 14 | Docs (domain spec for the 26 Dec decisions, UX 3.9 "In v0.3"), run `20261226000100_shared_push.sql` and `20261227000100_own_reminders.sql` on the hosted project (both done by 30 Dec, owner), deploy the invite page, release. Ships in 0.4.0, not as 0.3.0 (decided 30 Dec; delivery section 9a) | Phones | Release published | |

### Hand-off to the home PC (27 Dec 2026)

Steps 1 to 6 were built on the office PC on 26 and 27 Dec, in commits `f6edd27` to `13f25d7` on `feat/tend-v0.3` (pushed). Last full `tool/check.sh` there: domain 828, data 488, app 369, server 93, invite page 3, rule IDs 130 named and 81 exempt, all passing. None of it has run on a phone or against the hosted project.

**What the code does now**

- Domain: a shared item is judged on every member's entries (SC1); each completed period carries `creditedTo` (SY2, `shared_item.dart`); `doneCounts` gives "You 2 · Sam 3" (SO6); a void of someone else's entry is ignored in the fold (SY3); ties in fold order go by entry id (SY6, SH1).
- Data and app: `TendStore.othersEntries()` reads other people's shared entries apart from `load()`, so they are never saved, exported or uploaded as the person's own. `TendController.judgedEntries` (own plus others' on shared items) feeds every read and `replan`, so another member's done marks the item done and suppresses this phone's reminder. Undo offers only the person's own entry.
- Server: migration `20261226000100_shared_push.sql` makes a shared entry on a Shared item wake its other members, never the writer.
- Screens: Add someone offers "One of us does it", then Who does it? with only Anyone selectable; the invite has no goal and says "share".

**Decisions made on the way** (also in delivery section 9 and the fix list): SH1 fixed by entry id (owner, 26 Dec); SH2, history from before sharing seen only by its creator, accepted for v0.3 (owner, 26 Dec).

**To do at home, in order**

1. Pull `feat/tend-v0.3`, put Flutter on the PATH, and run `bash tool/check.sh` once.
2. Optional and independent of v0.3: the open v0.2 phone checks (delivery section 8), above all step 22, the two-phone sync spike, which v0.3 step 13 needs.
3. Step 7: accepting a shared invite. Where to start: `SocialModel.join` in `app/lib/social/social_model.dart` (it already passes no copy for Shared), `invite_accept_screen.dart` (its wording assumes Together in places), `FakeSocial.acceptInvite` for Shared, and the 26 Dec decision that the joiner gets the creator's reminder time copied (reminders are per person: a `reminders` row on the joiner's phone, made from the item's version, since the creator's reminder rows are never shared).
4. Then steps 8 to 11 (screens and the reminder clearing on a push with the app closed), each with widget or app tests over the fake server, then try them on two phones with two accounts.
5. Before step 13: run the shared-push migration on the hosted project. Done by 30 Dec.

### Found and fixed while building

- **SH1, 26 Dec (step 3).** SY6 broke a `recordedAt` tie by device, but another member's entry arrives without its device (TX27), so a same-millisecond double completion was credited to a different person on each phone. Ties are now broken by entry id (SY6, TX6; domain spec 3.12). Two vectors changed on purpose (`same-day-set-on-two-devices`, `shared-double-completion-offline`). Tests: `E1 SY6 entries fold in (recordedAt, id) order`, the sync harness's same-millisecond tie.

- **Shared reminders were one set for everyone, 27 Dec (step 7).** The hand-off above says a creator's reminder rows are never shared. They were: `pull` sent an item's `reminders` to every member, and any member could edit or delete them, so one person changing their reminder would have changed the other's. No item is shared on the hosted project yet, so nobody was affected. Fixed on the server (TX90), and the copy for a joiner is made there too, in the same transaction as joining, not on the phone as the hand-off planned.
- **A moved time silenced the other person's reminder, 27 Dec (step 9).** A reminder names its time of day (`AtSlot`), and an edit remakes only the editor's own, so after one member moved a shared item the other's reminder planned nothing. The planner now follows the item's times (RM5). Left as it is: someone whose reminder is for an item with no time gets only the first time when several are added.

### Test suite cleanup (24 Dec 2026)

The tests had grown to 1,569 Dart tests in about 24,000 lines, plus 95 server tests. They ran in about 75 seconds, so the problem was size, not speed: every helper was copied into each file that used it, so a change to a constructor meant editing a dozen files. Four commits on 24 Dec, each passing `tool/check.sh`:

| Commit | What |
| ------ | ---- |
| `be529ec` | One `test/support/fixtures.dart` per package: domain builders (items, versions, entries, tracks, zones, the write context), `tend_data`'s store helpers (moved out of `store_test.dart`, which other tests had been importing) and the app's controller and pump setup. Repeated setup became small helpers per file. Every test name unchanged |
| `28b12c0` | 48 tests removed that asserted the same behaviour on equivalent input as a test that stays. Four tests that checked nothing new fixed or removed |
| `366e464` | Shared `pause`, `event`, `archived` and `overrideOf` builders |
| `f76ff65` | The 47 less certain duplicates settled one by one: 13 removed, 6 merged into the test that covered them, 28 kept |

| | Before | After |
| - | ------ | ----- |
| `tend_domain` tests | 820 | 776 |
| `tend_data` tests | 439 | 429 |
| App tests | 310 | 301 |
| Server tests | 95 | 91 |
| Dart test code | 24,066 lines | 21,707 lines |

How duplicates were judged:

- A test went only if another test asserts the same thing on equivalent input. Same rule on a different edge, input shape or layer is not a duplicate. Where a duplicate had one assertion its cover lacked, the assertion moved into the cover before the duplicate went.
- In a pair with a test the spec requires (golden TX60, property TX59, reference vectors TX61, sync sim TX62, server TX88, the v0.1 fixture TX21), the other test went. Those tests were never edited to absorb a merge.
- No rule ID lost its last test name (TX57): 211 rules, 123 named in tests, 88 exempt, as before.
- Kept on purpose: unit tests that pin down a failure a property, vector or sim run only flags; positive controls; the only direct test of `resumePause`; the week-start regression test for commit `2cb6e32`; and the only checks of the weekly tile's screen-reader label, an import's store write and the never-paired People state.

Found on the way:

- **Four tests checked nothing new.** "RM3 snoozing one day does not move another day" could never see another day (the planner's default of one reminder per item hid it); it now plans the whole week and checks both days. "S6 voiding a completion recomputes later periods" voided nothing. "T2 a stored date is not re-bucketed when settings change" discarded the result it should have checked. A golden test repeated one `expect` line.
- **Two could not fail for the reason in their name.** "after the move, changes are queued as the account's" could not check the user on a row (outbox rows have no user column). The RLS test "items: nobody deletes one but through purge_item" was refused by the TX25 trigger before RLS was reached. Both removed; the behaviour is covered elsewhere.
- **Case tables saved less than expected.** `tool/check_rule_tests.dart` reads rule IDs only from a name written in the `test()` or `group()` call, so an ID inside a table row is invisible to it, and a formatted row takes about five lines. Most rule tests keep their own `test('E3 …')` line; shared helpers were the bigger win.
- **The override builder is `overrideOf`.** A top-level function named `override` in the fixtures hides the `@override` annotation in every file that imports them.

## 5. v1.x

Branch `feat/tend-v1.x`, cut from `feat/tend-v0.3` on 28 Dec 2026. Scope, order and status are in [tend-delivery.md](tend-delivery.md) section 9a. Code comments cite the steps below as "v1.x step N".

### Weekday targets: plan (28 Dec 2026)

> **29 Dec 2026:** steps 4 to 7 are replaced by the steps in [tend-variations.md](tend-variations.md), a wider design the owner agreed. Steps 1 to 3 stand.

**Goal:** an item can ask for more on some days than others: run 5 km every day, 6 on Tuesday, 10 on Saturday (domain spec G3 to G3b, UX spec 3.5).

**What is there already**

- `Target.dayOverrides` is stored, exported and imported, and each occurrence carries its own day's target (`_resolveTargets` in `occurrences.dart`). Evaluation, the status line, the Today bar, the amount sheet and the Everything row all read that one.
- On the server a version's tracks are one JSON column, so overrides sync and reach a Shared member or a Together invite as they are.

**What is missing or wrong**

- `ItemDraft` reads and writes only the base target, so **editing an item that has weekday targets drops them** without a word. No screen can set them yet, so only imported data could be affected.
- `slotEvaluationFor` and the S9 check in `validateVersion` look at the base target only. With two times a day, a base of 4 and a Saturday of 5, Saturday would be judged slot by slot at 2.5 each.
- `validateVersion` accepts any override: negative, zero, or for a weekday that does not exist.
- No words for a range, and no reference vector with weekday targets.

**How it looks: the week view** (agreed 28 Dec 2026; More options, under "How do you count it?"). The aim is the least effort for the person, with nothing hidden.

```
 Every day                   −   5 km   +
 Different on some days?
```

Tapping that line opens the week:

```
 Mon   Tue   Wed   Thu   Fri  [Sat]  Sun
  5     5     5     5     5    10    off

 Saturday                    −  10 km   +
 Same as other days  ·  Take Saturday off
```

Each day shows its number, and the one stepper changes whatever is selected.

| The person | What happens |
| --- | --- |
| Changes the number with no day selected | Every day changes, except the days with their own number |
| Taps a day | The stepper changes only that day |
| Taps the selected day again | Nothing is selected; the stepper is back on the other days |
| **Same as other days** | The day goes back to the usual number |
| **Take Saturday off** | The day shows "off" and leaves the schedule. The last day left cannot be taken off |
| Taps an "off" day | It is back on, at the usual number |

- "Every day" reads "Other days" once a day has its own number.
- The line shows for Count, Amount and Time on a daily or picked-weekday schedule (G3b). The week starts on the person's first day of the week, and is open from the start on an item that already varies.
- Days off are changed here and in the schedule picker. Both change the one schedule, so they cannot disagree.
- On a small phone with large text the week wraps onto two rows.
- The item's summary reads "5 km, 10 on Sat" with one or two such days, and "5 to 10 km, varies by day" with more. Today shows only that day's number, as now.

Two earlier designs were dropped: a switch with a stepper for every day (up to seven steppers to change one day), and day chips that each added a stepper (chips elsewhere mean "do it on this day", and the week could not be seen whole).

**Choices made where the spec was silent**

| # | Question | Choice |
| - | -------- | ------ |
| a | The usual number changes | Days with their own number keep it; the rest follow |
| b | A day's number is set equal to the usual one | It is an ordinary day, with no override |
| c | A day is taken off and put back | It has the usual number |
| d | The schedule changes to one with no weekday targets ("3 times a week") | The week goes and that schedule's own number is used |
| e | Several times a day, and a day's target does not split evenly | The item is judged on each day's total, as a single uneven target is today. Nothing is refused on screen |
| f | Smallest target on a day | One step, as today. A day off is a day left out of the schedule. Only a limit ("at most") can be 0 on a day (G3a) |
| g | A day is taken off after "If you miss one" was chosen | The choice stays; it is the same rhythm with a day less |

**Steps**, in order; all of them on any PC until step 7.

| # | Step | Done when | Status |
| - | ---- | --------- | ------ |
| 1 | Domain rules. `allowsWeekdayTargets(rule)`: daily and picked weekdays only (G3b). `validateVersion` refuses an override that is negative, 0 on an at-least target, or not on weekday 1 to 7 (G3a), and checks S9 against every day's target. `slotEvaluationFor` does the same. G3a says so in the domain spec | Domain tests name G3a, G3b and S9; both rules leave `rule_tests_exempt.txt` | Done 28 Dec: `weekdaysOf` and `allowsWeekdayTargets` in `slots.dart`, `Target.values`; an at-most target may be 0 on a day. Tests in `occurrences_test.dart` and `views_test.dart` |
| 2 | A reference vector: a daily run with a base and two overrides over two weeks, one day met at the base but short of its own target, and an edit of the overrides that leaves closed days as they were (V2, V3) | Written by `make.dart` and passing; the other files unchanged | Done 28 Dec: `run-more-on-some-days.json` |
| 3 | `ItemDraft`: holds the usual target and the days that differ, loads both from an item, and saves them by choices a to d. Taking a day off and putting it back (c, g). An edit that touches nothing about the target saves the same track | Draft tests, among them: load, change the name, save, and the overrides are still there | Done 28 Dec: `ownTargets`, `setTargetOn`, `sameAsOtherDays`, `takeDayOff` and `putDayBack`. An edit no longer drops weekday targets. Putting the last day back restores the item's own daily rule. Tests in `item_draft_test.dart` |
| 4 | Words: "5 km, 10 on Sat" and "5 to 10 km, varies by day" for the item page, the Everything row and the How much row on the add screen, and in full for a screen reader. A single target reads as it does now | `words_test.dart` | |
| 5 | More options: the line, the week, the one stepper and its two actions, from the kit's `CountStepper` | Widget tests: shown only where G3b says; the days follow the schedule and the first day of the week; every row of the table above; fits a small phone at the largest text size | |
| 6 | Through the app: add an item that varies, and Today, the amount sheet, the widget and Everything each show that day's number; tomorrow shows tomorrow's; an edit leaves closed days alone. A Shared item and a Together copy keep their overrides | App tests, plus `tool/check.sh` | |
| 7 | Try it on the phones, once 0.4.0 is on both. The friend sets "10 km on Saturday", then takes Sunday off, with no help | Both done unaided; recorded below | |

**Risk to know about:** a phone still on 0.2.0 or 0.3.0 shows and judges weekday targets correctly, but its edit form drops them (the first point under "missing" above). On a Shared item, one member editing from an older version would take them off for both. So both phones get the new version before a Shared item uses them, or step 3's loading fix goes into 0.3.x first.

### Weekday amounts and names: built (29 Dec 2026)

Group A of [tend-variations.md](tend-variations.md), steps 4 to 7. What was found or decided on the way:

- **An "off" day that is tapped is also selected**, so it can be changed, or taken off again, at once.
- **"Same every time" keeps what was set** until the item is saved, in case of second thoughts. Days taken off stay off: they are part of the schedule.
- **Coming up needed the occurrences, not only their dates.** `comingUp` in `upcoming.dart` gives each date its name and amount; `nextDates` is now made from it.
- **The minutes bug.** An item counted in minutes said "0 of 0 min today" for 10 of 20: the add screen saves minutes with the unit "min", and the status line divided by 60 as if they were seconds. Only the words were wrong, not what is stored or judged. Fixed on `feat/tend-v0.2` (`7540bab`) and merged forward. The released 0.2.0 still has it, until the next release goes on the phones.
- **Two versions made at the same instant** are ordered by their random ids, so a test that edits an item must move its clock.

### Lists that alternate: built (29 Dec 2026)

Group B of [tend-variations.md](tend-variations.md), steps 8 and 9. What was found or decided on the way:

- **Migration:** `supabase/migrations/20261229000100_entry_line.sql`, which lets the server keep which line was done. Run on the hosted project by 30 Dec (owner).
- **A list given to a weekly item shows this week** (VR8a). An edit normally starts with the next period, so the list would have seemed not to save.
- **Next up reaches one that is still waiting.** Changed while an earlier one is overdue, that one takes the new line, since it is the one on show.
- **A half-made list is not saved.** Done waits until two lines have a name, or an amount that differs.
- **"I did a different one" on a counted item** logs what was left of that line, so it is done in one go. Undo takes it back.
- **A reminder and the widget carry the line they showed**, so Done records that one even if Next up has changed since.
- **"3 times a week" shows what was done**, not what is next, on a row done today ("Push · Done").
- Not seen on a phone yet. The widget's one new line of Kotlin has not been compiled.

### Times that differ: built (29 Dec 2026)

Group C of [tend-variations.md](tend-variations.md), step 10. What was found or decided on the way:

- **The time screen is the one the item uses**, asking only for the time. The reminder stays one choice for the item.
- **A day can have more or fewer times than the others** (meds twice, once on Saturday). One time that day is a plain tick, with no "0 of 1".
- **Reminders are not rewritten.** The planner stands in for the times no reminder names, as it already did for a Shared item someone else moved (RM5).
- **A time on one day of an item that is usually anytime turns no reminder on.** Turned on, it would also remind on the anytime days, at the default time.
- Logging a past day of such an item does all of that day's times.
- Not seen on a phone yet.

**Not in this feature:** different targets by date or by week, targets that grow (DV4a, fifth in the order; it will raise these per-day targets in proportion), and weekday targets for "N times a week". Patterns that repeat over more than a week, or that change what is done rather than how much, are their own feature: variations (domain spec section 20).

### Small wins: built (29 Dec 2026)

Domain spec DV4. The rules are in `packages/tend_domain/lib/src/wins.dart`, the words in `app/lib/words/wins.dart`. What was decided:

- **Worked out, never stored.** No table, setting or migration. Undo takes a win back, and history from before this version counts.
- **"First week" means the first full week kept**, not a week since the item was made, and it can still be won after a bad start.
- **"Best streak beaten" needs a best of 3 or more to beat.** Otherwise a new habit would beat its record every day.
- **Habits only**, like streaks (K6). A chore done ten times has no message.
- **No pop-up, sound or setting.** It is a few words on a message that was already there. Done from a reminder or the widget shows no message, so You lists the week's wins too.
- DV4 also held the suggestions. They are not built, so they now have their own ID, DV4b, and come with growing targets (fifth in the order).
- Not seen on a phone yet.

### Notes on a completion: built (29 Dec 2026)

Domain spec E12. Rules in `packages/tend_domain/lib/src/notes.dart`, the sheet and the card in `app/lib/ui/screens/note_sheet.dart`. What was found or decided:

- **A note belongs to a day, not to a tap.** Eight glasses of water have one note.
- **An ordinary correction would have shown.** It is recorded now, so a note on last week's walk would have put it at the top of the friend's "Lately", and on a chore both did it would have given them the credit. The noted copy keeps the original's time.
- **Closing the sheet saves**, with Undo, instead of asking.
- **Undo of a noted Done offers the way back**, note included. Taking back an undo now also restores the amount and the line of the list; before, it logged one step.
- The message after Done has no "add note" button: it is one tap away with a long press, and that message already has Undo and small wins.
- A widget or reminder Done has no note; it can be added later.
- Not seen on a phone yet.

**Fixed on the way, on v0.1 and merged forward:** the item page's icon square was stretched across the page.

### Limits and things to stop: built (29 Dec 2026)

Domain spec 7.3, AV1 to AV8, RM7 and DV4, UX spec 3.10. The design was agreed the same day; its file is deleted now that all five steps are built (it is in git, `docs/tend-limits.md`). Rules in `limits.dart`, `typed_limit.dart`, `wins.dart` and `planning.dart` (domain), the screens in `add_item_screen.dart`, `today_screen.dart`, `limit_questions.dart`, `watched_page.dart` and `watch_reminder_screen.dart`. No server change and no migration. What was found or decided while building:

- **"The period you can act on" was the wrong one.** It is the latest open period. Once today is over its limit it is closed, and the latest open one is a yesterday nobody has answered for, so the next coffee would have been logged there. A use or a slip now always goes to the period today is in (AV7).
- **The question is a card over the tiles**, not on the tile as the design had it: a tap on the tile means one more today.
- **"Take back the last one" was added.** Undo lasts five seconds, and a stray slip would otherwise have cost the whole count for good.
- **A month** was added beside a day and a week: the rules had it, and "max 2 a month" is as easy to type.
- **"What is it?" is in the card with the sentence**, not in More options, so what typing filled in can be seen.
- **The reminder has no buttons at all**, not even snooze, since it only says how things stand. It keeps quiet over the limit and on the day of a slip, when it would only rub it in.
- **The reminder is planned for each day by itself**, not from what is due: a week's limit would otherwise have had one a week.
- **"Day streak", not "kept in a row".** Tend's streaks forgive one miss (K4), so "14 kept in a row" could have a day over in the middle.
- **A tap on the item page's calendar opens the day** and logs nothing. This is also where a slip logged by mistake on an earlier day is taken back.
- **A limit's win is dated the day after** its last day, when it is known. Dated on the day itself, a Sunday's win would never have been on You.
- **The first day of something to stop is chosen once.** A wrong one means adding it again.
- The widget leaves them out from the start, for the same Done button.
- Ten years of counting takes about 20 ms to work out on this computer.
- Not seen on a phone yet.

### Growing targets: built (29 Dec 2026)

Domain spec DV4a, DV4b (the raise half) and V3b, UX spec 3.4. Rules in `growing.dart` (domain), the card and its sheet in `target_card.dart`. No server change and no migration. What was found or decided while building:

- **"Not now" is a setting, not an entry or a version.** It is about the person, not the item, and settings already reach their other phones.
- **Medicine is never offered more.** "21 in a row. Go up a little?" on two pills a day would be bad advice. It goes by the unit, so pills counted as "times" are not caught; "Don't ask again for this one" is there for the rest.
- **A raise starts tomorrow**, where another edit of a daily item starts today: raising today's target would undo a day just done.
- **An edit waiting to start was ignored by the next edit** (V3b). Going from 3 to 4 times a week and back in the same week stayed at 4. It was there from v0.1 on, and is fixed on every branch.
- **"In a row" forgives no miss**, unlike the streak (K4): after a miss the target is not yet easy.
- **Weekly goals are offered a raise after 6 in a row** (decided the same day): 21 would be 21 weeks. "Weekly" is anything that comes round once a week or less, so "every Saturday" too, not only "3 times a week". Something monthly also takes 6, which is half a year; to be seen in use.
- **The easier target is what usually gets done** (DV4c, decided the same day), not a fixed step down. Days with nothing done are left out of "usually": someone who does all 8 glasses or none does not need a smaller number, so they get no offer.
- **It starts today**, where a raise starts tomorrow: a lower target can make today count, and undoes nothing.
- "Not now" and "Don't ask again" are kept apart for the two offers: turning down less is not turning down more.
- At the largest text size, "100%" ran out of its box on the item page, and so did the words on the done button. Both fit now.
- Not seen on a phone yet.

### Take turns: built (30 Dec 2026)

Domain spec SO3 and SO3a, UX spec 3.9. Rules in `turns.dart` (domain); the card, the options and the sheet in `shared_section.dart`. It was meant to wait for the v0.3 trial; the owner chose to start. What was found or decided while building:

- **The documents and the design file disagreed** on what happens when Sam does my turn. The text said the turn moves on from me (so to Sam again), the design's own example left it with me. The design won: the turn goes to whoever comes after the one who did it last, so nobody does two in a row by being kind.
- **Only the start is stored**, in the version's `extra`, like "due soon from". No new table or column, it syncs as it is, and an app from before v1.x treats the item as Anyone.
- **The newest start counts over all versions**, not the version in effect. A weekly item's edit starts next week; whose turn it is has to change now.
- **Sam's turn stays on my Today** and counts among the things left, as in the design file. To be seen in use.
- **Days ahead are planned as if each turn gets done.** If I miss mine on a habit, it is still mine tomorrow, and the phones know that once they plan again after midnight (the hourly top-up). A phone that runs no background work reminds the wrong one of us that morning. A chore does not have this: it stays late with the one whose turn it is.
- **Giving the turn away does not wake the other phone**: only a done does. It learns within the hour, or when opened.
- **Migration:** `supabase/migrations/20261230000100_invite_turns.sql`, so the invite can say "You take turns". Run on the hosted project 30 Dec (owner).
- Not seen on a phone yet.

### More item icons (30 Dec 2026)

Domain spec AP1 and AP2, UX spec 3.5 and 8. The 17 icons missed most of what people track, and `walk` and `run` were nearly the same drawing. There are now 125, in 10 groups.

- **Where the list came from.** Habits: [Loggd's 40 most tracked](https://loggd.life/blog/most-tracked-habits-2026) and [Daily Pact's shares and ideas](https://daily-pact.com/blog/habit-tracker-ideas), both apps' own users, and YouGov's 2026 resolutions. Chores: [a 42-chore list](https://evenhaus.me/blog/household-chores-list/). Hobbies: US surveys by Statista, CivicScience and Self Financial. Admin, car and pets are our own judgement.
- **All drawn again from one set**, Tabler Icons (MIT), rather than mixing it with ours: it has the same grid, line and caps. The old keys all stay, so nothing saved changes key. The app's own icons (tabs, tick) are unchanged.
- **The guess from a name used only the preset names**, so "Wash the dishes" got a car. Each icon now has its own words.
- **The add screen showed a dot** until saving, whatever the guess was. It now shows the icon that will be saved.
- An app from before this draws a new icon as the dot (AP3).
- Existing items keep the icon they were saved with.
- The reference vectors changed only in their `icon` lines: names like "Meds" and "Dishes" now get more than a dot.
- Not seen on a phone yet.

### Ten item colours (30 Dec 2026)

Domain spec AP1, UX spec 8. The owner wanted uncommon, rich colours and chose all ten offered, with the deepest three (oxblood, malachite, prussian) a little brighter so their small icons do not look black.

- **The seven old keys stay** and only their colours change, so `coral` now draws oxblood. Existing items change shade; nothing saved changes.
- **Coral was almost the accent.** Oxblood is clearly apart from the add button.
- An app from before this draws the three new keys as its teal (AP3).
- Items from before colours still pick from the first seven, or they would have changed colour.
- For some colour-blind people a few pairs look alike, as before; every item also has an icon and a name.
- Not seen on a phone yet.

### Dark mode: built (30 Dec 2026)

UX spec 3.8 and 8. The owner decided: done tiles stay deep with white text (light ones look pastel), near-black rather than black, and now, not after the v0.3 trial.

- **`card` did two jobs**, the white surface and the white text on a colour. The second is now `onItem` or `onInk`. An item colour is asked for from the theme (`context.itemLook`) as a fill, a line, a tint or a part. The light values did not change.
- **The accent is the same in both looks.** A lighter one was planned, but it needed dark text, and white on the red-orange is Tend's look.
- **The setting is per phone** and not in the synced settings: two phones can want different looks.
- **The widget holds both sets of colours** from Android 12, so it should change with the phone by itself. Before that a widget can hold one, and changes when the app next updates it.
- A person who picks Light on a dark phone sees a moment of dark as the app opens: Android draws that screen before the app runs.
- Screens were looked at as test renders in dark: Today, its sheet, Everything, item pages, People, You, Settings, adding, the icon picker, the pickers for date and time, and Today at the largest text.
- **The Android side** (`TodayWidget.kt` and the colour resources) was written on a PC with no Android SDK. Compiled on the home PC 30 Dec, and on the owner's phone the same day.
- **To check on a phone:** outdoors and at night; switching while the app is open; the status and navigation bars; the widget in both, and whether it follows on HyperOS; the opening screen.
- At 200% text the tab bar broke "Everything" over two lines, in light too. Tab labels now grow to 1.4 times at most and stay on one line.

### Home PC, 30 Dec 2026: v1.x on the owner's phone

- **The owner's phone moved to the release key:** backup, uninstall, the published 0.2.0, then the v1.x build (it still said 0.3.0, build 3) over it as an ordinary update.
- **Signing in failed at first.** HyperOS closed Tend for memory while the person was in their email, and it reopened on Today with nowhere to type the code. Asking again within a minute was refused with only "Couldn't send a code just now". Fixed on `feat/tend-v0.3` (tech spec 9.9). The released 0.2.0 still has it.
- **The reminder checklist asked for ticks the phone could answer.** It now reads Autostart, the battery setting and pop-ups (tech spec section 8). HyperOS does not tell apps about Floating notifications. Reading Autostart and the battery setting is still to be confirmed in the app on the phone.
