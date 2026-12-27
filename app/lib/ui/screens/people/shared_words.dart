import 'package:tend_domain/tend_domain.dart';

/// Words for a Shared item (UX 3.1, 3.9, TodaySocial.dc.html).

/// The other people on it: "Sam", or "2 others".
String sharedWith(SharedView v) => v.others.length == 1
    ? v.others.single.displayName
    : '${v.others.length} others';

/// A Shared tile's line on Today while there is nothing more to say than
/// who it is shared with.
String sharedTileLine(SharedView v) => 'With ${sharedWith(v)} · anyone';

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

/// " for both" after what a change to a Shared item does for everyone on
/// it; empty on an item of one's own.
String forAll(SharedView? v) => v == null || v.waiting
    ? ''
    : v.others.length == 1
    ? ' for both'
    : ' for everyone';
