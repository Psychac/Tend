# Tend — Open Work

One list of everything still open, merged from [GAPS.md](GAPS.md) (spec conformance),
[ARCHITECTURE-AUDIT.md](ARCHITECTURE-AUDIT.md) (`A`/`B`/`C` findings) and [UX-AUDIT.md](UX-AUDIT.md) (`U` items and
"Still open"). Written 9 November 2026 at `ca33fe9`. Those files keep the history and the reasoning; **this file is where
you look to decide what to do next.** Update it when something closes.

Done work is not repeated here: see the "Done" tables in GAPS.md and [decisions/](decisions/README.md).
Phase 2 (G-33 to G-45) is untouched by design and stays listed in GAPS.md.

**Size:** S ≈ under a day · M ≈ 1–3 days · L ≈ a week or more.
**Source IDs** point back to the original finding so nothing is lost.

## 1. Waiting on you

These block other work or change what gets built. None needs code first.

| #   | Decision                                                                                                                                                                                         | Default if you say nothing            | Source           |
| --- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ------------------------------------- | ---------------- |
| D1  | **Sign off derived due dates** (ADR 0004). Built and merged, never marked accepted.                                                                                                              | Treat as accepted; close G-58         | G-58             |
| D2  | **shadcn/ui:** adopt it for complex controls (dialog, select, date picker), or drop it from §3.1? Nothing uses it today.                                                                         | Adopt, so the code matches the spec   | G-26             |
| D3  | **Notifier contract:** define it now, or wait until Web Push (G-33) is scheduled?                                                                                                                | Wait; it is speculative until Phase 2 | G-25             |
| D4  | **Spec rulings for Phase 2:** who owns snooze, delivery records and notification opt-in across devices; restore rewrites `owner_id`; keep or drop the `client_mutation_id` columns; §3.5 wording | None. Not needed until Phase 2 starts | B3, B4, B5, G-53 |
| D5  | **"Must do every time" per activity** (bills, renewals) so a late completion does not clear earlier owed dates. Deliberately not built.                                                          | Build only when a real need appears   | ADR 0004 §5      |

## 2. Do next (cheap, high value)

| #   | Item                                                                                                                                                                                                                                                                    | Size | Source         |
| --- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---- | -------------- |
| N1  | **Verify the usage-schedule bug.** Logging a usage-schedule service should reset the open usage item. Audit marked it open; no test or fix was found. The derived-due change did not touch usage schedules, so assume it is still open. Write a failing test, then fix. | S    | A7, G-50       |
| N2  | **Fix `format:check`** (6 files fail: `deployment/vercel/README.md`, `docs/GAPS.md`, `docs/decisions/0003…`, `docs/decisions/0004…`, `packages/domain/src/entities/due-change.ts`, `tests/e2e/organise.e2e.ts`). Run Prettier on them.                                  | S    | G-47           |
| N3  | **Stop the flaky component tests** (`editing`, `corrections`, `attachments` time out under parallel load, pass alone). Raise timeouts or cap the pool.                                                                                                                  | S    | A3, G-47       |
| N4  | **Local pre-push hook** running lint, typecheck and test. Stands in for CI (deferred, G-06); do N2 and N3 first or the hook fails on day one.                                                                                                                           | S    | C4, G-47       |
| N5  | **Remove or use Zustand.** Declared in `apps/web/package.json`, imported nowhere.                                                                                                                                                                                       | S    | G-27, C7       |
| N6  | **Detect a date rollover** on the existing minute tick so an app left open overnight does not show yesterday as "today". Likely bug, never reproduced.                                                                                                                  | S    | A4, G-48       |
| N7  | **Check a real Vercel preview deploy:** install, add an activity and reload, go offline and reload, deploy a new version and see the update banner. Steps in [deployment/vercel/README.md](../deployment/vercel/README.md).                                             | S    | G-05 follow-up |

## 3. Protect the data

| #   | Item                                                                                                                                                                                                                                                                                                                                            | Size | Source   |
| --- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---- | -------- |
| P1  | **Run the repository tests on the real database.** They use `node:sqlite` with typed columns and a real primary key; production is PowerSync's view-over-JSON tables with no constraints. `NOT IN (subquery)`, `LIMIT -1`, `COLLATE NOCASE`, `INSERT OR IGNORE` and integer-versus-real comparisons are only covered by the Chromium e2e suite. | M    | A1, G-46 |
| P2  | **Export inside a read transaction.** `exportBackup` runs one `SELECT` per table with no snapshot, so a write from a second tab can yield a backup that restore rejects.                                                                                                                                                                        | S    | A5, G-49 |
| P3  | **Stream or chunk backups.** JSON and zip, with attachment bytes, are built wholly in memory; a phone with hundreds of MB of attachments can run out.                                                                                                                                                                                           | M    | A6, G-49 |

Do P2 and P3 together.

## 4. Quality passes

| #   | Item                                                                                                                                                                                                                                                                                                                                                                        | Size | Source       |
| --- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---- | ------------ |
| Q1  | **Large-history performance.** Seed about 50k completions; measure Dashboard, History, Insights, Calendar, asset alerts. Known problems: Insights loads every completion and silently caps readings at 5,000 (usage readings at 500); Dashboard, activity list and alerts query per row; every screen re-reads on any change (`watch` unused). Add indexes, bound Insights. | M    | A2, C3, G-22 |
| Q2  | **Accessibility audit.** Add axe checks to component or e2e tests; keyboard walkthrough of every screen; contrast in both themes; `prefers-reduced-motion`. Calendar grid, charts and focus rings are unverified.                                                                                                                                                           | M    | G-20, C7     |
| Q3  | **Browser compatibility.** Playwright defines no projects (Chromium only). Run the suite on Firefox and WebKit; manual pass on Android Chrome and iOS Safari. SQLite WASM persistence and multi-tab there is the largest unverified assumption.                                                                                                                             | M    | G-21, C6     |
| Q4  | **Content-Security-Policy** in `vercel.json` (needs `wasm-unsafe-eval` and `worker-src` for PowerSync). Pair with: precache only the WASM variant a browser needs (about 7 MB precached now), then test offline on every supported browser.                                                                                                                                 | S    | A8, A9, G-51 |

Q2, Q3 and Q4 touch the same offline-on-every-browser test, so run Q3 first.

## 5. Stored occurrences that remain (Phase 2 risk)

[ADR 0004](decisions/0004-derived-due-dates.md) removed stored occurrences for calendar, fixed-interval and
after-completion schedules, which resolves B1 and B2 for them. Still stored: usage, condition and event schedules, and
dated one-offs.

| #   | Item                                                                                                                                                                                                                                                                   | Size | Source       |
| --- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---- | ------------ |
| S1  | **Deterministic ids for the remaining stored occurrences** (schedule id + trigger, UUIDv5) so two synced devices do not each create one. Needed before Phase 2; cheap now, a migration later. Then check whether `reconcile` still rewrites shared rows for them (B2). | M    | B1, B2, G-52 |
| S2  | **Rename `occurrence_id`** on reminder deliveries and completions, or leave it. It now sometimes names a derived date. Cosmetic.                                                                                                                                       | S    | ADR 0004     |

S1 is the only item here that must happen before Phase 2.

## 6. Spec, structure and hygiene

| #   | Item                                                                                                                                                                                                                                                                                                                                                                      | Size | Source   |
| --- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---- | -------- |
| H1  | **Bring the spec up to date** (§11.1 literal backticks; §23 ADR table out of order; missing: categories, multi-currency, Calendar, theming, household/digital/routines, asset alerts, replacement planning, readings, diagnostics, module layout; version and date header; changelog; link to the gap list). Derived dues and places-as-assets already done in `ca33fe9`. | S    | G-29     |
| H2  | **Finish §16 structure.** Create `packages/design-system` as part of the DESIGN.md work (tokens, then components); decide whether integration tests move to `tests/integration` and whether any fixtures are shared; write the `docs/{product,architecture,domain,deployment,testing}` pages.                                                                             | M    | G-24     |
| H3  | **Lint boundaries.** `no-restricted-imports` for layers and type-aware rules (`no-floating-promises`). Layering is clean today only by discipline.                                                                                                                                                                                                                        | S    | C1, G-54 |
| H4  | **Split the large components:** `ActivityFormPage.tsx` (876 lines), `AssetsPage.tsx`, `SettingsPage.tsx`.                                                                                                                                                                                                                                                                 | S    | C2, G-54 |
| H5  | **Refresh GAPS.md:** commit pin `b5cffc3`, "Where things stand" counts, the G-52 and G-58 rows, version note (`0.1.0`). Collapse the two audits' resolved items.                                                                                                                                                                                                          | S    | C5, G-54 |
| H6  | **Optional:** rename `Asset` to `Thing` in code now that it holds places too.                                                                                                                                                                                                                                                                                             | S    | G-56     |

## 7. UX leftovers

| #   | Item                                                                                           | Size | Source          |
| --- | ---------------------------------------------------------------------------------------------- | ---- | --------------- |
| X1  | Reminders on a one-off with a due date (repeating activities only today)                       | S    | UX-AUDIT, U-01  |
| X2  | Settings for Calendar week start (always Monday) and date format (follows the browser)         | S    | UX-AUDIT        |
| X3  | Install prompt and a "ready offline" indicator                                                 | S    | UX-AUDIT idea 7 |
| X4  | Look at the asset readings chart, the regenerated icons and the sidebar mark in a real browser | S    | G-18, G-32      |

Notifications only firing while the app is open is Phase 2 (G-33), not listed here.

## 8. Not planned

- **CI (G-06):** deferred indefinitely by decision. N4 is the substitute.
- **Phase 2 (G-33 to G-45):** Web Push, Supabase, PowerSync Cloud, upload handler, RLS, conflict UI, remote
  attachments, environments, Oracle self-hosting, sync tests, gamification. Also inherited: encrypted storage, app lock
  and encrypted backups (G-19), remote error reporting (G-23), asset-alert notifications (G-13). See GAPS.md.

## Suggested order

1. **D1–D3** (a few minutes of your time), then **N1–N7** in one batch. N2 and N3 before N4.
2. **P1–P3**: they protect everything built afterwards.
3. **Q1**, then **Q3 → Q4 → Q2**.
4. **H1, H3, H5**, then **S1** before Phase 2 starts.
5. H2, H4, X1–X4 as time allows.
