# Tend UX specification

What people see and do: principles, navigation, screens, plain-words copy, the visual identity and the design files.

- **What the numbers and states mean** is in [tend-domain-spec.md](tend-domain-spec.md). This document decides how they are shown, never what they are.
- **Visual craft** (motion, components, accessibility, the done checklist) is the general standard in [reference/design-standard.md](reference/design-standard.md). It is binding for quality. Tend's own look (colours, type, spacing, shapes) is section 8 of this document, and it wins where the two differ.
- **The design files** in [design/screens/](design/screens/) show every screen in this look, clickable. Section 9 lists them and says how to change them. This document and the design files must agree; when they don't, fix one of them before building.
- Scope is in [tend-product.md](tend-product.md); stages are in [tend-delivery.md](tend-delivery.md).

Items marked **ASSUMED** are defaults the owner has not confirmed; build them as written and keep them easy to change.

Items marked **(after v1)** are specified here but not built in v1; the list is section 3 of [tend-delivery.md](tend-delivery.md).

**Version 2, 5 December 2026:** the redesign. The owner chose the "tiles" look (look A, refined) on 4 Dec 2026 and approved all screens on 5 Dec 2026. Version 1 (paper, moss green, serif titles, list rows) is replaced.

---

## 1. Principles

**Rule of the house:** minimal cognitive load. Hick's law applies everywhere.

1. **Lower mental load.** The app decides what is due and when; the person only acts.
2. **One primary action per screen**, visually dominant.
3. **Three or fewer visible choices** for any main decision; the rest go behind "More options".
4. **Defaults over options.** If most people would never change a setting, don't show it by default. The model is highly configurable (domain spec X8, X10); the interface reveals that in layers.
5. **Plain words.** Show "Every 2 weeks" and "From when I last did it". Never show internal terms (section 7).
6. **Undo instead of confirm.** Marking done, skip and pause show an Undo message for about 5 seconds (the `undoSeconds` setting). Never show "Are you sure?" for done, skip or pause.
7. **No guilt.** Missed items are shown calmly. Skip and pause are always one tap away. No red alarm styling, no shaming copy.
8. **Empty states teach.** A new user sees presets, not a blank list.
9. **Private by default.** Nothing is visible to another person unless that item was explicitly shared.
10. **Offline-first.** Solo items need no network or account, ever.
11. **No forced classification.** People never choose between task, chore and habit (domain spec X9).
12. **Every tap answers.** A tap that changes something gives feedback at once: a pop on the tile, a haptic, and an Undo message that says what happened ("Gym done · Sam will see it").

**Targets the UI must meet:** add an item from a preset or one line of text in under 10 seconds; mark done in 1 tap from Today, from the notification and from the widget; new users need Settings in their first week close to never; no more than 3 visible choices on a main step; items done on time rising from week 1 to week 4.

## 2. Navigation

Bottom tabs: **Today · Everything · You**. A **People** tab appears between Everything and You once the person shares anything or receives an invite (v0.2), so the bar has three tabs or four, never more.

The **add button** is a floating rounded square (56 px, accent colour) at the bottom right of Today and Everything, above the tab bar. It is not a tab. When an Undo message is showing it moves up above the message so the two never overlap.

| Tab           | Purpose                                                                         | Primary action    |
| ------------- | ------------------------------------------------------------------------------- | ----------------- |
| Today         | What needs doing now: Waiting for you, then Morning, Afternoon, Evening, Anytime | Tap a tile: done  |
| Everything    | All items in sections by when they are due; search                              | Open an item      |
| People (v0.2) | Invites, Together and Shared items, recent activity, your people                | Invite or respond |
| You           | This week at a glance, backups, settings                                        | Save a backup     |

## 3. Screens

Each screen names its design file in [design/screens/](design/screens/) (section 9).

### 3.1 Today (`TodayRefined.dc.html`)

- **Header:** the date, the title "Today", one line "5 things left", and a small ring on the right that fills as things are done ("3/8"). When everything is done the title becomes "All done" and the line "Nothing left. Enjoy the evening."
- **Groups:** **Waiting for you** on top (overdue items), then **Morning** (slot before 12:00), **Afternoon** (12:00 to 16:59), **Evening** (17:00 or later) and **Anytime** (no slot). The grouping rule is domain spec DV1. A group header shows its name and "2 left".
- **Tiles:** two columns of equal tiles (124 px tall). Each tile has the item's icon in a tinted square, an empty tick circle top right (so it reads as tappable), the name (two lines at most) and one plain line (3.5). Tapping the tile marks it done: the tile fills with the item's colour, the tick fills, a short pop and a haptic, and an Undo message. Tapping a done tile undoes it.
- **Counts:** a count item adds one per tap and shows a thin progress bar and "3 of 8 glasses". It fills with colour when the target is reached.
- **A small win** (domain spec DV4) is added to that message: "Done: Walk. That’s the first full week", "That’s 10 times now", "Best streak yet: 8 days". No pop-up and no extra tap. The words never say "you", as on a Shared item someone else may have done part of it.
- **A finished group folds** into one white line: a filled tick, the group's name and "3 done · Show". Tapping it opens the group again. Today gets shorter as the day goes on.
- **Waiting for you** uses ordinary tiles with a calm line ("Since Tue, no rush"). Severity (domain spec S4a) shows only through order. A collapsed task row reads "Overdue ×N, since Tue". Never red, never alarm copy.
- **Long-press a tile** opens the actions sheet (3.2).
- **Paused items** leave Today; a quiet line at the bottom reads "Paused: Gym · Resume".
- **Limits and things to stop** have their own group at the bottom, "Keeping an eye on" (3.10). It is not in the header's count or the ring.
- **Shared and Together tiles** (v0.2) show the other person's initials where the tick would be, and the Undo message says what happened ("done for you both", "Sam will see it") (`TodaySocial.dc.html`).
  - **Shared, in v0.3 (27 Dec 2026):** the line is "With Sam · anyone" while it is due, or the usual status when it is late or part done ("Since Tue", "3 of 8 glasses"). Done, it is "Done for you both" or "Done by Sam", whoever gets the credit (SY2). The message after Done is "Done for you both. Sam will see it." Tapping a tile only Sam did undoes nothing and says "Only Sam can undo this."; if both did it, undoing yours says "Still done: Sam did it too". Until someone joins, and after everyone else leaves, it is an ordinary tile.

### 3.2 Today: actions and other states

**Actions sheet** (`TodayActions.dc.html`), from a long-press. A bottom sheet with the item's icon, name and schedule. For count, amount and duration items the amount entry sits on top: a big number with − and +, shortcuts ("+2", "+5", "Fill to 8"), a progress bar, and Save. A number over the E4 bound shows a calm line asking to check it. Below are, in order: **Skip today**, **I did it on another day**, **Pause**, **Edit**, **Open**. On items with a minimum (after v1) the sheet also offers **Just the minimum**. An item that alternates also offers **I did a different one** (v1.x, VR7), first in the list.

**A note** (domain spec E12). The actions sheet offers "Done, with a note" while the item is due, and "Add a note" or "Change the note" once it is done today; a counted item has it once something is logged. It opens a small sheet: the item, the day, a text field and Save. Closing the sheet any other way also keeps what was typed, and the message "Note saved" has Undo, so a stray tap loses nothing. An item kept with someone says "Only you see your notes." The message after an ordinary Done does not offer a note: most Dones need none.

**I did it on another day** (`LogDay.dc.html`). A month calendar of the last 60 days. Done days are filled with the item's colour, missed days are grey, partly done ones (6 of 8 glasses) a light shade of the colour, both tappable, today and future days are not available. A line explains the result before saving ("It counts for Tue 1 Dec, the day it was due. Today stays as it is."). Counted items ask how many. After saving, an Undo message.

**Pause** (`PauseSheet.dc.html`). A bottom sheet: one line on what pausing does ("leaves Today, no reminders, nothing counts as missed, your streak waits"), then **Until a day** (with quick dates and "Pick a date…") or **Until I resume**. The button says what will happen ("Pause until Mon 14 Dec"). There is no confirmation screen: it returns to Today with an Undo message and the quiet paused line. Resume ends either kind early (domain spec L4).

**First run** (`TodayFirstRun.dc.html`). Title "What do you want to keep up with?", one line on how Tend works, then preset tiles grouped **Health**, **Home** and **People** (3.6). Tapping a tile selects it (it fills with its colour); "Start with 3 things" adds them all. "Something else? Type your own" opens Add.

**All done.** The header says "All done", every group is folded, and the ring is full.

### 3.3 Everything (`EverythingPage.dc.html`)

- Title, a line "14 things, sorted by when they are due", and a search box. Search filters as you type; with no match it offers "Add it".
- **Sections**, each collapsible with a count: **Waiting for you**, **This week**, **Later**, **Paused**, **Done and archived** (folded by default). Done or skipped one-offs and archived items are in the last; a skipped one-off is marked "Skipped" (domain spec DV2).
- Each row: icon, name, the schedule in plain words, and on the right when it is next due ("Today", "By Sun", "Fri 11", "3 of 8", "Until 2 Jan").
- Tapping a row opens the item page (3.4).

### 3.4 Item page

**Habit** (`ItemPage.dc.html`):

- Back, and a ⋯ menu with **Edit**, **Pause** (or Resume), **Log another day**, **Export** and **Archive**.
- The icon, the name, and the schedule with its reminder ("Every evening · reminder at 9:30 pm").
- Three numbers: current streak (on the item's colour), best streak, and this month's rate.
- A **calendar of the last five weeks**, starting on the week-start day: done days filled with the item's colour, partly done days (6 of 8 glasses) in a light shade of it, missed days grey, paused days dashed, today outlined. Tapping a missed day marks it done for that day; tapping a partly done one asks "How many more glasses?" with what is left filled in; tapping a done day, or today, opens its note. "Partly done" is in the key only when there is such a day. It is for amounts a day has to itself, not "20 km a week", where any day with something logged is done. A year grid (after v1).
- **Small wins** (domain spec DV4), under the calendar once there is one: "First full week", "Done 10 times", "Best streak beaten", each with its day, newest first.
- **Notes** (domain spec E12), under the calendar or the history once there is something to show: "Add a note for today" when today is done, then the latest three notes with their days, and "Show all". Tapping one changes it. Tapping a done day on the calendar, or a row of **Done before** or your own row of **Who did it**, opens that day's note. A day with a note has a small dot.
- **Coming up:** the next five dates.
- One big button at the bottom: **Done for today**, which turns to "Done today · tap to undo".

**Chore, task or one-off** (`ItemChore.dc.html`): no streak and no grid. A status card ("Waiting since Tue" on a soft tint, or "Done today · next one by Thu 4 Mar" on the item's colour), a **Done before** list with how late each one was, a line explaining that chores never count as missed, and **Done**.

**Archived:** the page dims, the bottom shows "Archived. It is off Today and Everything; its history is kept." and **Bring it back**.

What the status line and numbers show depends on the item (3.7).

### 3.5 Add an item (under 10 seconds)

**Main screen** (`AddFlow.dc.html`). One screen, read as one sentence.

1. **What?** One text field ("What do you want to keep up with?"). Below it, preset tiles that filter as you type (3.6). Picking one fills everything.
2. **The sentence.** Once there is a name, a card reads it back: "Water the plants **every 3 days** **in the evening**". Each highlighted part is a button. Tapping the schedule part shows **exactly 3 quick picks** plus **Just once** and **Custom…**; tapping the time part shows Anytime, Morning, Afternoon, Evening and **Specific times…**. A **Coming up** row previews the next 4 dates, live.
3. **More options**, folded, as rows that summarise the current choice (reminder, how much, if you miss one, while paused). Tapping a row opens the More options screen.
4. **Save:** one wide button that names the item ("Add "Water the plants"").

**How often** (`AddCustom.dc.html`, from "Custom…"). Six kinds as tabs: **Every few**, **On days**, **Times per**, **Monthly**, **Yearly**, **Once**. Each kind is a sentence with tappable parts, and tapping a part opens its own picker below:

- Every few: "Every **[2] [weeks]** counting from **[fixed dates | when I last did it]**", with a one-line explanation of the difference ("Stays on its dates even if you are late. Good for bins, rent, pills." or "Moves with you … Good for haircuts, filters, plants.").
- On days: tap the days of the week.
- Times per: "**[3]** times a **[week | month]**".
- Monthly: "Each month on the **[1st, last day]**" with a 1 to 31 date grid plus "Last day" (a date a short month lacks falls on its last day), or "the **[last] [Fri]**" (first to fourth or last). These are the domain spec's `MonthDays` and `NthWeekday`.
- Yearly: "Every year on **[14] [Mar]**" (29 February falls on the 28th in other years; `YearDates`).
- Once: "Just once, by **[date]**", optional, with a line that it shows on Today a few days before and never fails.

Numbers use − and + steppers; choices use chips. **Coming up** previews the dates. One button: **Use this**.

**When in the day** (`AddTime.dc.html`, from "Specific times…"). Morning, Afternoon and Evening as cards that can be chosen together on daily and weekday schedules ("Morning and evening"), or Anytime. **Specific times** replace the part of day; add several, each adjusted in 15-minute steps. **Remind me** is a switch with **When** (at the time, 15 min before, 1 hour before, the day before) and **If I don't do it** (just once, again in 1 hour, every 30 min 3 times), and a preview of the notification with its Done button. The button names the result ("Use evening").

**More options** (`AddMore.dc.html`):

- **Colour and icon** (domain spec AP1): ten colour dots and the most used icons, with a live preview. If the item's icon is not one of those, it comes first. **All icons** opens the whole set on its own screen, in groups, with a search that knows other words for each ("dentist" finds the tooth); a tap picks one and goes back (no design file).
- **How do you count it?** Just done, Count, Amount or Time spent; with a target stepper for the last three ("8 glasses", "20 min").
- **Does it change?** (v1.x; [tend-variations.md](tend-variations.md); domain spec G3 to G3b and VR1 to VR10; no design file): a row that reads "Same every time", or what differs. Not on a one-off or "Just log". It opens its own screen: **Same every time**, **By weekday** (daily and picked-weekday schedules only) or **It alternates**. By weekday shows the week, each day with its number, a tick, or "off". The panel under it changes the other days, or the tapped day: its amount, its name, **Same as other days** and **Take Saturday off**. Tapping an "off" day brings it back. The summary reads "5 km, 10 on Sat · Long run on Sat", or "5 to 10 km, varies by day" when more than two days differ. Today, reminders and the widget show that day's name and number, and Coming up shows each date's. **It alternates** has 2 to 12 lines to name, move and take away, **Next up**, and **After a missed one** where one can be missed. A day, and a line except on "N times a week", can also have its own **Time**, picked on the When in the day screen without its reminder part.
- **If you miss one:** "It waits until you do it" (shows as overdue, no streak to lose) or "It counts as missed" (keeps a streak). It starts on the default for how often the item recurs, and is not shown for one-offs, "from when I last did it" schedules or "Just log".
- **Give me extra days:** none, 1 or 3 (grace).
- **While paused** ("Waits for me", the default, or "Keeps its deadline"; domain spec L2b), shown only when the item waits until done.
- A row to **Time of day and reminder**.
- Minimum version (after v1) and any other setting from domain spec section 4.6 go here too, folded.

Every detail screen ends with one button that returns to the sentence.

**Growing a target** (v1.x; domain spec DV4a; no design file). After a good stretch the item page shows one quiet card: "21 in a row. Go up a little?" ("6 weeks in a row" for a weekly goal) with the new target ("5 km → 6 km", or one line per day when it varies). It is under the three numbers. **Go up** accepts, with Undo. **Adjust** opens a sheet with a stepper for each amount, filled in, and **Don't ask again for this one**. **Not now** puts it away until as many more in a row, with Undo. On a shared item it says who else it changes for. Settings has **Offer to go up**: Never, or after 14, 21 or 30 in a row; something weekly is always after 6. It is never a notification and never blocks logging.

**An easier target** (v1.x; domain spec DV4c; no design file). The same card, in the same place, when an amount often falls short: "Make this a little easier?", "8 glasses → 6 glasses" and "It’s about what usually gets done." **Make it easier** accepts, with Undo ("From today: 6 glasses"); **Adjust** and **Not now** are as above. The words never say missed, failed or behind. Settings has **Offer to make it easier**: Never, or after 3 of 5. Only one of the two cards ever shows.

**A change that waits to start**, a raise or an edit of a week's target, is said under the schedule: "From tomorrow: 6 km".

**Typed schedules (Should):** parse only simple patterns ("every 3 days", "every 2 weeks", "3 times a week", "every Monday", "daily", "last day of the month", "15th of each month", "first Monday", "every year on 4 March"). Echo the result back as the sentence. If parsing fails, keep the quick picks. Never block saving.

**Edit** uses the same screens, filled in.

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

| Item is                          | Tile line and item page show                       |
| -------------------------------- | -------------------------------------------------- |
| Frequent (daily, several a week) | Current and best streak, this month, 5-week calendar |
| Infrequent (monthly, yearly)     | "Next: Sun 23 Nov · last done 12 Oct"              |
| Waits until done (chore, task)   | "Due soon, Sat 30 May", "Waiting since Tue"; done-before list |
| Usage-based                      | Distance or hours until due                        |
| Count                            | "3 of 8 glasses" and a progress bar                |
| Times in a period                | "1 of 3 this week"                                 |
| Rating (after v1)                | Today's rating and a trend                         |
| To avoid (after v1)              | Days since the last slip                           |
| No schedule                      | "Last: 4 days ago"                                 |
| Together (v0.2)                  | "14 of 24 with Sam"; the pair's progress           |
| Shared (v0.3)                    | "Sam's turn", "Done by Sam"; who did it            |

Schedule sentences: "Every 2 weeks on Sunday · next: Sun 23 Nov", "3 times a week · 2 of 3 done this week".

### 3.8 You

**You** (`YouTab.dc.html`):

- **This week:** a bar per day (green when the day was complete, the accent for today), then three numbers: done, on time, best streak, and one encouraging line ("Back on track after a quiet Tuesday."). Under it, this week's small wins (three at most, "Walk: first full week"), so one reached from a reminder or the widget is still seen. The full weekly review (domain spec DV6) comes after v1 and replaces this card.
- **Your data:** **Save a backup** (export; the line says when the last one was saved), **Bring in a backup** (import), **Copy backup as text** (the fallback when saving a file does not work).
- **App:** Settings, and About (version, how many things, works offline).

Nothing here is needed to start using the app.

**Settings** (`SettingsScreen.dc.html`). One line on top: "Most people never need these. Changes apply from now on; past days keep how they were judged." Then each choice as a card with a one-line explanation and chips: **Look** (Same as phone, Light, Dark; kept on this phone, not synced; no design file), **Week starts on** (Monday, Sunday, Saturday), **My day ends at** (Midnight, 2 am, 4 am), **One-off things show up** (on the day, 3 days before, a week before), and **Reminders** (a switch, and the time used for things with no set time). Other user-level settings in domain spec 4.6 stay hidden unless the spec says to show them (for example the E4 bounds).

**Bring in a backup** (`ImportScreen.dc.html`). One line: it adds what is new and changes nothing that is here. A large **Choose a backup file** button, or paste the text. After it: "Backup brought in", the date of the backup, and a plain report ("New things 2, Times done 57, Pauses 1. The rest was already here."), then **See Today**. A damaged, newer or non-Tend file gets a calm refusal: "That backup can't be read … Your data is exactly as it was."

### 3.9 People (v0.2 and later)

The user-facing wording when adding someone is **"We each do it"** (Together) and **"One of us does it"** (Shared). The words Together and Shared may appear in the People tab and on the item once set up, never during creation. "Who does it?" for shared items appears only after choosing it and defaults to Anyone.

**People tab** (`PeopleTab.dc.html`): invites waiting for an answer (with **Not now**, which tells the other person nothing, and **Look**), **Doing it together** items with a two-colour progress bar, **Shared** items ("one of us does it") with who they are shared with and their state, a short **Lately** list ("Sam went to the gym"), and **Your people** with **Invite**. The tab shows a dot when something new arrives.

- **A Shared item's state (v0.3, Anyone only):** "To do", "Overdue", "Paused", or "Done by Sam" / "Done by you" until it is next due; if nobody did it last time, "Next: Wed". An item with no schedule says "Done by Sam" on the day and "Last: Sam" after. With Take turns (v1.x) it says "Your turn" or "Sam's turn" while it is due, with ", overdue" when late. "1 of 2" comes with Both of us. Archived items, and one-offs finished before today, are not listed.

**+ Add someone** (`AddSomeone.dc.html`), from the item page, in four steps with a step indicator:

1. **How do you want to share it?** "We each do it" or "One of us does it", each with a one-line description and examples.
2. For "We each do it": the **monthly goal** for the pair (a stepper, suggested from both schedules; "changes start next month"), and **How to play it**: **Team up** (default; one shared total, cheers) or **Friendly race** (weekly rounds scored on how well each keeps their own target). For "One of us does it": **Who does it?** **Anyone** (usual), **Take turns**, **Both of us**, each with what it means for reminders.
   - **In v1 (decided 7 Dec 2026):** only **Team up** and **Anyone** can be chosen. **Friendly race**, **Take turns** and **Both of us** stay visible with their description, greyed, with a small **Coming later** label; tapping one does nothing and selects nothing (delivery section 3).
3. **Sign in to share** (skipped if signed in), with one line that the person's other things stay on the phone and private.
4. **Invite them:** a link that works for 7 days, with "Only what you share here is visible to them", and **Share the invite**.
   - **In v0.2 (decided 20 Dec 2026):** "One of us does it" (Shared) shows greyed with **Coming later**, since Shared arrives in v0.3. Sign-in is by **email code** only: the design file's "Continue with Google" is dropped. There is no invite web page yet (step 21), so step 4 shows the invite **code** and **Copy the invite** copies a short message with it; the other person enters the code from the People tab's **Have an invite code?**.
   - **In v0.3 (decided 26 Dec 2026):** "One of us does it" can be chosen. Its step 2 is **Who does it?** with **Anyone** selected and **Take turns** and **Both of us** greyed as Coming later; there is no goal. The invite reads "Invite someone to share …" and the copied message "Share “…” with me on Tend". The invite page names both ways, since it cannot tell which an invite is.
   - **In v1.x (30 Dec 2026):** **Take turns** can be chosen too ("It goes back and forth. Only the one whose turn it is gets reminded. You go first."). It is not offered on a one-off. The person invited sees "You take turns" and "Only when it's your turn".

**Together item** (`TogetherItem.dc.html`): a "Together with Sam" label, each person's schedule, the pair's total against the goal ("14 of 24 sessions") with a two-colour bar, each person's count, the days left, a pace line ("Ahead of pace"), this week side by side, and a note that the other person sees counts and the total, never notes. At the bottom a **Cheer** button (sends a push) beside the main button ("I went today").

- Push goes out when the partner logs the habit or sends a cheer. It never announces a broken streak.
- A target change applies from the next month. Either person can leave quietly; the other sees "left", not a failure.

**Shared item** (`SharedItem.dc.html`): a "Shared with Sam · take turns" label, whose turn it is (the person's card is outlined in the accent), what happens to reminders, a **Who did it** history with the split ("You 2 · Sam 3"), and **Done**, which says whose turn is next. Any member can mark done and it is done for everyone. Reminders go to all members (or the person whose turn it is) and clear by push when one marks done.

- **In v0.3 (27 Dec 2026), Anyone only:** the chip reads "Shared with Sam · anyone". **Who did it** shows the split over the last 3 months ("You 2 · Sam 3") and the last 5 times with who did each and how late; it takes the place of **Done before** on a chore. When only Sam did it today, the main button reads "Done by Sam" and does nothing (SY3).
- **With Take turns (v1.x, 30 Dec 2026):** a card under the name shows everyone on it, the one whose turn it is outlined ("Your turn", "Their turn next" once done), the others "Did it last" or "Next", one line on reminders, and **Make it Sam's turn**, which works at once and has Undo. After Done: "Done. Sam's turn next.", and the button reads "Done · Sam's turn next · undo". A turn someone else did is named: "You did Sam's turn", "Sam did your turn". A skip says "Still your turn." **Who does it** in the ⋯ menu changes between Anyone and Take turns; whoever did not do it last goes first.
- **On Today**, a tile taken in turns says "Your turn" or "Sam's turn" and shows that person's face. Sam's turn stays on my Today and can be done by me. The widget says "Your turn" or "Not your turn", since it knows no names. A reminder starts with "Your turn".
- The ⋯ menu: **Archive for both**; **Delete for both** for the person who made it (asks first, removes the history on both phones, no undo, L3); **Leave** for the other (asks first; it goes from their phone, and the times they did it stay in the history, SO2). Skipping says "Skipped … for both".
- Either may edit. The edit screen says the change reaches the other person too, except the reminder.
- Until someone joins, the page says so and offers **Add someone** again, which goes straight to **Who does it?**

**Invite, the other person's view** (`InviteAccept.dc.html`): who is inviting, the item, what "one of you does it" or "we each do it" means, a short list (how often, who does it, reminders, needs an account), that only completions are visible, then **Join** or **Not now**. After joining: both faces, "You and Priya share it now", and **See Today**.

- **In v0.3 (27 Dec 2026), a Shared invite:** facts are How often, Who does it (Anyone), Reminders (Both of you, until one is done) and Needs. After joining, the line says the item shows on Today **when it is due** (it keeps the inviter's days, so it may not be due today) and that changing your reminder does not change theirs. The waiting card on the People tab says "one of us does it".

### 3.10 Limits and things to stop (v1.x; no design file)

Domain spec 7.3, AV1 to AV8 and RM7. Something to do is finished; these are not, so nothing here fills, folds or counts as left. The words stay calm: no red, no praise and no blame.

**Setting one up.** The add screen's card starts with **Do it**, **Limit it**, **Stop it**. Do it is the default. Typing picks one too (AV6): "max 2 coffees a day" gives "Coffees **at most 2** **a day**".

- **Limit it:** "Coffee **at most 2 cups** **a day**". The first part opens a stepper, Count, Amount or Minutes, and what is counted; the second is a day, a week or a month. **Does it change?** offers By weekday, where a day can allow none, or have no limit.
- **Stop it:** "Smoking **counting from today**". The highlighted part opens a calendar of the last ten years. There is nothing else to set.
- One line says what to expect, in place of Coming up. How much, If you miss one and extra days are not offered.
- An edit shows what it is, and says it cannot be changed (AV4).

**Today: "Keeping an eye on".**

- **A limit's tile** has a + where the tick would be. A tap logs one: "Coffee: 1 left today", with Undo. The tile says "1 left today", "3 left this week", "None left today" or "1 over today".
- **The tile of something to stop** says "12 days", or "Counting from today". A tap opens the sheet and logs nothing. **I slipped** is its first row; the message is "Logged. That was 12 days.", with Undo.
- **The sheet** of a limit has the amount entry without a bar or "Fill to", then **None today** while nothing is logged. Both kinds have **Take back the last one** (today's, for a tap noticed too late), **Add a note** once something is logged, **It was on another day**, Pause, Edit and Open. There is no Skip today.
- **The question.** The day after a limit's day, week or month with nothing logged, a card over the tiles asks "Coffee: none yesterday?", with **None** and **I had some**. It is not on the tile, where a tap means one more today. I had some asks how many; for a week or a month it opens the calendar first. Left alone, the card is gone the next day.

**The item page.**

- **A limit** has three numbers, day streak, best streak and average a day (or a week, a month), then the calendar with days Kept, Over (dark grey) and Not known (light grey).
- **Something to stop** has days so far, the longest, and "27 of the last 28 days", since a slip after a good month leaves the first at 0. Its calendar marks only the slips.
- **A tap on a day** opens it and logs nothing by itself: how it went, then Add some or I slipped that day, None that day, Take back the last one, and the note.
- Notes and small wins are as on a habit. There is no Coming up and no Add someone. The big button says **Add one**, or **I slipped**, which is quiet.

**The reminder** is in More options, off until turned on: a switch and a time. It comes once a day, "Coffee, 1 left today" or "Smoking, 12 days so far", with no buttons. The screen shows how it will look and says that the name shows on the lock screen.

**You** leaves both out of This week's bars and numbers, and says their small wins: "Smoking: a week".

**Everything** says the limit under the name ("At most 2 a day") and how it stands on the right. The widget leaves both out.

## 4. Reminders (UX)

- A reminder's notification shows the item's name and schedule, a **Done** action and a snooze action ("In 1 hour", or the length set in Settings), plus a tap target that opens the item. The **When in the day** screen previews it.
- The first reminder asks for notification permission, with a plain sentence explaining why.
- Reminders and ignored notifications never create a failure (domain spec X6).

## 5. Copy and style

- Friendly, calm and short. Celebrate completions and comebacks ("Back on track").
- Never guilt-trip, and never announce broken streaks to anyone.
- Dates are relative when close ("today", "tomorrow", "Tue") and absolute otherwise ("Sun 23 Nov").
- Buttons say what will happen ("Pause until Mon 14 Dec", "Add "Gym"", "Start with 3 things"), not "OK" or "Confirm".
- Backups are "Save a backup" and "Bring in a backup", never export or import.
- Tend has its own colourful, calm identity (section 8): one-tap tiles that fill with colour, and a Today that feels finished when done. Borrow patterns from other apps, not their looks.

| App                 | Take                                                                  |
| ------------------- | --------------------------------------------------------------------- |
| Duolingo            | Small celebrations, streak freeze, friend quests, personality in copy |
| Apple Fitness rings | One glanceable daily shape, friend sharing                            |
| Tody / Sweepy       | Upkeep shown as gradually getting "dirtier"                           |
| Streaks             | One-tap tiles                                                         |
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

**Dark** is near-black, not black, so cards can be lighter than the page. White text goes on item colours in both looks. What sits on ink (a button, the Undo message) is white in light and near-black in dark, where ink itself is light. The home-screen widget follows the phone, whatever the app is set to.

**Colour**

| Token | Light | Dark | Use |
| ------------ | --------- | ----- | ---------------------------------------------------------- |
| paper | `#F4F3EF` | `#111215` | screen background, tab bar |
| card | `#FFFFFF` | `#222329` | tiles, cards, sheets |
| ink | `#17181C` | `#F1F0EC` | text, main buttons, the Undo message |
| secondary | `#5F6068` | `#A9A8A3` | secondary text, inactive tabs, icons in lists |
| hairline | `#E6E4DE` | `#3A3B43` | dividers, empty ring and bars |
| field | `#F4F3EF` | `#2F3037` | chips, steppers and fields that sit on a card |
| accent | `#D4462A` | `#D4462A` | the add button, the day ring, today in charts, key actions |
| accent text | `#B83C22` | `#FF9A82` | highlighted words and links on light backgrounds |
| accent tint | `#FFF1EC` | `#3A2420` | behind highlighted words; the waiting status card uses `#FFF1E2` |
| undo action | `#FFB59F` | `#B83C22` | "Undo" on the dark message |
| on | `#18805A` | `#5DBE93` | switches that are on |

**Supporting colours**, used by the design files for small parts:

| Token | Light | Dark | Use |
| -------- | --------- | ----- | --------------------------------------------------------- |
| row line | `#F1F0EC` | `#2F3037` | lines between rows inside a card or sheet |
| control | `#D9D7D0` | `#55565E` | the sheet handle, the empty tick ring on a tile |
| track | `#EDEBE5` | `#3F4049` | a progress track on a tile, the border of an unpicked option |
| dashed | `#C9C6BD` | `#5F6068` | dashed outlines ("Custom…", choose a file), an empty radio dot |
| muted | `#B8B6AE` | `#7D7E86` | paused and unavailable marks |
| warning | `#9A4A00` | `#F0A868` | a gentle warning ("Check the number?") |
| danger | `#B3261E` | `#FF8F85` | Archive and other actions that take something away |

**Item colours** (domain spec AP1). Ten uncommon ones, named after old pigments, stones and leather. White text on any of them passes 4.5:1. A tile that is not done uses the colour for its icon on a 10% tint; a done tile fills with it. Dark has two shades of each, since one deep enough for a done tile is too dark for an icon. The first seven keys are from an earlier palette and stay, since items store them. The design files still show that palette.

| Key | Name | Light | Dark: done tile | Dark: icon |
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

**Shape:** radius 20 for cards and tiles, 16 for inputs and main buttons, 12 for icon squares and small buttons, 28 for the top of bottom sheets, fully round for chips. Tiles are 124 px tall.

**Elevation:** flat. Only the add button (a soft shadow) and floating menus have shadows; no glows.

**Motion:** tap on a tile scales to 96%; done fills the colour in 250 ms and pops the tick with a slight overshoot; the Undo message slides up; folding groups and the ring animate. Respect Reduce Motion (design standard 5.6).

**Touch targets:** 44 px or more.

## 9. Design files

Every screen in this document has a design file in [design/screens/](design/screens/): one `.dc.html` file per screen (HTML with a small script for the clickable parts) and `canvas.json`, the layout of the board they sit on. They were drawn on a Claude design canvas, "Tend redesign directions" (`https://claude.ai/artifact/MfQNR2TGqikRKjzqc8Q8A6`, private to the owner's account).

| File                     | Screen                                           |
| ------------------------ | ------------------------------------------------ |
| `TodayRefined.dc.html`   | Today (3.1)                                      |
| `TodayActions.dc.html`   | Long-press actions sheet and amount entry (3.2)  |
| `LogDay.dc.html`         | I did it on another day (3.2)                    |
| `PauseSheet.dc.html`     | Pause (3.2)                                      |
| `TodayFirstRun.dc.html`  | First run (3.2)                                  |
| `EverythingPage.dc.html` | Everything (3.3)                                 |
| `ItemPage.dc.html`       | Item page, habit (3.4)                           |
| `ItemChore.dc.html`      | Item page, chore, and archived (3.4)             |
| `AddFlow.dc.html`        | Add, the sentence (3.5)                          |
| `AddCustom.dc.html`      | Add › How often (3.5)                            |
| `AddTime.dc.html`        | Add › When in the day and reminder (3.5)         |
| `AddMore.dc.html`        | Add › More options (3.5)                         |
| `YouTab.dc.html`         | You (3.8)                                        |
| `SettingsScreen.dc.html` | Settings (3.8)                                   |
| `ImportScreen.dc.html`   | Bring in a backup (3.8)                          |
| `PeopleTab.dc.html`      | People (3.9)                                     |
| `AddSomeone.dc.html`     | + Add someone (3.9)                              |
| `TogetherItem.dc.html`   | Together item (3.9)                              |
| `SharedItem.dc.html`     | Shared item (3.9)                                |
| `InviteAccept.dc.html`   | Invite, the other person's view (3.9)            |
| `TodaySocial.dc.html`    | Today with shared items, four tabs (3.1, 3.9)    |
| `Main.dc.html`           | The first draft of Today, kept for comparison    |

How to use and change them is in [design/README.md](design/README.md).
