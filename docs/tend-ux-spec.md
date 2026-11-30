# Tend UX specification

What people see and do: principles, navigation, screens, plain-words copy and style.

- **What the numbers and states mean** is in [tend-domain-spec.md](tend-domain-spec.md). This document decides how they are shown, never what they are.
- **Visual craft** (tokens, motion, components, accessibility, the done checklist) is the general standard in [reference/design-standard.md](reference/design-standard.md). It is binding for quality; this document says what Tend's screens are.
- Scope is in [tend-product.md](tend-product.md); stages are in [tend-delivery.md](tend-delivery.md).

Items marked **ASSUMED** are defaults the owner has not confirmed; build them as written and keep them easy to change.

Items marked **(after v1)** are specified here but not built in v1; the list is section 3 of [tend-delivery.md](tend-delivery.md).

---

## 1. Principles

**Rule of the house:** minimal cognitive load. Hick's law applies everywhere.

1. **Lower mental load.** The app decides what is due and when; the person only acts.
2. **One primary action per screen**, visually dominant.
3. **Three or fewer visible choices** for any main decision; the rest go behind "More options".
4. **Defaults over options.** If most people would never change a setting, don't show it by default. The model is highly configurable (domain spec X8, X10); the interface reveals that in layers.
5. **Plain words.** Show "Every 2 weeks" and "From when I last did it". Never show internal terms (section 7).
6. **Undo instead of confirm.** Marking done shows an undo toast for about 5 seconds. Never show "Are you sure?" for done, skip or pause.
7. **No guilt.** Missed items are shown calmly. Skip and pause are always one tap away. No red alarm styling, no shaming copy.
8. **Empty states teach.** A new user sees presets, not a blank list.
9. **Private by default.** Nothing is visible to another person unless that item was explicitly shared.
10. **Offline-first.** Solo items need no network or account, ever.
11. **No forced classification.** People never choose between task, chore and habit (domain spec X9).

**Targets the UI must meet:** add an item from a preset or one line of text in under 10 seconds; mark done in 1 tap from Today, from the notification and from the widget; new users need Settings in their first week close to never; no more than 3 visible choices on a main step; items done on time rising from week 1 to week 4.

## 2. Navigation

Bottom tabs: **Today · Everything · You**. **People** arrives in v0.2 (shared and together items, partners, invites, nudges, cheers). The "+" add button sits on Today and Everything; it is not a tab.

| Tab           | Purpose                                                                  | Primary action    |
| ------------- | ------------------------------------------------------------------------ | ----------------- |
| Today         | What needs doing now: Overdue, then Morning, Afternoon, Evening, Anytime | Tap to mark done  |
| Everything    | All items by next due; search and simple filters                         | Open an item      |
| People (v0.2) | Shared and Together items, partners, invites, nudges, cheers             | Invite or respond |
| You           | Progress, weekly review (after v1), settings, export                     | Read the review   |

## 3. Screens

### 3.1 Today

- Groups: **Overdue** on top, then **Morning** (slot before 12:00), **Afternoon** (12:00 to 16:59), **Evening** (17:00 or later), **Anytime** (no slot). The grouping rule is domain spec DV1.
- Each row shows the name and one plain status line (3.5). Tapping the row's check marks it done, with a small tick animation, a haptic and an undo toast.
- A count item increments by 1 per tap and shows "3 of 8". Long-press opens an amount entry.
- A limit habit shows an **allowance counting down** ("2 left") with a minus control and a "Done for today" action (domain spec 7.3; after v1). An unconfirmed day is shown calmly (section 7).
- Swipe or a row menu offers Skip, Pause and Edit. There is one primary action per row: done. On count, amount and duration items that have a minimum (after v1), long-press or the row menu also offers **Just the minimum**; it never competes with the check.
- Overdue rows show their severity (domain spec S4a) through calm visual weight and ordering, never alarm colours or shaming copy. A collapsed row reads "Overdue ×N, since Tue".
- When everything is done, show a clear "All done for today" state.
- Empty first run: show presets (3.4), not a blank list.

### 3.2 Everything

All items sorted by next due, with search. Tapping opens the item detail: the schedule sentence, the next 4 to 5 dates, streak or last done, a recent 4-week grid (a year grid for habits), and Edit, Pause, Archive and Export. One-offs that are done or skipped leave the list and appear under a Done filter, a skipped one marked "Skipped".

### 3.3 Add an item (under 10 seconds)

1. **What?** One text field plus a preset list below it (3.4). Typing filters presets.
2. **When?** Pre-filled from the preset or name, with exactly **3 quick picks** plus "Custom".
   - Custom is a tappable sentence: Every **[2] [weeks]** on **[Sun]**, counting from **[fixed dates | when I last did it]**. Tapping a bold part changes only that part.
   - Custom also offers **Each month**, on chosen dates (1 to 31 and "Last day"; a date a short month lacks falls on its last day) or on a weekday ("the **[last] [Fri]**", first to fourth or last), and **Each year**, on a month and day (29 February falls on the 28th in other years). These are the domain spec's `MonthDays`, `NthWeekday` and `YearDates`.
   - Typing works for the same kinds: "last day of the month", "15th of each month", "first Monday", "every year on 4 March".
   - Show a live preview of the next 4 to 5 dates.
3. **Time of day** (visible, not under More options): **Anytime** (default), **Morning**, **Afternoon**, **Evening**, and **+ Specific time**. On daily and weekday schedules more than one can be chosen ("Morning and evening", or 8:00 am and 8:30 pm).
4. **Save.** Everything else goes under **More options**: count target and unit, grace days, **If you miss one** ("It counts as missed", which keeps a streak, or "It waits until you do it", which shows as overdue until done; it starts on the default for how often the item recurs, and is not shown for one-offs, "from when I last did it" schedules or "Just log"), **While paused** ("Waits for me", the default: days in a pause are not counted as late; or "Keeps its deadline": lateness counts from the real due date; shown only when the item waits until done, domain spec L2b), minimum version (after v1), reminders, and any other setting from domain spec section 4.6.

"Just once" is a quick pick for a one-off, with an optional due date. For shared items, "Who's it for?" is not asked for solo items.

**Typed schedules (Should):** parse only simple patterns ("every 3 days", "every 2 weeks", "3 times a week", "every Monday", "daily"). Echo the result back as the tappable sentence. If parsing fails, keep the quick picks. Never block saving.

### 3.4 Presets (ASSUMED list; easy to edit in one file)

A preset is data (domain spec PR1). Starter list:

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

### 3.5 Display adapts automatically

The rule is domain spec DV3. In plain words:

| Item is                          | Status line and detail show           |
| -------------------------------- | ------------------------------------- |
| Frequent (daily, several a week) | Current and best streak, 4-week grid  |
| Infrequent (monthly, yearly)     | "Next: Sun 23 Nov · last done 12 Oct" |
| Usage-based                      | Distance or hours until due           |
| Count                            | "3 of 8 glasses today"                |
| Times in a period                | "2 of 3 this week"                    |
| Rating (after v1)                | Today's rating and a trend            |
| To avoid (after v1)              | Days since the last slip              |
| No schedule                      | "Last: 4 days ago"                    |
| Together (v0.2)                  | Adds the partner's progress           |
| Shared (v0.3)                    | Adds "Done by Asha, Tue"              |

Schedule sentences: "Every 2 weeks on Sunday · next: Sun 23 Nov", "3 times a week · 2 of 3 done this week".

### 3.6 You

Settings (notifications, default grace, week start, day start, and the user-level settings in domain spec 4.6), **Export** (all sources as JSON; a valid file even with zero items), the weekly review (domain spec DV6; after v1) and About. Nothing here is needed to start using the app.

### 3.7 People (v0.2 and later)

The user-facing wording when adding someone is **"We each do it"** (Together) and **"One of us does it"** (Shared). The words Together and Shared may appear in the People tab and on the item once set up, never during creation. "Who does it?" for shared items appears only after choosing it and defaults to Anyone.

**Together flow:** item detail, "+ Add someone", sign in (if not already), choose "We each do it", set a monthly target for the pair (for example "24 sessions between us"), share the invite.

- Shown on the item: your progress, the partner's progress, the pair's total against the target, and a **Cheer** button that sends a push.
- Push goes out when the partner logs the habit or sends a cheer. It never announces a broken streak.
- A target change applies from the next month. Either person can leave quietly; the other sees "left", not a failure.

**Shared:** any member can mark done and it is done for everyone; history shows who did it. Reminders go to all members and clear by push when one marks done.

## 4. Reminders (UX)

- A reminder's notification has a **Done** action plus a tap target that opens the item.
- The first reminder asks for notification permission, with a plain sentence explaining why.
- Reminders and ignored notifications never create a failure (domain spec X6).

## 5. Copy and style

- Friendly, calm and short. Celebrate completions and comebacks ("Back on track").
- Never guilt-trip, and never announce broken streaks to anyone.
- Dates are relative when close ("today", "tomorrow", "Tue") and absolute otherwise ("Sun 23 Nov").
- Tend has its own calm visual identity: generous spacing and a Today that feels finished when done. Borrow patterns from other apps, not their looks.

| App                 | Take                                                                  |
| ------------------- | --------------------------------------------------------------------- |
| Duolingo            | Small celebrations, streak freeze, friend quests, personality in copy |
| Apple Fitness rings | One glanceable daily shape, friend sharing                            |
| Tody / Sweepy       | Upkeep shown as gradually getting "dirtier"                           |
| Streaks             | One-tap tiles                                                         |
| Things 3            | Calm style, a Today that feels finished                               |
| Finch               | Warmth for self-care                                                  |
| HabitKit            | Year grid                                                             |

Avoid guilt notifications, currencies, shops, lives, room-by-room setup and paywalled widgets.

## 6. Off the phone (later)

PC layout (sidebar, list and detail), calendar views with drag and drop, bulk actions, keyboard-first shortcuts, paste-a-list setup and wide review screens. The phone is primary; PC is for planning and review.

## 7. Plain words for domain concepts

The interface never shows these internal terms. **Proposed** wording; confirm in use.

| Domain term                              | Never shown     | Say instead                                  |
| ---------------------------------------- | --------------- | -------------------------------------------- |
| Occurrence, period, cycle                | yes             | "today", "this week", "this month"           |
| Entry, fact, void                        | yes             | "done", "undo"                               |
| Activity, item profile, behaviour policy | yes             | the item's name; nothing                     |
| `avoidLimit`, allowance                  | yes             | "2 left today"                               |
| `unconfirmed`                            | yes             | "Not confirmed" (neutral, no colour alarm)   |
| `partial`                                | yes             | "2 of 3"                                     |
| `failed`                                 | yes             | "Missed" (calm)                              |
| Habit strength                           | partly          | "Strength 72%", shown only on frequent items |
| Mode: just me, shared, together          | during creation | "We each do it", "One of us does it"         |
| Overdue severity                         | yes             | order and visual weight only                 |
