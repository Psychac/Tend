# Tend v0.1 fix list

Bugs and gaps found by reviewing the built v0.1 code against the domain spec, tech spec and UX spec on 26 Nov 2026. Each item says what is wrong, where, how to see it, what the spec expects and how to fix it. Work them roughly in order; tick the status column when an item is fixed **and** has a test named after its rule.

- Behaviour: [tend-domain-spec.md](tend-domain-spec.md). Build: [tend-tech-spec.md](tend-tech-spec.md). Screens: [tend-ux-spec.md](tend-ux-spec.md). Status: [tend-delivery.md](tend-delivery.md).
- "Confirmed" means a throwaway test reproduced it. "Read" means found by reading the code only.
- The spec is the authority. Where code and spec disagree, the code changes. Where two docs disagree, section 6 asks the owner.

At review time all existing tests passed (546 domain, 119 data, 81 app) and the analyzer was clean, so none of these are covered by current tests.

---

## 1. Data loss and wrong results (fix first)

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

### F1. Adding before storage has loaded overwrites saved data

- **Where:** [app/lib/main.dart](../app/lib/main.dart) (`runApp` before `controller.load()`), [app/lib/state/controller.dart](../app/lib/state/controller.dart) (`load`, `_commit`), [app/lib/ui/shell.dart](../app/lib/ui/shell.dart) ("+" shown while `loaded == false`).
- **Scenario:** storage holds 2 items. Tap "+" and save a preset before the load finishes. Afterwards storage and screen hold 1 item; the 2 are gone. Confirmed.
- **Worse case:** a damaged save makes `PrefsStore.load` throw. Nothing catches it, `loaded` stays false, Today shows a skeleton forever, and the first add overwrites the damaged save with no message.
- **Expected:** no write can happen before a successful load. A failed load shows a clear error and never overwrites what is stored (delivery: "a damaged save is refused on load rather than half read").
- **Fix:** the controller refuses writes until loaded (throw or no-op), "+" hidden or disabled until loaded, `load` catches errors into a `loadFailed` state the shell shows, and writes stay blocked after a failed load.
- **Done:** the controller refuses writes until storage is read (`canWrite`), a failed read sets `loadFailed` and never overwrites; the shell shows a banner with Try again, Today shows a message instead of first-run chips, and "+", Export, Import and Settings are hidden until the read succeeds. Tests: `F1 …` in app `controller_test.dart` and `app_test.dart`.

### F2. Doing a chore early does not move its due date

- **Rule:** S6, CH1 (`dueOn = lastDoneOn + interval`), CH5; worked example "Change air filter".
- **Where:** `_afterCompletion` in [occurrences.dart](../packages/tend_domain/lib/src/occurrences.dart). For each period it takes the first completion **on or after** the due date, so a completion before the due date never restarts the interval.
- **Scenario:** every 90 days, done 1 Mar and again 20 May. Shows due 30 May; expected due 18 Aug. Every 7 days, done 1 Nov and 6 Nov: on 9 Nov it shows overdue since 8 Nov; expected due 13 Nov. Confirmed (two reviewers).
- **Fix:** the chain uses the latest completion inside the current period (on or after that period's start), not the first one on or after its due date. A completion closes the period and the next period's due is that completion + interval.
- **Done:** `_afterCompletion` follows later completions inside the period to the latest one. Tests: `S6 CH1 …` in `occurrences_test.dart`.

### F3. A chore or one-off due inside a pause vanishes for good

- **Rule:** L2, CH1.
- **Where:** [evaluate.dart](../packages/tend_domain/lib/src/evaluate.dart) pause check uses `lastDay = end ?? start`. An open-ended chore period has no end, so its due date stands in, and a pause covering that day skips the whole period.
- **Scenario:** every 7 days, done 1 Nov (due 8 Nov), paused 6 to 9 Nov. On 15 Nov: period `skipped(pause)`, no current period, no next due, nothing on Today. Same for a one-off due inside a pause. Confirmed.
- **Expected:** once the pause ends, the chore is due again (from the day after the pause), not lost.
- **Fix:** an open-ended period is only skipped by a pause that is still covering today; when the pause ended, the period stays open and is due from the day after the pause ends.
- **Done (chores):** an open-ended period has no last day, so today stands in while it is open: a pause hides it only while the pause lasts. A one-off whose fixed due date falls in a pause is still `skipped` by L2's wording; see D3. Tests: `a chore due inside a pause` in `evaluate_test.dart`.

### F4. Cancelling or failing a chore makes it vanish for good

- **Rule:** CH1, CH4, 5.2 (cancel); delivery decision "a fail on a task or chore is treated as dropping it (skipped)".
- **Where:** `_chainDates` in [evaluate.dart](../packages/tend_domain/lib/src/evaluate.dart) restarts the interval only on `complete` and `skip`.
- **Scenario:** every 7 days, then a `cancel` (or `fail`) on 8 Nov. On 30 Nov: period skipped, no current, no next due. Confirmed.
- **Fix:** `cancel` and `fail` restart the chain the same way `skip` does.
- **Done:** cancel and fail anchor the chain like skip. Tests: `CH4 a cancel/fail restarts …` in `evaluate_test.dart`.

### F5. Changing week start re-judges closed weeks

- **Rule:** T2 (settings changes affect only future period boundaries), V3 (closed periods are never re-judged). Settings screen copy: "changes apply from now on".
- **Where:** [evaluate.dart](../packages/tend_domain/lib/src/evaluate.dart) and [views.dart](../packages/tend_domain/lib/src/views.dart) pass the **current** `weekStart` to `occurrences()` for the whole history. Same likely for `dayStartHour`.
- **Scenario:** weekly quota of 3, created Mon 2 Nov, done Mon 2, Wed 4, Sun 8 Nov. Week start Monday: week of 2 Nov completed. Switch to Sunday: that week disappears and the next becomes partial; best streak changes. Confirmed (two reviewers).
- **Fix:** read the setting as it was in effect on each period's first day. Settings rows already carry when they were set; build a "week start at date" lookup (and day start) and use it per period. A change takes effect from the next full period.

- **Done (decided: stretch the current week):** spec rule T2a. `WeekGrid` holds dated week-start changes (stored as the `weekStartChanges` setting); quota periods use it, so closed weeks never move and the week in progress runs on to the first week on the new start. `dayStartHour` needs nothing more: entries keep the date they were given (T1). Tests: `week_grid_test.dart`, and `T2a …` in app `controller_test.dart`.

### F6. Correcting an undone entry brings it back

- **Rule:** E5, E6.
- **Where:** `correctEntry` in [write.dart](../packages/tend_domain/lib/src/write.dart).
- **Scenario:** add 3, undo, correct to 5: the item now counts add 5. Confirmed.
- **Fix:** refuse a correction of an entry that is voided (no entry in effect), with a named issue.
- **Done:** `correctEntry` refuses an entry not in effect. Validation also refuses a second undo of the same entry (part of G3). Tests in `write_test.dart`.

### F7. An Android export would be refused by the web app as damaged

- **Rule:** TX51, XP3.
- **Where:** [export.dart](../packages/tend_domain/lib/src/export.dart) checks the integrity code against the file decoded and **re-encoded**; amounts are doubles, written as `1.0` on the Dart VM, which JavaScript decodes and re-encodes as `1`.
- **Scenario:** a file exported on Android with any whole-number amount, imported in the web build: "The file looks truncated or damaged". Simulated on the VM.
- **Fix:** write whole-number doubles as integers in the canonical encoding (so both platforms produce the same bytes), and check the integrity code against a canonical form that normalises numbers the same way on both.
- **Done:** the canonical form writes whole doubles as ints (up to 2^53); import also accepts the older CRC over `1.0`, so existing saves and files still load. Tests: `whole numbers read the same on the phone and the web` in `export_test.dart`.

### F8. Entries in the same millisecond swap order after a round trip

- **Rule:** TX14 (timestamps stored to milliseconds), XP3 (export, import, export is identical).
- **Where:** `Entry.compareForFold` in [entry.dart](../packages/tend_domain/lib/src/entry.dart) sorts on microseconds; storage keeps milliseconds.
- **Scenario:** `set 5` (+100 µs) then `add 1` (+900 µs) in one millisecond, ids ordered the other way: after export and import, progress goes from 6 to 5. Confirmed.
- **Fix:** truncate `recordedAt` (and other stored instants) to milliseconds when rows are built, so memory and storage agree.
- **Done:** fold order compares `recordedAt` to the millisecond, and `WriteContext.now` is taken to the millisecond. Test: `E1 TX14 the fold order survives a round trip` in `model_test.dart`.

---

## 2. Reminder planner (fix before building notifications)

| ID  | Item                                                           | Status |
| --- | -------------------------------------------------------------- | ------ |
| F9  | With `onlyIfUnmet: false` a done period is carried to today    | Fixed  |
| F10 | "Day before" reminder fires on the due day and every day after | Fixed  |
| F11 | Planner plans per reminder, not per item                       | Fixed  |

### F9. With `onlyIfUnmet: false` a done period is carried to today

- **Rule:** RM1, TX39 (stable key).
- **Where:** [planning.dart](../packages/tend_domain/lib/src/planning.dart), the past-period filter and the catch-up step.
- **Scenario:** daily at 09:00, done 15 Nov, planned at 16 Nov 07:00: key `i1|2026-11-15|…`, expected `…|2026-11-16|…`. A Done from that notification would record against yesterday, and the key changes daily so the OS notification is cancelled and rescheduled. Confirmed.
- **Fix:** only open (unmet, not past) periods are candidates for catch-up; a closed or completed past period is never carried forward.
- **Done:** only an open, unmet period is carried forward to today; a completed or skipped one kept by `onlyIfUnmet: false` is reminded only at its own time. Test: `RM1 TX39 a done day is not carried to today …` in `planning_test.dart`.

### F10. "Day before" reminder fires on the due day and every day after

- **Where:** [planning.dart](../packages/tend_domain/lib/src/planning.dart), relative-to-due offset handling.
- **Scenario:** one-off due 16 Nov, "day before at 20:00", planned 16 Nov 07:00: planned for 16 Nov 20:00, and again each day after. Its key uses the item's start date, not the due date. Confirmed.
- **Fix:** a relative reminder whose fire time is already past is dropped (not caught up); the occurrence key uses the due date.
- **Done:** a `dayBefore` reminder whose day has passed plans nothing. The occurrence key stays the period start (for a one-off, its start day): that is the occurrence's identity everywhere (`forPeriod`, 6.5), so it is kept on purpose. Tests: `a day-before reminder …` in `planning_test.dart`.

### F11. Planner plans per reminder, not per item

- **Rule:** TX41 ("next occurrence per item").
- **Where:** [planning.dart](../packages/tend_domain/lib/src/planning.dart).
- **Scenario:** an item with several reminders can produce more notifications than TX41 allows. Read.
- **Fix:** check TX41's exact wording and limits; plan the next occurrence per item, then that occurrence's reminders.
- **Done:** the planner picks the item's next occurrence (the one its earliest reminder is for) and plans only that occurrence's reminders; later ones come with the top-up (TX41). Test: `TX41 only the next occurrence per item …` in `planning_test.dart`.

---

## 3. Smaller logic bugs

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
- **F17** ([custom_schedule_sheet.dart](../app/lib/ui/custom_schedule_sheet.dart) `Every(_every, _unit, widget.today)`). Rules: V1, V3; delivery "Editing appends a version only when what the item expects changed". "Every 2 weeks from 17 Nov": Edit, Custom, Use this, Save on 26 Nov adds a version and moves next dates from 1 Dec to 10 Dec. Confirmed. **Fix:** keep the existing anchor when n and unit are unchanged. **Done:** the sheet keeps the item's own `Every` (with its anchor) when n and unit are unchanged. Test: `F17 …` in app `app_test.dart`.
- **F18** ([feedback.dart](../app/lib/ui/feedback.dart), `markDoneOn` in the controller). An "every Monday" item: picking Tue 24 says "That day is before this started." Every refusal shows that text. Confirmed. **Fix:** return the reason from the controller and show the right message (for example "It wasn't due that day"). **Done:** `whyNotLoggedOn` gives the reason (not yet, before it started, not due that day). Tests in app `features_test.dart`.
- **F19** ([presets.dart](../packages/tend_domain/lib/src/presets.dart)). Worked example 16 uses distinct days; UX 3.4 lists the gym as a check. Two taps on Monday count 2 of 3. Read. **Fix:** match UX 3.4 and section 16 (check measure, quota counted on distinct days). **Done:** the gym preset counts `distinctDays`. The add/edit screen kept rebuilding quota tracks from the count alone, which dropped that on edit; it now keeps the loaded track when the count is unchanged. Ordinary "N times a week" items still sum (S2). Tests: `G2 the gym preset counts days, not taps`, and the rename test in `app_test.dart`.
- **F20** ([views.dart](../packages/tend_domain/lib/src/views.dart) `_nextDue` takes `pauses` but never uses them; sort uses the newest open period). Rule: DV2. Under an open-ended pause, Everything shows "next due 8 Nov", inside the pause. Confirmed. **Fix:** a paused item shows "Paused" (or the first due date after a dated pause) and overdue items sort by the oldest overdue period. **Done:** next dates skip days in a pause and an open-ended pause shows none; Everything sorts overdue items by their oldest overdue date. Tests: `DV2 F20 …` in `views_test.dart`.

---

## 4. Gaps against the spec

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

## 5. Smaller issues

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

- **N1** [import_screen.dart](../app/lib/ui/import_screen.dart): add `if (!mounted) return;` after each await. **Done:** a `mounted` check after each await on the import screen.
- **N2** [feedback.dart](../app/lib/ui/feedback.dart), [today_screen.dart](../app/lib/ui/today_screen.dart): whole numbers only for "times", a sane upper bound, and a message for unreadable text. **Done:** the amount sheet explains what is wrong: not a number, not more than 0, whole numbers only for counts, more than 100,000. A decimal comma is accepted. Tests: `amount_test.dart`.
- **N3** [main.dart](../app/lib/main.dart), [controller.dart](../app/lib/state/controller.dart): re-read the zone on resume; resolve the row's period at tap time, not from the last build. **Done:** coming back to the app reads the device zone again (`setTimezone`); Done and skip re-read a view built before the day turned, keeping the row's period only if still open. Tests: `N3 …` in app `controller_test.dart`.
- **N4** [item_detail_screen.dart](../app/lib/ui/item_detail_screen.dart): start the grid and labels from the week-start setting. **Done:** the grid starts on the week-start day, with labels in that order. Test: `N4 …` in `app_test.dart`.
- **N5** Either keep archived items reachable (an "Archived" filter in Everything with Restore), or change the copy. **Done:** archived items appear under Everything's Archived filter and their page offers Restore (done with G5).
- **N6** [sentence.dart](../packages/tend_domain/lib/src/sentence.dart): "Just once, by Tue 1 Dec"; "Every year on 14 Mar"; "Every 2 months on the 31st". **Done:** "Every year on 14 Mar", "Every 2 months on the 31st"; the one-off part came with G1. Tests in `views_test.dart`.
- **N7** [typed_schedule.dart](../app/lib/ui/typed_schedule.dart): map "daily" to `Every(1, day)`. **Done:** typed "daily" and the "Every day" quick pick both store `Every(1, day)`, as the presets do. Opening Custom from "Every day" now starts on days.
- **N8** [migrations.dart](../packages/tend_data/lib/src/migrations.dart): pass the transaction handle to `DataMigration.run`. **Done:** `DataMigration.run` and `saveVersion` receive the transaction's `SqlRunner`; the store records the version through it. Test: `N8 …` in `schema_test.dart`.

---

## 6. For the owner to decide (docs disagree)

| ID  | Question                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                    | Status  |
| --- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------- |
| D1  | "Monthly expense report": worked example 16 says it is a task (one collapsed overdue row, no streak), but rule U2 makes a month-days schedule a habit. The Decided: task. U2 now judges calendar kinds by how often they recur (`approxRecurrenceDays`); tests `U2 calendar days are judged by how often they recur`. Follow-up (27 Nov): the person chooses what a miss does under More options ("If you miss one"), and each version stores it (new rule U6), so a later rule change never re-judges history; older data is filled in once on load or import. Now in the app: More options, "If you miss one".                                                                                                                            | Decided |
| D3  | A one-off (or task) whose fixed due date falls inside a pause is `skipped(pause)` under L2, so it disappears. For a chore that was a bug (F3); for a one-off, should it instead stay due after the pause ends, as a task never fails (TK2)? Decided: due again after the pause. New rule L2a; tests `a one-off due inside a pause (L2a)`. Follow-up (27 Nov): L2a now keys on the stored `onMiss` (U6), not the schedule kind, so a recurring task that waits also comes back, and a one-off set to fail is skipped as L2 says. New rule L2b: "While paused" chooses whether paused days count as late (default: they do not). Tests `a repeating task due inside a pause (L2a)` and `L2b …`. Now in the app: More options, "While paused". | Decided |
| D2  | Pause ends: tech spec 4.3 says the end is set once and resuming twice does nothing; domain spec L4 lets an end move earlier again. The code follows L4 (domain spec wins on behaviour); the tech spec needs a matching edit. Done: tech spec 4.2, 4.3, TX29, decision 9 and the 9.2 conflict table now say `to_date` only moves earlier. Left for the sync work: tech spec 4.3 says a later end is ignored, but the store rejects it with an L4 error; a synced pause row with a later end must be dropped quietly.                                                                                                                                                                                                                         | Decided |

---

## 7. Rules with no test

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

## 8. Rules with no test, found 30 Nov 2026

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
- v2 and later, or extensions: minimum version (MV2, MV4, MV7, MV8), checklists and subtasks (C2, C4, C5, TK3), dependencies and calendar blocks (TK4, TK7, CL1 to CL4), ratings (RT4), meters (UC1 to UC6), strength and consequences (H1 to H4, CQ1 to CQ3), routines (R1 to R8), goals (PG1 to PG6), timers (TM1 to TM6), small wins, year grid and weekly review (DV4 to DV6), gamification (GM1 to GM6, TX3).

## 9. Code quality sweep, 24 Dec 2026

A review of all three packages against the guiding principles (simple, configurable, extensible, modular, fast, intuitive; [tend-product.md](tend-product.md) section 3), aimed at the code itself: is it readable, modular and easy to find your way in. At the same time the lint rules were tightened in all three packages (strict casts, inference and raw types; `unawaited_futures`, `prefer_final_locals`, `directives_ordering`, `avoid_dynamic_calls` and others), and every resulting issue was fixed.

"Read" items were found by reading the code; each was checked against it. Effort: S under a day, M a few days, L a week or more.

### 9.1 Bugs found (fixed)

| ID  | Item                                                                                                                                                                                                                                    | Status |
| --- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------ |
| QS1 | The store checked new entries against default settings, not the saved ones, so an amount allowed by a raised limit (E4, X8) passed the domain and was then refused by the store. Test: `E4 the limit checked is the one the user saved` | Fixed  |
| QS2 | `saveSettings` with a changed week start copied five fields by hand and dropped the rest (reminders, the max amounts, any future setting). Test: `a week start change keeps every other change saved with it`                           | Fixed  |

### 9.2 Structure and modularity

| ID  | Item                                                                                                                                                                                                                                                                                                                                                                                                                                                          | Effort | Status |
| --- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------ | ------ |
| QS3 | **One table, one description.** A synced table's policy (append-only, LWW, pause), person column and order are spread over about 8 hand-kept lists in `store.dart`, `sync_engine.dart` and `fake_sync_server.dart`, and `TendBackup` is rebuilt field by field 6 times in the controller and in 6 places in `export.dart`. Add the policy to `Table` in `schema.dart`, one list of table bindings, and `TendBackup.copyWith`. A new table then needs one edit | M      | Open   |
| QS4 | **Item draft out of the add screen.** `_AddItemScreenState` (about 825 lines) builds tracks, policy and miss defaults, and `_MoreOptions` calls its parent's `setState` through an `ignore: invalid_use_of_protected_member`. Move the fields and rules into a pure `ItemDraft` with unit tests; the screen reads it                                                                                                                                          | M–L    | Open   |
| QS5 | **Split the large files along their seams.** `store.dart` (open, rebase merge, write rules, table writers, account move, purge, social reads), `controller.dart` (reads, write queue, day clock), `evaluate.dart` (profile, period, streak, lifecycle); long functions `buildToday`, `planReminders`, `importData`                                                                                                                                            | M      | Open   |
| QS6 | **Write depends on View.** `write.dart` imports `views.dart` for `mainTrack`, `currentVersion`, `displayDate`, which are model queries. Move them to the model files                                                                                                                                                                                                                                                                                          | S      | Open   |
| QS7 | **Schedule kinds are switched on in about 10 places**, several with `_ =>`, which turns off the sealed-class exhaustiveness check. Remove the wildcards, then move per-kind traits onto the `ScheduleRule` subclasses                                                                                                                                                                                                                                         | S–M    | Open   |
| QS8 | **Logic living in `ui/`.** `When`, `typed_schedule.dart`, `counting.dart`, `WeekGlance.of`, `_monthPercent`, `_nextWeekStart` (duplicates `weekStartOf`) are pure logic; reminder carry-over and the draft version are written in both the controller and the add screen. Move to the domain, with tests                                                                                                                                                      | M      | Open   |
| QS9 | **Folder layout in the app.** `lib/state/` mixes the controller, stores and Android services; `bench_main.dart` sits in `lib/`. Suggested: `state/`, `data/`, `platform/`, `social/`, `sync/`, `ui/{screens,kit}`                                                                                                                                                                                                                                             | S      | Open   |

### 9.3 Configurable (X8)

| ID   | Item                                                                                                                                                                                                                                                                                   | Effort | Status |
| ---- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------ | ------ |
| QS10 | Hard-coded preferences that should be settings: day-part times 08/13/19 and Today group bounds 12/17 (`slots.dart`), warn-before 7 days (`views.dart`, marked ASSUMED), reminder lead options −15/−60, snooze 60 min, undo window 5 s, grace choices {0, 1, 3}, default count target 8 | S–M    | Open   |
| QS11 | `remindersFor(defaultTime: '09:00')` repeats `UserSettings.defaultReminderTime` instead of reading it; defaults are written twice in `UserSettings` and `Policy` (constructor and `fromKeyValues`/`fromJson`). Use shared `static const` defaults                                      | S      | Open   |
| QS12 | English text built in the domain (`statusLine`, `reminderLine`, `sentence.dart`, am/pm in `slotLabel`) blocks other languages and a 24-hour clock. Return small values and render them in the app                                                                                      | M      | Open   |

### 9.4 Fast and smooth

| ID   | Item                                                                                                                                                                                                                                                                                                    | Effort | Status |
| ---- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------ | ------ |
| QS13 | Rebuilding an item's view costs O(periods × entries) over its whole history, with a second full pass when more than one period is overdue; the planner re-evaluates again. Bucket entries once per item, and add the pure-Dart 300 items / 50,000 entries benchmark the tech spec asks for (section 12) | M      | Open   |
| QS14 | App reads scan all entries per item (`_entriesOf`), and the view cache fingerprints with `jsonEncode` on every access. Keep an entries-by-item index and a cheaper fingerprint                                                                                                                          | S–M    | Open   |
| QS15 | Sync reset runs one outbox query per local row; load the outbox ids into a set once                                                                                                                                                                                                                     | S      | Open   |

### 9.5 Readability and consistency

| ID   | Item                                                                                                                                                                                                                                                                                                                                                             | Effort | Status |
| ---- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------ | ------ |
| QS16 | Four different rules for "the person did it" (`_lastDone`, `daysSinceLast`, `_doneToday`, `_isSession`), so "last done" and "days since" can disagree. One `countsAsDone(Entry)`                                                                                                                                                                                 | S      | Open   |
| QS17 | Entry rules E4 to E8 are written twice in the store (`_check` and `appendEntries`); purge and sync-forget delete an item's rows from different table lists, so a local purge leaves rows in `item_access`, `item_members`, `shared_entries` and others. One shared helper for each                                                                               | S      | Open   |
| QS18 | Design tokens bypassed: raw colours, font sizes, off-grid spacing and durations in several screens, despite `kit.dart` saying "never from raw values". Three step buttons, two sentence-word widgets, two hand-rolled undo snackbars, about 8 copies of month and weekday names. Add the missing tokens and a test that refuses raw values outside `tokens.dart` | S–M    | Open   |
| QS19 | Missing `copyWith` on `Entry`, `ItemVersion`, `Policy`, so fields are copied by hand (`correctEntry` lists all 25). Sync engine tuning numbers (rounds, backoff, retry) are buried in code; local-state keys and outbox rewriting are duplicated                                                                                                                 | S      | Open   |
| QS20 | Sync engine is not safe to re-enter on its own (the app's scheduler prevents it today); a pulled row that conflicts with a local append-only row is not logged as the tech spec (9.4) asks. TX12's exception list misses the entry rewrite on sync replace and in the device-id migration                                                                        | S      | Open   |

### 9.6 Kept on purpose

These were judged good and should stay: the pure, deterministic domain with injected clock, zones and ids; the append-only entry log with an explicit fold order; writes as `intent + context → rows` with validation in one place; schema-driven DDL that only adds; the outbox written in the same transaction; optimistic writes in the controller; spec rule IDs cited throughout the code.
