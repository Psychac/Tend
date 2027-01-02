# Tend delivery plan and status

What ships when, how each stage is judged, and where we are. Update this file whenever something moves.

- Scope and reasons: [tend-product.md](tend-product.md). Behaviour: [tend-domain-spec.md](tend-domain-spec.md). Build details: [tend-tech-spec.md](tend-tech-spec.md). Screens: [tend-ux-spec.md](tend-ux-spec.md).

As of 2 Jan 2027: **Tend 0.4.2 is out**, with everything built so far and the new design. Next are the two-phone checklist and a two-week trial (section 7).

---

## 1. Stages

v1 is for two people, the owner and one friend, both on Android, installed as an APK. It ships in three stages, and **each stage must pass its gate before the next ships to the phones**. Work on the next stage starts as soon as the current one is finalized (built and installed); it does not wait for the trial (decided 5 Dec 2026, see "Branches" below). Sync is the heavy part, so it waits, and the easy sync case (Together) comes before the hard one (Shared).

| Stage             | Ships                                                                                                       | Backend                         | Tests bet |
| ----------------- | ----------------------------------------------------------------------------------------------------------- | ------------------------------- | --------- |
| **v0.1 Solo**     | Items, schedules, presets, Today, Everything, reminders with Done, streaks, export                          | None. Fully offline, no account | B1, B2    |
| **v0.2 Together** | Sign-in, invites, People tab, one habit kept together (each person's own copy, linked), cheers, server push | Hosted Supabase (own sync)      | B4        |
| **v0.3 Shared**   | "One of us does it": one item, any member marks it done (Anyone only)                                       | Same                            | B3        |

**Bets:**

- **B1:** Tend takes recurring things off our minds.
- **B2:** Logging is effortless enough to keep doing.
- **B3:** Sharing removes "did you do X?" coordination.
- **B4:** Doing a habit together makes us more consistent.

**What happened:** v0.1 and v0.2 were released as stages. v0.3 and the first v1.x features were built while the v0.2 trial ran, and ship together as 0.4.0 (decided 30 Dec 2026, an exception to the gates below).

**Branches:** each stage was built on its own branch, cut from the one before: `feat/tend-v1-mobile` (v0.1), `feat/tend-v0.2`, `feat/tend-v0.3`, `feat/tend-v1.x`. **All work and fixes now go on `feat/tend-v1.x`.** The earlier branches are finished; 0.2.x gets no more fixes once 0.4.0 is on both phones.

## 2. Stage gates

Pass or fail per stage. The trial of 0.4.0 is judged on all three rows at once. If it fails a gate or hits the stop rule, work on the next stage pauses until the cause is understood.

| Stage | Done when                                                                                                                             |
| ----- | ------------------------------------------------------------------------------------------------------------------------------------- |
| v0.1  | Both people use it daily for 2 weeks (**ASSUMED** duration). No lost completions. Each has 10 or more items                           |
| v0.2  | The friend joins in under 5 minutes unaided. The Together habit syncs both ways. Push arrives. 2 weeks of use                         |
| v0.3  | An offline double completion reconciles to one. All sync conflict tests pass (tech spec 9.2, TX62). Reminders clear by push. 2 weeks of use |

**Success criteria across stages:** daily use on at least 5 days a week; at least 10 items each with no other reminder app; add in under 10 seconds; 1-tap done; the friend joins in under 5 minutes unaided; no "did you do X?" messages; Together on-time rate at least the solo rate; recovery after a miss; no lost or duplicated completions.

**Stop rule:** if either person stops logging for 3 days in a stage, pause features and find out why.

Long-term targets to validate once there are more users are in [tend-product.md](tend-product.md) section 3.

## 3. Not built (do not build)

The domain spec models most of these, so the model never has to change; **the screens and code for them do not exist**. If a task seems to need one, stop and ask.

- Everyone ("Both of us") on a Shared item, and other rotation options
- Compete ("Friendly race")
- Strength score, minimum version (two-minute rule)
- Ratings (mood, energy), insights
- Limits with someone: designed in [tend-limits-shared.md](tend-limits-shared.md), waits for the trial
- For limits: cutting down step by step, money saved, what to do instead when tempted, and the widget
- Consequences (strict streaks, stakes, partner told)
- Usage-based, event or condition schedules
- Free-text parsing beyond the simple patterns in UX spec 3.5
- Checklists, meters, cost on completion
- Weekly review, year grid
- Variations beyond VR1 to VR10 (domain spec section 20)
- Task dependencies, priority and calendar blocks (off and hidden even in the model, domain spec SP1)
- Gamification: points, rewards, levels, currency (domain spec section 14)
- Focus timers, routines and goals: in the domain spec, waiting until someone misses them
- PC or web build, calendar views, keyboard shortcuts
- iOS, app stores
- Self-hosting or "use your own server", encryption
- Health Connect, location reminders, habit stacking
- Asset inventory, finances, public feeds or leaderboards

## 4. Roadmap

The order is indicative; the trial decides it.

| Phase | Likely contents |
| --- | --- |
| v1.x, built | Items that vary (by weekday or a list), small wins, notes on a completion, limits and things to stop, growing and easier targets, Take turns, more icons and colours, dark mode. All in 0.4.0 |
| v1.x, after the trial | Limits with someone ([tend-limits-shared.md](tend-limits-shared.md)). Everyone for Shared and compete rounds for Together, if there is a real use |
| v2 | Strength score, minimum version, year grid (DV5), weekly review, ratings, usage-based schedules, fuller schedule text parsing, details (checklist, meter, cost), consequences, PC web build with calendar and keyboard |
| Later | iOS and app stores; self-hosting; encryption; Health Connect / Apple Health; location reminders; habit stacking; insights; gamification if evaluated |

## 5. Risks

| Risk                                                                | Mitigation                                                                                                         |
| ------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------ |
| Offline sync conflicts lose or duplicate completions                | Derived occurrences; conflict rules as tests; Shared last                                                          |
| Our own sync engine has a bug that loses or leaks data              | Outbox rows kept until acknowledged; the simulation harness and contract scenarios (tech spec TX62, TX89); `pull` privacy tested column by column (TX88); export before the first sync |
| APK install friction blocks the friend                              | One-page guide; first install on a call                                                                            |
| Widgets need native code                                            | Widget is a Should                                                                                                 |
| Hosted backend limits or pausing                                    | Check free-tier terms in the sync spike                                                                            |
| Scope creep from a rich domain model | The list in section 3; the scope test in tend-product.md |
| The model is far larger than v1                                     | Build the v1 subset of the domain spec and keep the rest reserved; do not build model features the UI cannot reach |
| Two-person bias                                                     | Capture the friend's needs before v0.2                                                                             |
| Feature rules confuse (streak vs strength, minimum version weights) | One main progress number per item; add rules only after v1                                                         |
| Long Today lists recreate mental load                               | Watch in the trial; consider caps or a "this week" bucket in v2                                                    |

## 6. Open decisions (build the ASSUMED default until told otherwise)

| Decision                                       | Default to build                                 |
| ---------------------------------------------- | ------------------------------------------------ |
| Is there a real shared chore or bill to try Shared on? | Assume yes |
| First Together habit                           | Any; not a code decision                         |
| Days of use per stage                          | 2 weeks                                          |
| Minimum version in v1                          | Not in v1 (domain spec MV5)                      |
| Import data from the old Tend                  | Not in v1; start fresh, keep the old export      |
| App name                                       | "Tend"                                           |
| Week start                                     | Monday                                           |
| Default grace days                             | 0 daily, 1 weekly or longer, 3 monthly or longer |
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

## 7. Where we are

**Tend 0.4.0** (build 4, tag `v0.4.0`, [GitHub release](https://github.com/Psychac/Tend/releases/tag/v0.4.0)) was published 31 Dec 2026, before the two-phone checklist, by the owner's choice, so that the friend can download it. Both phones go to it straight from 0.2.0. All its migrations are on the hosted project and the invite page is deployed.

| Version | Released | What | Record in [tend-build-log.md](tend-build-log.md) |
| --- | --- | --- | --- |
| 0.1.0 | 5 Dec 2026 | v0.1 Solo. Its trial was skipped | Section 1 |
| 0.2.0 | 23 Dec 2026 | v0.2 Together. Trial began by 24 Dec; carries on in 0.4.0 | Section 2 |
| 0.3.0 | Not released | v0.3 Shared, shipped in 0.4.0 | Section 4 |
| 0.4.0 | 31 Dec 2026 | v0.3 and v1.x | Section 5 |
| 0.4.1 | 2 Jan 2027 | The design rethink, and the fixes of the review | Sections 7 and 8 |
| 0.4.2 | 2 Jan 2027 | The app icon in plum and blush, to match the new design; nothing else in the app changes | None |

**Next, in order**

1. Both phones install 0.4.2, published 2 Jan 2027, which is 0.4.1 with the new icon (its two migrations were run on the hosted project 31 Dec 2026): it has the new design ([tend-design-rethink.md](tend-design-rethink.md)), the 13 bugs to fix first, six more about reminders and the widget (RV14 to RV19), and pauses and week starts that agree on both phones. Both phones need it for those two.
2. The owner's phone has 0.4.0. The friend saves a backup and installs it from the release over 0.2.0, without uninstalling.
3. Until both have it, no Shared item, and no list or weekday amount, name or time on an item both can edit: a phone on 0.2.0 does not know them, and **editing there removes them** for both.
4. Run [tend-phone-checklist.md](tend-phone-checklist.md) on both phones. Fixes go in the next release. A reminder that does not clear by push (its 2.3) comes first.
5. One trial of 2 weeks covers v0.2, v0.3 and v1.x together, by section 2 and the stop rule. If it fails, there is more to look through for the cause.

**What it runs on:** Tend's own sync (outbox, `push` and `pull` in Supabase), `sqlite_async` on the phone, sign-in by emailed code, push by FCM from a Supabase Edge Function, and the invite page on Firebase Hosting (https://tend-6035a.web.app). One Supabase project serves development and the trial (decided 23 Dec 2026); `app/env/dev.json` is the env file for releases too.

## 8. The trial, and what is still open

**To record during the trial**

- Trial of 0.4.0 started (both phones have it): _record_.
- Friend's join time, unaided or not: _record_.
- Together habit syncing both ways: _record_.
- Push arriving on both phones, app open and closed: _record_.
- An offline double completion counted once, and a reminder clearing by push: _record_.
- Each person's item count, days used, any lost or duplicated completion, and any 3-day gap: _record_.

**Open, and needs a phone** (none blocks the trial)

- Autostart and the battery setting read correctly by the reminder checklist on the owner's phone.
- Dark mode: outdoors and at night, switching while open, the system bars, the opening screen, and the widget in both looks on HyperOS.
- The widget, redrawn for 0.4.1 and never seen on a phone yet: place it, make it smaller and larger, press a circle with the app closed, and read its title again in the evening.
- **Send the invite** opening the phone's list of apps. The Settings Reminders switch.
- A second phone maker (stack spike item 4, tech spec 13).
- Whether swiping Tend away on HyperOS drops its reminders until it is next opened (RV8).
- Two accounts on one phone; the hourly task's round; the network coming back.

**Open, on any PC**

- The one-page install guide: Autostart, battery and floating notifications on HyperOS, and "install unknown apps" for the browser used.
- Reading at start is slow with heavy data: about 1.9 s before Today shows with 50,000 entries, against 1.5 s. Fix when someone has that much history: read recent entries first, or use `period_cache`.
- A transaction open at the sync horizon, which PGlite cannot test (v0.2 step 22).

Known bugs are in [tend-fix-list.md](tend-fix-list.md): the review of 31 Dec 2026 found 39 (RV items). The 13 to fix first, RV14 to RV19 and the 2 decided by the owner are done, for 0.4.1; 18 are open.

## 9. Making a release

No CI, by the owner's choice; checks run in the pre-push hook (`tool/check.sh`; install the hook in each clone with `sh tool/install_hooks.sh`). Releases are made on the home PC.

1. Bump `version` in `app/pubspec.yaml` (name and build number; the build number must go up for Android to update).
2. `flutter build apk --release --split-per-abi --dart-define-from-file=env/dev.json` from `app/` (without the env file the build is solo only, with no sign-in or sync). `app/android/app/google-services.json` must be there too, or the build has no push. It signs with the release key named in `app/android/key.properties` (git-ignored). The key is `D:\Android\keys\tend-release.jks`, alias `tend`, certificate `CN=Tend`; the owner keeps the key and its password backed up. Without them no update can be installed over this release.
3. Check the signature: `apksigner verify --print-certs` should show `CN=Tend`.
4. `gh release create vX.Y.Z --draft ...` with the arm64 and armv7 APKs renamed `tend-X.Y.Z-<abi>.apk`, **and the same two again as `tend-arm64.apk` and `tend-armv7.apk`**: the invite page links to `releases/latest/download/tend-arm64.apk`, so it always offers the newest release. Check the draft, then publish. The repository is public, so published APKs are public.
5. The invite page (`site/`, https://tend-6035a.web.app) changes only when its files do: `npx firebase-tools deploy --only hosting` from the repo root, after `npx firebase-tools login` once per PC.

Builds signed with the debug key (everything before 0.1.0) cannot be updated to a release build: uninstall once, then bring in a backup.

Both phones run release-signed builds, so test builds need the release key too (home PC). `--android-project-arg=tendDebugKey=true` signs with the debug key, for a phone that has no release build. Test reminders in a release build (`flutter run --release`): HyperOS kills a debug build's background process.
