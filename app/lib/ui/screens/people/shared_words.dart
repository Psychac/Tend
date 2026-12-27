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
