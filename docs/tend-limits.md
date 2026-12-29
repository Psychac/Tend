# Design: limits and things to stop

**Status: agreed by the owner, 29 Dec 2026. Steps 1 to 3 of 5 (the rules, setting it up, Today) are built; not seen on a phone.** Their rules are in the domain spec (7.3, AV1 to AV7) and their screens in the UX spec (3.10), which is right where this differs. Doing it with someone is part two, [tend-limits-shared.md](tend-limits-shared.md). As each step is built, its rules move to the domain spec and its screens to the UX spec; when all are done, this file is deleted.

Sections 1 to 4 are what a person sees. Section 5 is what was decided. Sections 6 to 8 are for building it.

---

## 1. The idea

Everything in Tend so far is something to **do**. Two kinds of habit work the other way round:

| | Example | What matters |
| --- | --- | --- |
| **A limit** | At most 2 coffees a day; at most 3 takeaways a week; 1 hour of games | How much is left |
| **Something to stop** | No smoking; no biting nails | How long it has been |

Three things follow, and they shape the whole design:

1. **They are not tasks.** Nothing is "left to do", so they do not count in "5 things left" or the ring, and never keep Today from saying "All done".
2. **A good day needs little or no tapping.** Doing nothing is the success. An app that asks for a tap to prove it is one more chore.
3. **A bad day is the hard moment.** It is when people give up on the item, or on the app. The words stay calm, nothing turns red, and one slip does not wipe out what came before it.

"Just show me how often, I don't want a limit" is already there: an item with **no schedule** counts the times and says when the last one was. It needs no third kind.

## 2. Setting it up

The add screen gets one row above **How much**:

```
 What is it?        [ Do it ]  [ Limit it ]  [ Stop it ]
```

**Do it** is the default, so nothing changes for anyone else. Typing sets it too: "max 2 coffees a day", "at most 3 takeaways a week" and "no smoking" fill in the row, the number and how often.

- **Limit it** asks for **At most** (a number, and what is counted: times, an amount or time) and **a day** or **a week**. "Does it change?" by weekday works as it does now: none on weekdays, 2 on Saturday.
- **Stop it** asks for one thing, **Counting from**: today, or an earlier day for someone who has already stopped. There is no number and no schedule.
- **If you miss one** and **It alternates** are not shown for either.
- The kind is chosen once. Changing "do" into "stop" would turn every past success into a slip, so the edit screen shows it but does not change it.

## 3. Using it

### Today

They have their own group at the bottom, **Keeping an eye on**. It is not counted in the header.

```
 Keeping an eye on
 ┌────────────────┐  ┌────────────────┐
 │ Coffee         │  │ Smoking        │
 │ 1 left today   │  │ 12 days        │
 └────────────────┘  └────────────────┘
```

**A limit.** A tap logs one, as on any counted tile: "Coffee: 1 left", with Undo. The tile counts down and stays there all day. It never fills as done, because having the last coffee is not an achievement.

| | The tile says |
| --- | --- |
| Some left | "1 left today", "2 left this week" |
| At the limit | "None left today" |
| Over it | "1 over today" |

**Something to stop.** The tile says how long it has been: "12 days". A tap does **not** log a slip, because a stray tap here would hurt. It opens the sheet with **I slipped**.

**After a slip** the message says "Logged. That was 12 days.", with Undo. The sheet and the item page offer a note, since what led to it is worth remembering. Nothing asks for one.

**The long-press sheet** has "Add several" for a limit, then "It was on another day", "Pause", "Edit" and "Open". There is no "Skip today".

### A day with nothing logged

For a **limit**, a day with nothing logged could be a perfect day or a forgotten one.

- **Something logged and within the limit:** the day is **kept**, with nothing to confirm.
- **Nothing logged:** the next day, the tile asks once: "Yesterday: none?", with **None** and **I had some**. Unanswered, it goes away at the end of that day, and the day stays neutral: it neither adds to the streak nor breaks it.
- Anyone who wants to say so on the day has **None today** in the sheet.

For **something to stop**, nothing is ever asked. The count runs by itself until a slip is logged.

### The item page

**A limit:** three numbers (kept in a row, best, average a day), then the calendar with days **kept**, **over** and **not known**, then the notes.

**Something to stop:** three numbers (days so far, the longest, and "27 of the last 28 days"), then the calendar with only the slips marked. The third number is there because one slip after 27 days is a very good month, and the first number alone would say 0.

The big button says **Add one** or **I slipped**. The second is a quiet outline, not the filled button.

### Small wins, reminders and the week

- **Limits:** the wins there are now (first full week, best streak beaten), judged only once a day is over. "Tenth time" does not apply.
- **Something to stop:** a week, a month, 100 days, and passing the longest so far. They show on the item page and on You.
- **Reminders** are off unless turned on. A limit's says "Coffee: 1 left today". Something to stop has a plain one, "Smoking: 12 days so far". Neither has a Done button.
- **This week on You** leaves both out of the bars and the numbers, which are about things due.
- **The widget** leaves both out at first.

## 4. With other people

Both are **just me** at first: the page has no "Add someone". The app that is on both phones now would tell the other person "Sam did Smoking" for a slip. Doing it with a friend is part two: [tend-limits-shared.md](tend-limits-shared.md).

## 5. Decided 29 Dec 2026

| | Question | Decided | The other way |
| --- | --- | --- | --- |
| 1 | Does something to stop need a tap each day? | **No.** The count runs until a slip is logged | A daily "none today". More certain, but a daily reminder of the thing being given up, and a missed tap looks like a failure |
| 2 | A limit day within the limit, with something logged | **Kept**, nothing to confirm | "Done for today" each evening, as the domain spec says now |
| 3 | A limit day with nothing logged | **Ask once the next day**, then leave it neutral | Count it as kept. No question, but the streak grows while the app is not used |
| 4 | Where they show on Today | **Their own group**, outside the header's count | Among the other tiles, by time of day |
| 5 | Tapping something to stop | **Opens the sheet** | Logs a slip at once, with Undo |
| 6 | Sharing them | **Not at first**, and planned properly as part two | Build the words for it now |

Question 1 trusts the person to log a slip. The count can be wrong if they do not, but only they see it.

## 6. The model

Nothing new is stored. A limit is `behaviour: avoidLimit` with an `atMost` target, and something to stop is the same with a target of 0. Both exist, are checked (AV2), and travel in the item's `policy` and `tracks`, which the server keeps as JSON without reading. **No migration is expected.**

**Rules that changed in step 1** (domain spec 7.3 step 3, AV1, AV3 and decision 17; "now" below is before it):

- **A limit is judged when its period ends.** Now, using the last of the allowance makes it `completed` at once, so the tile would turn to done and the next tap would undo instead of log. It stays `open` while within the limit. Going over is still `failed` at once.
- **Closed, within the limit, with something logged: `completed`.** Now it is `unconfirmed`.
- **Closed with nothing logged: `unconfirmed`**, as now, after one day of grace in which to answer. A `complete` entry says "none".
- **A target of 0 keeps its states**, but no screen asks for the `complete` or shows `unconfirmed`. Its numbers come from the slips and the start day.
- **Days so far** counts from the last slip, or from the start day when there is none.

**Two faults it fixed.** Neither could be seen, since no screen makes such an item:

- Saying "none today" sets "days since the last slip" back to 0, because the confirmation counts as the latest entry.
- A slip counts as having **done** the item: it makes the row done, and fills the day on the calendar.

Both come from one question the code asks in about ten places: "does this entry count as done?" (`countsAsDone`). It needs a second one beside it, "does this entry count as a slip or a use?", and each place has to ask the right one: last done, done today, the calendar, notes, on time, lists, coming dates, "Lately" and who did it.

## 7. What could go wrong

- **An old version of the app** shows a limit as an ordinary counted item. Nothing is lost, and only the person's own phone has it.
- **Weekly limits and the start of the week:** changing the week start must not judge a closed week again (T2). The rules are there; it needs a test.
- **Typing "no" and "max":** "No sugar in tea" is something to stop, but "Call Max" and "No. 5 bus pass" are not. Typing only fills in the row, where it can be seen and changed.
- **Days go by the item's day start**, so a coffee at 1 am belongs to the day before if the day starts at 4.
- **It is a sensitive subject.** Names of these items show on Today and in reminders. The add screen says once that a reminder shows the name on the lock screen.

**Left for later:** cutting down step by step (10 a day, then 8), which fits growing targets, the next feature, as an offer to lower a limit; an estimate of money saved; what to do instead when tempted.

## 8. Steps

Each ends with every test passing and a commit.

1. **Rules (built 29 Dec 2026):** judging a limit at its end, the one-day question, days so far and the longest, and the second question beside `countsAsDone`. Tests, examples and vectors.
2. **Setting it up (built 29 Dec 2026):** the row, "At most", "Counting from", and typing.
3. **Today (built 29 Dec 2026):** the group, the tiles, the sheet, the messages, and yesterday's question.
4. **The item page:** the numbers, the calendar and the button.
5. **Around it:** reminders (none can be set until then, and the line about the name on the lock screen comes with them), small wins, You, sharing left out, and the docs. The widget already leaves them out, and the item page already has no "Add someone".

Then a look on a phone before anything else is built on it.
