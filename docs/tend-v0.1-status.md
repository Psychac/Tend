# Tend v0.1 (Solo): status

As of 17 Nov 2026, branch `feat/tend-v1-mobile`. Scope and rules are in `tend-mvp.md`; this file tracks progress against it. Update it whenever something moves.

**Stack:** Flutter (Dart). Chosen over Expo on 17 Nov 2026 (see the decisions log in `tend-full-scope.md`).

**Where things are**

- `packages/tend_domain`: pure Dart, no Flutter. 74 tests.
- `app/`: the Flutter app. 17 widget tests.
- The old TypeScript packages and `apps/web` are untouched on this branch. They are the behaviour reference and are not part of v1.

**Verification so far:** `dart test`, `flutter test`, `flutter analyze` and `flutter build web` all pass. The app has been run in Chrome by the owner (served with `flutter run -d web-server`, since the company browser policy blocks `-d chrome`). It has not been run on an Android device.

## Done

### Domain (`tend_domain`)

- Item, Schedule (interval, weekdays, per-period, none), Measure (check, count), Fact, Pause.
- Windows for every schedule kind, using the item's time zone for day boundaries. Old zone names such as `Asia/Calcutta` resolve; unknown zones fall back to UTC.
- Outcomes: done, skipped, paused, missed, open. Grace days, open-ended pauses, count targets, per-period distinct days.
- Undo is a new fact and only cancels the undoer's own fact. Facts are never edited.
- Never-miss-twice streaks (current and best). Streaks only for frequent items.
- Today list: Overdue, Morning, Afternoon, Evening, Anytime. One entry per item, or one per open slot for items due several times a day. Empty means all done.
- Time of day: items have `slots` (Morning, Afternoon, Evening or a specific time). Daily and weekday items can have several; each slot is its own window with its own done, skip and missed, and streaks count days. Older exports with a single reminder time import as one slot.
- Everything list: sorted by next due, no-schedule items last.
- Plain-words schedule sentences, relative dates, one status line per item type, next-dates preview.
- All 20 presets from the brief (one file), with filtering.
- JSON export and import: versioned, valid with zero items, round-trips.
- Determinism test: fact order does not change results.

### App (`app/`)

- Today, Everything and You tabs, with the "+" button on the first two.
- Today: groups, one-tap done, undo toast (about 5 seconds, no confirm dialogs), count items add one per tap, long-press amount entry, row menu with Skip, Pause and Open, "All done for today" state, first-run preset chips.
- Everything: list by next due, search.
- Item detail: schedule sentence, status line, next 5 dates, 4-week grid for frequent items, best streak, Edit, Pause or Resume, Archive with undo.
- Add and edit: name field, preset chips that filter as you type, exactly 3 schedule suggestions plus Custom, live next-dates preview, a visible Time of day row (Anytime, Morning, Afternoon, Evening, Specific time), Save. More options holds count target and unit, and grace days.
- Custom schedule sheet: Every N units (fixed dates or from when last done), On days, N times a week or month, Just log.
- You: item count, export (copies JSON to the clipboard), About.
- Data persists between sessions (shared preferences, behind a `TendStore` interface). The screens refresh when the date changes or the app resumes.
- Groundwork from section 9.1 of the brief: ids are UUIDs generated on the device, and every item carries `createdBy`.

### Docs

- Old web-app docs (`Tend.md`, `GAPS.md`, `BACKLOG.md`, `DESIGN.md`, the audits, the spike note and the decision records) moved to `docs/archive/web-pwa/` with a README marking them superseded. Their content is unchanged. `docs/README.md` says which docs are current and which wins.
- Root `README.md` now leads with the Flutter app; the old web-app instructions sit under a "Legacy" heading.
- `.prettierignore` skips the Flutter and Dart folders, so the repo-wide `format:check` is not tripped by generated files.

## Pending for v0.1

### Needs Android (do on the home PC)

- **Stack spike (gate before v0.1 is declared done):**
  1. Domain package runs inside the Flutter app on a phone. (Passes tests here; not yet on a device.)
  2. PowerSync works local-only on a phone.
  3. A reminder fires with the app killed, and its Done button records a completion.
  4. A home-screen widget shows Today (Should; must never block the stage).
- **Reminders (section 7 of the brief):** local notifications with a Done action and a tap-to-open target. Ask for permission when the first reminder is set. Reschedule after any change to items, facts or pauses. Schedule at most the next window per item. Each item's slots (time of day) are already saved; nothing fires yet. One notification per open slot.
- **Real storage:** replace `PrefsStore` with the PowerSync SQLite implementation behind the same `TendStore` interface.
- Build and install the APK, plus the one-page install guide.

### Can be done here (not started)

- Haptic and a small tick animation on done (Today rule in the brief).
- Edit in the Today row menu (it is currently only on the item detail screen).
- Settings in You: notifications, default grace, week start. The brief lists them; week start is fixed to Monday for now.
- Export as a saved file, and an Import screen. Export works but only copies to the clipboard.
- Corrections such as "I did it yesterday" (a new fact with the right window). The domain supports it; there is no UI.
- Typed schedules ("every 3 days", "3 times a week", "every Monday") echoed back as the sentence (a Should).
- The Custom editor is stepper and chip controls, not the brief's "tappable sentence". Decide whether to change it.
- Recent 4-week grid is shown only for frequent items, and not for count progress. Check against the brief after real use.
- Add a single config value for the Supabase and PowerSync addresses (section 9.1). It is not needed until v0.2.
- Show a pause on Today and add a way to pause with an end date (pauses are open-ended today).

### Process

- Dart checks are not in the pre-push hook or any CI yet. The existing hook only covers the TypeScript packages.
- Branch is local only. It has not been pushed, so the home PC cannot pull it yet.

## Assumptions made that the owner has not confirmed

- A window that is already met counts as done even while it is still open (for example 3 of 3 weekly sessions on day 4).
- "From when I last did it" items get a nominal window end of one interval after the due date, so a long-undone item eventually becomes missed and the cadence continues.
- A fixed-date item stays due, and shows under "Needs attention", from its due date until the day before the next one, unless done.
- "Today" uses the device time zone; each item keeps its own zone for its day boundaries.
- Presets and default grace days are as listed in the brief (marked ASSUMED there).

## Stage gate for v0.1 (from the brief)

Not started. Done when both people use it daily for 2 weeks, with no lost completions and 10 or more items each. This cannot begin until reminders and real storage are on a phone.

## Suggested order from here

1. Here: haptic and tick, row-menu Edit, settings, file export and import, corrections UI, typed schedules.
2. Home PC: install the Android toolchain, run the stack spike, then build reminders and PowerSync storage.
3. First install on the friend's phone; start the 2-week trial.
