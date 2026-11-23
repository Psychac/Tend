> **Superseded on 19 Nov 2026** by [tend-domain-spec.md](../tend-domain-spec.md), which was built from the competitor research. Nothing here is the authority. Kept for reference only.

# Tend logical model (proposal v2)

Status: **proposal, not yet the authority.** Once approved, sections 4 and 5 of `tend-mvp.md` are replaced by this file's content and the Dart domain is rebuilt to match. Nothing in code follows this yet.

Why a rebuild: the first model grew one schedule type at a time (interval, weekdays, per-period, none), then count, then slots. Each was patched onto the last, and the seams show. See "What this fixes" at the end.

## 1. The idea in one paragraph

An **item** has a **plan** that says when its **cycles** open and what each cycle needs (its **expectations**). The person's actions are **facts**, written once and never edited. Everything else (what is due, done, missed, the streak, the status line) is **derived** from plan plus facts plus today's date. Nothing derived is ever stored.

```
Item ── has ──> Plan(s)  ── generates ──> Cycles ── split into ──> Expectations
  │                                                                     ▲
  └── has ──> Facts (done / skip / undo) ── are matched to ─────────────┘
```

Plain-words test: "Take meds, every day, morning and evening" is one item, one plan, a one-day cycle each day, two expectations per cycle. "Pay electricity, monthly on the 28th" is one plan, a one-month cycle, one expectation. "Gym 3 times a week" is a one-week cycle with one expectation that needs 3 days. "Call the dentist by Friday" is a one-off: one cycle, due Friday.

## 2. Definitions

### 2.1 Item

```
Item {
  id, name, timezone, createdBy, createdAt, archivedAt?, presetId?
  mode            // solo | together | shared (solo only in v0.1)
  plans: [Plan]   // append-only, ordered by `from`; at least one
}
```

An item holds identity only. How it repeats lives in plans, so changing it never rewrites history (section 2.3).

### 2.2 Plan

```
Plan {
  from: LocalDate        // first day this plan applies
  recurrence: Recurrence // when cycles open
  target: Target         // what one cycle needs
  measure: Measure       // check, or an amount
  graceDays?: int        // override; default in 4.3
}
```

**Recurrence** answers _when does a cycle open?_ Exactly five kinds:

| Kind                      | Meaning                                           | Cycles                                                                                                             |
| ------------------------- | ------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------ |
| `Every(n, unit, anchor)`  | every n days, weeks, months, years on fixed dates | cycle k starts at anchor + k·n units, ends the day before the next                                                 |
| `OnDays(set of weekdays)` | e.g. Mon, Thu                                     | each matching day is a one-day cycle                                                                               |
| `Rolling(n, unit)`        | n units after I last did it                       | cycle 0 starts at `from`; cycle k+1 starts n units after cycle k was completed, or at the end of k if it never was |
| `Once(dueOn?)`            | one-off task                                      | a single cycle from `from`; due on `dueOn`, or no due date ("someday")                                             |
| `Never`                   | just log it when it happens                       | no cycles, never due, never missed                                                                                 |

"Daily" is `Every(1, day)`. "3 times a week" is `Every(1, week)` with a `Times(3)` target, anchored on a Monday. There is no separate per-period kind.

**Target** answers _what does one cycle need?_ Exactly three kinds:

| Kind                         | Meaning                                                                  | Expectations per cycle |
| ---------------------------- | ------------------------------------------------------------------------ | ---------------------- |
| `Once(at?)`                  | one completion (default). `at` is an optional time of day on the due day | 1                      |
| `Times(n)`                   | n completions on n different days ("3 times a week")                     | 1, needing n days      |
| `AtTimes([slot, slot, ...])` | one completion at each time of day ("morning and evening")               | one per slot           |

A **slot** is `morning`, `afternoon`, `evening` or a clock time `HH:mm`. Morning, afternoon and evening stand for 08:00, 13:00 and 19:00 when a clock time is needed.

**Measure** is `Check` (default) or `Amount(total, unit)` ("8 glasses").

### 2.3 Why plans are a list

Editing an item appends a plan that applies **from a date** (today by default). Cycles that started before that date keep the old plan. Changing "daily" to "weekly" tomorrow does not turn last month into weekly windows, change old streaks, or orphan old facts. The first model derived everything from the current schedule, so any edit silently rewrote history.

### 2.4 Validity (enforced by one function, used by the UI and the importer)

- `AtTimes` needs at least 2 slots, and only with a one-day cycle: `OnDays`, or `Every(1, day)`. One slot is just `Once(at)`.
- `Times(n)` needs `n >= 2`, only with a cycle longer than one day, and `n` at most the cycle's days. `Times(1)` is `Once`.
- `Times(n)` cannot be combined with `Amount`. `AtTimes` with `Amount` means each slot needs the full amount.
- `Once` recurrence only allows `Once` target and no `Amount` of a repeating kind (an amount is fine).
- `Never` allows only `Once` target and `Check`.
- `Rolling` allows only `Once` target.

The UI never offers an invalid combination, and never silently drops a choice. Changing the recurrence to one that cannot hold the current target resets the target and says so.

### 2.5 Facts

```
Fact {
  id, itemId, userId
  kind     // done | skip | undo
  cycle    // ordinal of the cycle it is about (0, 1, 2 ...); null for Never
  slot?    // which slot, for AtTimes; null otherwise
  on       // LocalDate the thing happened, in the item's zone
  amount?  // for Amount measures
  at       // UTC instant it was recorded
  tz
  undoes?  // for undo: id of the fact it cancels, same user only
}
```

- `cycle` is an **ordinal**, not a date. It stays valid when plans change and when a Rolling cycle's start moves.
- `on` is separate from `at`, so "I did it yesterday" is a new fact with yesterday's `on`. Facts are never edited.
- The app attaches a new fact to the earliest actionable cycle by default. From item detail the person can log against the next cycle ("done early").

## 3. Derivation (pure functions, deterministic, unit-tested)

```
effective(facts)                 -> facts minus undone ones
cycles(item, until)              -> [Cycle { ordinal, plan, opens, due, ends }]
expectations(cycle)              -> [Expectation { cycle, slot? , needs, amount? }]
outcome(expectation, today)      -> done | skipped | paused | missed | open | upcoming
cycleOutcome(cycle, today)       -> done | partial | missed | skipped | paused | open | upcoming
streak(item, today)              -> { current, best }
```

### 3.1 Cycle dates

- `opens` is the first day the cycle can be acted on. `ends` is its last day.
- `due` is the day it is expected: the start for chore-like cycles (`Every` with `Once`, `Rolling`, `OnDays`), the end for `Times(n)`, `dueOn` for `Once`, and the day itself for `AtTimes`.
- A cycle is **overdue** when it is open, not met, and `due` is before today.
- Month arithmetic keeps the anchor day and clamps to month end (31 Jan, 28 Feb, 31 Mar).

### 3.2 Expectation outcome

Using only effective facts for that cycle (and slot):

- **done**: `Once`: at least one done fact. `Times(n)`: done facts on at least n distinct `on` days. With `Amount`, the summed amount must also reach the total.
- **skipped**: a skip fact and not done. Neutral.
- **paused**: a pause covers the cycle's last day. Neutral. (Pause and resume mid-cycle does not excuse the cycle.)
- **missed**: not done, and today is after `ends + grace`.
- **open**: opened, not met, not past grace. **upcoming**: not yet opened.
- **`Once` recurrence never becomes missed.** It stays open and overdue until done, skipped or archived. No guilt.

### 3.3 Cycle outcome and streaks

- **done**: every expectation done. **partial**: some done, some missed. **missed**: none done and at least one missed. **skipped / paused**: all expectations neutral.
- A streak counts **cycles**, not expectations, so "morning and evening" is one day.
- **done** adds one. **partial** adds nothing and does not count as a miss. **missed** counts toward never-miss-twice: one miss keeps the streak, two in a row end it. Neutral cycles are ignored.
- Streaks show only for items expected at least weekly.

### 3.4 Grace default

`graceDays` default: 0 for one-day cycles, 1 for cycles of 7 to 27 days, 3 for 28 days or more. A `Rolling` cycle's length is its n units. Overridable per plan under More options.

### 3.5 Today, Everything, status line

- **Today**: every open expectation whose cycle has opened, one row each. Overdue on top, then Morning, Afternoon, Evening (by slot or `at`; before 12:00, 12:00 to 16:59, 17:00 on), then Anytime. A one-off shows from its `from` date, or from its due date if it has one within 7 days (default, adjustable).
- **Everything**: active items by next due. `Never` items last, by latest log. Done one-offs leave Everything and appear under a "Done" filter.
- **Status line** (one per row): count and amount "3 of 8 glasses", times "2 of 3 this week", streak for frequent items, "Next: Sun 23 Nov · last done 12 Oct" for infrequent, "Last: 4 days ago" for `Never`, "Due Fri" or "Overdue" for one-offs. An `AtTimes` row starts with its slot.

## 4. Reminders

One reminder per open expectation, at its slot time (or `at`, or none). Done acts on that expectation. Rescheduled after any change to plans, facts or pauses.

## 5. Sharing (v0.2 and v0.3 compatibility, no new code in v0.1)

- **Together**: two items, one per person, each with its own plan and facts, linked by a pairing. Nothing in this model changes.
- **Shared**: one item, facts from several users. An expectation is met when any member's effective done fact meets it. Two offline completions of the same expectation both stay in history and count once, credited to the earlier `at`. `cycle` as an ordinal makes this deterministic.

## 6. Export and import

Export version 2: items (with plans), pauses, facts. Valid with zero items. Version 1 files (single schedule) import by converting each old item to one plan starting at its creation date, and each old fact's window date to a cycle ordinal. Nothing has shipped, so this is a small convenience, not a promise.

## 7. What this fixes

| Problem in v1                                                                              | In this model                                                                                      |
| ------------------------------------------------------------------------------------------ | -------------------------------------------------------------------------------------------------- |
| Schedule mixed "when", "how many" and "what time"                                          | Recurrence, Target, Measure, and slots on the target                                               |
| Per-period, count and slots were three separate mechanisms                                 | One Target and one Measure; invalid combinations are rejected, not patched                         |
| Slots needed `allowsManySlots`, silent truncation, and a "null slot means first slot" rule | `AtTimes` is only valid where it makes sense; `Once(at)` covers the single-time case; no fallbacks |
| `dayResults` existed only to undo the slot split                                           | A cycle is the unit of streaks; expectations live inside it                                        |
| No one-off tasks                                                                           | `Once(dueOn?)`                                                                                     |
| Editing a schedule rewrote history                                                         | Plans are append-only and apply from a date                                                        |
| `windowKey` was a date that moved for "from when I last did it"                            | Facts reference a cycle ordinal                                                                    |
| First cycle depended on the item's creation time                                           | First cycle starts at the plan's `from`                                                            |
| Pause covered a cycle only if fully inside it                                              | A pause covering the cycle's last day makes it neutral                                             |

## 8. Decisions I made that you may want to change

1. **A partial day does not add to the streak and does not count as a miss.** Alternative: a partial day counts as done.
2. **A pause covering the cycle's last day excuses it.** Alternative: any overlap, or full cover.
3. **One-offs are in v0.1.** They need no extra screens beyond a "Just once" quick pick and an optional due date.
4. **Early completion is explicit** (item detail, "Done early"), not automatic.
5. **Plans apply from a date, default today.** Editing never asks "from when?"; a later "change from…" option can come in v0.2.
6. **No migration of real data**, since v0.1 has not shipped.

## 9. Rebuild plan

1. Replace `model.dart`, `derive.dart`, `due.dart`, `slots.dart`, `export.dart`, `sentence.dart` and `presets.dart` in `tend_domain` with this model. Port the existing test intent; add tests for each section 3 rule, plan changes mid-history, one-offs, Rolling ordinals, and determinism.
2. Adapt `TendController` and the screens: the add screen gets a "Just once" pick and due date, the Time of day row maps to `Once(at)` or `AtTimes`, Today uses expectations.
3. Fold this file into `tend-mvp.md` sections 4 and 5, update `tend-v0.1-status.md`, and delete this proposal marker.
