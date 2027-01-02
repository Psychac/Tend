import 'package:tend_domain/tend_domain.dart';

import '../../../words/words.dart';

/// Words for a Shared item (UX 3.1, 3.9, TodaySocial.dc.html).

/// The other people on it: "Sam", or "2 others".
String sharedWith(SharedView v) => v.others.length == 1
    ? v.others.single.displayName
    : '${v.others.length} others';

/// A Shared tile's line on Today while there is nothing more to say than
/// who it is shared with.
String sharedTileLine(SharedView v) =>
    'With ${sharedWith(v)} · ${whoDoesIt(v.item)}';

/// Who does a Shared item, in a word: "anyone" or "take turns".
String whoDoesIt(Item item) => takesTurns(item) ? 'take turns' : 'anyone';

/// Whose turn it is: "Your turn", "Sam’s turn".
String turnWord(
  String holder, {
  required String me,
  required SocialData social,
}) => holder == me
    ? 'Your turn'
    : '${social.nameOf(holder) ?? 'Someone else'}’s turn';

/// Who comes next, after Done: "Sam’s turn next."
String nextTurnSentence(
  Turns turns, {
  required String me,
  required SocialData social,
}) => '${turnWord(turns.now, me: me, social: social)} next.';

/// When [done] was done for someone else's turn, whose (SO3): "You did Sam’s
/// turn", "Sam did your turn". Null when it was their own, or nobody's.
String? tookTurnLine(
  Entry done,
  Turns? turns, {
  required String me,
  required SocialData social,
}) {
  final held = turns?.heldBy[done.id];
  if (held == null || held == done.userId) return null;
  final whose = turnWord(held, me: me, social: social);
  return '${doerName(done.userId, me: me, social: social)} did '
      '${held == me ? 'your turn' : whose}';
}

/// "Done for you both", or "Done for everyone" with more than two people.
String doneForAll(SharedView v) =>
    v.others.length == 1 ? 'Done for you both' : 'Done for everyone';

/// Who did it, on a done tile: [credited] is the member who gets the credit
/// (SY2).
String sharedDoneLine(SharedView v, String credited, {required String me}) {
  if (credited == me) return doneForAll(v);
  final name = v.others.where((p) => p.id == credited).firstOrNull?.displayName;
  return 'Done by ${name ?? 'someone else'}';
}

/// The person [id] in a sentence about who did it: "You", "Sam", or someone
/// whose name went with them when they left.
String doerName(String id, {required String me, required SocialData social}) =>
    id == me ? 'You' : social.nameOf(id) ?? 'Someone who left';

/// "You 2 · Sam 3" (SO6): how often each did it among [times], the person
/// first, then the others by how often.
String splitLine(
  Iterable<DoneBy> times, {
  required String me,
  required SocialData social,
}) {
  final counts = <String, int>{};
  for (final t in times) {
    counts[t.userId] = (counts[t.userId] ?? 0) + 1;
  }
  final others = [
    for (final id in counts.keys)
      if (id != me) id,
  ]..sort((a, b) => counts[b]!.compareTo(counts[a]!));
  return [
    for (final id in [me, ...others])
      '${doerName(id, me: me, social: social)} ${counts[id] ?? 0}',
  ].join(' · ');
}

/// How a Shared item stands, in a word or two (UX 3.9, People tab): "Done by
/// Sam" until it is next due, "To do", "Waiting since Tue", or when it is next due.
/// Null when there is nothing to say yet.
String? sharedState(
  ItemView view, {
  required String me,
  required SocialData social,
  bool paused = false,
  Turns? turns,
}) {
  String who(String id) =>
      id == me ? 'you' : social.nameOf(id) ?? 'someone else';
  String since() => formatDate(view.overdueSince!, view.today);
  if (paused) return 'Paused';
  if (turns != null && view.isDue) {
    final whose = turnWord(turns.now, me: me, social: social);
    return view.isOverdue ? '$whose, since ${since()}' : whose;
  }
  if (view.isOverdue) return 'Waiting since ${since()}';
  if (view.isDue) return 'To do';
  if (view.version.schedule.rule is AsNeeded) {
    final last = whoDidIt(view).firstOrNull;
    if (last == null) return null;
    return last.on == view.today
        ? 'Done by ${who(last.userId)}'
        : 'Last: ${who(last.userId)}';
  }
  // The latest period, when somebody met it.
  final credited = view.periods.lastOrNull?.creditedTo;
  if (credited != null) return 'Done by ${who(credited)}';
  final next = view.nextDue;
  return next == null ? null : 'Next: ${formatDate(next, view.today)}';
}

/// " for both" after what a change to a Shared item does for everyone on
/// it; empty on an item of one's own.
String forAll(SharedView? v) => v == null || v.waiting
    ? ''
    : v.others.length == 1
    ? ' for both'
    : ' for everyone';
