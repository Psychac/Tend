import 'package:tend_domain/tend_domain.dart';

/// One Lately line in words: "Sam did Gym", "Sam cheered you on Gym",
/// "You cheered Sam on Gym". The People tab and the push notification
/// (TX45) both say it this way.
String latelyText(LatelyLine l, String me) {
  final who = l.personId == me ? 'You' : l.personName ?? 'Someone';
  if (!l.isCheer) return '$who did ${l.itemName}';
  final whom = l.cheeredId == me ? 'you' : l.cheeredName ?? 'them';
  return '$who cheered $whom on ${l.itemName}';
}

/// What arrived from others between [before] and [after]: the Lately lines
/// in [after] that are someone else's and were not in [before], newest
/// first. Push shows these after its sync round (TX45). Lines are matched by
/// item, not by its name: either member may rename a Shared item (SY4), and
/// that is not news about what was done.
List<LatelyLine> arrivedFromOthers(
  List<LatelyLine> before,
  List<LatelyLine> after,
  String me,
) {
  String key(LatelyLine l) =>
      '${l.personId}|${l.cheeredId}|${l.itemId}|${l.on}|'
      '${l.recordedAt.toIso8601String()}';
  final seen = {for (final l in before) key(l)};
  return [
    for (final l in after)
      if (l.personId != me && !seen.contains(key(l))) l,
  ];
}
