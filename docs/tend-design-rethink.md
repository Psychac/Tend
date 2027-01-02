# Tend design rethink

**Status: direction approved by the owner, 2 Jan 2027. The new screens are not built.** [tend-ux-spec.md](tend-ux-spec.md) still describes the app; these rules move there screen by screen as they are built, after the 0.4.0 trial. The Add screen is being rethought again.

**Review it on the canvas:** [Tend design rethink canvas](https://claude.ai/artifact/GtY9uS2gEd1qLKvFygjvML) (private to the owner's account), 30 screens with the reasons as notes under each. Its files are in [design/rethink/screens/](design/rethink/screens/), in the format [design/README.md](design/README.md) describes, and replace `design/screens/` as the screens are built. [design/rethink/index.html](design/rethink/index.html) is the first version, kept only as a linked demo; its colours, calendar and buttons are out of date.

## 1. The idea

Tend succeeds when people stop keeping recurring things in their heads (product plan, section 3). So the design is judged by one question: **can the person let go of it?** That needs two things on every screen: what needs you now, and proof that the rest is taken care of.

## 2. Rules

Each rule says what it rests on. **Research** has a source in section 6. **Practice** is design reasoning or something measured in this app. **Bet** is a judgement to test in use.

| # | Rule | Because | Rests on |
| --- | --- | --- | --- |
| 1 | Finishing something says when it returns ("Done. Back on Sunday") | A concrete plan stops an unfinished goal intruding | Research 1 |
| 2 | Today ends by saying the rest is taken care of, and names the next thing | Saving frees memory only when the store is trusted | Research 2 |
| 3 | Never show two numbers that seem to disagree | Same. "34 day streak" above five plain gaps looks broken, so a forgiven miss is drawn as a link (rule 17) | Research 2 |
| 4 | Count only what today needs. Something with spare days sits under "Any day this week" | "7 things left" included a gym visit not due today | Practice |
| 5 | Habits keep their streak. Their page leads with it ("34 days going"), with "25 of the last 30 days" under it. Today shows a streak only in the line after Done | Letting go is the point of a chore; showing up is the point of a habit, and a live streak helps | Owner's choice, Research 3 |
| 6 | One number per item | Measuring can lower enjoyment | Research 5 |
| 7 | Ask only what Tend can't work out, and never guess when it doesn't know | "Call the dentist" defaulted to every day | Practice |
| 8 | Offer "after breakfast" before a clock time | Event cues built more automatic habits than reminders | Research 6 |
| 9 | Finished things go quiet; what is left stands out | A done tile is now the loudest thing on Today | Practice |
| 10 | Undo has no time limit: the tick is the undo | Nothing to catch, nothing covering the list | Practice |
| 11 | Rows never move while the person is on the screen | A second quick tap must not hit another item | Practice |
| 12 | The header stays pale while the day is open and turns deep only when it is done. Words always say it too | The strong header is saved for being finished | Bet |
| 13 | Item colours identify, and never report a state | Two meanings for one colour can't both be read | Practice |
| 14 | At most one suggestion at a time, at the start of a week | People start goals more readily at a new week | Research 7, and a bet |
| 15 | Each button looks like its job. Main action: plum, one per page, at the bottom. Other actions: icon and word, in pairs. Answers: round, ticked when picked. Going somewhere: a row with an arrow. Back, close and more: round, icon only. Finishing: the circle, only on an item's row | Owner review: text-only buttons did not read as buttons | Practice |
| 16 | Search sits on the list it searches. Settings live in You, with last week, backups and the account | Owner review: as chips, then as a gear in the header, they had no home | Practice |
| 17 | On a calendar, days done in a row join into one band. A miss the streak forgave is a thin link in the band; a miss that ended it is a gap | The picture and the number agree; filled squares read as a wall of boxes | Practice |
| 18 | The title is about now ("3 things now"), with the evening mentioned once. Progress is one continuous bar, never one piece per thing | Pieces crowd past about six; one bar works for 3 or 30 | Practice, and a bet on the wording |
| 19 | Finished things fold into one line the next time Tend is opened, not while the person is looking | A long day gets shorter without breaking rule 11 | Practice |
| 20 | The add button sits in the middle of the bar, a filled circle with two tabs on each side. People is always there, even with nothing shared, and then says what sharing is for | The owner chose the middle. With three tabs it would be lopsided | Owner's choice |
| 21 | A page one level down has no tabs. Its main action sits where the tabs were. Back is an arrow with no word; X means leave without saving, so only Add has it | The same page opens from Today or Everything, so a named back link could be wrong | Practice |
| 22 | After one miss, the page says what today decides: "Read today to keep your 33 days" | "Never miss twice" only helps if the person knows which day is the second | Research 3, and a bet on the wording |
| 23 | When a streak ends, never show a zero. The page leads with the last 30 days, the longest streak stays, and the next Done is "Day 1 of a new streak" | A visible broken streak discourages; one miss does not harm habit formation | Research 3, 4 |
| 24 | A habit done together has a pair streak and a monthly race ("You 4, Sam 5"). A period only one of them kept pauses the streak. The race starts level each month. Nobody is told about a broken streak | Competition encourages, as long as neither can ruin it for the other or fall behind for good | Owner's choice, and a bet |

Rule 7 replaces "Hick's law applies everywhere". Few choices is still right, but Hick's law is not the reason (Liu et al., CHI 2020).

## 3. What changes

| Now | Proposed | Touches |
| --- | --- | --- |
| Two-column tiles; a tap anywhere is Done; long press for the rest | Full-width rows; the circle (72 × 62) is Done; the row opens the sheet. **Chosen by the owner** | UX 3.1, 3.2 |
| Waiting, Morning, Afternoon, Evening, Anytime | Now, Later today, Any day this week, Keeping an eye on | UX 3.1, **DV1** |
| Ring and "7 things left" | "3 things now", "2 more this evening" and one bar | UX 3.1 |
| Undo message, 5 seconds | Undo in the row | UX 1 (6, 12), `undoSeconds` |
| Three stat cards and a grid of squares on a habit | The streak as the title, the last 30 days and the longest streak under it, then a calendar of joined bands. **Chosen by the owner** | UX 3.4, product section 8 (streaks) |
| "Done. Back tomorrow" for a daily habit | "Done. 12 days going", from a streak of 2. Everything else still says when it returns | Rule 1, UX 1 |
| Shared habit: the month's total | The pair streak, then the month as two bars | UX People, **SO4** |
| Chore page led by a status card | "Plants last watered a week ago" | UX 3.4 |
| "Every day, anytime" for an unknown name | Nothing chosen; Just once, Every day, Every week, Something else | UX 3.5 |
| Four tabs and a floating add button | The same four tabs with the add button in the middle of the bar, never over the list. People always shows | UX 2 |
| You tab: week chart, backups, settings one level down | You tab: last week as one line that opens Looking back (weekly review, DV6), then settings and backups directly | UX 3.8 |
| Red-orange accent, near-black ink | Plum and soft blush ("dusk"), chosen by the owner for now | UX 8 |

**Also drawn:** first run, the schedule picker, a habit's three-dot menu, pause, logging another day, and sharing in three steps (who does it, sign in if needed, send the invite), with the invite as the other person sees it.

**Stays:** Manrope (the narrowest alternative measured saves about 5%), Tabler icons, the ten pigment colours, the add sentence, calm wording, and every rule about slips and privacy.

**Streaks keep their rules** (K1 to K7, SO4, one miss forgiven). The calendar needs one new fact from the domain: which misses the streak forgave.

**New to the domain model:** a cue in words ("after breakfast") on an item, and an offer to change how often something comes round when its real rhythm differs. Both need domain rules before they are built.

## 4. Colours

**Dusk**, chosen by the owner on 2 Jan 2027 "for now". Marigold and green was rejected the same day.

Changing theme later means new values in `tokens.dart`, the widget's own colours in Android's `colors.xml`, and a contrast check in both looks. That holds only while nothing else uses a raw colour. Two spare themes, light look only:

| Theme | ground | ink | secondary | line | header | header done, ticks | bar track | empty circle |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Harbour | `#F2F4F5` | `#14262F` | `#53646D` | `#DAE1E4` | `#D9E8EE` | `#1F4F66` | `#B3CBD6` | `#7D8F98` |
| Paper | `#F5F4F1` | `#1B1B1E` | `#5F5F66` | `#E3E1DB` | `#E8E5DD` | `#26262B` | `#C9C5BA` | `#8A8984` |

Contrast was computed with the WCAG formula. Text needs 4.5, marks need 3.

| Role | Light | Dark | Contrast (light, dark) |
| --- | --- | --- | --- |
| ground | `#F6F2F1` | `#161015` | |
| card | `#FFFFFF` | `#241A23` | |
| ink on ground | `#2B1A29` | `#F3EAF0` | 14.7, 15.9 |
| secondary (on ground, on card) | `#6B5868` | `#B9A6B4` | 5.9, 7.4 |
| header, day open, and its text | `#F2E0DC`, `#2B1A29` | `#45293F`, `#F6D9D0` | 12.8, 9.6 |
| header, day done, and its text | `#5A2A52`, `#FFFFFF` | `#6E3A65`, `#F3EAF0` | 11.1, 7.3 |
| empty circle on card | `#94818F` | `#83707E` | 3.6, 3.7 |

## 5. Build order, once approved

The 0.4.0 trial comes first: changing every screen during it would hide why it passed or failed. Each step ships alone.

1. **Fixes that need no approval of the look:** no "every day" default for an unknown name; the cut-off lines on tiles; "Overdue" on a tile, which UX section 7 forbids.
2. Tokens, both looks, and the widget's colours.
3. Today: rows, groups, the header, undo in the row. DV1 changes first, with tests.
4. Item sheet and the two item pages.
5. Add.
6. The bar, Everything, You, Looking back.
7. People, the widget and reminders.
8. The cue, then the rhythm offer, after their domain rules.

**To check in use:** can each person say what is left today after a two-second look; do they open Tend less but still finish; does anyone tap a row expecting Done; does the streak help, or does anyone log a day they did not do just to keep it.

## 6. Sources

Read as abstracts and summaries, not in full. They support a direction; they do not prove these screens work.

1. Masicampo and Baumeister 2011, [Consider it done!](https://pubmed.ncbi.nlm.nih.gov/21688924/)
2. Storm and Stone 2015, [Saving-enhanced memory](https://www.researchgate.net/publication/269415529_Saving-Enhanced_Memory_The_Benefits_of_Saving_on_the_Learning_and_Remembering_of_New_Information)
3. Silverman and Barasch 2023, [On or off track](https://academic.oup.com/jcr/article-abstract/49/6/1095/6623414)
4. Lally et al. 2010, [How are habits formed](https://onlinelibrary.wiley.com/doi/abs/10.1002/ejsp.674)
5. Etkin 2016, [The hidden cost of personal quantification](https://scholars.duke.edu/display/pub1134328)
6. Stawarz, Cox and Blandford 2015, [Beyond self-tracking and reminders](https://research-information.bris.ac.uk/en/publications/beyond-self-tracking-and-reminders-designing-smartphone-apps-that/)
7. Dai, Milkman and Riis 2014, [The fresh start effect](https://faculty.wharton.upenn.edu/wp-content/uploads/2014/06/Dai_Fresh_Start_2014_Mgmt_Sci.pdf)

**Not used, because the evidence is weak or against it:** [Hick's law](https://dl.acm.org/doi/10.1145/3313831.3376878) as a reason to cut options; the [Zeigarnik effect](https://doi.org/10.1057/s41599-025-05000-w); "lists scan faster than grids"; "21 days to a habit".
