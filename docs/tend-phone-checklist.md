# Tend two-phone checklist

What to try on two real phones, now that 0.4.0 is out (published 31 Dec 2026, before this list was run). Everything here already passes in tests on the PC; phones are where Android, the network and push can still surprise us.

- **Install first:** both phones go straight from 0.2.0 to 0.4.0 (decided 30 Dec 2026). Do 2.1 before anything else.
- **Part 1** checks syncing and doing things together (v0.2 steps 4 and 22).
- **Part 2** checks shared items (v0.3 step 13). Do it once Part 1 passes.
- **Part 3** checks that items that vary make sense to someone new (v1.x step 11).

**You** have phone A and **your friend** has phone B. Do each part on a call or side by side: about 30 minutes for Part 1 and two hours for Part 2 (over an hour of it waiting for reminders), plus the one-week check. Tick what works. For anything else, write down the time and what each phone showed.

**"Close the app"** means swiping it away from recent apps. Do not use Force stop: Android then blocks push until the app is opened again.

## Before you start (both phones)

- [ ] Settings, Account says **Up to date**.
- [ ] Notifications are allowed for Tend. On Xiaomi, also turn on Autostart and Floating notifications, and set Battery saver to No restrictions.
- [ ] You, **Save a backup**, and keep it somewhere other than the phone.

## Part 1: syncing and together

### 1.1 Old 0.1.0 data (only a phone that once ran 0.1.0)

**Must pass on each such phone before it gets 0.3.0 or later,** which deletes the last copy of the old data.

**Passed 30 Dec 2026** on your phone (A). Your friend's phone (B) never ran 0.1.0, so it has nothing to check.

- [x] Every item from before is in Everything, or in its Done and archived section.
- [x] Two or three items you know well show their old history on their calendars.
- [x] Their reminders are still set.

### 1.2 Doing it together

Use an item you both do ("We each do it"), or set one up: open the item on A, **+ Add someone**, **We each do it**, and send the code. On B: People, **Have an invite code?**

| Do this | You should see | OK |
| --- | --- | --- |
| Both apps open. B taps Done. | Within a minute, A's count for the two of you goes up by one | ☐ |
| Close the app on A. A new day or a second item: B taps Done. | Within a minute, A gets "(B's name) did (item)" | ☐ |
| Close the app on B. A opens the item and taps **Cheer**. | B gets "(A's name) cheered you on (item)" | ☐ |

### 1.3 No network

| Do this | You should see | OK |
| --- | --- | --- |
| Turn on airplane mode on both. Each marks two different things done. | Settings, Account says Offline, with changes waiting | ☐ |
| Close the app on A while it is still offline, then open it again. | What A marked is still done | ☐ |
| Turn airplane mode off on both and wait a minute. | Both say **Up to date**, with the same count for the two of you, and nothing lost or doubled | ☐ |
| Turn airplane mode off on A and close the app straight away. Open it a few minutes later. | **Up to date**, and nothing lost or doubled | ☐ |

- [ ] **One week:** leave a spare phone signed in as one of you offline for 7 days while you both keep using Tend, then connect it. Its totals match. With no spare phone, skip this and note that only the simulated version has run.

### 1.4 Reminder buttons and the widget

On either phone, with Tend's widget on the home screen. New in 0.4.1.

| Do this | You should see | OK |
| --- | --- | --- |
| Set two things for the same time, each reminding again after a while. When both appear, tap **Done** on one and **In 1 hour** on the other straight after. | Neither reminds again before the hour is up; then only the second does | ☐ |
| With Tend open on Today, pull the notifications down and tap **Done** on a reminder. | It is done on Today within a few seconds, without leaving the app | ☐ |
| Tap a due tile on the widget. | The tile fills, and Today shows it done | ☐ |
| After midnight, before opening Tend: if the widget still shows yesterday's date, tap a due tile that comes every day. | The widget changes to today, and nothing is marked done | ☐ |

### 1.5 Before Part 2

- [ ] Record in [tend-delivery.md](tend-delivery.md) section 8: join time, both ways syncing, push arriving. The two weeks of use are counted on 0.4.0.

## Part 2: shared items

### 2.1 Set up (you, on the PC), before Part 1

- [x] 1.1 has passed.
- [x] In the Supabase SQL editor, run `supabase/migrations/20261226000100_shared_push.sql`, then `supabase/migrations/20261227000100_own_reminders.sql`, once each and in that order. Done by 30 Dec 2026.
- [x] Check they took. This should return `true` and `true` (it did, 30 Dec 2026):

  ```sql
  select
    pg_get_functiondef('entries_push'::regproc) like '%item_members%' as shared_push,
    exists (
      select 1 from information_schema.columns
      where table_schema = 'public'
        and table_name = 'reminders' and column_name = 'created_by'
    ) as own_reminders;
  ```

- [x] Deploy the invite page (done 31 Dec 2026): `npx firebase-tools deploy --only hosting` from the repo root.
- [x] Move your phone (A) to the release key. Done 30 Dec 2026, so release builds now install over it.
- [x] Your phone (A) has 0.4.0 (31 Dec 2026).
- [ ] Your friend's phone (B): save a backup, then install 0.4.0 from the [release](https://github.com/Psychac/Tend/releases/tag/v0.4.0) over 0.2.0, **without uninstalling**.
- [ ] Both phones still have all their items, and Account says **Up to date**.

### 2.2 Share an item

On A, add these four, each every day. An item can be done only once a day, so each test has its own.

| Item | Time | Reminder |
| --- | --- | --- |
| Test 1 | 40 minutes from now | At the time |
| Test 2 | 45 minutes from now | At the time, and again in 1 hour |
| Test 3 | 50 minutes from now | At the time |
| Mine only (do not share) | 45 minutes from now | At the time |

| Do this | You should see | OK |
| --- | --- | --- |
| A opens Test 1, **+ Add someone**, **One of us does it**, **Anyone**, and sends the invite. | Both of us is greyed, "Coming later" (before v1.x, Take turns too) | ☐ |
| B: People, **Have an invite code?**, paste it, **Join**. | Test 1 appears on B, with the same reminder time | ☐ |
| Do the same for Test 2 and Test 3. | All three are under Shared in People on both phones, and Mine only is not on B | ☐ |

### 2.3 Reminders clear by push (the important one)

Close the app on A before Test 1's time, and leave it closed for all three rows.

| Do this | You should see | OK |
| --- | --- | --- |
| **Before Test 1's time,** B marks Test 1 done. | A gets no reminder at that time, and no message about it | ☐ |
| Wait until **Test 2 and Mine only have both appeared** on A. B marks Test 2 done. | Within a minute Test 2's reminder goes from A with no message. **Mine only's stays** | ☐ |
| Wait an hour. | Test 2 does not remind A again | ☐ |
| A opens the app. | Test 1 and Test 2 say "Done by (B's name)" | ☐ |

### 2.4 Who did it

| Do this | You should see | OK |
| --- | --- | --- |
| A taps Test 1, which B did. | "Only (B's name) can undo this." It stays done | ☐ |
| B undoes Test 1. | Within a minute it is due again on A | ☐ |
| Airplane mode on both. **B marks Test 3 done; a minute later A does too.** Airplane mode off on both, and wait a minute. | Both phones say B did it, and "Who did it" lists today once | ☐ |

### 2.5 Changing and leaving

| Do this | You should see | OK |
| --- | --- | --- |
| B edits Test 1 and moves it to 10 minutes from now. Close the app on A. | A is reminded at the new time | ☐ |
| B moves Test 1 to 10 minutes from now again, then pauses it (**Until I resume**). A's app is closed. | The sheet on B says it is paused for A too. A gets no reminder, and A's app shows it paused | ☐ |
| A resumes it. | Within a minute it is back on B | ☐ |
| B opens Test 3's ⋯ menu and chooses **Leave**. | It goes from B and stays on A with its history | ☐ |
| A opens Test 1's ⋯ menu and chooses **Delete for both**. | It goes from both phones | ☐ |
| A does the same for Test 2, and deletes or archives the rest. | Nothing from the test is left on Today | ☐ |
| B marks an item you do **together** as done, with A's app closed. | A still gets "(B's name) did (item)" | ☐ |

## Part 3: items that vary

Your friend does these on phone B, **with no help from you**. If they get stuck, the design changes.

- [ ] Set up a run of 5 km a day, with 10 km on Saturday.
- [ ] Take Sunday off.
- [ ] Set up a clean that alternates between a deep clean and a quick clean.

## Afterwards

- Record the results in [tend-build-log.md](tend-build-log.md): Part 1 under v0.2 step 22, Part 2 under v0.3 step 13, Part 3 under v1.x.
- 0.4.0 is already published. If 2.3 fails, fix it first, in 0.4.1: clearing reminders by push is part of the v0.3 gate.

**Not covered here:** that private columns never reach the other phone's database file (tech spec 13, sync spike item 1). A release build does not let us open that file, and the app has no screen for notes yet, so this rests on the server tests.
