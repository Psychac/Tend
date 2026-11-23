> **Superseded on 19 Nov 2026.** This build brief was split into [tend-domain-spec.md](../tend-domain-spec.md) (data model, derivation, behaviour), [tend-tech-spec.md](../tend-tech-spec.md) (stack, sync, backend, testing), [tend-ux-spec.md](../tend-ux-spec.md) (screens, copy) and [tend-delivery.md](../tend-delivery.md) (stages, gates, not-in-v1, open decisions). Kept for reference only.

# Tend v1 (MVP): build brief for coding agents

Status: scope agreed 17 Nov 2026. Items marked **ASSUMED** are defaults the owner has not yet confirmed (see section 13). Build them as written and keep them easy to change.

Read this whole file before writing code. If a task seems to need something listed in section 11 (Not in v1), stop and ask; do not build it.

---

## 1. What you are building

Tend is a phone app that remembers everything recurring in a person's life (chores, maintenance, life admin, habits), so they don't have to. The person tells it once; Tend works out what is due; marking something done takes one tap.

v1 is for two people: the owner and one friend. Both use Android phones and install the app as an APK. v1 ships in three stages, and each stage must work before the next begins:

| Stage             | Ships                                                                                                       | Backend                         |
| ----------------- | ----------------------------------------------------------------------------------------------------------- | ------------------------------- |
| **v0.1 Solo**     | Items, schedules, presets, Today, Everything, reminders with Done, streaks, export                          | None. Fully offline, no account |
| **v0.2 Together** | Sign-in, invites, People tab, one habit kept together (each person's own copy, linked), cheers, server push | Hosted Supabase + PowerSync     |
| **v0.3 Shared**   | "One of us does it": one item, either person marks it done                                                  | Same                            |

Build stages in order. Do not add v0.2 code paths to v0.1 screens except the groundwork in section 9.1.

## 2. Product rules (apply to every screen)

1. **Lower mental load.** The app decides what is due and when; the person only acts.
2. **One primary action per screen**, visually dominant.
3. **Three or fewer visible choices** for any main decision; the rest go behind "More options".
4. **Defaults over options.** If most people would never change a setting, don't show it by default.
5. **Plain words.** Show "Every 2 weeks" and "From when I last did it". Never show internal terms: calendar, fixed interval, completion interval, occurrence, fact, mode, Just me, Together, Shared (social wording is in section 8).
6. **Undo instead of confirm.** Marking done shows an undo toast for about 5 seconds. Never show an "Are you sure?" dialog for done, skip or pause.
7. **No guilt.** Missed items are shown calmly. Skip and pause are always one tap away. No red alarm styling, no shaming copy.
8. **Empty states teach.** A new user sees presets, not a blank list.
9. **Facts are never rewritten.** History is append-only; streaks and stats are computed from it (section 5).
10. **Private by default.** Nothing is visible to another person unless that item was explicitly shared with them.
11. **Offline-first.** Solo items need no network or account, ever.

Success targets the UI must meet: add an item from a preset or quick pick in under 10 seconds; mark done in 1 tap from Today and from the notification.

## 3. Tech stack and repo

- **Flutter (Dart)**, Android only in v1. No iOS build and no web/PC build in v1 (Flutter keeps both open for later).
- **Local storage:** SQLite via PowerSync's Flutter SDK used local-only in v0.1. This keeps one storage layer that later turns on sync.
- **Backend (v0.2+):** one hosted Supabase project (Postgres, Auth) plus PowerSync for sync.
- **Notifications:** `flutter_local_notifications` for local reminders with a "Done" action; the action handler runs in a background isolate and opens the database itself. Server push in v0.2 goes through Firebase Cloud Messaging (`firebase_messaging`) (**ASSUMED**; confirm in the sync spike).
- **Widget (Should, any stage):** an Android home-screen widget (`home_widget` plus some Kotlin). It must never block a stage.

**Existing repo (current Tend, a web PWA in TypeScript).** The stack changed from Expo to Flutter, so the TypeScript packages are not reused as code. They stay on `main` as the reference for behaviour. Plan:

| Old                       | Plan                                                                                                                                                              |
| ------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `packages/domain`         | Port to Dart, extending for the v1 model. Keep scheduling strategies, grace days, pause, skip, append-only facts. Port its unit tests as the behaviour reference. |
| `packages/application`    | Port only what v1 needs (due, logging, undo, corrections, export). Assets, attachments, alerts, calendar and insights are parked.                                 |
| `packages/contracts`      | Becomes Dart repository interfaces                                                                                                                                |
| `packages/infrastructure` | New SQLite/PowerSync adapter in Dart                                                                                                                              |
| `apps/web`                | Not extended. The new app is `app/` (Flutter).                                                                                                                    |

The Dart domain lives in its own pure-Dart package (`packages/tend_domain`) with no Flutter imports, so its tests run with plain `dart test`.

Where this brief and the existing TypeScript domain disagree, follow this brief for behaviour. Note any conflict in the PR description.

The type sketches in section 4 are written as TypeScript for shape only. Implement them as Dart sealed classes and enums.

**Spikes come first** (each is a gate):

- **Stack spike, before v0.1:**
  1. The Dart domain package passes its tests, and runs inside the Flutter app.
  2. PowerSync works local-only on a phone.
  3. A reminder fires with the app closed and its Done button records a completion.
  4. An Android home-screen widget shows Today.
  5. Web build check: skipped, since PC is out of v1.
- **Sync spike, before v0.2:**
  1. Two phones sync a Together item.
  2. A server push reaches the other phone.
  3. Items created with no account move into a new account on sign-in, with no duplicates.

## 4. Data model

One kind of thing: an **item**. Chores, maintenance, admin and habits are all items. The user never picks a type; the display adapts (section 6.5).

### 4.1 Item

```ts
type Item = {
  id: string; // UUID, generated on device
  name: string;
  schedule: Schedule;
  measure: Measure;
  slots?: string[]; // when in the day: 'morning' | 'afternoon' | 'evening' | "HH:mm" local. Empty = anytime. Also decides the Today group and reminder time
  graceDays: number; // default 0 for daily, 1 for weekly+, 3 for monthly+ (ASSUMED)
  timezone: string; // IANA zone of the creator's device at creation
  mode: 'solo' | 'together' | 'shared'; // 'solo' only in v0.1
  createdBy: string; // local user id; becomes the account id after sign-in
  createdAt: string; // ISO UTC
  archivedAt?: string;
  presetId?: string;
};
```

Pauses are stored as records, not as a flag: `Pause = { id, itemId, from: date, to?: date }`. Windows that fall inside a pause are neutral (section 5).

### 4.2 Schedule

Map these to the existing domain strategies where they exist. Add `perPeriod` and `none` if missing.

```ts
type Schedule =
  | {
      kind: 'interval';
      every: number;
      unit: 'day' | 'week' | 'month' | 'year';
      countFrom: 'fixed' | 'lastDone';
      start: string; /* ISO date */
    }
  | { kind: 'weekdays'; days: (0 | 1 | 2 | 3 | 4 | 5 | 6)[] } // e.g. Mon, Wed, Fri
  | { kind: 'perPeriod'; times: number; period: 'week' | 'month' } // "3 times a week, any days"
  | { kind: 'none' }; // log when it happens; never due
```

- `countFrom: 'fixed'` ("On fixed dates") means the next due date follows the calendar, whether or not the last one was done late.
- `countFrom: 'lastDone'` ("From when I last did it") means the next due date is the last done date plus the interval.
- Usage-based (km, hours), event and condition schedules exist in the domain but are **not exposed in v1**.

### 4.3 Measure

```ts
type Measure =
  | { kind: 'check' } // default
  | { kind: 'count'; target: number; unit: string }; // "8 glasses"; at least target
```

"At most" amounts, ratings (mood or energy) and habits to avoid are not in v1.

### 4.4 Facts (history)

Every user action that changes history is a new row. Rows are never edited or deleted.

```ts
type Fact = {
  id: string; // UUID
  itemId: string;
  windowKey: string; // ISO date that identifies the window (section 5.1)
  slot?: string; // which of the item's slots this is about, when it has several a day (section 5.1)
  userId: string;
  kind: 'done' | 'skipped' | 'undo';
  amount?: number; // count measures: amount logged in this fact
  at: string; // ISO UTC timestamp
  tz: string; // device IANA zone at the time
  undoes?: string; // for kind 'undo': id of the fact it cancels
};
```

- **Undo** writes an `undo` fact pointing at the user's own earlier fact. A user can only undo their own facts.
- **Corrections** (for example, "I did it yesterday") are new facts with the right `windowKey`.
- **Occurrences are derived, never stored.** "Missed" is never written. It is derived when a window ends with no `done` fact.

## 5. Derivation rules

All of this is pure Dart in `tend_domain`, deterministic, and unit-tested.

### 5.1 Windows

A window is the span in which one completion is expected.

| Schedule           | Window                                              | windowKey    |
| ------------------ | --------------------------------------------------- | ------------ |
| interval, fixed    | From one due date to the day before the next        | The due date |
| interval, lastDone | From the due date (last done + interval) until done | The due date |
| weekdays           | That day                                            | The date     |
| perPeriod week     | Monday–Sunday (**ASSUMED** week start: Monday)      | The Monday   |
| perPeriod month    | Calendar month                                      | The 1st      |
| none               | No windows; never due, never missed                 | The log date |

**Slots (several times a day).** `slots` says when in the day something is due. A day part stands for a representative time (Morning 08:00, Afternoon 13:00, Evening 19:00); a specific time is an `"HH:mm"`.

- One slot or none: the day is still one window. The slot only sets the Today group and the reminder time.
- Two or more slots, on **weekdays** schedules and **every-day** intervals counted from fixed dates only: each due day has **one window per slot**. They share the `windowKey` (the date) and are told apart by the fact's `slot`. Each slot is done, skipped or missed on its own, and a slot's window runs to the end of that day (plus grace). Other schedules use only their first slot.
- A fact with no `slot` counts for the item's first slot. This keeps older history valid when slots are added later.
- Count measures: the target applies to each slot.

Use the **item's timezone** for day boundaries. A window's outcome is final at window end plus `graceDays`.

### 5.2 Window outcome

Count only `done` facts that have not been undone.

- **check:** done if at least one `done` fact.
- **count:** done if the sum of `amount` is at least the target. Partial progress is shown, but the window counts as done only when the target is reached.
- **perPeriod:** done if the number of done facts (on distinct days) is at least `times`.
- **skipped:** a `skipped` fact and no `done`. This is neutral.
- **paused:** the window lies inside a pause. This is neutral.
- **missed:** none of the above, and the window plus grace has ended.
- **open:** the window is still running.

### 5.3 Streaks: "never miss twice"

- Walk windows in order, ignoring neutral ones (skipped, paused). For an item with several slots a day, a streak counts **days**: a day is missed if any slot was missed, done if at least one was done and none missed.
- The **current streak** is the number of done windows since the streak began.
- **One missed window does not end the streak.** A second missed window in a row (neutral windows between them don't separate them) ends it. A missed window adds 0 to the count.
- The **best streak** is the maximum ever, computed from history.
- Show streaks for **frequent** items only: an expected rate of at least one window per week.

### 5.4 What is due

- **Today:** items with an open window whose due date is today or earlier (overdue first), plus perPeriod items not yet met this period. An item with several slots a day shows **one row per open slot**, each in its own group.
- **Overdue:** the window's due date has passed and it is still within grace. Once past grace, the window becomes missed and the next window opens. The app never stacks multiple missed copies of one item.
- **Everything:** all active items sorted by next due date. Items with no schedule sort last, by last logged.

## 6. Screens (v0.1)

Bottom tabs: **Today · Everything · You**. People arrives in v0.2. The "+" add button sits on Today and Everything; it is not a tab.

### 6.1 Today

- Groups: **Morning** (slot before 12:00), **Afternoon** (12:00–16:59), **Evening** (17:00 or later), **Anytime** (no slot). **Overdue** sits above all groups.
- Each row shows the name and one plain status line (6.5). Tapping the row's check marks it done, with a small tick animation, a haptic and an undo toast.
- A count item increments by 1 per tap and shows "3 of 8". Long-press opens an amount entry.
- Swipe or a row menu offers Skip, Pause, Edit. There is one primary action per row: done.
- When everything is done, show a clear "All done for today" state.
- Empty first run: show presets (6.3), not a blank list.

### 6.2 Everything

All items sorted by next due, with search. Tapping opens the item detail: the schedule sentence, the next 4–5 dates, streaks or last done, a recent 4-week grid, and Edit, Pause, Archive and Export.

### 6.3 Add an item (under 10 seconds)

1. **What?** One text field plus a preset list below it (6.4). Typing filters presets.
2. **When?** Pre-filled from the preset or name, with exactly **3 quick picks** plus "Custom".
   - Custom is a tappable sentence: Every **[2] [weeks]** on **[Sun]**, counting from **[fixed dates | when I last did it]**. Tapping a bold part changes only that part.
   - Show a live preview of the next 4–5 dates.
3. **Time of day** (visible, not under More options): **Anytime** (default), **Morning**, **Afternoon**, **Evening**, and **+ Specific time**. On daily and weekday schedules, more than one can be chosen ("Morning and evening", or 8:00 am and 8:30 pm). On other schedules choosing one replaces the last.
4. **Save.** Count target and grace sit under "More options".

Typed schedules (Should): parse only simple patterns ("every 3 days", "every 2 weeks", "3 times a week", "every Monday", "daily"). Echo the result back as the tappable sentence. If parsing fails, keep the quick picks. Never block saving.

### 6.4 Presets (ASSUMED list; easy to edit in one file)

| Preset                | Default schedule                        | Measure          |
| --------------------- | --------------------------------------- | ---------------- |
| Change bedsheets      | Every 2 weeks, from when last done      | check            |
| Clean the fridge      | Every month, from when last done        | check            |
| Descale the kettle    | Every 2 months, from when last done     | check            |
| Water plants          | Every 3 days, from when last done       | check            |
| Take out the trash    | Weekdays: user picks (default Mon, Thu) | check            |
| Vacuum                | Every week                              | check            |
| Clean the bathroom    | Every week                              | check            |
| Clean the AC filter   | Every 3 months                          | check            |
| Water purifier filter | Every 6 months                          | check            |
| Wash the car          | Every 2 weeks                           | check            |
| Car service           | Every 12 months, fixed                  | check            |
| Pay electricity bill  | Every month, fixed date                 | check            |
| Renew insurance       | Every year, fixed date                  | check            |
| Renew a domain        | Every year, fixed date                  | check            |
| Back up the phone     | Every month                             | check            |
| Drink water           | Daily                                   | count, 8 glasses |
| Read                  | Daily                                   | check            |
| Go to the gym         | 3 times a week                          | check            |
| Walk                  | Daily                                   | check            |
| Stretch               | Daily                                   | check            |

### 6.5 Display adapts automatically

| Item is                          | Status line and detail show           |
| -------------------------------- | ------------------------------------- |
| Frequent (daily, several a week) | Current and best streak, 4-week grid  |
| Infrequent (monthly, yearly)     | "Next: Sun 23 Nov · last done 12 Oct" |
| Count                            | "3 of 8 glasses today"                |
| perPeriod                        | "2 of 3 this week"                    |
| No schedule                      | "Last: 4 days ago"                    |
| Together (v0.2)                  | Adds the partner's progress           |
| Shared (v0.3)                    | Adds "Done by Asha, Tue"              |

Schedule sentences: "Every 2 weeks on Sunday · next: Sun 23 Nov", "3 times a week · 2 of 3 done this week".

### 6.6 You

Settings (notifications, default grace, week start), **Export** (all items, pauses and facts as JSON; a valid file even with zero items) and About. No other settings in v1.

## 7. Reminders (v0.1)

- These are local notifications, scheduled on device. They must fire offline with the app closed.
- A slot is its own reminder: one notification per open slot, at the specific time or the day part's representative time. Done acts on that slot.
- Each notification has a **Done** action that writes a `done` fact without opening the app, plus a tap target that opens the item.
- Reschedule notifications after any change to an item, its facts or its pauses. Schedule at most the next window per item.
- Ask for notification permission when the first reminder is set, not at first launch.
- From v0.3, a Shared item's reminder on the other phone is cleared when the partner marks it done (by push).

## 8. Social stages

The user-facing wording when adding someone: **"We each do it"** (Together) and **"One of us does it"** (Shared). The words Together and Shared may appear in the People tab and on the item once set up, never during creation.

### 8.1 v0.2 Together

- **Flow:** item detail → "+ Add someone" → sign in (if not already) → choose "We each do it" → set a monthly target for the pair (e.g. "24 sessions between us") → share the invite.
- Each person has **their own item copy**, with their own schedule and facts. A `pairing` links the copies and holds the shared monthly target.
- **Each person writes only to their own copy.** The partner's copy is read-only to you.
- **Shown on the item:** your progress, the partner's progress, the pair's total against the monthly target, and a **Cheer** button that sends a push.
- **Server push** goes out when the partner logs the Together habit or sends a cheer. It never announces a broken streak.
- **Target changes** apply from the next month.
- **Leaving:** either person can leave quietly. Each copy becomes a solo item and history stays. The other person sees "left", not a failure.
- **Compete mode is not in v1.**

### 8.2 v0.3 Shared

- **One item, several members.** Any member can mark it done, and it is done for everyone. History shows who did it.
- **"Who does it?"** is fixed to **Anyone**. Take turns and Everyone are not in v1.
- **Reminders** go to all members. When one marks done, the others' reminders clear by push.
- **Time zone:** due dates and missed windows use the **creator's timezone**.
- **Deleting:** only the creator can delete; other members can leave.

### 8.3 Sync conflict rules (these are test cases)

| Situation                                         | Rule                                                                                                  |
| ------------------------------------------------- | ----------------------------------------------------------------------------------------------------- |
| Both mark the same Shared item done while offline | Keep both facts. The window counts as done once. Credit goes to the earlier `at`. History shows both. |
| Undo                                              | Only cancels the undoer's own fact; never the partner's                                               |
| Two edits to a Shared item's schedule             | Last write wins; the change is recorded and visible to both                                           |
| Together copies                                   | No conflicts possible: each person writes only to their own copy                                      |
| Clock skew                                        | Order by `at`, break ties by `id`; never derive outcomes from server receive time                     |

## 9. Accounts, invites, sync (v0.2)

### 9.1 Groundwork already in v0.1 (invisible)

- Supabase and PowerSync addresses live in **one config value**, not scattered constants.
- All local tables use UUIDs generated on device and include `createdBy`, so they can sync later without rewriting ids.
- Put server-side logic in plain Postgres (tables, RLS, functions) and PowerSync sync rules. Avoid features that only exist on hosted Supabase.

### 9.2 Sign-in

- Sign-in is not needed for solo use, and the app never asks for it at first launch.
- It starts when the user first taps "+ Add someone" or opens an invite.
- **Method (ASSUMED): email one-time code** (a 6-digit code typed into the app). This avoids deep-link dependence on a sideloaded APK. The owner may choose Google sign-in instead.
- On first sign-in, all local items, pauses and facts upload to the account. Replace the local user id with the account id. There must be no duplicates and no merging of two accounts.

### 9.3 Invites (ASSUMED mechanics)

- An invite = a row `{ token, kind: 'together' | 'shared', itemId, createdBy, expiresAt (7 days), usedBy? }`.
- The owner shares a link to a simple static page holding the APK download, a one-page install guide and the **invite code**. The app accepts the code by pasting it or by opening the link if already installed.
- **Friend flow:** open the link → install the APK → open the app → enter the invite code → sign in → land directly on the item.
- **Target:** under 5 minutes, unaided.

### 9.4 Backend tables (sketch; refine in the sync spike)

`profiles(id, display_name, push_token)`, `items`, `item_members(item_id, user_id, role)`, `facts`, `pauses`, `pairings(id, target, period)`, `pairing_members(pairing_id, user_id, item_id)`, `invites`.

**RLS:**

- A user reads items they are a member of, plus the partner items linked through a pairing (read-only).
- A user writes facts only as themselves and only to items they are a member of.

**PowerSync sync rules:** each user syncs their member items, their facts and pauses, and the partner items and facts linked through their pairings.

## 10. Testing and definition of done

- **Unit tests (domain/application):**
  - window generation for every schedule kind
  - outcomes, including grace and pause
  - never-miss-twice streaks
  - count and perPeriod
  - timezone day boundaries
  - undo
  - export round-trip
  - Derivation must be deterministic: the same facts always give the same result.
- **Conflict tests (v0.3):** every row of 8.3, simulated with two local databases syncing.
- **Manual checklist per stage:**
  - Add from a preset in under 10 seconds.
  - Done in 1 tap from Today and from the notification with the app killed.
  - The undo toast works.
  - Airplane mode on: everything solo works.
  - Export opens as valid JSON.

**Stage gates:**

| Stage | Done when                                                                                                      |
| ----- | -------------------------------------------------------------------------------------------------------------- |
| v0.1  | Both people use it daily for 2 weeks (**ASSUMED** duration). No lost completions. Each has 10 or more items.   |
| v0.2  | The friend joins in under 5 minutes unaided. The Together habit syncs both ways. Push arrives. 2 weeks of use. |
| v0.3  | An offline double completion reconciles to one. All 8.3 rules pass. Reminders clear by push. 2 weeks of use.   |

## 11. Not in v1 (do not build)

- Take turns, Everyone, and other rotation options
- Compete mode
- Strength score, minimum version (two-minute rule), milestones, difficulty suggestions
- Ratings, mood or energy, "at most" amounts, habits to avoid, insights
- Consequences (strict streaks, stakes, partner told)
- Usage-based, event or condition schedules in the UI
- Free-text parsing beyond the simple patterns in 6.3
- Checklists, notes, meters, cost on completion
- Weekly review
- PC or web build, calendar views, keyboard shortcuts
- iOS, app stores
- Self-hosting or "use your own server", encryption
- Health Connect, location reminders, habit stacking
- Asset inventory, finances, public feeds or leaderboards

## 12. Copy and style

- Friendly, calm and short. Celebrate completions and comebacks ("Back on track").
- Never guilt-trip, and never announce broken streaks to anyone.
- Dates are relative when close ("today", "tomorrow", "Tue") and absolute otherwise ("Sun 23 Nov").
- Tend has its own calm visual identity: generous spacing and a Today that feels finished when done. Borrow patterns from other apps (Things 3 calm, Streaks one-tap, Duolingo small celebrations), not their looks.

## 13. Open decisions (build the ASSUMED default until told otherwise)

| Decision                                       | Default to build                                 |
| ---------------------------------------------- | ------------------------------------------------ |
| Is there a real shared chore or bill for v0.3? | Assume yes; v0.3 waits if not                    |
| First Together habit                           | Any; not a code decision                         |
| Days of use per stage                          | 2 weeks                                          |
| Minimum version                                | Not in v1                                        |
| Take turns                                     | Not in v1                                        |
| Sign-in method                                 | Email one-time code                              |
| Import data from current Tend                  | Not in v1; start fresh, keep the old export      |
| App name                                       | "Tend"                                           |
| Week start                                     | Monday                                           |
| Default grace days                             | 0 daily, 1 weekly or longer, 3 monthly or longer |
| Push transport                                 | Firebase Cloud Messaging                         |
