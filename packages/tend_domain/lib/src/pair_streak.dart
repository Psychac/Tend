import 'item_view.dart';
import 'local_date.dart';
import 'period.dart';
import 'policy.dart';
import 'week_grid.dart';

// The streak two people keep between them (SO7a).

/// How many weeks [mine] and [theirs], one copy each, were both kept, since
/// the week [from] is in. A week only one of them kept pauses the streak, and
/// one neither kept ends it. The week in progress counts as soon as both have
/// kept it, and can never end it.
int pairStreakOf(
  ItemView mine,
  ItemView theirs, {
  required LocalDate from,
  required WeekGrid grid,
}) {
  final today = mine.today;
  final a = _weeksKept(mine, grid);
  final b = _weeksKept(theirs, grid);
  var streak = 0;
  for (
    var start = grid.weekOf(from).$1;
    !start.isAfter(today);
    start = grid.weekOf(start).$2.addDays(1)
  ) {
    final x = a[start];
    final y = b[start];
    if (x == null && y == null) continue; // it asked for nothing
    final open = !grid.weekOf(start).$2.isBefore(today);
    if ((x ?? true) && (y ?? true)) {
      // Something still open may yet be missed.
      if (!open || (x != null && y != null)) streak++;
    } else if (!open && x != true && y != true) {
      streak = 0;
    }
  }
  return streak;
}

/// By week start: whether [v] was kept that week, forgiving as many misses
/// as its own streak forgives in a row (K4). Weeks that asked for nothing,
/// or still have something open, are left out.
Map<LocalDate, bool> _weeksKept(ItemView v, WeekGrid grid) {
  final done = <LocalDate, int>{};
  final missed = <LocalDate, int>{};
  final open = <LocalDate>{};
  final policy = v.version.policy;
  void add(Map<LocalDate, int> to, LocalDate week) =>
      to[week] = (to[week] ?? 0) + 1;
  for (final p in v.periods) {
    final on = p.occurrence.dueOn ?? p.occurrence.periodEnd;
    if (on == null) continue;
    final week = grid.weekOf(on).$1;
    switch (p.result.state) {
      case PeriodState.completed:
        add(done, week);
      case PeriodState.failed:
        add(missed, week);
      case PeriodState.partial:
        if (policy.partialPolicy == PartialPolicy.done) add(done, week);
        if (policy.partialPolicy == PartialPolicy.miss) add(missed, week);
      case PeriodState.open:
        open.add(week);
      case PeriodState.upcoming ||
          PeriodState.skipped ||
          PeriodState.tracked ||
          PeriodState.unconfirmed:
        break;
    }
  }
  return {
    for (final week in {...done.keys, ...missed.keys})
      if (!open.contains(week))
        week:
            (done[week] ?? 0) > 0 &&
            (missed[week] ?? 0) <= policy.missTolerance,
  };
}
