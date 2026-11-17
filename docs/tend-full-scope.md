# Tend: full app plan

Consolidated plan for the Tend redesign: vision, goals, scope, product design, technology, decisions, roadmap and open questions. As of 17 Nov 2026.

**Sources:**

- Project docs `tend-redesign/00`–`09`. Live brief: https://claude.ai/artifact/NiKQ86oBkQbxJv7Sy5GskR
- MVP scope: https://claude.ai/artifact/VJvAUypAxrujHKjg9okRgq
- Research: `research/habit-app-survey.md` (17 apps) and `research/habit-science.md` (Atomic Habits, The Power of Habit).

The build-level spec for v1 is in `TEND_MVP_AGENT_BRIEF.md`.

---

## 1. Vision

**Tend remembers everything recurring in your life, so you don't have to, and lets someone have your back.**

People carry a constant background list: clean the fridge, service the car, renew the domain, drink water, go to the gym. Tracking it is mental load, and most apps add to that load with setup, forms and choices. Tend takes the list off your mind. You tell it once, it works out what is due, and marking something done takes one tap.

Some things are easier with another person. Tend lets you share responsibility for a task, or keep up a habit together with a friend by collaborating or competing. The app works fully on your own; the social side is an amplifier, never a requirement.

**What changes from the old Tend:**

- It becomes social.
- It adds habits.
- It drops the asset inventory and lifecycle features.
- It moves from an offline-only web app to a phone-first app.
- Sync becomes a core requirement.

The scheduling engine and append-only history carry over.

## 2. Audience

| Phase    | Who                                                                                         |
| -------- | ------------------------------------------------------------------------------------------- |
| v1 (MVP) | The owner and one friend, both on Android                                                   |
| After v1 | Anyone: one person alone, or with others socially. The two are distinct but can be combined |

First-run onboarding must be seamless for anyone from day one, even though v1 has only two users.

## 3. Goals, measures, principles

Tend succeeds when people stop keeping recurring things in their heads. Every product decision is judged against that.

### Goals

1. **Lower mental load.** The app decides what is due and when; the person only acts.
2. **Make doing it effortless.** Adding takes seconds; marking done takes one tap.
3. **Work alone, better together.** Fully useful for one person; another person can share the work or the motivation.
4. **Keep people going.** Encourage consistency, and make it easy to get back on track after a miss.

The goals are not yet ranked (open question, section 13).

### Long-term success measures (targets, to validate once there are more users)

| Measure                                               | Target                         |
| ----------------------------------------------------- | ------------------------------ |
| Time to add an item from a preset or one line of text | Under 10 seconds               |
| Taps to mark done from a notification or widget       | 1                              |
| New users who need Settings in their first week       | Close to none                  |
| Visible choices on any one screen or step             | 3 or fewer for the main action |
| Items done on time, week 4 vs week 1                  | Rising, not falling            |

v1 uses pass/fail criteria for two users instead (section 10).

### Product principles

- **Decide for the user, then let them adjust.** Smart defaults first, options second, advanced options out of sight.
- **One thing per screen.** Each screen has one primary action.
- **No forced classification.** People never pick between task, chore and habit; the app adapts.
- **Social is optional.** The core loop never depends on another person.
- **Consequences are opt-in.** By default a miss costs nothing, and skips and pauses are neutral. Any item can turn on consequences: a strict streak, lost strength or points, a partner told, an agreed stake. A global setting sets the default for new items; it starts off.
- **Facts are kept faithfully.** What happened is recorded once and never silently rewritten; scores and streaks are derived from it.
- **Private by default.** Nothing is visible to anyone else until explicitly shared.
- **Your data stays yours.** Offline-first: solo items need no network or account. Shared items save on the phone and sync when back online. Full export at any time.

## 4. Scope

**Scope test:** does it help someone keep up with something recurring, with less thinking? If it adds a choice, a screen or a field, it must remove more load than it adds.

| In scope              | Examples                                                                  |
| --------------------- | ------------------------------------------------------------------------- |
| Home upkeep           | Clean the fridge, change bedsheets, descale the kettle, seasonal chores   |
| Maintenance of things | Car service every 10,000 km or 12 months, AC filter, water purifier       |
| Life admin            | Renew insurance, pay a bill, renew a domain, back up the phone            |
| Basic habits          | Drink water, read 20 minutes, gym 3x/week                                 |
| Self-tracking         | Mood, energy, simple fitness counts (after the consolidated habit vision) |
| Shared work           | A chore or bill that either of two people can mark done                   |
| Doing it together     | The same habit kept by two people, collaborating or competing             |

- **Parked:** asset inventory (purchase price, vendor, warranty, lifecycle, replacement planning). Upkeep tasks on things stay.
- **Moved elsewhere:** finances (budgets, expenses, accounts) go to a separate app. Tend may record a cost on a completion but does no accounting.
- **Non-goals:**
  - full to-do or project management
  - calendar replacement
  - public social network (feeds, followers, strangers, permanent leaderboards)
  - medical records or clinical tracking
  - password or secret storage

## 5. Modes: who an item is for

Every item has exactly one mode. Personal and social items live side by side in Today.

|                        | Just me                | Shared ("One of us does it")                 | Together ("We each do it")                          |
| ---------------------- | ---------------------- | -------------------------------------------- | --------------------------------------------------- |
| What it is             | My item, only I see it | One item, several people responsible         | Each person has their own copy, linked              |
| Done means             | I mark it done         | Anyone marks it done; done for everyone      | Each marks their own                                |
| Typical use            | Most upkeep and habits | Household chores, shared bills, a shared car | Gym 3x/week with a friend                           |
| Social layer           | None                   | Who did it, fairness over time               | Collaborate (shared goal) or compete (short rounds) |
| Needs account and sync | No                     | Yes                                          | Yes                                                 |

**Shared: "Who does it?"** (shown only after choosing Shared; defaults to Anyone):

| Option           | Done when                                                                                                                                                                                     | Reminders go to                   |
| ---------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------- |
| Anyone (default) | The first person marks it done                                                                                                                                                                | Everyone                          |
| Take turns       | Whoever's turn it is marks it done; the turn moves on. A skip keeps the turn with you. Someone else doing it on your turn counts, and the turn moves on from you                              | The person whose turn it is       |
| Everyone         | Each member has done their part ("2 of 3 done"). If the window closes early, it is recorded as partly done, not failed. The group streak counts only full windows; a partial window pauses it | Those who haven't done their part |

More options (hidden): always the same person, whoever did it least recently, random.

**Together:**

- **Collaborate (default):** a shared goal ("24 gym sessions between us this month"), with cheers and nudges.
- **Compete (opt-in):** short rounds that reset weekly, scored on each person's completion rate against their own target, not raw totals.
- Provisional: the pairing links people and the goal, not schedules. Each person keeps their own schedule. Competing targets lock at round start.
- Leaving turns each copy into a Just me item, and everyone keeps their history.

**Rules for social items:**

- Sharing is per item.
- Notes, mood and self-tracking are never shared unless marked.
- Anyone can leave quietly; others see "left".
- No permanent leaderboards and no broken-streak announcements.
- An item is never both Together and Shared.

## 6. Item model

One kind of thing, an **item**. The app changes how an item is shown, never what the user must choose.

| Part            | Holds                                                                                                                                                    |
| --------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Name            | "Clean the fridge", "Gym"                                                                                                                                |
| Schedule        | Every day, Mon/Wed/Fri, 3x a week, every 6 months, every 10,000 km, or no schedule                                                                       |
| Mode            | Just me, Shared or Together                                                                                                                              |
| Measure         | Check (default), amount (number + unit + target, at least or at most) or rating (a scale). Durations, counts, limits and habits to avoid are all amounts |
| Reminder        | Time of day and how early (optional)                                                                                                                     |
| Minimum version | A smaller version that still counts (provisional, mechanics open)                                                                                        |
| Details         | Checklist, notes, meter (km), cost on completion (hidden until opened)                                                                                   |
| Consequences    | Strict streak, lost strength or points, partner told, agreed stake (off unless turned on)                                                                |

**Display adapts:**

| Item is              | Shown as                              |
| -------------------- | ------------------------------------- |
| Frequent             | Streak and strength, small grid       |
| Infrequent           | Next due and last done                |
| Usage-based          | Distance or hours until due           |
| Count                | Progress to today's target            |
| Rating               | Today's rating and a trend            |
| To avoid (at most 0) | Days since the last slip              |
| No schedule          | Last happened, how often              |
| Social               | Who did it, or the partner's progress |

**History:**

- Each completion is a fact: who, when, outcome (done, skipped, missed), optional amount or rating, optional level (full or minimum), optional cost.
- Facts are never edited; corrections are new facts. Streaks and scores are always computed.

**Carried over from the old Tend:**

- the scheduling strategies (calendar, fixed interval, after completion, usage, condition, event)
- grace days, pause and skip
- append-only completions, corrections and measurements

**Changes:**

- Add "X times per period, any days" and "no schedule".
- Add amounts and ratings to completions, and measure with direction to items.
- Add owners, mode and Together links.
- Derive occurrences instead of storing them: store only facts (done, skipped, snoozed, cancelled) tagged with item and due date. "Missed" is derived after the grace period. This is provisional.
- Add a completion level for the minimum version.
- Keep reminders open to non-time triggers, for habit stacking later.

## 7. UX and navigation

**Rule of the house:** minimal cognitive load. Hick's law applies everywhere.

| Tab        | Purpose                                                                          | Primary action    |
| ---------- | -------------------------------------------------------------------------------- | ----------------- |
| Today      | What needs doing now, by morning, afternoon, evening and anytime; overdue on top | Tap to mark done  |
| Everything | All items by next due; search, simple filters                                    | Open an item      |
| People     | Shared and Together items, partners, invites, nudges, cheers                     | Invite or respond |
| You        | Progress, weekly review, settings, export                                        | Read the review   |

**Adding an item:**

1. What? One text field or a preset.
2. When? Pre-filled, at most three suggestions.
3. Who's it for? Not asked for solo items.
4. Save. Everything else goes under More options.

**Schedules:**

- A tappable sentence ("Every **2 weeks** on **Sun**, counting from **fixed dates**") with a live preview of the next dates.
- Smart defaults from the name. Typing works too, echoed back as the sentence.
- "Counting from" is in plain words: on fixed dates, or from when I last did it.

**Who's it for:**

- The default is just your avatar.
- "+ Add someone" shows two outcome cards: "One of us does it" (Shared) or "We each do it" (Together), then only that choice's follow-up.

**Rules:**

- three or fewer visible choices
- one primary action per screen
- defaults over options
- plain words
- one-tap done from Today, notification and widget
- undo instead of confirm
- empty states teach
- no guilt

**UI references** (borrow patterns, not looks):

| App                 | Take                                                                                  |
| ------------------- | ------------------------------------------------------------------------------------- |
| Duolingo            | Small celebrations, streak freeze, friend quests, weekly leagues, personality in copy |
| Apple Fitness rings | One glanceable daily shape, friend sharing                                            |
| Tody / Sweepy       | Upkeep shown as gradually getting "dirtier"                                           |
| Streaks             | One-tap tiles                                                                         |
| Things 3            | Calm style, a Today that feels finished                                               |
| Finch               | Warmth for self-care                                                                  |
| HabitKit            | Year grid                                                                             |

Avoid guilt notifications, currencies, shops, lives, room-by-room setup and paywalled widgets.

**Off the phone (later):**

- PC layout: sidebar, list and detail.
- Calendar views with drag and drop, bulk actions, keyboard-first shortcuts, paste-a-list setup, wide review screens.
- Phone is primary; PC is for planning and review.

## 8. Habits

Habits are ordinary items. The consolidated habit vision is still to be written. It will run every candidate feature through the scope test and Hick's law, keep the smallest set, and list the rest as later with reasons.

**Agreed:**

- Basic habits and self-tracking are both in scope.
- Habits use the same model and history.
- Streaks show current and best, per scheduled window.
- Consequences are off by default.
- Three measures: check, amount, rating.
- **Never miss twice:** a streak survives one missed window and ends on the second. Skips are neutral. A strict streak is opt-in.
- Minimum version (two-minute rule): provisional. It counts fully for the streak and at half weight for strength.
- Small wins: first week, 10th time, best streak beaten.
- Difficulty suggestions: raise an easy target, or shrink an often-missed one.
- Logging feels rewarding.

**Candidate features:**

| Status      | Features                                                                                                                                                                  |
| ----------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Likely      | Strength score (Loop-style); current and best streak; year grid; count targets; X per week any days; skip vs fail, pause or vacation; time-of-day groups; a note on a log |
| Yes         | Habits to avoid (amount at most); mood and energy (rating); collaborate or compete (Together)                                                                             |
| To evaluate | Points and custom rewards; Health Connect / Apple Health auto check-ins; penalties                                                                                        |
| Later       | Habit stacking; identity line; slip triggers and replacement routines; keystone and mood insights; location reminders                                                     |

## 9. Technology

**Platform must:**

- give one-tap done from widgets and notifications
- fire reminders with the app closed and offline
- send server push for social items
- read health data later
- run on Android and iOS
- offer PC as a secondary screen

**Provisional stack (changed 17 Nov 2026):** Flutter (Dart) for Android and iOS, Flutter web or desktop for PC later, and PowerSync (Flutter SDK) for local-first storage and sync.

| Option              | Why not chosen (for now)                                                                                                                                                                                |
| ------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| PWA (current Tend)  | No widgets, weak iOS push, no offline reminders while closed, no health data                                                                                                                            |
| Expo (React Native) | Was the first choice. Dropped for Flutter: the v1 model changes the domain enough that reusing the TypeScript code saves little, and Flutter's notification and PowerSync support are as good or better |
| Capacitor           | UI is being redesigned anyway; PowerSync support newer                                                                                                                                                  |
| Tauri               | Mobile ecosystem younger; PowerSync alpha                                                                                                                                                               |

**Reuse:**

- The TypeScript `domain` and `application` are ported to Dart, with their tests as the behaviour reference. Parked areas (assets, attachments, alerts, calendar, insights) are not ported.
- `contracts` become Dart repository interfaces
- new SQLite/PowerSync adapter in Dart
- `apps/web` replaced by the Flutter app

**Sync server:**

- One hosted backend by the owner (a single Supabase project at first).
- Everyone in a social group uses the same server.
- The backend choice (Supabase + PowerSync) is to be re-evaluated, with realistic self-hosting as a criterion.

**Self-hosting (later; proposed design):**

- No server question at first launch.
- At sign-in, a small "Use your own server" link opens a URL field.
- Invite links carry the server address, so a friend connects automatically.
- **Push problem:** Android push needs the app's Firebase credentials, so self-hosted servers need a push relay run by the owner, or must go without push.
- **Sign-in problem:** Google needs an OAuth client per server; email needs a mail server. Email links are the easier path for self-hosters.
- **Setup effort:** Supabase's Docker stack plus PowerSync's open edition is realistic for technical users only.
- **v1 groundwork:** the server address is one config value; server logic stays in plain Postgres; the JSON export can be restored.

**Distribution and cost:**

- Android first, shared as an APK.
- App stores much later; iOS builds delayed.
- Flutter is free; APKs build locally with the Android SDK (or in CI).
- Store fees: Apple yearly, Google Play one-time.

**Encryption:** planned for later, not v1. The hosted backend's operator can read data; tell partners.

## 10. v1 (MVP) summary

Full spec: `TEND_MVP_AGENT_BRIEF.md`. Live scope doc: https://claude.ai/artifact/VJvAUypAxrujHKjg9okRgq

v1 is for the owner and one friend, on Android, as an APK. It ships in three stages. Sync is the heavy part, so it waits, and the easy sync case (Together) comes before the hard one (Shared).

| Stage         | Ships                                                                              | Backend                     | Tests bet |
| ------------- | ---------------------------------------------------------------------------------- | --------------------------- | --------- |
| v0.1 Solo     | Items, schedules, presets, Today, Everything, reminders with Done, streaks, export | None                        | B1, B2    |
| v0.2 Together | Sign-in, invites, People tab, one Together habit (collaborate), cheers, push       | Hosted Supabase + PowerSync | B4        |
| v0.3 Shared   | "One of us does it" with Anyone only                                               | Same                        | B3        |

**Bets:**

- **B1:** Tend takes recurring things off our minds.
- **B2:** Logging is effortless enough to keep doing.
- **B3:** Sharing removes "did you do X?" coordination.
- **B4:** Doing a habit together makes us more consistent.

**Success criteria** are pass/fail per stage:

- daily use on at least 5 days a week
- at least 10 items each, with no other reminder app
- add in under 10 seconds
- 1-tap done
- the friend joins in under 5 minutes unaided
- no "did you do X?" messages
- Together on-time rate at least the solo rate
- recovery after a miss
- no lost or duplicated completions

**Stop rule:** if either person stops logging for 3 days in a stage, pause features and find out why.

**Build order:**

1. Stack spike
2. v0.1
3. Sync spike (two-phone sync, push, local-to-account move)
4. v0.2
5. v0.3 (including the offline double-completion test)
6. Review

## 11. Roadmap after v1

The order is indicative; trial results decide it.

| Phase | Likely contents                                                                                                                                                                                                                                                                                                                            |
| ----- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| v1.x  | Take turns and Everyone for Shared; compete rounds for Together; widget if not yet shipped                                                                                                                                                                                                                                                 |
| v2    | Consolidated habit vision features: strength score, minimum version, milestones, difficulty suggestions, ratings (mood, energy), habits to avoid. Usage-based schedules (km, hours) in the UI. Fuller schedule text parsing. Details (checklist, notes, meter, cost). Weekly review. Consequences. PC web build with calendar and keyboard |
| Later | iOS and app stores; self-hosting; encryption; Health Connect / Apple Health; location reminders; habit stacking; insights                                                                                                                                                                                                                  |

## 12. Decisions log

| Area                          | Decision                                                                                          | Status                      |
| ----------------------------- | ------------------------------------------------------------------------------------------------- | --------------------------- |
| Goal                          | Lower the mental load of keeping up with recurring things                                         | Decided                     |
| Users                         | One person alone or with others; distinct but combinable                                          | Decided                     |
| v1 audience                   | Owner and one friend; onboarding seamless for anyone                                              | Decided                     |
| v1 shape                      | Three stages: Solo, then Together, then Shared                                                    | Decided                     |
| Social modes                  | Shared (one item, many owners) and Together (linked copies)                                       | Decided                     |
| Shared reminders and rotation | Per item via "Who does it?" (Anyone, Take turns, Everyone)                                        | Decided (Anyone only in v1) |
| Together schedules            | Each person keeps their own; pairing links people and goal                                        | Provisional                 |
| Leaving                       | History stays; sync stops; item becomes Just me                                                   | Decided                     |
| Habits                        | Basic habits and self-tracking, from a consolidated vision                                        | Decided; vision not written |
| Never miss twice              | Streak survives one miss                                                                          | Decided                     |
| Minimum version               | In the first release per the brief; v1 scope moves it to v2                                       | Open                        |
| Asset inventory               | Parked; upkeep tasks stay                                                                         | Decided                     |
| Finances                      | Separate app                                                                                      | Decided                     |
| UX rule                       | Minimal cognitive load; Hick's law                                                                | Decided                     |
| Primary device                | Phone; PC secondary                                                                               | Decided                     |
| Tech stack                    | Flutter (Dart), PowerSync; replaces the earlier Expo choice                                       | Provisional (spike)         |
| Occurrences                   | Derived from facts, not stored                                                                    | Provisional                 |
| Account split                 | Solo works offline without an account; account turns on sync                                      | Decided                     |
| Encryption                    | Later, not v1                                                                                     | Decided                     |
| Backend                       | Hosted Supabase + PowerSync for v1; re-evaluate with self-hosting in mind                         | Open                        |
| Phones                        | Android for owner and first partner                                                               | Decided                     |
| Distribution                  | APK first; stores much later                                                                      | Decided                     |
| iOS                           | Delayed                                                                                           | Decided                     |
| Self-hosting                  | Later; proposed: chosen at sign-in, carried by invite                                             | Proposed                    |
| Sync conflict rules           | Earlier timestamp gets credit; undo own facts only; last write wins on edits; creator's time zone | Proposed                    |

## 13. Open questions

**Product:**

- [ ] Rank the four goals for when they conflict.
- [ ] Name: keep Tend or find a better one.
- [ ] Minimum version mechanics, and whether it is in v1.
- [ ] Write the consolidated habit vision.
- [ ] Is there a real shared chore or bill for v0.3? Which habit goes first for v0.2?
- [ ] Days of use per stage (2 weeks proposed).

**Architecture:**

- [ ] Revisit the data model and sync design as a whole (occurrences, Together pairing).
- [ ] Backend: confirm Supabase + PowerSync; free-tier limits.
- [ ] Sign-in method for v0.2 (email code vs Google).
- [ ] Push transport (Firebase Cloud Messaging proposed).

**Migration:**

- [ ] What moves from the current Tend repo, what is retired, and whether existing data is imported or started fresh.

## 14. Risks

| Risk                                                                | Mitigation                                                      |
| ------------------------------------------------------------------- | --------------------------------------------------------------- |
| Offline sync conflicts lose or duplicate completions                | Derived occurrences; conflict rules as tests; Shared last       |
| APK install friction blocks the friend                              | One-page guide; first install on a call                         |
| Widgets need native code                                            | Widget is a Should                                              |
| Hosted backend limits or pausing                                    | Check free-tier terms in the sync spike                         |
| Scope creep from a rich brief                                       | Not-in-v1 list by default; the scope test                       |
| Two-person bias                                                     | Capture the friend's needs before v0.2                          |
| Feature rules confuse (streak vs strength, minimum version weights) | One main progress number per item; add rules only after v1      |
| Long Today lists recreate mental load                               | Watch in the trial; consider caps or a "this week" bucket in v2 |
