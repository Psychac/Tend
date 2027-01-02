import 'item_view.dart';
import 'local_date.dart';
import 'period.dart';
import 'policy.dart';
import 'schedule.dart';
import 'streak.dart';

// What a habit's page says about its streak (K8, K9): which misses it
// forgave, whether the next one would end it, and how much of the last while
// was kept.

/// Where a streak stands (K9).
enum StreakState {
  /// Nothing has counted yet.
  none,

  /// Running, and the last one was kept.
  going,

  /// Running, with no more misses to forgive: the one open now decides.
  atRisk,

  /// The last one ended, and no new one has started.
  ended,
}

/// How much of the last while was kept: [done] of [of], counted in [unit]s
/// (days, weeks, months), or in times when that is null. [all] when it is
/// everything there is so far, not yet a full window.
typedef RecentKept = ({int done, int of, EveryUnit? unit, bool all});

/// [view]'s streak as its page tells it.
class StreakStory {
  const StreakStory({
    required this.state,
    required this.current,
    required this.best,
    required this.forgiven,
    required this.recent,
  });

  final StreakState state;
  final int current;
  final int best;

  /// The days missed inside a run that the streak went on over (K8). Only
  /// for things due by the day: a week has no one day it was missed on.
  final Set<LocalDate> forgiven;

  /// Null before the first one was due.
  final RecentKept? recent;
}

/// How many of the last ones are counted: 30 days, 8 weeks, 6 months.
int _window(EveryUnit? unit) => switch (unit) {
  EveryUnit.week => 8,
  EveryUnit.month => 6,
  EveryUnit.year => 5,
  _ => 30,
};

/// What one of [rule]'s is called when counted back: a day only when every
/// day counts ("of the last 30 days" is wrong for Mondays and Thursdays).
EveryUnit? _countedIn(ScheduleRule rule) => switch (rule) {
  Every(n: 1, :final unit) => unit,
  PeriodQuota(period: QuotaPeriod.week) => EveryUnit.week,
  PeriodQuota(period: QuotaPeriod.month) => EveryUnit.month,
  _ => null,
};

StreakStory streakStoryOf(ItemView view) {
  final policy = view.version.policy;
  final counter = StreakCounter(policy.partialPolicy, policy.missTolerance);
  final forgiven = <LocalDate>{};
  var pending = <LocalDate>[];
  final judged = <bool>[];
  for (final p in view.periods) {
    if (!p.result.isClosed) continue;
    final state = p.result.state;
    final (ran, missed) = (counter.current, counter.misses);
    counter.add(state);
    if (counter.current == 0) {
      pending = [];
    } else if (counter.misses > missed) {
      if (p.occurrence.lengthDays == 1) pending.add(p.occurrence.periodStart);
    } else if (counter.current > ran) {
      forgiven.addAll(pending);
      pending = [];
    }
    if (const {
      PeriodState.completed,
      PeriodState.partial,
      PeriodState.failed,
    }.contains(state)) {
      judged.add(
        state == PeriodState.completed ||
            (state == PeriodState.partial &&
                policy.partialPolicy == PartialPolicy.done),
      );
    }
  }
  forgiven.addAll(pending); // the streak is still running over it
  final unit = _countedIn(view.version.schedule.rule);
  final window = _window(unit);
  final last = judged.length <= window
      ? judged
      : judged.sublist(judged.length - window);
  return StreakStory(
    state: counter.current == 0
        ? counter.best == 0
              ? StreakState.none
              : StreakState.ended
        : counter.misses > 0 && counter.misses >= policy.missTolerance
        ? StreakState.atRisk
        : StreakState.going,
    current: counter.current,
    best: counter.best,
    forgiven: forgiven,
    recent: last.isEmpty
        ? null
        : (
            done: last.where((kept) => kept).length,
            of: last.length,
            unit: unit,
            all: judged.length < window,
          ),
  );
}
