# Tend delivery plan and status

What ships when, how each stage is judged, and where we are. Update this file whenever something moves.

- Scope and reasons: [tend-product.md](tend-product.md). Behaviour: [tend-domain-spec.md](tend-domain-spec.md). Build details: [tend-tech-spec.md](tend-tech-spec.md). Screens: [tend-ux-spec.md](tend-ux-spec.md).

As of 19 Nov 2026, branch `feat/tend-v1-mobile`.

---

## 1. Stages

v1 is for two people, the owner and one friend, both on Android, installed as an APK. It ships in three stages, and **each stage must work before the next begins**. Sync is the heavy part, so it waits, and the easy sync case (Together) comes before the hard one (Shared).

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

**Build order:** 1. Stack spike. 2. v0.1. 3. Sync spike (two-phone sync, push, local-to-account move). 4. v0.2. 5. v0.3 (including the offline double-completion test). 6. Review. Spike definitions are in tech spec section 8.

## 2. Stage gates

Pass or fail per stage.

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

- `packages/tend_domain`: pure Dart, no Flutter. 74 tests on the earlier model, plus 531 on the v3 rebuild.
- The v3 rebuild lives beside the old model in `lib/src/v3/`, exported as `package:tend_domain/v3.dart`. The app still uses the old model until stage G. Rebuild stages (each is one commit): **A** model and codecs (done), **B** validate and measure (done), **C** scheduling (done), **D** evaluation (done), **E** views and writes (done), **F** reminders and export (done), **G** switch the app over and delete the old model. Habit strength (7.5 to 7.6) is deferred; its policy fields are carried.
- `packages/tend_data`: the v0.1 local schema (step 1 below), declared once as a PowerSync `Schema`, with a plain-SQLite DDL generator so `dart test` runs it against real SQLite here. 73 tests. No repositories or PowerSync database yet.
- `app/`: the Flutter app. 17 widget tests.
- The old TypeScript packages and `apps/web` are untouched on this branch and are not part of v1.

**Verification so far:** `dart test`, `flutter test`, `flutter analyze` and `flutter build web` all pass. The app has been run in Chrome by the owner (served with `flutter run -d web-server`, since the company browser policy blocks `-d chrome`). It has not been run on an Android device.

### Important: the built domain predates the new spec

The code below implements the **earlier v1 model** (windows, `windowKey`, one schedule per item, no versions). The new domain spec (v3) replaces that model. Work order:

1. ~~Build the v1 subset of the database schema defined in [tend-tech-spec.md](tend-tech-spec.md) section 4.~~ **Done** in `packages/tend_data` (14 tables; v2, v0.2 and extension tables left out). Not enforced there, by design (TX17): foreign keys, unique `idempotency_key`, append-only and set-once rules. The repositories must enforce them.
2. Rebuild `tend_domain` to the spec and port tests by rule ID; keep the existing tests where the rule is unchanged.
3. Adapt `TendController` and the screens.

Everything listed as **Done** is therefore _behaviourally useful reference_, not final.

### Done

**Domain (`tend_domain`, earlier model)**

- Item, Schedule (interval, weekdays, per-period, none), Measure (check, count), Fact, Pause.
- Windows for every schedule kind using the item's time zone for day boundaries. Old zone names such as `Asia/Calcutta` resolve; unknown zones fall back to UTC.
- Outcomes: done, skipped, paused, missed, open. Grace days, open-ended pauses, count targets, per-period distinct days.
- Undo is a new fact and only cancels the undoer's own fact. Facts are never edited.
- Never-miss-twice streaks (current and best); streaks only for frequent items.
- Today list: Overdue, Morning, Afternoon, Evening, Anytime; one entry per item, or per open slot for items due several times a day.
- Time of day: items have `slots`; daily and weekday items can have several, each its own window; streaks count days.
- Everything list sorted by next due, no-schedule items last.
- Plain-words schedule sentences, relative dates, one status line per item type, next-dates preview.
- All 20 presets (one file), with filtering.
- JSON export and import: versioned, valid with zero items, round-trips.
- Determinism test: fact order does not change results.

**App (`app/`)**

- Today, Everything and You tabs, with "+" on the first two.
- Today: groups, one-tap done, undo toast (about 5 seconds, no confirm dialogs), count items add one per tap, long-press amount entry, row menu with Skip, Pause and Open, "All done for today" state, first-run preset chips.
- Everything: list by next due, search.
- Item detail: schedule sentence, status line, next 5 dates, 4-week grid for frequent items, best streak, Edit, Pause or Resume, Archive with undo.
- Add and edit: name field, preset chips that filter as you type, exactly 3 schedule suggestions plus Custom, live next-dates preview, a visible Time of day row, Save. More options holds count target and unit, and grace days.
- Custom schedule sheet: Every N units (fixed dates or from when last done), On days, N times a week or month, Just log.
- You: item count, export (copies JSON to the clipboard), About.
- Data persists between sessions (shared preferences, behind a `TendStore` interface). Screens refresh when the date changes or the app resumes.
- Groundwork: ids are UUIDs generated on the device and every item carries `createdBy`.

**Docs and repo**

- Old web-app docs live in `docs/archive/web-pwa/`, marked superseded.
- The docs set is now: product, domain spec, tech spec, UX spec, delivery (this file), plus `reference/` and `archive/`.
- `.prettierignore` skips the Flutter and Dart folders.

### Pending for v0.1

**Needs Android (do on the home PC)**

- Stack spike (tech spec section 8): domain runs on a phone; PowerSync works local-only; a reminder fires with the app killed and its Done button records an entry; a home-screen widget shows Today (Should).
- Reminders: local notifications with a Done action and a tap-to-open target; permission when the first reminder is set; reschedule after changes; one notification per open slot. Slots are saved; nothing fires yet.
- Real storage: replace `PrefsStore` with the PowerSync SQLite implementation behind `TendStore`.
- Build and install the APK, plus the one-page install guide.

**Can be done here (not started)**

- Rebuild the domain to the v3 spec (see above). This takes priority over the items below, which may change with it.
- Haptic and a small tick animation on done.
- Edit in the Today row menu.
- Settings in You: notifications, default grace, week start, day start.
- Export as a saved file, and an Import screen.
- Corrections such as "I did it yesterday" (the domain supports it; no UI). With the new model this becomes `forPeriod` and `occurredOn`.
- Typed schedules echoed back as the sentence (a Should).
- The Custom editor is stepper and chip controls, not the "tappable sentence". Decide whether to change it.
- Recent 4-week grid is shown only for frequent items and not for count progress. Check after real use.
- Single config value for the Supabase and PowerSync addresses (not needed until v0.2).
- Show a pause on Today, and a way to pause with an end date (pauses are open-ended today).

**Process**

- Dart checks are not in the pre-push hook or any CI.
- The branch is local only; it has not been pushed, so the home PC cannot pull it yet.

### Assumptions made that the owner has not confirmed

- A window that is already met counts as done even while it is still open (for example 3 of 3 weekly sessions on day 4).
- "From when I last did it" items get a nominal window end of one interval after the due date, so a long-undone item eventually becomes missed and the cadence continues.
- A fixed-date item stays due, and shows under "Needs attention", from its due date until the day before the next one, unless done.
- "Today" uses the device time zone; each item keeps its own zone for its day boundaries.
- Presets and default grace days are as in UX spec 3.4 and domain spec P1.

### Stage gate for v0.1

Not started. See section 2. It cannot begin until reminders and real storage are on a phone.

### Suggested order from here

1. Here: derive the schema, rebuild the domain to the spec, adapt screens, then haptic and tick, settings, file export and import, corrections UI.
2. Home PC: install the Android toolchain, run the stack spike, then build reminders and PowerSync storage.
3. First install on the friend's phone; start the 2-week trial.
