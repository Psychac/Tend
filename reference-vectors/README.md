# Reference vectors

Shared test cases for Tend's rules (tech spec TX61). Each file is one case: definitions, entries and settings, the day it is evaluated on, and the results expected. `tend_domain` runs every file in `packages/tend_domain/test/vectors_test.dart`. Any other implementation of the rules, such as a server-side check, runs the same files and must produce the same results, so the two cannot drift apart.

## A vector

| Field    | What it holds                                                                                                                 |
| -------- | ----------------------------------------------------------------------------------------------------------------------------- |
| `id`     | The file name without `.json`                                                                                                 |
| `title`  | What the case shows, in plain words                                                                                           |
| `rules`  | The domain spec rule IDs it exercises                                                                                         |
| `user`   | Whose settings apply                                                                                                          |
| `today`  | The tracking date it is evaluated on                                                                                          |
| `from`   | The first date of the range evaluated                                                                                         |
| `to`     | The last date of the range                                                                                                    |
| `asOf`   | Optional. An instant: entries recorded after it are not known yet (E10). It applies to `periods` only                         |
| `data`   | The inputs, in the `data` block format of an export file (XP): `items`, `versions`, `entries`, `pauses`, `settings` and so on |
| `expect` | The results                                                                                                                   |

In `data`, a field left out of a row means null. Sections with no rows are left out. Every version has its `onMiss` and `trackStreak` written in (U6), so nothing depends on how a reader would fill them.

## Expected results

`expect.items` has one entry per item id:

- **`periods`**: every period in `from` to `to`, in date order. Each has `start`, `end` (left out when open-ended), `due`, `state`, `progress` and `target` (for the first required track), `ratio` (rounded to 4 places), `skipReason`, `overdue`, `daysLate`, `severity`, `creditedTo` (on a shared item, the member credited with a completed period, SY2), and `tracks`: every track's value for the period, optional tracks such as a rating included.
- **`doneCounts`**: shared items only. Completed periods in `from` to `to` per member (SO6), keys in order; a member with none is left out.
- **`view`**: what the item shows on `today`: `status` (the status line as a value: `kind` plus its fields, from `statusOf`; the app puts it into words), `current` (the start of the period in progress), `streak`, `nextDue`, `lastDone`, `daysSince`, `overdueCount`, `overdueSince`, `severity`, `done`, `dropped`, `choreStatus` and `unmatchedLogs`.

`expect.today` lists the rows on the Today screen in order: `item`, `slot`, `group`, `overdueCount`, `overdueSince`, `severity` and `status`.

Fields whose value is null are left out. Whole numbers are written without a decimal point. Dates are `YYYY-MM-DD`, instants ISO 8601 in UTC.

## Changing them

The cases are built in `packages/tend_domain/test/vectors/scenarios.dart`. To add or change one, edit that file and run, from `packages/tend_domain`:

```sh
dart run test/vectors/make.dart
```

That rewrites every file here. The test fails while the files and the scenarios disagree. The `expect` blocks are what `tend_domain` computes, so review the diff: a changed `expect` is a change in behaviour, and the golden tests (Q4) pin the same cases to the spec's wording.
