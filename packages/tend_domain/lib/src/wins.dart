import 'evaluate.dart';
import 'item_view.dart';
import 'limits.dart';
import 'local_date.dart';
import 'period.dart';
import 'schedule.dart';
import 'stats.dart';
import 'streak.dart';

// Small wins (DV4): moments worth a kind word, worked out from the entries.
// Nothing is stored, so an undo takes a win back.

enum SmallWinKind {
  /// Everything due in a week got done, for the first time.
  firstFullWeek,

  /// Done for the tenth time.
  tenth,

  /// A streak grew longer than the best one before it.
  bestStreak,

  /// Something to stop: 7 days without.
  week,

  /// 30 days without.
  month,

  /// 100 days without.
  hundredDays,

  /// More days without than ever before.
  longest,
}

/// One small win of an item.
class SmallWin {
  const SmallWin(this.kind, {required this.on, required this.count});
  final SmallWinKind kind;

  /// The day it was reached.
  final LocalDate on;

  /// How many: times done, the length of the streak when it was reached, or
  /// the days without.
  final int count;

  @override
  String toString() => 'SmallWin($kind on $on, $count)';
}

/// The shortest best streak worth beating.
const bestStreakFloor = 3;

/// Every small win of [view], oldest first (DV4). Only for items that keep a
/// streak (K6): a chore done ten times is not an achievement.
List<SmallWin> smallWinsOf(ItemView view) {
  if (!view.info.trackStreak) return const [];
  if (kindOf(view.version) == HabitKind.stop) return _stopWinsOf(view);
  final policy = view.version.policy;
  final streak = StreakCounter(policy.partialPolicy, policy.missTolerance);
  final unbroken = StreakCounter(policy.partialPolicy, 0);
  final rules = {for (final v in view.item.versions) v.id: v.schedule.rule};
  final wins = <SmallWin>[];
  final builds = kindOf(view.version) == HabitKind.build;
  var done = 0;
  var toBeat = 0;
  var hadWeek = false;
  for (final p in view.periods) {
    if (!p.result.isClosed) continue;
    final before = streak.current;
    streak.add(p.result.state);
    unbroken.add(p.result.state);
    if (before > 0 && streak.current == 0) toBeat = streak.best;
    if (p.result.state != PeriodState.completed) continue;
    done++;
    void won(SmallWinKind kind, int count) => wins.add(
      SmallWin(
        kind,
        on: builds
            ? lastLoggedOn(p, view.log) ??
                  p.occurrence.dueOn ??
                  p.occurrence.periodStart
            : _judgedOn(p, view.today),
        count: count,
      ),
    );
    final week = _runForWeek(rules[p.occurrence.versionId], p.result.target);
    if (!hadWeek && week != null && unbroken.current >= week) {
      hadWeek = true;
      won(SmallWinKind.firstFullWeek, unbroken.current);
    }
    // Ten days within a limit is not doing something ten times.
    if (done == 10 && builds) won(SmallWinKind.tenth, done);
    // Once for each streak, as it passes the old best.
    if (toBeat >= bestStreakFloor && streak.current > toBeat) {
      won(SmallWinKind.bestStreak, streak.current);
      toBeat = 0;
    }
  }
  return wins;
}

/// The day a limit's period [p] was known to be kept: the day after it, or
/// [today] when "none" was said before its end.
LocalDate _judgedOn(EvaluatedPeriod p, LocalDate today) {
  final next = (p.occurrence.periodEnd ?? today).addDays(1);
  return next.isAfter(today) ? today : next;
}

/// The days without that are a small win, each time they are reached: after
/// a slip a week is worth as much as the first one was.
const _stopMarks = {
  7: SmallWinKind.week,
  30: SmallWinKind.month,
  100: SmallWinKind.hundredDays,
};

/// The small wins of something to stop, oldest first (DV4).
List<SmallWin> _stopWinsOf(ItemView view) {
  final wins = <SmallWin>[];
  var from = view.item.firstStart;
  var longest = 0;
  for (final to in [
    ...useDays(view).where((d) => !d.isAfter(view.today)),
    view.today,
  ]) {
    final days = from.daysUntil(to);
    void won(SmallWinKind kind, int n) =>
        wins.add(SmallWin(kind, on: from.addDays(n), count: n));
    for (final MapEntry(key: n, value: kind) in _stopMarks.entries) {
      if (days >= n) won(kind, n);
    }
    if (longest >= bestStreakFloor && days > longest) {
      won(SmallWinKind.longest, longest + 1);
    }
    if (days > longest) longest = days;
    from = to;
  }
  return wins..sort((a, b) => a.on.compareTo(b.on));
}

/// The win that [after] has and [before] did not: what the entry between
/// them earned. One at most, the rarest first. Logging a past day can move a
/// win to another day; that is not a new one.
SmallWin? newSmallWin(ItemView before, ItemView after) {
  final had = smallWinsOf(before);
  final has = smallWinsOf(after);
  for (final kind in const [
    SmallWinKind.bestStreak,
    SmallWinKind.firstFullWeek,
    SmallWinKind.tenth,
  ]) {
    final now = has.where((w) => w.kind == kind).toList();
    if (now.length > had.where((w) => w.kind == kind).length) return now.last;
  }
  return null;
}

/// How many periods in a row, all done, make a week under [rule]: 7 for
/// every day, 3 for Monday, Wednesday and Friday, 1 for "3 times a week".
/// Null when a week holds only one time or none: doing it once is not yet a
/// week kept.
int? _runForWeek(ScheduleRule? rule, num? target) => switch (rule) {
  Every(unit: EveryUnit.day, :final n) ||
  AfterCompletion(unit: EveryUnit.day, :final n) when n < 7 => (7 / n).ceil(),
  Weekdays(:final days) when days.length > 1 => days.length,
  PeriodQuota(period: QuotaPeriod.week) when (target ?? 0) > 1 => 1,
  _ => null,
};

/// The wins of [views] reached from [start] on, newest first.
List<({ItemView view, SmallWin win})> smallWinsSince(
  Iterable<ItemView> views,
  LocalDate start,
) => [
  for (final v in views)
    for (final w in smallWinsOf(v))
      if (!w.on.isBefore(start)) (view: v, win: w),
]..sort((a, b) => b.win.on.compareTo(a.win.on));
