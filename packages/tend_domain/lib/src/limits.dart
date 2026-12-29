import 'entry.dart';
import 'evaluate.dart';
import 'item.dart';
import 'item_view.dart';
import 'local_date.dart';
import 'period.dart';
import 'policy.dart';
import 'track.dart';

// Limits and things to stop (7.3, AV1 to AV5): items where doing nothing is
// the success, so an entry is a use or a slip, never a completion.

/// What an item asks of the person.
enum HabitKind {
  /// Do it: everything that is not one of the others.
  build,

  /// At most so much a day, a week or a month.
  limit,

  /// Not at all: a limit of nothing, on every day.
  stop,
}

/// The kind of [v], read from its target alone (AV4): a partner's phone gets
/// an item's tracks but not its policy (TX27).
HabitKind kindOf(ItemVersion v) {
  final target = mainTrack(v)?.target;
  if (target == null ||
      target.comparator != Comparator.atMost ||
      v.policy.behaviour == Behaviour.avoidCounter) {
    return HabitKind.build;
  }
  final never =
      target.value == 0 && target.dayOverrides.values.every((n) => n == 0);
  return never ? HabitKind.stop : HabitKind.limit;
}

/// Whether [item] is a limit or something to stop. An item never changes
/// from doing to avoiding (AV4), so any version answers.
bool isAvoided(Item item) =>
    item.versions.any((v) => kindOf(v) != HabitKind.build);

/// Whether [e] used some of a limit, or was a slip. "None today" is a
/// `complete`, which is the opposite (AV5).
bool isUse(Entry e) =>
    (e.op == EntryOp.add || e.op == EntryOp.set) && (e.amount ?? 0) > 0;

/// The days [view]'s person used some or slipped, oldest first.
List<LocalDate> useDays(ItemView view) => {
  for (final e in view.log.effective)
    if (isUse(e)) e.occurredOn,
}.toList()..sort((a, b) => a.compareTo(b));

/// The period today is in, whatever its state: the one a use or a slip goes
/// to. Not `view.current`, which is the latest period still open: once today
/// is over its limit, that is a yesterday nobody has answered for. Null on a
/// day with no limit.
EvaluatedPeriod? periodNow(ItemView view) =>
    view.periods.where((p) => p.occurrence.contains(view.today)).lastOrNull;

/// The period to ask about, "Yesterday: none?" (AV5): a limit's, just ended
/// with nothing logged. Null when there is nothing to ask.
EvaluatedPeriod? limitQuestionOf(ItemView view) {
  if (kindOf(view.version) != HabitKind.limit) return null;
  for (final p in view.periods.reversed) {
    final end = p.occurrence.periodEnd;
    if (end == null || !end.isBefore(view.today)) continue;
    return p.result.state == PeriodState.open ? p : null;
  }
  return null;
}

/// How something to stop is going (AV1).
class StopCount {
  const StopCount({
    required this.days,
    required this.longest,
    required this.recentKept,
    required this.recentDays,
  });

  /// Days since the last slip, or since the start with none.
  final int days;

  /// The longest run of days, this one included.
  final int longest;

  /// Of the last [recentDays] days, today included, how many had no slip.
  final int recentKept;

  /// 28, or fewer for an item that has not run that long.
  final int recentDays;

  @override
  String toString() =>
      'StopCount($days, longest $longest, '
      '$recentKept of $recentDays)';
}

/// The count for [view], something to stop, from its slips and its first day.
StopCount stopCountOf(ItemView view) {
  final today = view.today;
  final start = view.item.firstStart;
  if (start.isAfter(today)) {
    return const StopCount(days: 0, longest: 0, recentKept: 0, recentDays: 0);
  }
  final slips = [
    for (final d in useDays(view))
      if (!d.isAfter(today)) d,
  ];
  var longest = 0;
  var from = start;
  for (final to in [...slips, today]) {
    final n = from.daysUntil(to);
    if (n > longest) longest = n;
    from = to;
  }
  final ran = start.daysUntil(today) + 1;
  final recentDays = ran < 28 ? ran : 28;
  final since = today.addDays(1 - recentDays);
  return StopCount(
    days: (slips.isEmpty ? start : slips.last).daysUntil(today),
    longest: longest,
    recentKept: recentDays - slips.where((d) => !d.isBefore(since)).length,
    recentDays: recentDays,
  );
}
