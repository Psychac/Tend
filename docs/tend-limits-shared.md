# Design: limits and things to stop, with someone

**Status: agreed by the owner, 29 Dec 2026.** Part two of limits and things to stop, which are built for one person (domain spec AV1 to AV8, UX spec 3.10). Nothing here is built. When it is, its rules move to the domain spec and its screens to the UX spec, and this file is deleted.

Sections 1 to 5 are what people see. Section 6 is what was decided. Sections 7 to 9 are for building it.

---

## 1. Three ways to do it with someone

"Share it" means three different things here, and each fits a different need:

| | Example | Whose number is it |
| --- | --- | --- |
| **We each do it** | We both stop smoking; we both keep to 2 coffees | One each |
| **We share one limit** | At most 3 takeaways a week for the house | One between us |
| **Someone supports me** | I am stopping; Sam does not smoke, but wants to help | Mine; Sam only sees it |

The first two are the ways Tend already has, Together and Shared. The third is new, and for stopping something it may be the one that helps most: the friend who can help is often one who has nothing to stop.

Something to stop has no "share one limit": one count between two people would mean one person's slip ends the other's days.

## 2. The rule that matters most

**A slip is never announced.** Not by a notification, not in Lately, not by a dot on a tab. The other person sees it only if they open the item, as a smaller number.

People hide what they expect to be judged for, and an item someone hides from is worse than none. So:

- **What the other person sees is said before joining**, in one sentence, on both phones.
- **Good news is told:** "Sam reached a week without Smoking". A week, a month, 100 days, and a new longest.
- **Asking for help is the person's own act:** a **Reach out** button (section 3).
- **No ranking.** Never "Sam is ahead", no race, no shared total that one slip spoils.

## 3. We each do it

Each has their own item, with their own limit and their own days. Sam's can be 3 coffees and yours 2.

```
 Together with Sam

   You            Sam
   12 days        30 days
   27 of 28       25 of 28

 [ Reach out ]            [ I slipped ]
```

- **For a limit** it shows this week for each: seven small days, kept, over or not known.
- **No goal for the pair.** The add steps leave out the monthly goal.
- **Reach out** sends one message, "Sam could use a word about Smoking", and nothing else: not whether there was a slip. The other person can answer with a **Cheer**, or by calling.
- **Cheer** works as now, at any time.
- **Milestones both reach** are told to both: "A week without it, both of you."

**What the other person sees:** the days so far, the longest, and which days were kept. Never notes, times, or how many on one day.

**Starting partway.** If you have 40 days when Sam joins, Sam sees 40. The last slip before that has to be known for it to be right, so joining says "Sam will see how long it has been so far".

## 4. We share one limit

One item, one number. Either person logs, and it counts for both.

```
 Takeaway
 2 left this week · with Sam
```

- A tap logs one, as yours. The other phone's number follows without a notification.
- **The last one used:** also silent. The number is there when someone looks.
- The item page has **Who had one**, in place of Who did it: "You 1 · Sam 1".
- **"Last week: none?"** is asked on both phones; the first answer settles it.
- Both logging the last one while offline makes it "1 over". That is what happened, so it stays.
- Either can undo only their own.

## 5. Someone supports me

You invite Sam as a supporter. Sam gets no item of their own, no reminder and nothing on Today.

- Sam sees it on the **People** tab, under **You're supporting**: "Aniket · Smoking · 12 days".
- Sam can **Cheer**, and gets your **Reach out** and your milestones.
- You see "Sam is supporting you" on the item's page, and can end it there. Sam can leave quietly.
- More than one supporter is possible, each invited separately. They do not see each other.
- It fits any habit, not only these: "Sam supports my gym". It should be built that way, and offered on limits and things to stop first.

## 6. Decided 29 Dec 2026

| | Question | Decided | The other way |
| --- | --- | --- | --- |
| 1 | What does the other person see after a slip? | **The smaller number, only if they look** | Nothing until the person chooses to tell. Kinder, but the number they see would then be untrue |
| 2 | Is there a goal or a race for the pair? | **No** | "50 smoke-free days between us this month", as Together has now. One slip then costs the other person too |
| 3 | Do they see how many, on a limit? | **Only kept or over** | "3 of 2 coffees". More open, and more to be judged on |
| 4 | Is **Someone supports me** built? | **Yes, last**, as it needs the most on the server | Leave it out; a supporter can join with an item of their own |
| 5 | Which comes first? | **We each do it**, then the shared limit, then the supporter | The shared limit first: it is the smallest |

## 7. The model

**What is there already.** Together is a pairing with one item each, and Shared is one item with members. A partner's phone gets the item's targets, and that is enough to know it is a limit (AV4, built in part one). A shared limit already adds up everyone's entries (SC1). A push to the other phone is a silent wake-up; the phone decides what to say.

**What has to change:**

- **Less must be sent (questions 1 and 3).** Today a partner's phone is sent each shared entry with its amount and time, and hiding them on the screen would not be enough: what the other person cannot see must not be sent (TX27). For these items the server sends **one row for each period**, saying kept, over or slipped, in place of the entries. The person's own phone writes that row, because only it can judge the period; the server cannot read a target. This is one new table, `standings`: item, period, state, and nothing else.
- **Starting partway** falls out of the same table: joining writes the row for the last slip and the longest run.
- **Reach out** is a `cheers` row with a kind. A cheer is already a message between two people in a pairing that starts a push (SO11).
- **A supporter** is a new kind of invite and a member of the pairing with no item. Today every member must have one.

**A shared limit** needs none of that: its entries are the shared history of one item, as now.

## 8. What could go wrong

- **An old version of the app.** It would say "Sam did Smoking" after a slip. With `standings` it is sent nothing it can misread, and an invite to one of these items is refused by the server for a version that does not say it understands them, with "Update Tend to join this". Both phones are updated before the first invite.
- **The row and the entries disagreeing**, since one is made from the other. The phone writes the row again after every change to that period, and a test plays random edits on two phones and compares.
- **A row that arrives late.** Until the phone has synced, the other person sees yesterday's number. It says "as of yesterday" when it is more than a day old, so that silence is not read as success.
- **Pressure.** A person may stop logging slips because someone is looking. That is why leaving is quiet, why ending support is one tap, and why the page never asks for a reason.
- **It is sensitive.** The item's name appears on the other person's phone: in Reach out, a cheer and a milestone. Joining shows the name as they will see it.

## 9. Steps

After part one is built and has been on a phone, and after 0.3.0 has passed its trial, since this builds on Shared and Together as they are there.

1. **Standings:** the table, who may read it, the phone writing it, sync, and the two-phone tests. A migration.
2. **We each do it:** the join screens, the page, Lately and milestones.
3. **Reach out.** A small migration.
4. **We share one limit:** the tile, Who had one, and the question on both phones. No migration.
5. **Someone supports me:** the invite, the People section and ending it. A migration.

Each can ship without the ones after it.
