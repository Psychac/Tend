import 'entry.dart';
import 'evaluate.dart';
import 'item.dart';
import 'item_view.dart';
import 'local_date.dart';
import 'measure.dart';
import 'period.dart';
import 'policy.dart';
import 'schedule.dart';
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
List<LocalDate> useDays(ItemView view) => useDaysIn(view.log);

/// [useDays], from an item's [log].
List<LocalDate> useDaysIn(EntryLog log) => {
  for (final e in log.effective)
    if (isUse(e)) e.occurredOn,
}.toList()..sort((a, b) => a.compareTo(b));

/// How much of a limit was used on [day], or how many slips there were.
num usedOn(ItemView view, LocalDate day) {
  num used = 0;
  for (final e in view.log.effective) {
    if (e.occurredOn != day) continue;
    if (e.op == EntryOp.add) used += e.amount ?? 0;
    if (e.op == EntryOp.set) used = e.amount ?? 0;
  }
  return used;
}

/// What is left of a limit in [p], a period of [v]; below zero is over.
num leftOf(ItemVersion v, EvaluatedPeriod p) =>
    p.occurrence.targetFor(mainTrack(v)!)!.value - p.result.progress;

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

/// How a day of a limit or something to stop went (AV8).
enum WatchedDay {
  /// Within the limit: its day, or the week or month it is in.
  kept,

  /// Over the limit.
  over,

  /// Nothing was logged, so nobody knows.
  unknown,

  /// Something to stop: a slip.
  slipped,

  paused,

  /// Nothing to say: not over yet, no limit that day, no slip, or outside
  /// the item's life.
  plain,
}

/// How each day from [from] to [to] went for [view]'s limit or something to
/// stop (AV8). For a week's or a month's limit every day of it says how the
/// whole went, since no single day was within it or over.
Map<LocalDate, WatchedDay> watchedDays(
  ItemView view,
  LocalDate from,
  LocalDate to,
) {
  final out = {
    for (var d = from; !d.isAfter(to); d = d.addDays(1)) d: WatchedDay.plain,
  };
  if (kindOf(view.version) == HabitKind.stop) {
    for (final d in useDays(view)) {
      if (out.containsKey(d)) out[d] = WatchedDay.slipped;
    }
    return out;
  }
  for (final p in view.periods) {
    final start = p.occurrence.periodStart;
    final end = p.occurrence.periodEnd ?? view.today;
    if (end.isBefore(from) || start.isAfter(to)) continue;
    final day = switch (p.result.state) {
      PeriodState.completed => WatchedDay.kept,
      PeriodState.failed || PeriodState.partial => WatchedDay.over,
      PeriodState.unconfirmed => WatchedDay.unknown,
      PeriodState.skipped => WatchedDay.paused,
      // Over with nothing logged, and still asked about (AV5).
      PeriodState.open when end.isBefore(view.today) => WatchedDay.unknown,
      _ => WatchedDay.plain,
    };
    for (var d = start; !d.isAfter(end); d = d.addDays(1)) {
      if (d.isAfter(view.today) || d.isBefore(view.item.firstStart)) continue;
      if (out.containsKey(d)) out[d] = day;
    }
  }
  return out;
}

/// How much is used in a day, week or month of [view]'s limit, on average
/// (AV8): over the ones that ended in the last 28 days, 12 weeks or 12
/// months. One with nothing logged counts only if it was said to be none.
/// Null before there is one.
double? averageUse(ItemView view) {
  final since = switch (view.version.schedule.rule) {
    PeriodQuota(period: QuotaPeriod.week) => view.today.addDays(-84),
    PeriodQuota() => view.today.addDays(-365),
    _ => view.today.addDays(-28),
  };
  var used = 0.0;
  var known = 0;
  for (final p in view.periods) {
    final end = p.occurrence.periodEnd;
    if (end == null || !end.isBefore(view.today) || end.isBefore(since)) {
      continue;
    }
    if (p.result.state != PeriodState.completed &&
        p.result.state != PeriodState.failed) {
      continue;
    }
    used += p.result.progress;
    known++;
  }
  return known == 0 ? null : used / known;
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
