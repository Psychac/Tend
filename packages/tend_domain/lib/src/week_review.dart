import 'dart:math' as math;

import 'item_view.dart';
import 'limits.dart';
import 'local_date.dart';
import 'period.dart';
import 'schedule.dart';
import 'stats.dart';
import 'week_grid.dart';
import 'wins.dart';

// Looking back at a week (DV6).

/// How one item's week went.
class ItemWeek {
  const ItemWeek({
    required this.view,
    required this.done,
    required this.of,
    required this.before,
    required this.beforeOf,
    required this.onTime,
    required this.times,
  });

  final ItemView view;

  /// What was kept of the [of] that the week asked for: days, or times for
  /// "3 times a week". A chore or one-off is counted in the week it was done,
  /// and is never asked about.
  final num done;
  final num of;

  /// The same for the week before.
  final num before;
  final num beforeOf;

  /// Whether everything done was done by the day it was due (QS63).
  final bool onTime;

  /// Whether [done] counts times toward a week's number, not days.
  final bool times;

  bool get isHabit => view.info.trackStreak;
  bool get all => of > 0 && done >= of;
  double get share => of == 0 ? 0 : math.min(done / of, 1);

  /// Whether a habit that had mostly stopped the week before came back.
  bool get cameBack =>
      isHabit &&
      beforeOf > 0 &&
      before * 2 < beforeOf &&
      done > before &&
      done * 2 >= of;
}

/// The last whole week (DV6). Derived, never stored.
class WeekReview {
  const WeekReview({
    required this.start,
    required this.end,
    required this.items,
    required this.wins,
  });

  final LocalDate start;
  final LocalDate end;

  /// Every item the week asked for or that was done in it: habits first, the
  /// fullest first.
  final List<ItemWeek> items;

  /// The small wins reached in the week, newest first (DV4).
  final List<({ItemView view, SmallWin win})> wins;

  /// What something was done for.
  List<ItemWeek> get done => [
    for (final i in items)
      if (i.done > 0) i,
  ];

  /// Habits the week asked for and got nothing of.
  List<ItemWeek> get quiet => [
    for (final i in items)
      if (i.done == 0) i,
  ];

  /// The habit that came back the furthest after a quiet week.
  ItemWeek? get cameBack {
    ItemWeek? best;
    for (final i in items) {
      if (!i.cameBack) continue;
      if (best == null || _gain(i) > _gain(best)) best = i;
    }
    return best;
  }

  static double _gain(ItemWeek i) => i.share - i.before / i.beforeOf;
}

/// The review of the week before [today]'s on [grid], over [views]; null when
/// that week asked for nothing and nothing was done in it. Limits and things
/// to stop are never counted here (AV7), only their small wins are said.
WeekReview? weekReviewOf(
  Iterable<ItemView> views, {
  required LocalDate today,
  required WeekGrid grid,
}) {
  final (start, end) = grid.weekOf(grid.weekOf(today).$1.addDays(-1));
  final (beforeStart, beforeEnd) = grid.weekOf(start.addDays(-1));
  final mine = [
    for (final v in views)
      if (!isAvoided(v.item)) v,
  ];
  final items = <ItemWeek>[];
  for (final v in mine) {
    final now = _count(v, start, end);
    if (now.done == 0 && now.of == 0) continue;
    final was = _count(v, beforeStart, beforeEnd);
    items.add(
      ItemWeek(
        view: v,
        done: now.done,
        of: now.of,
        before: was.done,
        beforeOf: was.of,
        onTime: now.onTime,
        times: now.times,
      ),
    );
  }
  final wins = [
    for (final w in smallWinsSince(views, start))
      if (!w.win.on.isAfter(end)) w,
  ];
  if (items.isEmpty && wins.isEmpty) return null;
  final order = {for (final (n, i) in items.indexed) i: n};
  items.sort((a, b) {
    if (a.isHabit != b.isHabit) return a.isHabit ? -1 : 1;
    final s = b.share.compareTo(a.share);
    return s != 0 ? s : order[a]!.compareTo(order[b]!);
  });
  return WeekReview(start: start, end: end, items: items, wins: wins);
}

({num done, num of, bool onTime, bool times}) _count(
  ItemView v,
  LocalDate start,
  LocalDate end,
) {
  bool inWeek(LocalDate? d) =>
      d != null && !d.isBefore(start) && !d.isAfter(end);
  num done = 0;
  num of = 0;
  var onTime = true;
  var times = false;
  for (final p in v.periods) {
    final state = p.result.state;
    if (!v.info.trackStreak) {
      // A chore belongs to the day it was done, late or early.
      final on = lastLoggedOn(p, v.log);
      if (state == PeriodState.completed && inWeek(on)) {
        done++;
        final due = p.occurrence.dueOn;
        onTime = onTime && (due == null || !on!.isAfter(due));
      }
      continue;
    }
    if (!inWeek(p.occurrence.dueOn ?? p.occurrence.periodEnd)) continue;
    final judged =
        state == PeriodState.completed ||
        state == PeriodState.partial ||
        state == PeriodState.failed;
    if (!judged) continue;
    if (v.version.schedule.rule case PeriodQuota(period: QuotaPeriod.week)) {
      times = true;
      of += p.result.target ?? 1;
      done += p.result.progress;
    } else {
      of++;
      if (state == PeriodState.completed) done++;
    }
    if (state == PeriodState.completed) {
      onTime = onTime && doneOnTime(p, v.log);
    }
  }
  return (done: done, of: of, onTime: onTime, times: times);
}
