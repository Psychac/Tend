# Tend — Architecture Audit

Measured on `main` at `0d70b30` plus an uncommitted `README.md` edit, 8 November 2026. This is separate from
[GAPS.md](GAPS.md), which tracks conformance to [Tend.md](Tend.md), and from [UX-AUDIT.md](UX-AUDIT.md), which covers
what using the app is like. Findings here are about code, tests and what Phase 2 will need. Each one carries an ID
(`A`, `B`, `C`) and, where it is tracked as work, a gap number in GAPS.md.

The Playwright suite was not run and the app was not opened in a browser for this audit.

**Severity:** High = wrong data, lost data, or expensive to undo later · Medium = wrong in some conditions or erodes
the safety net · Low = hardening.

## Scope and intent

Tend is a local-first PWA for personal upkeep: chores, asset maintenance, ownership, digital renewals and routines,
built around Things → Activities → History. Phase 1 is fully offline, using PowerSync in local-only mode. Phase 2 adds
Supabase, PowerSync Cloud sync and Web Push. Gamification is deferred. Phase 1 is substantially built and the layering
matches the spec's intent.

## Verification

| Check               | Result                                                                                    |
| ------------------- | ----------------------------------------------------------------------------------------- |
| `lint`              | Clean                                                                                     |
| `typecheck`         | Clean (strict, `noUncheckedIndexedAccess`, `exactOptionalPropertyTypes`)                  |
| `build`             | OK. Main bundle 665 kB (194 kB gzip); four SQLite WASM variants precached, about 7 MB     |
| Unit tests          | 291 pass (domain 76, application 159, infrastructure 56)                                  |
| Web component tests | 126 pass; 3 fail in the full run and pass alone (A3)                                      |
| `format:check`      | Fails on `deployment/vercel/README.md` and `tests/e2e/organise.e2e.ts`                    |
| Playwright e2e      | Not run. GAPS.md reports 12 passing; the config has no browser projects, so Chromium only |

## What is sound

- **Layering is real.** `domain`, `contracts` and `application` import nothing from infrastructure, and features do not
  write through repositories directly. Each use case runs in one unit of work.
- **Data safety.** Backup is validated, checksummed and previewed, and applies in one transaction. Local migrations run
  under a lock, and data from a newer app is never touched. A full disk rolls the write back and tells the person.
  History is append-only; corrections are voids, not edits.
- **Scheduling is bounded and idempotent** (hard cap of 366 occurrences, pure generator).
- **The docs are candid** about limits and deferrals.

## A. Defects and risks in Phase 1

| ID  | Severity | Finding                                                                                                                                                                                                                                                                                                                                                                                                                                                       | Gap  |
| --- | -------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---- |
| A1  | High     | **The test database is not the production database.** Repository tests run on `node:sqlite` with typed columns and a real primary key. Production is PowerSync's view-over-JSON tables, with no constraints and different type affinity (see `Number(current.version)` in `sql-repositories.ts:93`). `id NOT IN (subquery)`, `LIMIT -1`, `COLLATE NOCASE`, `INSERT OR IGNORE` and integer-versus-real comparisons are checked only by the Chromium e2e suite. | G-46 |
| A2  | High     | **Reads do not scale, and some silently truncate.** `getInsights` loads all completions and caps readings at 5,000 (`insights.ts:118`), so meter trends go wrong past that. `usageReading` caps at 500. `getDashboard`, `listActivities` and `getAssetAlerts` query per row. `getHistory` over-fetches `offset+limit+1` from four sources plus every void. Insights is O(months × completions).                                                               | G-22 |
| A3  | Medium   | **Fixed 9 Nov 2026 (timeout 20 s, 4 workers, 5 s `findBy`); was: flaky UI tests.** `editing`, `corrections` and `attachments` component tests fail under parallel load and pass alone. One test takes about 2.4 s and a file up to 16 s, against a 5 s default timeout. With no CI, the suite is the only gate.                                                                                                                                               | G-47 |
| A4  | Medium   | **Stale "today" after midnight (likely, not reproduced).** Screens re-query on a revision counter, not on a date change, and reconcile runs only at startup and when the tab becomes visible. An app left open overnight probably shows yesterday's "today".                                                                                                                                                                                                  | G-48 |
| A5  | Medium   | **Export has no snapshot.** `exportBackup` runs one `SELECT` per table outside a transaction. A write from another tab between reads can produce a backup with dangling references that restore then rejects.                                                                                                                                                                                                                                                 | G-49 |
| A6  | Medium   | **Backups are built wholly in memory**, JSON and zip including attachment bytes. A phone with hundreds of MB of attachments can run out of memory.                                                                                                                                                                                                                                                                                                            | G-49 |
| A7  | Medium   | **Fixed 9 Nov 2026 (was open):** logging a usage-schedule service does not reset the open usage item (UX-AUDIT, "Still open"). A core feature shows the wrong due state.                                                                                                                                                                                                                                                                                      | G-50 |
| A8  | Low      | **No Content-Security-Policy** in `vercel.json`. No `innerHTML` use was found and CSV formulas are defused, so exposure is low, but all user data is readable by any injected script. The policy needs `wasm-unsafe-eval` and `worker-src` for PowerSync.                                                                                                                                                                                                     | G-51 |
| A9  | Low      | **Install weight.** All four WASM variants are precached (about 7 MB, about 2.8 MB gzipped) though one is used per browser. Restricting the glob needs an offline test on every supported browser.                                                                                                                                                                                                                                                            | G-51 |

## B. Gaps that will hurt in Phase 2

None of these is in the gap list's Phase 2 table, and the first two are cheap now and expensive once users have data.

| ID  | Severity | Finding                                                                                                                                                                                                                                                                                                                                                                                                                                         | Gap  |
| --- | -------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---- |
| B1  | High     | **Occurrence IDs are random UUIDs, so multi-device generation will duplicate.** `ensureOccurrences` and `reconcileSchedules` run on every device and create occurrences with `crypto.randomUUID()`. Idempotency is local only: it compares due dates on one device. Two synced devices each create "Monday's" occurrence. Deriving the ID from schedule ID plus due date (UUIDv5) makes duplicates collapse. Changing IDs later is a migration. | G-52 |
| B2  | High     | **`reconcileSchedules` mutates shared rows on every device.** Marking occurrences `missed` is a versioned update, so two devices make competing edits to one row. The version check (`sql-repositories.ts:93`) compares only with local state. Spec §7.6 rules out blind last-write-wins. Decide whether `missed` is stored (G-11) or computed on read.                                                                                         | G-52 |
| B3  | Medium   | **Cross-device ownership of snooze, delivery records and notification opt-in is undefined.** Snooze changes an occurrence; deliveries are per reminder and occurrence; the opt-in flag is per device in `localStorage`.                                                                                                                                                                                                                         | G-53 |
| B4  | Medium   | **Owner reassignment and restore.** G-40 rewrites every row's `owner_id` at first sign-in. Backups also carry `owner_id`, so restoring a Phase 1 backup into a signed-in account creates rows with the wrong owner. Restore must rewrite it, and the spec does not say so.                                                                                                                                                                      | G-53 |
| B5  | Medium   | **Spec points to rule on.** (a) §7.6 requires `(owner_id, client_mutation_id)` idempotency, but PowerSync's CRUD queue has its own operation identity and an upsert-by-UUID handler is already idempotent; justify the columns or drop them. (b) §3.5 says Phase 1 needs no data migration for sync, which is true only because the missing columns (G-37) are additive under ADR 0001.                                                         | G-53 |

B5 is for you to rule on. Per the standing rule, the spec is not edited to fit the code, and it is not edited here at all.

## C. Maintainability and process

| ID  | Finding                                                                                                                                                                                                           | Gap        |
| --- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------- |
| C1  | No machine-enforced boundaries. `eslint.config.js` is `recommended` only: no `no-restricted-imports` for layers and no type-aware rules such as `no-floating-promises`. The clean layering depends on discipline. | G-54       |
| C2  | Large components: `ActivityFormPage.tsx` (890 lines), `AssetsPage.tsx` (523), `SettingsPage.tsx` (383).                                                                                                           | G-54       |
| C3  | Every screen re-reads everything on any change (one `revision` counter); PowerSync `watch` is unused. Fine now, and it compounds A2.                                                                              | G-22       |
| C4  | No CI (G-06, deferred by decision). A3 and the format failures show the manual gate slipping. A local pre-push hook running lint, typecheck and test is the cheap mitigation and does not reopen G-06.            | G-47       |
| C5  | Doc drift: GAPS.md names different unformatted files than the two that fail, is pinned to commit `b5cffc3`, and says the version is `0.0.0` (it is `0.1.0`).                                                      | G-54       |
| C6  | Browser coverage is Chromium only; Firefox and WebKit behaviour for SQLite WASM persistence and multi-tab is the largest unverified assumption.                                                                   | G-21       |
| C7  | `zustand` was declared and never imported (removed 9 Nov 2026); no accessibility automation or reduced-motion handling.                                                                                           | G-27, G-20 |

## Recommended order

1. **Now, cheap:** A3, A5, the two format failures, a pre-push hook, and A7 (fix it or move it to a tracked bug).
2. **Before more features:** A1 and A2, which protect everything built on top.
3. **Before Phase 2 starts:** B1 and B2, then B4 and the B5 rulings.
4. **Hardening:** A8, A9, A6, then G-21 and G-20.
5. **Hygiene:** import-boundary lint, splitting the three large components, refreshing GAPS.md.

Two decisions are open: G-26 (adopt shadcn/ui or drop it from the spec), and whether `missed` stays stored (B2). B2 is a case
where the spec itself may be what needs to change.

## Since this audit

Open items from this audit are tracked in [BACKLOG.md](BACKLOG.md). B1 and B2 are resolved for date-based schedules by
[ADR 0004](decisions/0004-derived-due-dates.md); usage, condition and event schedules remain (BACKLOG S1).

- **Places merged into assets** (9 November 2026), [ADR 0003](decisions/0003-places-are-assets.md): one model for places and the things in them.
- **Next:** the derived-due spike, [SPIKE-derived-due.md](SPIKE-derived-due.md).
