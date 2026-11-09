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

| Date       | State                                                                                                                                                                                     |
| ---------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 2026-11-09 | Not started. Places merge ([ADR 0003](decisions/0003-places-are-assets.md)) done first so this branches from a simpler model; its migration code was then removed (pre-launch, no users). |

Update this table as you go, and write the result under a new heading when the spike ends.
