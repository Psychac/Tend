# 0004 — Due dates follow from the rule, not from stored occurrences

Status: accepted and built for date-based schedules (spec amendment awaiting a ruling, see below) ·
Spec: §6.3 to §6.5, §7.6, §8.2 · Spike: [SPIKE-derived-due.md](../SPIKE-derived-due.md) ·
Audit: [ARCHITECTURE-AUDIT.md](../ARCHITECTURE-AUDIT.md), B1 and B2

## Context

Every device used to generate occurrence rows for a schedule (`ensureOccurrences`,
`reconcileSchedules`), each with a random id, and rewrite shared rows (marking them `missed`). With
sync, two devices would each create "Monday's" row and compete over its status. Around those rows
sat a horizon and cap, missed-consolidation, supersede-on-edit and seven stored statuses.

## Decision

1. **Calendar, fixed-interval and after-completion schedules store no occurrences.** What is due is
   worked out on read (`deriveDue`, `due.ts`) from the rule, the completions, the person's changes
   and the schedule's `baselineOn` (nothing before it is owed; set at creation, on resume, on
   restore from archive and when the rule changes).
2. **A person's decision about a date is a `DueChange`**: append-only, one small row per skip,
   cancel, snooze or move, keyed by `(activity, rule date)`. A later change to the same date wins.
   Table `due_changes`; backup format 5.
3. **A derived date's id is `<activityId>:<ruleDate>`**, the same on every device. A completion
   names the date it answered through that id (`occurrence_id`); `plannedFor` still holds the
   date it was due after any move, for timeliness.
4. **One-off dates and triggered work stay stored.** A dated one-off, and the occurrences made by
   usage, condition and event schedules, are not a function of a rule, so they remain
   `occurrences` rows. `listDue` merges both; screens do not care which.
5. **Answering a later date clears earlier ones that are owed** (owner ruling, 9 Nov 2026). They
   stay in History as `missed` and Insights still counts them. A later per-activity "must do every
   time" option may keep the strict behaviour; it is not built.
6. **`missed` is derived**, not stored: a rule date that passed with no completion, skip or cancel.

## Consequences

- No duplicate rows across devices; no writes on startup for rule schedules; nothing to supersede
  when a rule changes, so editing a schedule applies at once.
- Dropped for rule schedules: generation horizon and cap, `consolidateMissed`, supersede on edit
  and on archive, `keep_outstanding` (the form shows it only for usage schedules).
- A changed rule starts afresh: dates owed under the old rule are not carried over. Changing only
  the grace days keeps what is owed.
- `listDue`, `listEnded` and `listActivities`/`getHistory` need a `now`, because what is due and
  what was missed depend on it.
- Backup no longer checks that `occurrence_id` points at a row (it may name a derived date).
- Code size did not fall much (new `due.ts` roughly offsets the code removed); the gain is fewer
  moving parts and no cross-device conflicts, not fewer lines.

## Still open

- **Spec amendment, needs a ruling.** §6.3 to §6.5 describe stored occurrences, a generation
  horizon, stored `missed` and an explicit policy when a schedule changes. See G-59 in GAPS.md.
- Usage, condition and event schedules are still stored (G-50 and G-52 apply to them).
- Reminder deliveries still key on `occurrence_id`; for derived dates that id is stable, so this
  works, but the column could be renamed.
