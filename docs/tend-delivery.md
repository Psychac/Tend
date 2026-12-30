# Tend delivery plan and status

What ships when, how each stage is judged, and where we are. Update this file whenever something moves.

- Scope and reasons: [tend-product.md](tend-product.md). Behaviour: [tend-domain-spec.md](tend-domain-spec.md). Build details: [tend-tech-spec.md](tend-tech-spec.md). Screens: [tend-ux-spec.md](tend-ux-spec.md).

As of 30 Dec 2026. v0.1 Solo is **done** (released as Tend 0.1.0 on 5 Dec 2026, branch `feat/tend-v1-mobile`); its trial gate was skipped when 0.2.0 went on the phones. v0.2 Together is **finalized** (released as Tend 0.2.0 on 23 Dec 2026, branch `feat/tend-v0.2`); both people are using it and its gate is running (section 8). v0.3 Shared is **built** on `feat/tend-v0.3` (steps 1 to 12); it will not be released by itself. v1.x is **built** on `feat/tend-v1.x`, with v0.3 in it, and both phones go straight to it as Tend 0.4.0 (decided 30 Dec 2026, section 9a).

---

## 1. Stages

v1 is for two people, the owner and one friend, both on Android, installed as an APK. It ships in three stages, and **each stage must pass its gate before the next ships to the phones**. Work on the next stage starts as soon as the current one is finalized (built and installed); it does not wait for the trial (decided 5 Dec 2026, see "Branches" below). Sync is the heavy part, so it waits, and the easy sync case (Together) comes before the hard one (Shared).

| Stage             | Ships                                                                                                       | Backend                         | Tests bet |
| ----------------- | ----------------------------------------------------------------------------------------------------------- | ------------------------------- | --------- |
| **v0.1 Solo**     | Items, schedules, presets, Today, Everything, reminders with Done, streaks, export                          | None. Fully offline, no account | B1, B2    |
| **v0.2 Together** | Sign-in, invites, People tab, one habit kept together (each person's own copy, linked), cheers, server push | Hosted Supabase (own sync)      | B4        |
| **v0.3 Shared**   | "One of us does it": one item, any member marks it done (Anyone only)                                       | Same                            | B3        |

Do not add v0.2 code paths to v0.1 screens, except the groundwork (ids made on the device, `createdBy` on every item, the tab bar taking a list of tabs).

**Bets:**

- **B1:** Tend takes recurring things off our minds.
- **B2:** Logging is effortless enough to keep doing.
- **B3:** Sharing removes "did you do X?" coordination.
- **B4:** Doing a habit together makes us more consistent.

**Build order:** 1. Stack spike. 2. v0.1. 3. Sync spike (two-phone sync, push, local-to-account move). 4. v0.2. 5. v0.3 (including the offline double-completion test). 6. Review. Spike definitions are in tech spec section 8. Building overlaps the trials: the sync spike and v0.2 are built while the v0.1 trial runs, and v0.3 while the v0.2 trial runs.

**Branches:** each stage has its own branch. When a stage is finalized, the next stage's branch is cut from it and new work goes there. A bug fix for an earlier stage is made on that stage's branch, released to the phones from there, and then merged forward into every later stage's branch (v0.1 → v0.2 → v0.3), never the other way. Merge forward soon after each fix, so the branches do not drift apart.

## 2. Stage gates

Pass or fail per stage. A gate decides when the next stage is installed on the phones, not when work on it starts. If a trial fails a gate or hits the stop rule, work on the next stage pauses until the cause is understood.

| Stage | Done when                                                                                                                             |
| ----- | ------------------------------------------------------------------------------------------------------------------------------------- |
| v0.1  | Both people use it daily for 2 weeks (**ASSUMED** duration). No lost completions. Each has 10 or more items                           |
| v0.2  | The friend joins in under 5 minutes unaided. The Together habit syncs both ways. Push arrives. 2 weeks of use                         |
| v0.3  | An offline double completion reconciles to one. All sync conflict tests pass (tech spec 9.2, TX62). Reminders clear by push. 2 weeks of use |

**Success criteria across stages:** daily use on at least 5 days a week; at least 10 items each with no other reminder app; add in under 10 seconds; 1-tap done; the friend joins in under 5 minutes unaided; no "did you do X?" messages; Together on-time rate at least the solo rate; recovery after a miss; no lost or duplicated completions.

**Stop rule:** if either person stops logging for 3 days in a stage, pause features and find out why.

Long-term targets to validate once there are more users are in [tend-product.md](tend-product.md) section 3.

## 3. Not in v1 (do not build)

The domain spec models most of these so the model never has to change; the **UI and code for them are not built in v1**. If a task seems to need one, stop and ask.

- Take turns, Everyone, and other rotation options
- Compete mode
- Strength score display, minimum version (two-minute rule), milestones, difficulty suggestions
- Targets that differ by weekday (v1.x)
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
| v1.x  | In this order (decided 28 Dec 2026): 1. weekday targets (domain spec G3 to G3b); 2. small wins (DV4); 3. notes on a completion; 4. limit and avoid habits; 5. growing targets, and shrinking often-missed ones (DV4b, DV4a); 6. Take turns for Shared, once the v0.3 trial is done. Variations (a pattern such as deep clean, then quick clean; domain spec section 20) are designed next to Take turns, since both ask whose or which turn it is. Everyone for Shared and compete rounds for Together wait for the same trial, and for a real use |
| v2    | Strength score, minimum version, year grid (DV5), weekly review, ratings (mood, energy), usage-based schedules in the UI, fuller schedule text parsing, details (checklist, meter, cost), consequences, PC web build with calendar and keyboard |
| Later | iOS and app stores; self-hosting; encryption; Health Connect / Apple Health; location reminders; habit stacking; insights; gamification if evaluated                                                                                                                                              |

Not in a phase yet: focus timers, routines and goals. They are in the domain spec; they wait until someone misses them.

## 5. Risks

| Risk                                                                | Mitigation                                                                                                         |
| ------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------ |
| Offline sync conflicts lose or duplicate completions                | Derived occurrences; conflict rules as tests; Shared last                                                          |
| Our own sync engine has a bug that loses or leaks data              | Outbox rows kept until acknowledged; the simulation harness and contract scenarios (tech spec TX62, TX89); `pull` privacy tested column by column (TX88); export before the first sync |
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
| Take turns                                     | Not in v1; built in v1.x                         |
| Sign-in method                                 | Email one-time code (decided 7 Dec 2026)         |
| Import data from the old Tend                  | Not in v1; start fresh, keep the old export      |
| App name                                       | "Tend"                                           |
| Week start                                     | Monday                                           |
| Default grace days                             | 0 daily, 1 weekly or longer, 3 monthly or longer |
| Push transport                                 | Firebase Cloud Messaging                         |
| Rank the four goals when they conflict         | Unranked (tend-product.md)                       |

### Assumptions the owner has not confirmed

- A window that is already met counts as done even while it is still open (for example 3 of 3 weekly sessions on day 4).
- "From when I last did it" items never become missed: they stay overdue, with the days late growing, until done (domain spec CH1).
- A fixed-date item stays due, and shows under "Needs attention", from its due date until the day before the next one, unless done.
- "Today" uses the device time zone; each item keeps its own zone for its day boundaries.
- Presets and default grace days are as in UX spec 3.4 and domain spec P1.
- "I did it on another day" allows the last 60 days and records the entry for the period that day falls in, not for the open one.
- Resuming on the day a pause started leaves it covering no days, so the item is expected again today.
- Import never overwrites the person's own settings with a file's.

How the spec was filled where it was silent during the v0.1 build is listed in [tend-build-log.md](tend-build-log.md) section 1.

## 7. Status: v0.1 Solo (done)

Finalized 5 Dec 2026 as Tend 0.1.0 (tag `v0.1.0` on `feat/tend-v1-mobile`, [GitHub release](https://github.com/Psychac/Tend/releases/tag/v0.1.0)). Flutter, chosen 17 Nov 2026. The full record of how it was built, the stack spike and the budgets measured on the phone is in [tend-build-log.md](tend-build-log.md) section 1.

**Gate:** skipped. 0.2.0 was installed on both phones by 24 Dec 2026, before the v0.1 trial ran, so the v0.2 gate's 2 weeks (section 8) is the first trial on two phones.

**Still open** (none blocks later stages; fixes go on `feat/tend-v1-mobile` and are merged forward):

- The one-page install guide (Autostart, battery and floating notifications on HyperOS; "install unknown apps" for the browser it is downloaded with).
- Try the Settings Reminders switch on the phone.
- Stack spike item 4: a second phone maker. Item 6: place the widget on the phone and try Done with the app closed.
- Reading at start is slow with heavy data (about 1.9 s before Today shows with 50,000 entries, against 1.5 s). Fix when someone has that much history: read recent entries first, or use `period_cache`.
- Only ST1 of the fix list ([tend-fix-list.md](tend-fix-list.md)) is open; it waits (decided 1 Dec 2026).

**Left for later** (not needed for v1): default grace as a user setting (only if the spec adds it); `period_cache` in the app; the E4 amount bounds on the Settings screen; carrying data from older test builds' shared preferences.

## 8. Status: v0.2 Together (finalized)

Finalized 24 Dec 2026 as Tend 0.2.0 (tag `v0.2.0` on `feat/tend-v0.2`, [GitHub release](https://github.com/Psychac/Tend/releases/tag/v0.2.0)), on both phones. v0.2 fixes go on `feat/tend-v0.2`, ship as 0.2.x and are merged forward. The decisions, the 23-step plan (steps are cited in code as "delivery step N") and the phone sessions are in [tend-build-log.md](tend-build-log.md) section 2.

What it runs on: sync is Tend's own (outbox, `push` and `pull` in Supabase, no PowerSync; decided 18 Dec 2026), the local database is `sqlite_async`, sign-in is by emailed code, push is FCM sent from a Supabase Edge Function, and the invite page is on Firebase Hosting (https://tend-6035a.web.app). One Supabase project serves dev and the trial (decided 23 Dec 2026); `app/env/dev.json` is the env file for releases too.

**Still open** (none blocks v0.3 work):

- Step 22, the two-phone sync spike (tech spec 13), including a done on one phone showing on the other with the app closed. Record each item in the build log.
- Step 4 on the phones: done 30 Dec 2026. The owner checked their phone; the friend's never ran 0.1.0. It was to check that each phone's 0.1.0 data arrived in full (items, entries, reminders) and that `tend.db` was renamed `tend.db.v01`.
- Step 13, the 90-day removal retention job: done 28 Dec 2026, its migration run on the hosted project. The first nightly run succeeded on 29 Dec, 03:00 India time. Nothing is left.
- On a phone with two accounts: People tab, invite by code, Together, a cheer and a partner's entry arriving as a notification, the hourly task's round, network back.
- A transaction open at the horizon, which PGlite cannot test (step 22).

### Stage gate for v0.2

Done when (section 2): the friend joins in under 5 minutes unaided, the Together habit syncs both ways, push arrives, and 2 weeks of use.

- Trial started: by 24 Dec 2026 (both phones on 0.2.0). Earliest pass: about 7 Jan 2027.
- Friend's join time, unaided or not: _record_.
- Together habit syncing both ways: _record_.
- Push arriving on both phones, app open and closed: _record_.
- Each person's item count, days used, any lost or duplicated completion and any 3-day gap (stop rule): record here as the trial runs.
- What is not recorded here by the time 0.4.0 goes on the phones is judged on 0.4.0 instead (decided 30 Dec 2026, section 9a). It no longer holds the next version back.

## 9. Status: v0.3 Shared

**Changed 30 Dec 2026:** v0.3 ships inside 0.4.0, and 0.3.0 is not released (section 9a). Where this section says 0.3.0, read 0.4.0; it no longer waits for the v0.2 gate.

Branch `feat/tend-v0.3`, cut from `feat/tend-v0.2` (0.2.0 plus status docs) on 24 Dec 2026. Planned 26 Dec 2026: the 14-step plan (cited in code as "v0.3 step N") is in [tend-build-log.md](tend-build-log.md) section 4.

**Where it stands (27 Dec 2026):** steps 1 to 12 are built and pass `tool/check.sh` (nothing has run on a phone yet; both migrations are on the hosted project). What is left needs phones: step 13 (the two-phone session, after v0.2 step 22) and step 14 (the release); both sessions are in [tend-phone-checklist.md](tend-phone-checklist.md). **Before 0.3.0 goes on a phone, do the v0.2 step 4 check on it** (section 8): 0.3.0 deletes `tend.db.v01`, the last copy of its 0.1.0 data. Do not send a real shared invite until 0.3.0 is on both phones (the two migrations it needs have run).

**Things only the owner can do, before 0.3.0 goes on the phones (step 14):** deploy the invite page (`npx firebase-tools deploy --only hosting`), whose wording now covers both ways of sharing. Already done, by 30 Dec 2026: `supabase/migrations/20261226000100_shared_push.sql` and `20261227000100_own_reminders.sql` were run on the hosted project.

**Scope:** "One of us does it", Anyone only (domain spec SO5). Take turns and Both of us stay greyed as Coming later. 0.3.0 removes the old `tend.db.v01` file (TX87).

**Already built in v0.2:** the server's `item_members`, `shared` invites, `share_item`/`accept_invite`/`leave_item`, member read and write rules and members in `pull`; the sync harness's shared cases (offline double completion keeps both entries, SY3 undo, two definition edits, purge reaching a member); creator-only purge (L3); shared-by-default visibility (PV1).

**Left to build:** judging a shared item on every member's entries (SC1, SY2); feeding those entries to item views, Today and reminders; `entries_push` waking shared members; the shared screens (Add someone, accepting, Today tile, item page, People tab); clearing a reminder when another member's done arrives.

**Decided 26 Dec 2026** (the spec was silent; the domain and UX specs are updated as each step lands):

- A member who joins gets the creator's reminder time copied to their phone; after that each person's reminder is their own (reminders are per person).
- Another member's done clears my reminder silently: no "Sam did it" notification (B3 is about less coordination, not more messages).
- Leaving takes the item off the leaver's lists; their past entries stay in the item's history for the others.
- Either member may edit the definition; the later change wins per field (SY4).

**Waits on:** the v0.2 two-phone spike (v0.2 step 22) before v0.3 step 13, and the v0.2 gate (section 8) before 0.3.0 goes on the phones, about 7 Jan 2027 at the earliest. The v0.2 retention job (v0.2 step 13) was built on `feat/tend-v0.2` and merged forward on 28 Dec. Open decision 6 (a real shared chore or bill) is still open; building goes ahead on its default.

- Gate (section 2): an offline double completion reconciles to one, all sync conflict tests pass (tech spec 9.2, TX62), reminders clear by push, and 2 weeks of use.

## 9a. Status: v1.x

Branch `feat/tend-v1.x`, cut from `feat/tend-v0.3` on 28 Dec 2026, while the v0.2 trial runs. This is an exception to section 1 (a branch is cut once the stage before it is built **and installed**): v0.3 is built but not installed. Fixes the phone checks turn up go on `feat/tend-v0.2` or `feat/tend-v0.3` first and are merged forward. If the stop rule (section 2) is hit, this work pauses.

**Scope and order:** the v1.x row of section 4. Each feature is planned when its turn comes.

**Now: items that vary**, by the design agreed 29 Dec 2026: [tend-variations.md](tend-variations.md). Its group A (weekday amounts and names) is **built**, 29 Dec 2026, with no server change and no migration; it has not been on a phone. Group B (lists that alternate) is **built** too, 29 Dec 2026: its migration, `supabase/migrations/20261229000100_entry_line.sql`, was run on the hosted project by 30 Dec 2026. Group C (times that differ) is **built** the same day, with no migration of its own. What was done is in [tend-build-log.md](tend-build-log.md) section 5.

**Small wins** (DV4), second in the order, are **built** 29 Dec 2026, with no server change and no migration. **Notes on a completion** (domain spec E12), third, are **built** the same day, also with no server change and no migration: the `note` column was there from v0.1. **Limits and things to stop** (domain spec AV1 to AV8), fourth, are **built** the same day, with no server change and no migration; they have not been on a phone. Left for later: cutting down step by step, which fits growing targets, an estimate of money saved, what to do instead when tempted, and the widget. Doing them with someone is planned in [tend-limits-shared.md](tend-limits-shared.md), which agreed 29 Dec 2026, and waits for part one to be used on a phone and for the v0.3 trial.

**Growing targets** (DV4a), fifth, are **built** 29 Dec 2026, with no server change and no migration; they have not been on a phone. Weekly goals are offered a raise after 6 in a row, and an often-missed target is offered at what usually gets done (DV4c); both were decided and **built** the same day.

**Take turns** (domain spec SO3, SO3a), sixth, is **built** 30 Dec 2026, before the v0.3 trial it was meant to wait for, by the owner's choice. `supabase/migrations/20261230000100_invite_turns.sql` lets an invite say that it is taken in turns; it was run on the hosted project 30 Dec 2026. It has not been on a phone.

**On the phones: Tend 0.4.0** (build 4), decided by the owner 30 Dec 2026. Both phones go from 0.2.0 straight to it, without a 0.3.0 release or trial between. This is an exception to section 2.

**Published 31 Dec 2026** ([GitHub release](https://github.com/Psychac/Tend/releases/tag/v0.4.0), tag `v0.4.0`), before the two-phone checklist, by the owner's choice, so that the friend can download it.

1. Done 31 Dec: the invite page is deployed and 0.4.0 is built with the release key.
2. The owner's phone has it since 31 Dec. The friend installs it from the release, over 0.2.0.
3. No Shared item, list or weekday amount on an item both can edit until both phones have it: a phone on 0.2.0 does not know them, and editing there removes them ([tend-variations.md](tend-variations.md)).
4. Run [tend-phone-checklist.md](tend-phone-checklist.md) on both. What it finds is fixed in 0.4.1; reminders not clearing by push (its 2.3) comes first.
5. One trial of 2 weeks then covers v0.2, v0.3 and v1.x together, by the gates in section 2 and the stop rule. The cost: if it fails, there is more to look through for the cause.

Fixes go on `feat/tend-v1.x` once 0.4.0 is on both phones; 0.2.x gets no more.

## 10. Making a release

No CI, by the owner's choice; checks run in the pre-push hook (`tool/check.sh`; install the hook in each clone with `sh tool/install_hooks.sh`). Releases are made on the home PC.

Making a release (no CI, by the owner's choice; done on the home PC):

1. Bump `version` in `app/pubspec.yaml` (name and build number; the build number must go up for Android to update).
2. `flutter build apk --release --split-per-abi --dart-define-from-file=env/dev.json` from `app/` (from 0.2.0: without the env file the build is solo only, with no sign-in or sync). `app/android/app/google-services.json` must be there too, or the build has no push. It signs with the release key named in `app/android/key.properties` (git-ignored). The key is `D:\Android\keys\tend-release.jks`, alias `tend`, certificate `CN=Tend`; the owner keeps the key and its password backed up. Without them no update can be installed over this release.
3. Check the signature: `apksigner verify --print-certs` should show `CN=Tend`.
4. `gh release create vX.Y.Z --draft ...` with the arm64 and armv7 APKs renamed `tend-X.Y.Z-<abi>.apk`, **and the same two again as `tend-arm64.apk` and `tend-armv7.apk`**: the invite page links to `releases/latest/download/tend-arm64.apk`, so it always offers the newest release. Check the draft, then publish. The repository is public, so published APKs are public.
5. The invite page (`site/`, https://tend-6035a.web.app) changes only when its files do: `npx firebase-tools deploy --only hosting` from the repo root, after `npx firebase-tools login` once per PC.

Builds signed with the debug key (everything before 0.1.0) cannot be updated to a release build: uninstall once, then bring in a backup.

Test builds for the owner's phone, which has a debug-signed build until it is moved to the release key ([tend-phone-checklist.md](tend-phone-checklist.md) 2.1), are signed with the debug key: `--android-project-arg=tendDebugKey=true`. Test reminders in a release build (`flutter run --release`): HyperOS kills a debug build's background process.
