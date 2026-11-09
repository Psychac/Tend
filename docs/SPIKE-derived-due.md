# Spike: derive "what is due" instead of storing occurrences

Handoff note. Written 9 November 2026 so the work can be picked up cold. Branch: `spike/derived-due`
(branch from `main` once the places merge is committed; **do not merge the spike until the decision at the end**).

## Why this exists

The architecture audit ([ARCHITECTURE-AUDIT.md](ARCHITECTURE-AUDIT.md)) found that most of the accidental
complexity, and the biggest Phase 2 risk, comes from **storing occurrences**:

- Every device generates occurrences (`ensureOccurrences`, `reconcileSchedules`) with random UUIDs, so two
  synced devices will each create "Monday's" row (finding B1).
- `reconcileSchedules` rewrites shared rows (marking `missed`), so devices make competing edits (B2).
- Around the stored rows sits a lot of machinery: bounded generation, a horizon and cap, missed-consolidation,
  seven statuses, and "fold later items" logic on the Dashboard.

The idea (from the owner, 8 Nov 2026): the whole app is **things and tasks, plus rules for scheduling and
tracking them**. So store only what a person did, and compute the rest.

## The proposal

Store, append-only:

- **Completions** (already append-only; `completion_voids` already handle corrections).
- **Overrides**, one small row per person's decision about a due date: `snooze`, `skip`, `cancel`, `move`,
  each keyed by `(activity_id, due_on)`.
- **Readings** (measurements), as today.

Compute on read, from the schedule rule + last completion + latest reading + overrides:

- The next due date(s) for each activity (calendar, fixed interval, completion interval, usage).
- Overdue / due today / upcoming, the Calendar, reminders, Insights' "on time" figure.

No generation, no reconcile, no stored `pending`/`missed`, no duplicate rows across devices. A completion
refers to `(activity_id, planned_for)` rather than an occurrence id.

## What to build in the spike (time-box: about two days)

Scope on purpose: **calendar and completion-interval schedules only.** Leave usage, condition and event
schedules as they are, behind the existing code, so the spike answers one question cheaply.

1. A pure function in `packages/domain/src/scheduling/` such as
   `dueDates(schedule, { today, lastCompletion, overrides, horizonDays })`, deterministic and bounded.
   Property tests: same inputs give the same output; feeding it its own output changes nothing;
   a completion or a skip moves the next date exactly as the stored version does today.
2. A **differential test**: run the existing stored-occurrence flow and the derived flow over the same
   scripted histories (complete early/late, skip, snooze, move, long absence, pause/resume, DST, month ends)
   and assert both report the same Dashboard and Calendar.
3. A derived `getDashboard` for those two strategy kinds behind a flag, not wired into the UI.
4. A written result in this file: lines of code removed or avoidable, tests that fall away, tests that
   needed a new idea, and what the differential test found.

## What would decide it

Adopt if **all** hold; otherwise keep stored occurrences and do G-52's smaller fix (deterministic ids from
schedule id + due date, and decide whether `missed` is stored):

- The differential test passes on the scripted histories, or its differences are bugs in the old code that
  the owner agrees are bugs.
- The derived path removes most of `occurrences.ts`, `generation.ts` and the reconcile code for those
  strategies, not just moves it.
- Usage, condition and event schedules have a believable derived form (write it down even if not built):
  - usage: due when `current reading - reading at last service >= every` (already nearly derived today);
  - condition: due when a reading crossed the threshold after the last completion;
  - event: due `delay` days after the other activity's latest completion, unless already completed since.

## Known costs and risks

- Rewrites `occurrences.ts`, `generation.ts`, `schedules.ts` (reconcile), `queries.ts` (`getDashboard`,
  `listActivities`), `calendar.ts`, `reminders.ts` (delivery key uses an occurrence id), `insights.ts`,
  History's skipped/missed entries; a large share of the 163 application tests.
- Reminder deliveries and completions are keyed on `occurrence_id`. They would move to `(activity_id,
due_on)`. That changes the schema and the backup format (version 4 today). Pre-launch there is no data to migrate (ADR 0001, "Before the first release"), so it is a schema change plus clearing local data.
- "Missed" becomes a display state (an overdue date passed over), not a stored fact. G-11 stored it on
  purpose; the owner should rule on that (this is G-52's decision).
- History used to show skipped/cancelled occurrences as rows; they would come from override rows.

## Where things are (for a fresh start)

- Spec: `docs/Tend.md` is the authority; do not change it to fit the code. Sections that matter: 6.3-6.5
  (statuses, strategies, policies: "bounded and idempotent"), 7.6 (conflict policy), 8.2 (append-only history).
- Occurrence lifecycle: `packages/domain/src/entities/occurrence.ts` (`transitionOccurrence`, `classifyOccurrence`),
  `packages/domain/src/scheduling/` (`missingDueDates`, `consolidateMissed`, `effectiveDueOn`).
- Use cases: `packages/application/src/occurrences.ts`, `generation.ts`, `schedules.ts`, `queries.ts`.
- Tests that pin current behaviour: `packages/domain/src/scheduling/scheduling.test.ts`, `zone-time.test.ts`,
  `packages/application/src/use-cases.test.ts`, `log-completion.test.ts`, `corrections.test.ts`.
- Gates: `pnpm lint`, `pnpm typecheck`, `pnpm test`, `pnpm test:e2e` (builds, then drives real Chromium).
  `format:check` fails on two pre-existing files (G-47). Component tests can time out under load and pass alone (G-47).
- Conventions: the owner marks gaps done and commits on request; keep GAPS.md honest (verify claims before writing).

## Status

| Date       | State                                                                                                                                  |
| ---------- | -------------------------------------------------------------------------------------------------------------------------------------- |
| 2026-11-09 | Places merge ([ADR 0003](decisions/0003-places-are-assets.md)) done first; its migration code was then removed (pre-launch, no users). |
| 2026-11-09 | **Spike run** on `spike/derived-due`. Result below.                                                                                    |

## Result (2026-11-09)

**What was built** (all on this branch, none of it used by the app yet):

- `packages/domain/src/scheduling/derive.ts` (110 lines): `deriveDue`, a pure function for calendar,
  fixed-interval and completion-interval schedules; plus `sequenceDatesBetween` in `generate.ts` (25 lines).
- `derive.test.ts` (8 tests): deterministic; same answer whatever order records merge in; cannot duplicate a
  date; folds a pile of misses into one overdue item; no back-fill after resume; nothing while paused; end
  date; a changed rule applies at once.
- `packages/application/src/derived-due.differential.test.ts` (15 tests): 12 scripted histories run through the
  real stored flow and `deriveDue`, compared **every simulated day** by effective due date. Histories: on time,
  late, early, backdated, skip, cancel, snooze, never touched, app closed three weeks, Mon/Thu, daily, monthly on
  the 31st, fixed interval, "after I complete it" (done late, skipped, logged, cancelled, snoozed), a zone behind UTC.

**What the differential test found.** The 12 histories match, day for day. Three differences are pinned as
explicit tests:

1. **A stored bug (new, real).** Move an item, and the next reconcile finds the _original_ date missing and
   generates it again, so the week shows twice. A move overwrites `dueOn`, and generation keys on `dueOn`.
   Derived cannot do this: a move is an override on the rule date. Logged as **G-57**; worth fixing on `main`
   whatever is decided here.
2. **Answering a later date.** Complete this week while last week is still owed: stored keeps last week overdue
   until it is acted on; derived treats answering a date as answering everything before it. Same for daily.
   This is a rule, not a bug: **needs an owner ruling** (which behaviour is intended).
3. A move is recorded differently (stored overwrites the due date; derived keeps the rule date and where it moved
   to). The date a person sees is identical, so the test compares effective dates.

**What the spike changed in the proposal.**

- "Store only what a person did" is not quite enough. Derived needs a **baseline date** per schedule (its
  creation, or the resume date after a pause); without it a schedule would owe every date since its start. That
  is one small stored field, not occurrences. It also replaces the stored "pause/resume never back-fills" rule.
- Derived is **more correct after a long absence**: the stored flow only knows dates it generated while the app
  was open (a 30-day window), so an absence longer than that silently loses dates. Derived reports them all.
- Moves must key on the rule date and completions must record the **rule date** they answered (`planned_for`),
  not the moved date. That changes what "planned versus actual" means after a move.

**Against the criteria above.**

| Criterion                                                | Result                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                          |
| -------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Differential test passes, or differences are agreed bugs | Met with three pinned differences: one stored bug (1), one rule needing your ruling (2), one representation detail (3)                                                                                                                                                                                                                                                                                                                                                                                                                                          |
| Removes most of the occurrence code, not just moves it   | **Not demonstrated.** Nothing was deleted, because the app still uses the stored flow. Estimate: about 250 to 300 lines of production code exist only to create and maintain stored occurrences for these strategies (`ensureOccurrences` for them, `consolidateMissed`, `planScheduleChange`, `reconcileSchedules`, the supersede flow in `editing.ts`, and the fold-later logic in `getDashboard`), against 135 lines added. The 7 occurrence statuses and the reminder, History and Insights code that read them would also change, which is the larger cost |
| Usage, condition, event have a believable derived form   | Written down, **not built**: usage is already nearly derived (due when current reading minus the reading at last service reaches `every`); condition is due when some reading after the last completion crossed the threshold (met, and the previous reading was not); event is due `delay` days after the other activity's latest completion unless this activity has been completed since                                                                                                                                                                     |

**Recommendation.** Adopt it for the date-based strategies, in this order, once you rule on point 2:

1. ~~Fix the move bug on `main` (G-57)~~ Done in 4d1d260 (occurrences keep `ruleDueOn`); merged into this branch.
2. ~~Rule on point 2~~ **Ruled 9 Nov 2026:** answering a later date clears earlier owed ones (derived behaviour; they stay in History as missed). A per-activity "must do every time" setting may keep the strict behaviour later (bills, renewals); build it only when a real need appears.
3. Then do the migration pre-launch, which is cheap now: add overrides and a schedule baseline, key reminder
   deliveries and completions on `(activity_id, due_on)`, drop stored `pending`/`missed`, derive Dashboard,
   Calendar and reminders. Pre-launch there is no data to convert (ADR 0001, "Before the first release").
4. Keep stored occurrences only if you decide you want an explicit per-date record for gamification later; it
   can be derived from completions and overrides just as well (spec 12.1).

**Not done by the spike:** override persistence and its sync behaviour, reminders, Insights, History and
Calendar on the derived path, and any UI change. Estimated at one to two weeks for the full move.

## Adopted (2026-11-09)

The owner ruled on point 2 and asked for derived due dates to be built. It is done for calendar, fixed-interval
and after-completion schedules, on this branch: see [ADR 0004](decisions/0004-derived-due-dates.md). The differential
test was removed once the stored flow it compared against was gone; `derive.test.ts` and `derived-due.test.ts` now
cover the behaviour. Usage, condition and event schedules were left stored.
