# Tend fix list

Open bugs, gaps and code-quality items in what is built. Each says what is wrong, where, and how to fix it. An item is done when it is fixed **and** has a test named after its rule; it then moves to [tend-build-log.md](tend-build-log.md) (section 3: the v0.1 review; section 4: SH1 and SH3; section 6: the three quality sweeps, QS items).

The spec is the authority. Where code and spec disagree, the code changes. Where two docs disagree, ask the owner.

## Open

Found 31 Dec 2026, in a review of the v0.3 and v1.x code in 0.4.0. Some are older. **Ran** means it was reproduced with a script or test; **Read** means it was found by reading the code and still needs a failing test first. Fixes ship in 0.4.1. One marked **Migration** needs a new file in `supabase/migrations`, run on the hosted project.

### Fix first

| ID | What is wrong | Where | Fix | Checked |
| --- | --- | --- | --- | --- |
| RV1 | A chore ("from when I last did it") becomes due today after any edit of its schedule or settings, even one done last week; an overdue one gets a second open period (CH1, S6, V3). `updateItem` passes no `completions`, and `_afterCompletion` starts a new version at its first day | `controller.dart`, `occurrences.dart` | Pass the completions, and count a new version's first due date from the last completion before it | Ran |
| RV2 | A chore that is counted, measured or timed never comes due again once done: only `complete`, `skip`, `cancel` and `fail` anchor the next date, and Done writes `add` (CH1, E2) | `evaluate.dart` `chainDates` | Anchor also on the day the target was reached | Ran |
| RV3 | Done pressed twice on the widget, or on a reminder and its repeat, counts for another time of day: 08:00 twice completes the day and drops the 20:00 reminder (E8, TX32). `notificationDoneKey` exists and is never called | `write.dart`, `controller.dart` `markDone` | Refuse a time of day that is already done, or use a key (with the user in it). Done, Undo, Done again must work | Ran (result), read (cause) |
| RV4 | The Undo message does not appear when a save takes longer than about a frame: the change removes the tile whose context it needs. Done, Skip, Pause, "None", target cards | `feedback.dart`, `today_screen.dart`, `pause_sheet.dart`, `target_card.dart`, `line_picker.dart` | Take the messenger before the await, as `_archive` does. Test with a slow store | Ran |
| RV5 | A tap made while the app reloads (on resume, after a sync) goes back to not done on screen, though it is saved; a second tap on a counted item adds one more (QS67) | `controller.dart` `load` | Check that nothing changed after the last await, not before three more | Ran |
| RV6 | Undo after "Take back" on a past day logs the use or slip on today, so a count of days restarts | `controller.dart` `redo`, `watched_page.dart` | Write it on the day it was | Ran |
| RV7 | Reminders of an item deleted for both, left, or erased keep coming for up to 7 days: the record of what is scheduled is deleted with the item, so nothing cancels them (TX40) | `item_rows.dart`, `account_move.dart` `eraseAll` | Keep `scheduled_notifications` out of the delete; cancel first when erasing | Read |
| RV8 | Alarms Android has dropped are never set again, as the plan is compared only with Tend's own record: after a force stop, or a restore to a new phone. A reboot repairs the first (TX41). Check on HyperOS whether swiping Tend away does it | `reminders.dart` `reconcileReminders` | Set every planned reminder again at each app start | Read |
| RV9 | A backup brought in while signed in never syncs: its rows keep the owner in the file, so the server refuses them (TX49, XP3) | `controller.dart` `importText` | Make the added rows the person's own | Ran |
| RV10 | At first sign-in, one item that belongs to someone else (from an old backup) stops everything from uploading (TX49, TX85) | `account_move.dart` | Queue one transaction per item | Ran |
| RV11 | Sign-in cut off just after the code is accepted looks signed in, but never syncs. Signing out and in again repairs it (tech spec 9.9) | `account.dart` `verifyCode`, `account_controls.dart` `verify` | At start, finish the move if there is a session and no `account_id`; a failed name must not stop it | Read |
| RV12 | Closing the sign-in screen while it signs in, or Back while leaving a shared item, closes one screen too many and can leave the app blank | `sign_in_screen.dart`, `shared_section.dart` | Pop only a screen that is still on top; no closing while busy | Read |
| RV13 | Once a pair ends, or an unanswered invite is stopped, neither copy can be used for Together again: `unique (item_id)` counts ended rows (SO10) | `pairing_members` | **Migration:** unique only while `left_at` is null. The fake server must do the same | Ran |

### Then

| ID | What is wrong | Where | Fix | Checked |
| --- | --- | --- | --- | --- |
| RV14 | Two reminder buttons pressed close together: the second plans from old data, which can cancel a snooze or bring back repeats of something done (RM2, RM3) | `notifications.dart`, `background.dart` | One background job at a time; reload before planning | Ran (result), read (cause) |
| RV15 | Done on a reminder while Tend is open does not reach the screen until the app is left and opened again (TX44) | `notifications.dart` | The background job tells the open app to reload | Read |
| RV16 | With a day that ends at 2 or 4 am, a time after midnight is planned a day early: Done is refused, or doing it that evening does not stop it (T1, RM2) | `planning.dart` `_timeFor` | A time before the day start falls on the next date | Ran |
| RV17 | The widget still showing yesterday records Done for today, and moves a list on (VR7) | `today_widget.dart`, `TodayWidget.kt` | Put the occurrence in the link; if it is over, only redraw | Read |
| RV18 | Editing anything that makes a new version removes the reminder showing and today's repeats (RM6) | `controller.dart` `updateItem` | Keep the reminder rows when they would be the same | Ran (planner) |
| RV19 | A shared item changed between anytime and set times: the other person is reminded at the first time only, or at the old ones (RM5) | `planning.dart` `_standIns`, `_timeFor` | Treat a shared item as one whose times vary | Ran |
| RV20 | A list with an older one still waiting shows the wrong Next up and coming lines after today's is done, and an edit can save it (VR5, VR8) | `list_walk.dart` `take` | Forget the waiting line when a later period is done | Ran |
| RV21 | An old backup restored before signing in overwrites newer data on the server, and makes a shared item just-me for both (SO1, TX49). Any member can also send a new `mode` | `account_move.dart`, `items_before_update` | **Migration:** only the sharing functions change `mode`. Pull before the first upload | Ran (server) |
| RV22 | List lines pulled by a phone still on 0.2.0 stay missing after it updates, so the two phones can show different lines (VR7). Avoided by not using lists until both have 0.4.0 | `ddl.dart` `applySchema` | Start the pull from the beginning when a synced table gains a column | Ran |
| RV23 | Joining a Together invite that was stopped, used or has expired leaves a stray item on Today | `social_model.dart` `join`, `invite_preview` | Look at the invite again first; remove the copy if refused. **Migration:** a stopped invite reads as closed | Read |
| RV24 | On "3 times a week", Who did it counts only whoever finished the week, and changing to turns can start with the one who just did it (SO3) | `shared_item.dart`, `turns.dart` `firstTurn` | One count of times, as `turnsIn` has | Ran |
| RV25 | Correcting the spelling of a typed limit puts back the amount, unit and period that were changed by hand (AV6) | `item_draft.dart` `typeName` | Fill again only the part whose own words changed | Ran |
| RV26 | Decimals add up inexactly: 0.7 + 0.2 + 0.1 of 1 litre is not done, and a limit can read "0.10000000000000009 litres left" (G1) | `measure.dart`, `words/text.dart` | Round to the thousandth, as `partly_done.dart` does | Ran |
| RV27 | The average of a limit mixes days with weeks after its period changes: 2.8 a week for 14 (AV8) | `limits.dart` `averageUse` | Count only periods of the same kind and measure | Ran |
| RV28 | Signing out with no network says it failed though it worked, and Erase this phone's data then stops before erasing (TX86) | `account.dart` `signOut` | Ignore a failure of the server call | Ran (library) |

### Small

| ID | What is wrong | Where | Fix | Checked |
| --- | --- | --- | --- | --- |
| RV29 | Typed limits read "1,500" as 1.5 (AV6) | `typed_limit.dart` | A comma before exactly three digits is a thousand | Ran |
| RV30 | "First full week" is won with partly done days (DV4) | `wins.dart` | A partly done day ends the run | Ran |
| RV31 | An item ignored for years, with a pause, slows Today: 0.2 to 0.5 s after 4 years on a PC | `period.dart` `_overdueOpen` | Work the overlap out, not day by day | Ran |
| RV32 | Erase leaves unanswered invites, and new things are written as the old account until a restart (TX86) | `social_model.dart`, `controller.dart` | Clear them, and go back to the local user | Read |
| RV33 | Trying to sign in as another account can, for a moment, sync one account's session with the other's data (TX86) | `account_controls.dart`, `account.dart` | Compare the accounts before keeping the session | Read |
| RV34 | The colour key on "I did it on another day" overflows at large text on a small phone | `kit/dates.dart` `DayKey` | Let the words wrap | Ran |
| RV35 | Opening the reminder screen and leaving it untouched turns the reminder off for a time picked later | `add_item_screen.dart` | Keep a choice only if something was touched | Ran |
| RV36 | Moving one specific time past another deletes one | `when_in_day_screen.dart` | Step over a time already taken | Read |
| RV37 | "Counting from 3 Dec" does not say the year | `words/limits.dart` | Add the year when it is not this one | Read |

### Decided 31 Dec 2026, to build

| ID | What happens now | Decision (owner) |
| --- | --- | --- |
| RV38 | A pause on a Shared item reaches only the phone that paused it. The other person sees it missed, and if it was the paused person's turn nobody is reminded | A pause is for both, as Skip and Archive are. **Migration:** members receive each other's pauses on the item. The rule goes in the domain spec when it is built |
| RV39 | Two people with different "Week starts on" settings can disagree on whether a shared weekly item is done (SC1) | A shared item follows the week start of whoever made it. The rule goes in the domain spec when it is built |

## Waiting, by the owner's decision

| ID | What is wrong | Decision |
| --- | --- | --- |
| ST1 | Settings should resolve item version, then category default, then user, then app. Categories hold only a name, colour and order, so there is no category default. | Waits (1 Dec 2026). Exempt in `tool/rule_tests_exempt.txt` |
| SH2 | History from before an item was shared is seen only by its creator: those entries are private (PV1) and never change (TX12). The creator's past periods, streak and "You 2 · Sam 3" count it; the other member's do not. Current and later periods agree. Other choices: judge a shared item only from the day it was shared, or offer to share its history. | Accepted (26 Dec 2026), since a chore is usually shared when it is made. Look again if the trial shows confusion |
