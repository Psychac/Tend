# Design: items that vary

**Status: agreed by the owner, 29 Dec 2026; not built yet.** Nothing here is built except the rules for amounts by weekday (v1.x steps 1 to 3 in the [build log](tend-build-log.md), section 5). As each group is built, its rules move to the domain spec and its screens to the UX spec; when all are done, this file is deleted.

Sections 1 to 5 are what a person sees, and section 6 lists what was decided. Sections 7 to 9 are for building it.

---

## 1. The idea

Some things are not the same every time: 10 km on Saturday but 5 on other days, gym at 7 on weekdays but 10 at the weekend, a deep clean one week and a quick clean the next.

An item has its **usual** amount, name and time. A **variation** says only what is different from the usual. One rule picks which variation applies.

| | Now | Later, with no redesign |
| --- | --- | --- |
| **What can differ** | The amount, the name, the time of day | Steps, once checklists exist |
| **What picks it** | The weekday, or the next one in a list | The date (first weekend of the month, a season), or the person on the day |

It stays **one item**: one row on Today, one history, one streak. Who does it (Take turns) and targets that grow are separate features that already have their own rules.

**What it handles**

| Example | How it is set |
| --- | --- |
| Run 5 km, 10 on Saturday | By weekday, amount |
| Gym at 7:00, 10:00 on Saturday | By weekday, time |
| Monday legs, Thursday arms | By weekday, name |
| Deep clean one weekend, quick clean the next | It alternates: 2 in the list |
| Workouts A, B, C, three times a week | It alternates: 3 in the list |
| Three normal runs, then a long one | It alternates: 5, 5, 5, 10 km |
| Recycling one week, general waste the next | It alternates, carrying on after a miss |

**What it does not handle at first**

- Weekdays and a list on the same item.
- Whole weeks that alternate, with several sessions in each ("week A, week B").
- "The first weekend of the month": a separate monthly item does this today.
- Reminders on for some days and off for others.

## 2. Setting it up

More options gets one row, **Does it change?**, which reads **Same every time**. Most people never open it. It opens a screen with three choices:

- **Same every time** (the default)
- **By weekday**
- **It alternates**

Only the choices that fit are shown. By weekday needs a daily schedule or picked weekdays. It alternates needs a schedule that repeats. A one-off, or an item with no schedule, does not have the row.

### By weekday

```
 Mon   Tue   Wed   Thu   Fri  [Sat]  Sun
  5     5     5     5     5    10    off

 Saturday
 Amount                      −  10 km   +
 Name                        Long run
 Time                        10:00 am
 Same as other days  ·  Take Saturday off
```

This is the week view agreed on 28 December, with a name and a time added.

- With no day selected, the panel shows **Other days**, and changing it changes every day that has nothing of its own.
- Tapping a day changes only that day. Tapping it again goes back to the other days.
- Name and Time start empty, as "Add a name" and "Same time as other days". Amount shows only on counted items.
- An item that is only ticked shows a tick on its days instead of a number.
- Days that differ are listed in words under the week when nothing is selected: "Sat: 10 km, Long run, 10:00 am".

### It alternates

```
 1   Deep clean
 2   Quick clean
 +   Add another

 Next up                     Deep clean
 After a missed one          Same one again
```

- The list holds 2 to 12 lines. Lines can be dragged into order, renamed and removed.
- On an item that is only ticked, each line needs a name. On a counted item each line has an amount, and the name is optional. The same name can be used twice.
- Each line can have its own time of day. It is not offered on "N times a week".
- **Next up** says which one comes first. It can be changed at any time, also from the item's page.
- **After a missed one** is explained in section 4. It is shown only where a miss can happen.

**A wording fix:** the last mock-up called that row "If you miss one". More options already has a row with that name, for whether a miss breaks the streak. The two must not share a name.

## 3. Using it

- **Today:** the row reads "Clean the house" with "Deep clean" under it. The amount is the one for that day or turn, as it is now.
- **Reminders and the widget:** the same name and amount, at that day's time.
- **Done** is still one tap, and records the one that was shown.
- **A different one:** a long press on the row offers **I did a different one**, then the list. It is only there when the item alternates.
- **Item page:** the next few dates each show their name and amount. History shows which one was done each time.
- **Everything:** "5 km, 10 on Sat", "5 to 10 km, varies by day", or "Next: Deep clean".

## 4. Whose turn is it, for a list

The rule in one line: **what comes next follows what you last did.**

| What happened (Deep clean was up) | What is next |
| --- | --- |
| Deep clean was done | Quick clean |
| Quick clean was done instead | Deep clean |
| It was skipped | Deep clean |
| It was started but not finished | Deep clean |
| It was missed | Deep clean (**Same one again**), or Quick clean (**Carry on**) |
| Done was undone | Deep clean, as if it had not happened |

**Same one again** is the default. It suits work and training, where the thing still needs doing, and matches Take turns, where a skip keeps your turn (SO3).

**Carry on** suits things the outside world decides, such as bins. The list then follows the dates alone, so a miss, a skip, a pause or doing a different one never shifts it.

- To move past one without doing it, change **Next up**.
- On "N times a week", the list moves on with **each session**, not each week.
- On an item that waits until it is done, or is counted from when it was last done, nothing is ever missed. The row is hidden and the same one stays up.

**Changing the list later:** renaming a line renames it in history too, so a typo can be fixed. Removing a line keeps its name in history. Adding or moving lines does not change what is up next.

## 5. With other people

- **Shared:** there is one list for everyone. If Sam does the deep clean, the quick clean is next for both.
- **Together:** each person has their own copy, so their own list and place in it. Someone who joins starts with a copy of the inviter's variations, from the line the inviter's list started on, not the one the inviter is at; they can change **Next up**. Each can see the names on the other's copy, as they already see the item's name.
- **Older versions:** a phone on 0.2.0 or 0.3.0 does not know about names, times or lists. It shows the usual ones, and **editing the item there removes the variations**. On a Shared item that removes them for both people, so both phones are updated before a Shared item varies.

## 6. Decided 29 Dec 2026

| # | Question | Decision | Why |
| - | --- | --- | --- |
| 1 | What happens after a missed one, by default? | Same one again | The deep clean still needs doing. Bins are the exception, and can be changed |
| 2 | Can weekdays have names? | Yes, optional | "Monday legs" is common, and it costs one quiet field |
| 3 | On "3 times a week", when does the list move on? | Each session | Workouts A, B, C are done in one week |
| 4 | If you did a different one, what is next? | The one after what you did | The alternative brings back the one you just did |
| 5 | In what order is it built? | Weekday amounts and names, then lists, then times | Times touch reminders and Today the most |

---

## 7. The model

**Where each part is kept.** Amounts stay with what they measure; names and times go with the schedule.

```
Target {
  value
  dayOverrides?   { weekday: value }        // exists (G3)
  lineValues?     { lineId: value }         // new
}

Schedule {
  rule, slots, ...
  variations? {                             // new
    by: weekday | list
    lines[] { id, name?, slots? }           // weekday: id is "1" to "7"
    start?    { on, lineId }                // list: Next up, from this date
    onMissed? again | carryOn               // list: default again
  }
}

Entry { ..., lineId? }                      // new; list only
```

- Weekday amounts keep `dayOverrides`, which phones on 0.2.0 and 0.3.0 already judge correctly.
- A line's id never changes, so a rename is safe. Its name is read from the newest version that has the line.
- A missing name, amount or time means the usual one.
- Inside `schedule` and `tracks`, variations reach the server, a Shared member, a partner and an invite with no change to any of them.

**Rules** (they get IDs when they move to the domain spec)

1. **One place decides.** The variation is worked out before a period is judged, and the occurrence carries the result: line, name, times and targets. Screens, reminders and the widget read only the occurrence.
2. **By weekday** depends on the date alone, like G3.
3. **A list with `again`:** walking forward in time, the line up is the one after the line last done; before anything is done, it is `start`. Work done before `start.on` is ignored. "Done" means the period was completed; on a quota, that a session was logged.
4. **A list with `carryOn`:** the line up is `start` moved on by the number of scheduled dates since `start.on`.
5. **What was recorded wins.** A period with an entry that has a `lineId` is judged on that line, whatever was up. So adding an old completion later can change what is next, but never the target of a period already logged. If its entries disagree, the latest one counts.
6. **An entry with no `lineId`** (an older phone, an import) counts for the line that was up.
7. **An edit of the schedule or the list** saves a new `start` with the line that is up now, so **Next up** does not jump.
8. **Times:** a line's `slots` replace the item's. When an item is only ticked, that day's target is its number of times. The S9 check uses the times and target of the same day or line.
9. **Reminders:** on, off, lead and repeat stay one choice for the item. Their times follow the occurrence. RM5 already does this for a Shared item whose times someone else moved, and is widened to cover this.
10. **Refused:** a list with fewer than 2 or more than 12 lines, two lines with one id, a value or a `start` for a line that does not exist, both kinds of variation at once, or a kind the schedule does not allow.

## 8. What changes, and what could go wrong

**No server change for weekdays.** Lists need **one small migration**: a `line_id` column on `entries`, also added to what `pull` returns for other people's shared entries and to the `shared_entries` view. It must run before the version with lists goes on a phone. Until it has, the server drops the field without an error, and the phone loses it when its own entry comes back.

**Code that reads the item's times directly** and must read the occurrence's: the done row on Today (`today_view.dart`), making and moving reminders (`planning.dart`), the item page, and the edit draft. Everything else already reads the occurrence.

| Risk | What we do |
| --- | --- |
| A reminder names the wrong line. Reminders are planned 7 days ahead, and with **Same one again** a miss changes what comes next | Plans are remade after every change and by the hourly task. Done on a notification records the line it named, so history matches what the person saw |
| An older phone's edit removes variations | Both phones are updated first (section 5). An edit from this version on keeps them |
| Working out the line slows Today | It is one forward pass, like "from when I last did it". The performance test gets an item with a list and long history |
| The screen is more than people want | It is behind one row. The friend's unaided test (step 11) decides |

## 9. Steps

Steps 1 to 3 are done and stay as they are. These replace steps 4 to 7 of the plan in the build log. Each group can ship without the next. **Groups A, B and C are built** (29 Dec 2026); group D, the phones, is what is left.

| # | Step | Done when |
| - | --- | --- |
| **A** | **Weekday amounts and names** | |
| 4 (done) | `variations` by weekday in the model, with names; the occurrence carries the name; validation; the draft keeps and sets names | Domain and draft tests; a reference vector; an edit of something else keeps them |
| 5 (done) | Words for the summaries, Today, reminders and the widget | `words_test.dart` |
| 6 (done) | The **Does it change?** row and the week view | Widget tests for every tap in section 2; fits a small phone at the largest text size. `varies_screen_test.dart` |
| 7 (done) | All the way through the app, Shared and Together included | App tests: `varies_screen_test.dart`, `social_model_test.dart` |
| **B** | **Lists** | |
| 8 (done) | The migration, `lineId` on entries, and rules 3 to 7 | Server tests; a vector for each row of the table in section 4; the sync harness with two people offline |
| 9 (done) | The list screen, Next up, **I did a different one**, and history with names | Widget and app tests: `list_screen_test.dart` |
| **C** | **Times** | |
| 10 (done) | Rules 8 and 9, and Time on both screens | Reminder tests: 7:00 on weekdays and 10:00 on Saturday, moved, turned off, and on a Shared item. `times_test.dart`, `own_times_test.dart` |
| **D** | **Phones** | |
| 11 | After 0.3.0 has passed its trial. The friend sets "10 km on Saturday", then takes Sunday off, then sets up a deep and a quick clean, with no help | All three done unaided. If not, the design changes |
