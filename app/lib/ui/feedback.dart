import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../social/app_social.dart';
import '../social/social_model.dart';
import '../state/controller.dart';
import '../words/words.dart';
import 'scope.dart';
import 'screens/log_day_screen.dart';
import 'screens/people/shared_words.dart';

/// A short message with Undo, shown for the `undoSeconds` setting (5 seconds
/// unless changed). Undo, never confirm.
SnackBar undoSnackBar(
  UserSettings settings,
  String message,
  VoidCallback undo,
) => SnackBar(
  content: Text(message),
  duration: Duration(seconds: settings.undoSeconds),
  action: SnackBarAction(label: 'Undo', onPressed: undo),
);

/// Bottom-of-screen messages, each replacing any other. On the messenger so
/// a caller can take it before an await and still use it after.
extension TendMessages on ScaffoldMessengerState {
  /// A short message.
  void say(String text) {
    clearSnackBars();
    showSnackBar(SnackBar(content: Text(text)));
  }

  /// [message] with Undo: see [undoSnackBar].
  void sayUndo(UserSettings settings, String message, VoidCallback undo) {
    clearSnackBars();
    showSnackBar(undoSnackBar(settings, message, undo));
  }
}

/// A short message at the bottom of the screen, replacing any other.
void showMessage(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).say(text);

/// Shows [undoSnackBar] in [context]'s messenger, replacing any other.
void showUndo(
  BuildContext context,
  String message,
  Future<void> Function() undo,
) =>
    ScaffoldMessenger.of(context)
        .sayUndo(TendScope.read(context).settings, message, undo);

/// One tap done. Count items add one; on a limit or something to stop it is
/// a use or a slip (AV5). Shows the undo toast.
///
/// Here and wherever a change is followed by a message, what the message
/// needs is taken from [context] first: the change itself often removes the
/// tile that was tapped, before a slow save is over (RV4).
Future<void> doneWithUndo(
  BuildContext context,
  ItemView view, {
  String? slot,
}) async {
  final c = TendScope.read(context);
  final messenger = ScaffoldMessenger.of(context);
  final social = context.getInheritedWidgetOfExactType<SocialScope>()?.notifier;
  final entry = await c.markDone(view, slot: slot);
  if (entry == null) return;
  messenger.sayUndo(
    c.settings,
    isAvoided(view.item)
        ? usedLine(view, c.reads.viewFor(view.item))
        : withWin(c, view, _doneMessage(social, c, view)),
    () => c.undo(entry),
  );
}

/// Done from a row of Today. The row itself says so, and its tick takes it
/// back, so there is no message, unless the row did not end up ticked: a
/// count went up by one, or what was late is off the list (RV4).
Future<void> doneInPlace(BuildContext context, TodayRow row) async {
  final c = TendScope.read(context);
  final view = row.view;
  final messenger = ScaffoldMessenger.of(context);
  final social = context.getInheritedWidgetOfExactType<SocialScope>()?.notifier;
  final entry = await c.markDone(view, slot: row.slot);
  if (entry == null) return;
  if (c.reads.todayTiles.any((r) => r.doneEntry?.id == entry.id)) {
    messenger.clearSnackBars();
    return;
  }
  messenger.sayUndo(
    c.settings,
    withWin(c, view, _doneMessage(social, c, view)),
    () => c.undo(entry),
  );
}

/// [message], and the small win the entry just written earned, if any (DV4).
/// [before] is the item's view from before that entry.
String withWin(TendController c, ItemView before, String message) {
  final win = newSmallWin(before, c.reads.viewFor(before.item));
  if (win == null) return message;
  return andThen(
    message,
    winSentence(win, streakUnitOf(before.version.schedule.rule)),
  );
}

String _doneMessage(SocialModel? social, TendController c, ItemView view) {
  // A Together item: the partner sees the new total (UX 3.1).
  final together = social?.together(view.item);
  if (together != null && !together.waiting) {
    final who = together.partnerName ?? 'They';
    return together.goal == null
        ? 'Done. $who will see it.'
        : 'Done. $who will see ${together.total} of '
              '${together.goal!.perMonth}.';
  }
  final after = c.reads.viewFor(view.item);
  final turns = c.reads.turnsOf(after);
  if (after.isDue) {
    final line =
        '${view.item.name}: ${statusLine(after, h24: c.settings.clock24)}';
    // "3 times a week" is passed on each time (SO3).
    return turns == null || turns.now == c.reads.turnsOf(view)?.now
        ? line
        : andThen(
            line,
            nextTurnSentence(turns, me: social!.me, social: social.data),
          );
  }
  // A Shared item: done for the others too (UX 3.1).
  final shared = social?.shared(view.item);
  if (shared != null && !shared.waiting) {
    if (turns != null) {
      final mine = c.reads.doneToday(after.item);
      return andThen(
        (mine == null
                ? null
                : tookTurnLine(
                    mine,
                    turns,
                    me: social!.me,
                    social: social.data,
                  )) ??
            'Done',
        nextTurnSentence(turns, me: social!.me, social: social.data),
      );
    }
    return '${doneForAll(shared)}. ${sharedWith(shared)} will see it.';
  }
  return 'Done: ${view.item.name}';
}

/// "None" for the period of [view]'s limit that has the key [occurrence]
/// (AV5): today's, or one that is over when [past], or the day [on].
Future<void> sayNoneWithUndo(
  BuildContext context,
  ItemView view,
  LocalDate occurrence, {
  bool past = false,
  LocalDate? on,
}) async {
  final c = TendScope.read(context);
  final messenger = ScaffoldMessenger.of(context);
  final entry = await c.sayNone(view, occurrence);
  if (entry == null) return;
  messenger.sayUndo(
    c.settings,
    saidNoneLine(view, past: past, on: on),
    () => c.undo(entry),
  );
}

Future<void> skipWithUndo(BuildContext context, ItemView view) async {
  final c = TendScope.read(context);
  final messenger = ScaffoldMessenger.of(context);
  final social = context.getInheritedWidgetOfExactType<SocialScope>()?.notifier;
  final entry = await c.skip(view);
  if (entry == null) return;
  final said = 'Skipped ${view.item.name}${forAll(social?.shared(view.item))}';
  final turns = c.reads.turnsOf(c.reads.viewFor(view.item));
  messenger.sayUndo(
    c.settings,
    // A skip keeps the turn (SO3).
    turns == null || social == null
        ? said
        : andThen(
            said,
            turns.now == social.me
                ? 'Still your turn.'
                : 'Still '
                      '${turnWord(turns.now, me: social.me, social: social.data)}.',
          ),
    () => c.undo(entry),
  );
}

/// "I did it on another day": opens the calendar of past days (UX 3.2,
/// LogDay.dc.html). Logging counts for the period that day falls in (FP1),
/// so today's is untouched.
Future<void> logEarlier(BuildContext context, ItemView view) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LogDayScreen(itemId: view.item.id),
      ),
    );
