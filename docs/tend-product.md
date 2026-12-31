# Tend product plan

The product plan: vision, goals, scope, modes, habits, decisions and open questions. As of 19 Nov 2026. It says what Tend is and why; the other docs say how it behaves, looks, is built and ships (see [README.md](README.md)).

**Sources:**

- Project docs `tend-redesign/00`-`09` and the live brief and MVP scope artifacts (earlier).
- Research: [reference/habit-apps-research.md](reference/habit-apps-research.md) (six competitors) and the earlier `research/habit-app-survey.md` and `research/habit-science.md`.
- The domain model: [tend-domain-spec.md](tend-domain-spec.md).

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

### Guiding principles

Every feature, screen and change is checked against these six. If a change breaks one, it needs a stated reason in the decisions log.

1. **Simple.** As simple as possible: the fewest screens, fields, choices and concepts that do the job. If it adds a choice, a screen or a field, it must remove more load than it adds (scope test, section 4).
2. **Configurable.** Anything that can be configured is configurable by the user, with a sensible default. Defaults are never hard-coded rules (domain [X8]; settings are data, tech spec section 1).
3. **Extensible.** New item kinds, tracks, strategies and features plug in without rewriting what exists. The engagement layer is an extension on top of the core (domain section 3.1); new tables and columns need no hand-written migration (tech spec [TX18], [TX21]).
4. **Modular.** Clear layers with one-way dependencies; the domain is a pure Dart package with no Flutter, clock or I/O in it (domain section 3.1, tech spec section 2). One topic lives in one place, in code as in docs.
5. **Fast and smooth.** Instant response, no jank, no waiting on the network. Budgets: cold start under 1.5 s, mark done under 100 ms offline, Today recompute under 50 ms (tech spec section 1), checked in CI.
6. **Intuitive.** A new person can use it without instructions and without opening Settings in their first week. Smart defaults first, a few options second, the rest behind More options (domain [X10]; measures below).

Simple and configurable pull against each other; [X10] settles it: everything is configurable in the model, but the interface shows only what most people need.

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
- **Consequences are opt-in.** By default a miss costs nothing, and skips and pauses are neutral. Any item can turn on consequences: a strict streak, lost strength or points, a partner told, an agreed stake. A global setting sets the default for new items; it starts off. Streaks and strength are indicators, not penalties; consequences are things done to the person.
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
  - a full project manager or calendar replacement (task dependencies, priority and calendar blocks exist in the model but are off and hidden by default)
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
| Take turns       | Whoever's turn it is marks it done; the turn moves on. A skip keeps the turn with you. Someone else doing it on your turn counts, and the turn goes on from them                          | The person whose turn it is       |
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

One kind of thing, an **item**. The app changes how an item is shown, never what the user must choose (no forced classification).

The full model is [tend-domain-spec.md](tend-domain-spec.md). In product terms an item has a name, a schedule, a mode (just me, shared or together), a measure (check, amount or rating), an optional reminder, an optional minimum version, optional details (checklist, notes, meter, cost on completion), optional consequences (off unless turned on), its own time zone, and three behaviour switches that are worked out from the schedule.

Principles that carry over from the old Tend: the scheduling strategies, grace days, pause and skip, and append-only history. What a person did is recorded once and never silently rewritten; streaks, strength and status are computed from it.

## 7. UX and navigation

**Rule of the house:** minimal cognitive load. Hick's law applies everywhere. One primary action per screen, three or fewer visible choices, defaults over options, plain words, one-tap done, undo instead of confirm, no guilt.

Navigation is four tabs (Today, Everything, People, You). The details, screens, copy and UI references are in [tend-ux-spec.md](tend-ux-spec.md). Visual craft is in [reference/design-standard.md](reference/design-standard.md).

## 8. Habits

Habits are ordinary items. The consolidated habit vision is still to be written. It will run every candidate feature through the scope test and Hick's law, keep the smallest set, and list the rest as later with reasons.

**Agreed:**

- Basic habits and self-tracking are both in scope.
- Habits use the same model and history.
- Streaks show current and best, per scheduled window.
- Consequences are off by default.
- Three measures: check, amount, rating.
- **Never miss twice:** a streak survives one missed window and ends on the second. Skips are neutral. A strict streak is opt-in.
- Minimum version (two-minute rule): v2. Only for at-least targets. It counts fully for the streak and at half weight for strength (configurable).
- Small wins: first full week, 10th time, best streak beaten. Said in the message after Done, on the item page and under This week; never a pop-up.
- Targets can differ by weekday, for habits with a plan: run 5 km on Monday, 6 on Tuesday, 10 on Saturday. The same target every day stays the default (domain spec G3 to G3b). Names and times can differ too, and a list can alternate (VR1 to VR10).
- Start small and build up: after a good stretch Tend offers a slightly higher target, and the person accepts, adjusts or ignores it. It never rises by itself. When a target often falls short, Tend offers what usually gets done instead. (Domain spec DV4a, DV4c.)
- Logging feels rewarding.

**Candidate features:**

| Status      | Features                                                                                                                                                                  |
| ----------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Likely      | Strength score (Loop-style); current and best streak; year grid; count targets; X per week any days; skip vs fail, pause or vacation; time-of-day groups; a note on a log |
| Yes         | Habits to avoid (amount at most); mood and energy (rating); collaborate or compete (Together)                                                                             |
| To evaluate | Points, rewards and penalties (designed only as an optional extension in the domain spec, not in v1 or v2); Health Connect / Apple Health auto check-ins                  |
| Later       | Habit stacking; identity line; slip triggers and replacement routines; keystone and mood insights; location reminders                                                     |

## 9. Technology

**Platform must:** give one-tap done from widgets and notifications, fire reminders offline with the app closed, send server push for social items, read health data later, and run on Android and iOS with PC as a secondary screen.

**Stack:** Flutter (Dart), SQLite on the phone, hosted Supabase with Tend's own sync (decided 18 Dec 2026). Distribution is Android first, as an APK. The full stack, options considered, repo layout, sync, self-hosting, encryption and cost are in [tend-tech-spec.md](tend-tech-spec.md).

## 10. v1 (MVP) summary

v1 is for the owner and one friend, on Android, as an APK. It was built in three stages: v0.1 Solo, v0.2 Together, v0.3 Shared; the first v1.x features came with the third. The stages, bets, success criteria, stop rule and build order are in [tend-delivery.md](tend-delivery.md).

## 11. Roadmap after v1

The order is indicative; trial results decide it. The roadmap table is in [tend-delivery.md](tend-delivery.md).

## 12. Decisions log

| Area                          | Decision                                                                                                         | Status                      |
| ----------------------------- | ---------------------------------------------------------------------------------------------------------------- | --------------------------- |
| Goal                          | Lower the mental load of keeping up with recurring things                                                        | Decided                     |
| Users                         | One person alone or with others; distinct but combinable                                                         | Decided                     |
| v1 audience                   | Owner and one friend; onboarding seamless for anyone                                                             | Decided                     |
| v1 shape                      | Three stages: Solo, then Together, then Shared                                                                   | Decided                     |
| Social modes                  | Shared (one item, many owners) and Together (linked copies)                                                      | Decided                     |
| Shared reminders and rotation | Per item via "Who does it?" (Anyone, Take turns, Everyone)                                                       | Decided (Anyone in v1, Take turns in v1.x) |
| Together schedules            | Each person keeps their own; pairing links people and goal                                                       | Provisional                 |
| Leaving                       | History stays; sync stops; item becomes Just me                                                                  | Decided                     |
| Habits                        | Basic habits and self-tracking, from a consolidated vision                                                       | Decided; vision not written |
| Never miss twice              | Streak survives one miss                                                                                         | Decided                     |
| Minimum version               | Not in v1; ships in v2. At-least targets only; full streak credit, half strength weight (domain spec MV1 to MV8) | Decided                     |
| Weekday targets               | A target can differ by weekday; same every day is the default. v1.x (domain spec G3 to G3b)                      | Decided 27 Dec 2026         |
| Growing targets               | Offered after a good stretch, never automatic; raises weekday targets in proportion. v1.x (domain spec DV4a)     | Decided 27 Dec 2026         |
| Order after v1                | Weekday targets, small wins, notes, limit and avoid habits, growing targets, then Take turns after the v0.3 trial | Decided 28 Dec 2026         |
| Asset inventory               | Parked; upkeep tasks stay                                                                                        | Decided                     |
| Finances                      | Separate app                                                                                                     | Decided                     |
| UX rule                       | Minimal cognitive load; Hick's law                                                                               | Decided                     |
| Primary device                | Phone; PC secondary                                                                                              | Decided                     |
| Tech stack                    | Flutter (Dart), SQLite on the phone; replaces the earlier Expo choice                                            | Decided 18 Dec 2026         |
| Occurrences                   | Derived from facts, not stored                                                                                   | Provisional                 |
| Domain model                  | `tend-domain-spec.md` replaces the old tend-model proposal; built from the research                              | Decided                     |
| Docs structure                | Live docs: product, domain, tech and UX specs, delivery, fix list, README; build log as the record; reference   | Decided; archive removed 24 Dec 2026 |
| Item identity                 | One item; its behaviour profile (habit, task, chore, routine, goal) is derived from the setup, never chosen      | Decided                     |
| Time zone                     | Each item has its own fixed zone                                                                                 | Decided                     |
| Facts and periods             | A fact may name its period; done early or late is explicit                                                       | Decided                     |
| Strength and consequences     | Strength is an indicator and always falls on a miss; consequences are opt-in things done to the person           | Decided                     |
| Heavy optional features       | Dependencies, priority and calendar blocks exist but are off and hidden by default                               | Decided                     |
| Account split                 | Solo works offline without an account; account turns on sync                                                     | Decided                     |
| Encryption                    | Later, not v1                                                                                                    | Decided                     |
| Backend                       | Hosted Supabase only, with Tend's own sync (no PowerSync service to host)                                        | Decided 18 Dec 2026         |
| Phones                        | Android for owner and first partner                                                                              | Decided                     |
| Distribution                  | APK first; stores much later                                                                                     | Decided                     |
| iOS                           | Delayed                                                                                                          | Decided                     |
| Self-hosting                  | Later; proposed: chosen at sign-in, carried by invite                                                            | Proposed                    |
| Sync conflict rules           | Earlier timestamp gets credit; undo own facts only; last write wins on edits; the item's own time zone           | Proposed                    |

## 13. Open questions

**Product:**

- [ ] Rank the four goals for when they conflict.
- [ ] Name: keep Tend or find a better one.
- [ ] Write the consolidated habit vision.
- [ ] Is there a real shared chore or bill to try Shared on? Which habit goes first for Together?
- [ ] Days of use per stage (2 weeks proposed).

**Architecture:**

- [ ] Validate the sync design on two phones ([checklist](tend-phone-checklist.md)). The data model, occurrences and Together pairing are specified in `tend-domain-spec.md`.
- [x] Backend: Supabase only, own sync (18 Dec 2026). Free-tier limits still checked in the sync spike.
- [x] Sign-in: emailed code (7 Dec 2026). Push: Firebase Cloud Messaging (21 Dec 2026).

**Migration:**

- [ ] What moves from the current Tend repo, what is retired, and whether existing data is imported or started fresh.

## 14. Risks

The risk register is in [tend-delivery.md](tend-delivery.md).
