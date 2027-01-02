# Tend UX specification

What people see and do: principles, navigation, screens, plain-words copy, the visual identity and the design files.

- **What the numbers and states mean** is in [tend-domain-spec.md](tend-domain-spec.md). This document decides how they are shown, never what they are.
- **Visual craft** (motion, components, accessibility, the done checklist) is the general standard in [reference/design-standard.md](reference/design-standard.md). It is binding for quality. Tend's own look (colours, type, spacing, shapes) is section 8 of this document, and it wins where the two differ.
- **The design files** in [design/rethink/screens/](design/rethink/screens/) show every screen in this look, clickable. Section 9 lists them and says how to change them. This document and the design files must agree; when they don't, fix one of them before building.
- Scope is in [tend-product.md](tend-product.md); stages are in [tend-delivery.md](tend-delivery.md).

Items marked **ASSUMED** are defaults the owner has not confirmed; build them as written and keep them easy to change.

Items marked **(after v1)** are specified here but not built; the full list is section 3 of [tend-delivery.md](tend-delivery.md).

**Version 3, 2 January 2027:** the design rethink, approved by the owner and built for 0.4.1. The reason for each choice, and what it rests on, is in [tend-design-rethink.md](tend-design-rethink.md); its rules 1 to 31 are binding here. Version 2 (tiles, red-orange, an Undo message) is replaced.

---

## 1. Principles

**Rule of the house:** ask only what Tend cannot work out, and never guess when it does not know.

1. **Lower mental load.** The app decides what is due and when; the person only acts.
2. **One primary action per screen**, visually dominant.
3. **Simple because everything has an answer**, not because anything is hidden. Every setting is one tap behind the sentence that sums it up.
4. **Defaults over options.** If most people would never change a setting, don't show it by default. The model is highly configurable (domain spec X8, X10); the interface reveals that in layers.
5. **Plain words.** Show "Every 2 weeks, from the last time". Never show internal terms (section 7).
6. **Undo instead of confirm.** On Today the tick is the undo, with no time limit. Skip, pause and changes show a message with Undo. Never show "Are you sure?" for done, skip or pause.
7. **No guilt.** Missed items are shown calmly. Skip and pause are always one tap away. No red alarm styling, no shaming copy.
8. **Empty states teach.** A new user sees presets, not a blank list.
9. **Private by default.** Nothing is visible to another person unless that item was explicitly shared.
10. **Offline-first.** Solo items need no network or account, ever.
11. **No forced classification.** People never choose between task, chore and habit (domain spec X9).
12. **Every tap answers.** Finishing something says what comes of it, in its own row: when it is back ("Done. Back on Sunday"), or the streak it keeps ("Done. 12 days going").

**Targets the UI must meet:** add an item from a preset or one line of text in under 10 seconds; mark done in 1 tap from Today, from the notification and from the widget; new users need Settings in their first week close to never; no more than 3 visible choices on a main step; items done on time rising from week 1 to week 4.

## 2. Navigation

The bar holds **Today · Everything · [+] · People · You**. The add button is a filled circle in the middle, never over a list. People is always there; with nothing shared it says what sharing is for.

A page one level down has no bar. Its main action sits at the foot, where the bar was. Back is a round arrow with no word; X means leave without saving.

| Tab | Purpose | Primary action |
| --- | --- | --- |
| Today | What needs doing now, then the rest of the day | Tap a circle: done |
| Everything | All items by when they are next due; search | Open an item |
| People | Invites, what you share, who did what lately | Invite or respond |
| You | Last week, settings, backups, account | Look back |

**Buttons look like their job.** The main one is plum, one per page, at the foot. Others are a tinted button with an icon and a word. Answers are rows or round chips, ticked when picked. Going somewhere is a row with an arrow. Finishing is the circle, only on an item's row.

## 3. Screens

Each screen names its design file in [design/screens/](design/screens/) (section 9).

### 3.1 Today (`Main.dc.html`)

- **Header:** the date, what is for now ("3 things now"), the rest of the day once ("2 more this evening") and one continuous bar. Pale while the day is open, deep plum once it is done ("That's today done").
- **Sections** (DV1b): **Now**, **Later today**, **Any day this week** and **Keeping an eye on** (3.10). Only the first two count in the header.
- **Rows** run the full width: icon, name, one line, and a circle. **The circle marks it done; the rest of the row opens its sheet** (3.2). The line says how long it has waited ("Waiting since Tuesday"), how far along it is, or when it is for. Never red, never "overdue".
- **Counts:** the circle has a + and a ring that fills; each tap adds one.
- **Done** fills the circle and the row says what comes of it: a small win (DV4), the streak from 2 up, or when it is back. Tapping the circle again takes it back, at any time that day.
- **Rows never move** while the person is looking. What was finished before the last visit folds into one line, "4 done today", that opens.
- **The end of the list** says what is looked after: "7 other things are taken care of. Next is Change bedsheets, on Saturday". It opens Everything.
- **Paused items** leave Today; a quiet line names them and offers Resume.
- **Shared:** the line says "With Sam · anyone", "Your turn" or "Sam's turn"; done, "Done for you both" or "Done by Sam".

### 3.2 Today: the sheet and other states

**The sheet** (`ItemSheet.dc.html`) opens from the row. Counted items have the amount on top: type it, nudge it with − and +, or use a shortcut. Then **Done**, and **Skip this time**, **I did it another day**, **Pause**, a note and **Open**. An item that alternates also offers **I did a different one** (VR7).

**A note** (E12) opens a small sheet with the day and a text field. Closing it any way keeps what was typed. On an item kept with someone it says "Only you see your notes."

**I did it another day** (`LogDay.dc.html`): a month calendar of the last 60 days where only days that can be changed can be tapped, with a line on what it will do. Counted items ask how many.

**Pause** (`PauseSheet.dc.html`): until a day, or until resumed. It says what stops and that the streak waits, and the button says the result ("Pause until Thu 17 Dec").

**First run** (`FirstRun.dc.html`): "What would you like off your mind?" Chips in Home, Health and Life admin; **Something else** opens Add; one button starts what was picked.

### 3.3 Everything (`Everything.dc.html`)

- A search bar at the top; with no match it offers to add what was typed.
- **Sections** (DV2a): **Today**, **This week**, **Later**, **Paused**, and **Done and archived**, folded.
- Each row: icon, name, how often, and when it is next for ("Now", "Sunday", "19 Dec"). It opens the item's page.

### 3.4 Item page

**Habit** (`Habit.dc.html`, `HabitRisk.dc.html`, `HabitEnded.dc.html`)

- The title is the streak: "34 days going", with "25 of the last 30 days" and the longest under it. After one miss it says what today decides ("Read today to keep your 33 days"). With no streak it leads with the last 30 days, never a zero; the next Done is "Day 1 of a new streak".
- **The calendar:** days done in a row join into one band. A miss the streak forgave is a thin link in it (K8); one that ended it is a gap. Partly done days are lighter, paused days are marked, and today is outlined. A tap on a missed or partly done day logs it; on a done day it opens the note.
- Then small wins, notes, and what is coming up (not for something daily).
- The main button at the foot: **Done for today**.

**Chore or one-off** (`Chore.dc.html`): the title says when it was last done ("Last done 3 days ago") and when it is next for. No streak. **Before this** lists the days it was done.

**The ⋯ menu** (`MoreSheet.dc.html`): log another day, pause or resume, change, share the history and archive. Archived, the page dims and offers **Bring it back**.

**Offers** (DV4b). One quiet card, never a notification, and nothing changes unless the person says so; every answer has Undo.

- "21 in a row. Go up a little?" with the new target (DV4a): **Go up**, **Adjust** (with **Don't ask again**), **Not now**.
- "Make this a little easier?" (DV4c), which never says missed, failed or behind.
- "It's been about every 5 days lately" on a chore (DV4d): **Make it every 5 days** or **Keep it as it is**.
- On a shared item it says who else it changes it for. **A change that waits to start** is said under the title: "From tomorrow: 6 km".

### 3.5 Add an item (`Add*.dc.html`)

**One sentence.** Type a name and the setup reads back: "**Every 3 days**, **any time**, **first one today**." Each underlined phrase opens the question it answers, right there, and closes with Done. The button names the thing: **Add "Water plants"**. Anything set that is not the usual answer joins the sentence.

- **When it cannot tell how often,** it asks that one question instead (Just once, Every day, Every week, Something else), and saving waits for the answer.
- **The name field takes plain words:** "Gym every mon, wed and fri at 7:10", "Rent on the 22nd", "max 2 coffees a day", "Antibiotics every 8 hours for 7 days". It says what the name will be, and **Use all my words** puts them back. The last thing the person did wins, typed or tapped.
- **The icon beside the name** opens icon and colour. **All icons** is the whole set, with search.
- **All settings** is the whole setup on one page, and is also the page for **Change**. What the person said is plum and bold; what Tend filled in is grey. Three groups: what it is (something to do, a limit, something to stop); when (how often, time of day, last done or first one, ends, reminder); how (how much, day to day, if you miss it, extra days, showing early, while paused).
- **Common answers are one tap; any other can be typed or picked.** Every number is a box, times are typed ("710", "9pm"), dates come from a calendar, and a cue takes the person's own words ("after the gym", CU1). No list ends in a choice the person cannot make.
- **Day to day** (G3, VR1 to VR10): the same every time, by weekday (type each day's amount; empty is a day off), or a list that alternates.
- **Something already there** with that name is said, with a way to open it. An end before the first one cannot be saved. Closing Add keeps what was typed for next time.

### 3.6 Presets (ASSUMED list; easy to edit in one file)

A preset is data (domain spec PR1) and carries a colour and an icon (AP2). First run groups them as shown.

| Preset                | Default schedule                        | Measure          | Colour | Icon   | First run |
| --------------------- | --------------------------------------- | ---------------- | ------ | ------ | --------- |
| Vitamins              | Daily, morning                          | check            | rose   | pill   | Health    |
| Drink water           | Daily                                   | count, 8 glasses | blue   | drop   | Health    |
| Read                  | Daily, evening                          | check            | green  | book   | Health    |
| Go to the gym         | 3 times a week                          | check            | violet | gym    | Health    |
| Walk                  | Daily                                   | check            | amber  | walk   |           |
| Stretch               | Daily                                   | check            | teal   | stretch |           |
| Water plants          | Every 3 days, from when last done       | check            | teal   | plant  | Home      |
| Change bedsheets      | Every 2 weeks, from when last done      | check            | amber  | bed    | Home      |
| Take out the trash    | Weekdays: user picks (default Mon, Thu) | check            | teal   | bin    | Home      |
| Pay electricity bill  | Every month, fixed date                 | check            | coral  | power  | Home      |
| Clean the fridge      | Every month, from when last done        | check            | blue   | fridge |           |
| Descale the kettle    | Every 2 months, from when last done     | check            | amber  | kettle |           |
| Vacuum                | Every week                              | check            | violet | vacuum |           |
| Clean the bathroom    | Every week                              | check            | blue   | bath   |           |
| Clean the AC filter   | Every 3 months                          | check            | amber  | aircon |           |
| Water purifier filter | Every 6 months                          | check            | teal   | filter |           |
| Wash the car          | Every 2 weeks                           | check            | blue   | car    |           |
| Car service           | Every 12 months, fixed                  | check            | teal   | service |           |
| Renew insurance       | Every year, fixed date                  | check            | coral  | shield |           |
| Renew a domain        | Every year, fixed date                  | check            | violet | web    |           |
| Back up the phone     | Every month                             | check            | blue   | backup |           |
| Call a parent         | Once a week                             | check            | coral  | phone  | People    |
| Birthdays             | Every year, fixed date                  | check            | rose   | cake   | People    |

### 3.7 Display adapts automatically

The rule is domain spec DV3. In plain words:

| Item is                          | Its line and its page show                       |
| -------------------------------- | -------------------------------------------------- |
| Frequent (daily, several a week) | Current and best streak, this month, 5-week calendar |
| Infrequent (monthly, yearly)     | "Next: Sun 23 Nov · last done 12 Oct"              |
| Waits until done (chore, task)   | "Due soon, Sat 30 May", "Waiting since Tue"; done-before list |
| Usage-based                      | Distance or hours until due                        |
| Count                            | "3 of 8 glasses" and a progress bar                |
| Times in a period                | "1 of 3 this week"                                 |
| Rating (after v1)                | Today's rating and a trend                         |
| To stop | "12 days" since the last slip (3.10) |
| No schedule                      | "Last: 4 days ago"                                 |
| Together                  | "14 of 24 with Sam"; the pair's progress           |
| Shared                    | "Sam's turn", "Done by Sam"; who did it            |

Schedule sentences: "Every 2 weeks on Sunday · next: Sun 23 Nov", "3 times a week · 2 of 3 done this week".

### 3.8 You (`You.dc.html`)

- **Last week** in one line, which opens **Looking back**.
- **Settings:** Reminders, Look, Week starts on, My day ends at, and More settings ("Most people never need these"). A choice opens in a sheet.
- **Your data:** save a backup, bring one in, copy it as text.
- **Account**, and about.

**Looking back** (`LookingBack.dc.html`, DV6): the last whole week in a sentence, what was done, up to three small wins, and at most **One thing to consider** (an offer from 3.4).

**Bring in a backup:** one line says that it adds what is new and changes nothing here. **Choose a backup file**, or paste the text. After it, a plain report and **See Today**. A damaged, newer or non-Tend file gets a calm refusal: "That backup can't be read … Your data is exactly as it was."

### 3.9 People

The user-facing wording when adding someone is **"We each do it"** (Together) and **"One of us does it"** (Shared). The words Together and Shared may appear in the People tab and on the item once set up, never during creation. "Who does it?" for shared items appears only after choosing it and defaults to Anyone.

**People tab** (`People.dc.html`): the title says what matters most ("Your turn: Take out the trash", or "You and Sam, 5 weeks going"). Invites waiting for an answer come first, with **Look** and **Not now**, which tells the other person nothing. Then **One of you does it**, rows with a circle as on Today; **You each do it**, with this month as a bar for each ("You 4, Sam 5") and **Cheer**; a short **Lately** list; and **Share something else**. With nothing shared it says what sharing is for and offers **Share a job**, **Keep a habit together** and **I have an invite code**.

- **A Shared item's state:** "To do", "Waiting since 6 Dec" (with turns, "Your turn, since 6 Dec"), "Paused", or "Done by Sam" / "Done by you" until it is next due; if nobody did it last time, "Next: Wed". An item with no schedule says "Done by Sam" on the day and "Last: Sam" after. With Take turns it says "Your turn" or "Sam's turn" while it is due, with ", overdue" when late. "1 of 2" comes with Both of us. Archived items, and one-offs finished before today, are not listed.

**+ Add someone** (`ShareHow.dc.html`, `Invite.dc.html`), on two pages:

1. **Who does it?** "We each do it", with a goal for the two a month, or "One of us does it", with **Anyone** or **Take turns** (not on a one-off). The one who invites goes first.
2. **Ready to send:** the message with its link, the code for typing it in, what they will see and what they won't. **Send the invite** opens the phone's own list of apps; **Copy it** is beside it. It works once, for 7 days.

Between the two, only for someone not signed in: "Where should we send your code?" (`ShareSignIn.dc.html`), with a name and an email. There is no password. Team up is the only way to play; a friendly race (SO9) and "both of us" (SO5) are not shown until they are built.

**Together item** ([older drawing](design/screens/TogetherItem.dc.html)): a "Together with Sam" label, each person's schedule, the pair's total against the goal ("14 of 24 sessions") with a two-colour bar, each person's count, the days left, a pace line ("Ahead of pace"), this week side by side, and a note that the other person sees counts and the total, never notes. At the bottom a **Cheer** button (sends a push) beside the main button ("I went today").

- **The pair's streak** (SO7a) is the title: "5 weeks going". A week only one kept pauses it.
- Push goes out when the partner logs the habit or sends a cheer. It never announces a broken streak.
- A target change applies from the next month. Either person can leave quietly; the other sees "left", not a failure.

**Shared item** ([older drawing](design/screens/SharedItem.dc.html)): a "Shared with Sam · take turns" label, whose turn it is (the person's card is outlined in the accent), what happens to reminders, a **Who did it** history with the split ("You 2 · Sam 3"), and **Done**, which says whose turn is next. Any member can mark done and it is done for everyone. Reminders go to all members (or the person whose turn it is) and clear by push when one marks done.

- **With Anyone:** the chip reads "Shared with Sam · anyone". **Who did it** shows the split over the last 3 months ("You 2 · Sam 3") and the last 5 times with who did each and how late; it takes the place of **Done before** on a chore. When only Sam did it today, the main button reads "Done by Sam" and does nothing (SY3).
- **With Take turns:** a card under the name shows everyone on it, the one whose turn it is outlined ("Your turn", "Their turn next" once done), the others "Did it last" or "Next", one line on reminders, and **Make it Sam's turn**, which works at once and has Undo. After Done: "Done. Sam's turn next.", and the button reads "Done · Sam's turn next · undo". A turn someone else did is named: "You did Sam's turn", "Sam did your turn". A skip says "Still your turn." **Who does it** in the ⋯ menu changes between Anyone and Take turns; whoever did not do it last goes first.
- **On Today**, a row taken in turns says "Your turn" or "Sam's turn" and shows that person's face. Sam's turn stays on my Today and can be done by me. The widget says "Your turn" or "Not your turn", since it knows no names. A reminder starts with "Your turn".
- The ⋯ menu: **Archive for both**; **Delete for both** for the person who made it (asks first, removes the history on both phones, no undo, L3); **Leave** for the other (asks first; it goes from their phone, and the times they did it stay in the history, SO2). Skipping says "Skipped … for both", and pausing "… paused for both"; the pause sheet says beforehand that it is paused for the other too, and either can resume it (L2c).
- Either may edit. The edit screen says the change reaches the other person too, except the reminder.
- Until someone joins, the page says so and offers **Add someone** again, which goes straight to **Who does it?**

**Invite, the other person's view** (`InviteAccept.dc.html`): "Priya wants to take turns with "Take out the trash"", what that means, and **How it works** in rows: how often, whose reminders, what the other person sees and never sees, and that it needs an account, if they have none. **Join Priya** or **Not now**. After joining: both faces, and **See Today**.

### 3.10 Limits and things to stop (no design file)

Domain spec 7.3, AV1 to AV8 and RM7. Something to do is finished; these are not, so nothing here fills, folds or counts as left. The words stay calm: no red, no praise and no blame.

**Setting one up.** **All settings** has what it is: something to do, a limit, or something to stop. Something to do is the default. Typing picks one too (AV6): "max 2 coffees a day" gives "Coffees **at most 2** **a day**".

- **Limit it:** "Coffee **at most 2 cups** **a day**". The first part opens a stepper, Count, Amount or Minutes, and what is counted; the second is a day, a week or a month. **Does it change?** offers By weekday, where a day can allow none, or have no limit.
- **Stop it:** "Smoking **counting from today**". The highlighted part opens a calendar of the last ten years. There is nothing else to set.
- One line says what to expect, in place of Coming up. How much, If you miss one and extra days are not offered.
- An edit shows what it is, and says it cannot be changed (AV4).

**Today: "Keeping an eye on".**

- **A limit's row** has a + in its circle. A tap logs one: "Coffee: 1 left today", with Undo. The row says "1 left today", "3 left this week", "None left today" or "1 over today".
- **The row of something to stop** says "12 days", or "Counting from today". A tap opens the sheet and logs nothing. **I slipped** is its first row; the message is "Logged. That was 12 days.", with Undo.
- **The sheet** of a limit has the amount entry without a bar or "Fill to", then **None today** while nothing is logged. Both kinds have **Take back the last one** (today's, for a tap noticed too late), **Add a note** once something is logged, **It was on another day**, Pause, Edit and Open. There is no Skip today.
- **The question.** The day after a limit's day, week or month with nothing logged, a card over the list asks "Coffee: none yesterday?", with **None** and **I had some**. It is not on the row, where a tap means one more today. I had some asks how many; for a week or a month it opens the calendar first. Left alone, the card is gone the next day.

**The item page.**

- **A limit** has three numbers, day streak, best streak and average a day (or a week, a month), then the calendar with days Kept, Over (dark grey) and Not known (light grey).
- **Something to stop** has days so far, the longest, and "27 of the last 28 days", since a slip after a good month leaves the first at 0. Its calendar marks only the slips.
- **A tap on a day** opens it and logs nothing by itself: how it went, then Add some or I slipped that day, None that day, Take back the last one, and the note.
- Notes and small wins are as on a habit. There is no Coming up and no Add someone. The big button says **Add one**, or **I slipped**, which is quiet.

**The reminder** is in All settings, off until turned on: a switch and a time. It comes once a day, "Coffee, 1 left today" or "Smoking, 12 days so far", with no buttons. The screen shows how it will look and says that the name shows on the lock screen.

**Looking back** counts neither, and says their small wins: "Smoking: a week".

**Everything** says the limit under the name ("At most 2 a day") and how it stands on the right. The widget leaves both out.

## 4. Reminders (UX)

- A reminder's notification shows the item's name and schedule, a **Done** action and a snooze action ("In 1 hour", or the length set in Settings), plus a tap target that opens the item.
- **The widget** (`Widget.dc.html`) is Today in small: "1 thing now, 2 later" over the bar, then a row per thing. The circle marks it done; the rest opens Tend. The words follow the clock between two visits of the app. Once the day is done the card shrinks to "That's today done" and what comes next. It shows as many rows as fit, five at most.
- The first reminder asks for notification permission, with a plain sentence explaining why.
- Reminders and ignored notifications never create a failure (domain spec X6).

## 5. Copy and style

- Friendly, calm and short. Celebrate completions and comebacks ("Back on track").
- Never guilt-trip, and never announce broken streaks to anyone.
- Dates are relative when close ("today", "tomorrow", "Tue") and absolute otherwise ("Sun 23 Nov").
- Buttons say what will happen ("Pause until Mon 14 Dec", "Add "Gym"", "Start with 3 things"), not "OK" or "Confirm".
- Backups are "Save a backup" and "Bring in a backup", never export or import.
- Tend has its own colourful, calm identity (section 8): one-tap circles, and a Today that feels finished when done. Borrow patterns from other apps, not their looks.

| App                 | Take                                                                  |
| ------------------- | --------------------------------------------------------------------- |
| Duolingo            | Small celebrations, streak freeze, friend quests, personality in copy |
| Apple Fitness rings | One glanceable daily shape, friend sharing                            |
| Tody / Sweepy       | Upkeep shown as gradually getting "dirtier"                           |
| Streaks             | One-tap finishing                                                         |
| Things 3            | Calm style, a Today that feels finished                               |
| Finch               | Warmth for self-care                                                  |
| HabitKit            | Year grid                                                             |

Avoid guilt notifications, currencies, shops, lives, room-by-room setup and paywalled widgets. Avoid a dark, neon "fitness tracker" feel (rejected in the redesign).

## 6. Off the phone (later)

PC layout (sidebar, list and detail), calendar views with drag and drop, bulk actions, keyboard-first shortcuts, paste-a-list setup and wide review screens. The phone is primary; PC is for planning and review.

## 7. Plain words for domain concepts

The interface never shows these internal terms. **Proposed** wording; confirm in use.

| Domain term                              | Never shown     | Say instead                                  |
| ---------------------------------------- | --------------- | -------------------------------------------- |
| Occurrence, period, cycle                | yes             | "today", "this week", "this month"           |
| Entry, fact, void                        | yes             | "done", "undo"                               |
| Activity, item profile, behaviour policy | yes             | the item's name; nothing                     |
| Overdue                                  | yes             | "Waiting for you", "Waiting since Tue"       |
| Grace                                    | yes             | "extra days"                                 |
| Export, import                           | yes             | "Save a backup", "Bring in a backup"         |
| `avoidLimit`, allowance                  | yes             | "2 left today"                               |
| `unconfirmed`                            | yes             | "Not confirmed" (neutral, no colour alarm)   |
| `partial`                                | yes             | "2 of 3"                                     |
| `failed`                                 | yes             | "Missed" (calm)                              |
| Habit strength                           | partly          | "Strength 72%", shown only on frequent items |
| Mode: just me, shared, together          | during creation | "We each do it", "One of us does it"         |
| Overdue severity                         | yes             | order and visual weight only                 |

## 8. Visual identity

These are the values `app/lib/ui/kit/tokens.dart` holds (tech spec TX67). Nothing else in the app uses raw colours or sizes. There are two looks, light and dark, with the same sizes and words.

The look is **dusk**: plum on soft blush, chosen by the owner for now. Another look is a change of these values, the widget's in `colors.xml`, and a contrast check. **Dark** is a deep plum, not black, so cards can be lighter than the page. White text goes on item colours in both looks. What sits on ink (a button, the Undo message) is white in light and near-black in dark, where ink itself is light. The home-screen widget follows the phone, whatever the app is set to.

**Colour**

| Token | Light | Dark | Use |
| --- | --- | --- | --- |
| paper | `#F6F2F1` | `#161015` | screen background |
| card | `#FFFFFF` | `#241A23` | rows, cards, sheets, the bar |
| ink | `#2B1A29` | `#F3EAF0` | text |
| secondary | `#6B5868` | `#B9A6B4` | secondary text, inactive tabs |
| field | `#F6F2F1` | `#332631` | chips, steppers and fields on a card |
| accent | `#5A2A52` | `#D9A6CC` | main buttons, the add button, done circles, the bar |
| on accent | `#FFFFFF` | `#161015` | what sits on it |
| accent text | `#5A2A52` | `#E3B3D7` | tappable words |
| accent tint | `#F2E0DC` | `#45293F` | secondary buttons |
| header | `#F2E0DC` | `#45293F` | Today while the day is open |
| header done | `#5A2A52` | `#6E3A65` | Today once it is done |
| header track | `#D8C2C3` | `#6B4C64` | the rest of the bar |
| circle | `#94818F` | `#83707E` | a circle still open |
| row line | `#E7DEDF` | `#3D2F3B` | lines between rows |
| waiting tint | `#FFF1E2` | `#3A2C1C` | a card that waits for an answer |
| on | `#5A2A52` | `#D9A6CC` | switches that are on |

**Supporting colours:**

| Token | Light | Dark | Use |
| --- | --- | --- | --- |
| control | `#D3C6CF` | `#5C4957` | the sheet handle |
| track | `#EDE4E5` | `#453543` | a progress track |
| dashed | `#C7B8C3` | `#6B5868` | dashed outlines |
| muted | `#B5A5B0` | `#83707E` | paused and unavailable marks |
| warning | `#9A4A00` | `#F0A868` | a gentle warning ("Check the number?") |
| danger | `#B3261E` | `#FF8F85` | Archive and other actions that take something away |

**Item colours** (domain spec AP1). Ten uncommon ones, named after old pigments, stones and leather. White text on any of them passes 4.5:1. They say which item it is, never how it is doing: the icon, on a 10% tint. Dark has two shades of each, since one deep enough to fill with is too dark for an icon. The first seven keys are from an earlier palette and stay, since items store them. The design files still show that palette.

| Key | Name | Light | Dark: fill | Dark: icon |
| --- | ---- | ----- | --------------- | ---------- |
| rose | Tyrian | `#97206F` | `#AC3782` | `#DB6FB4` |
| blue | Lapis | `#2A3E9E` | `#455FC2` | `#8296EE` |
| amber | Cognac | `#94481A` | `#9E5125` | `#DB8A55` |
| violet | Heliotrope | `#7E55B0` | `#7E55B0` | `#B592E0` |
| green | Malachite | `#0B663C` | `#217449` | `#4FAF80` |
| teal | Verdigris | `#17786F` | `#17786F` | `#4DB8AB` |
| coral | Oxblood | `#912435` | `#AF404D` | `#D9707A` |
| prussian | Prussian | `#175B83` | `#2B6B94` | `#5FA3C7` |
| absinthe | Absinthe | `#69700F` | `#69700F` | `#B4BA4A` |
| rosewood | Rosewood | `#A8566A` | `#A8566A` | `#E0A0AC` |

**Icons** (domain spec AP1): line icons, 2 px stroke, round caps, drawn on a 24 px grid. They are from [Tabler Icons](https://tabler.io/icons) (MIT licence), except `dot`, the fallback, so the item icons in the design files are older drawings of the same things. The set covers what people most often track, by habit apps' own published numbers, chore lists and hobby surveys (build log, 30 Dec 2026). Keys, by group in the picker:

| Group | Keys |
| ----- | ---- |
| Health and self-care | `pill`, `drop`, `tooth`, `bath`, `skincare`, `razor`, `sleep`, `sunrise`, `sun`, `pulse`, `doctor`, `vaccine`, `scales`, `eye`, `lungs`, `nosmoking` |
| Fitness | `gym`, `run`, `walk`, `steps`, `stretch`, `yoga`, `swim`, `bike`, `hike`, `stairs`, `football`, `basketball`, `tennis`, `cricket`, `karate` |
| Food and drink | `meal`, `cook`, `apple`, `salad`, `coffee`, `sweets`, `alcohol` |
| Mind and learning | `book`, `meditate`, `pray`, `journal`, `write`, `study`, `language`, `code`, `focus`, `plan`, `brain`, `mood`, `nophone` |
| Hobbies | `music`, `piano`, `sing`, `paint`, `camera`, `game`, `chess`, `puzzle`, `film`, `tv`, `sew`, `knit`, `craft`, `camp`, `travel` |
| Home | `home`, `bed`, `clean`, `vacuum`, `dishes`, `laundry`, `iron`, `tidy`, `bin`, `recycle`, `fridge`, `oven`, `kettle`, `toilet`, `filter`, `aircon`, `bulb`, `repair`, `diy`, `plant`, `garden`, `lawn`, `shopping` |
| Money and admin | `bill`, `power`, `savings`, `money`, `card`, `shield`, `document`, `passport`, `calendar`, `work`, `email`, `computer`, `backup`, `wifi`, `web`, `key` |
| Getting around | `car`, `service`, `fuel`, `motorbike` |
| People and pets | `phone`, `message`, `friends`, `baby`, `gift`, `cake`, `heart`, `dog`, `cat`, `paw`, `fish` |
| Anything | `star`, `trophy`, `flame`, `bell`, `dot` |

**Type:** Manrope only, weights 600, 700 and 800. Sizes: 30 (screen titles, 800), 22 to 26 (sheet and step titles, 800), 17 (main buttons, 800), 15 (body, names, group headers), 14 (chips and small buttons, 700), 13 (secondary lines), 12 (small labels, 700), 11 (tab labels). Big numbers (counts, streaks) are 26 to 44, weight 800.

**Spacing:** 4, 8, 12, 16, 20, 24. Screen side padding 20; gaps between groups 24, inside groups 12.

**Shape:** radius 20 for cards, 16 for inputs and main buttons, 12 for icon squares and small buttons, 28 for the top of bottom sheets, fully round for chips. Rows are full width, 56 px or taller.

**Elevation:** flat. Only the add button (a soft shadow) and floating menus have shadows; no glows.

**Motion:** the circle fills and its tick pops, the bar grows, sheets slide. Respect Reduce Motion (design standard 5.6).

**Touch targets:** 44 px or more.

## 9. Design files

Every screen here has a file in [design/rethink/screens/](design/rethink/screens/), named beside its section, and `canvas.json` is the board they sit on, with the reasons as notes. They were drawn on a Claude design canvas, "Tend design rethink canvas" (`https://claude.ai/artifact/GtY9uS2gEd1qLKvFygjvML`, private to the owner's account). The files in [design/screens/](design/screens/) are the look before it, kept for comparison. Where the app and a drawing differ, this document says which is right.

How to use and change them is in [design/README.md](design/README.md).
