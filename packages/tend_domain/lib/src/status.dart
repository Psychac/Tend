import 'core.dart';
import 'item.dart';
import 'item_view.dart';
import 'local_date.dart';
import 'occurrences.dart';
import 'policy.dart';
import 'schedule.dart';
import 'track.dart';

// The status under an item's name (UX spec 3.1), as values. The app words
// them, so the domain holds no language and no clock format (QS12).

/// What the line under an item's name says, before it is put into words.
sealed class ItemStatus with JsonEquality {
  const ItemStatus();

  /// The kind, as the reference vectors name it.
  String get kind;

  Map<String, Object?> get _fields => const {};

  @override
  Map<String, Object?> toJson() => {'kind': kind, ..._fields};
}

/// The current period was skipped (dropped for today).
class StatusSkipped extends ItemStatus {
  const StatusSkipped();
  @override
  String get kind => 'skipped';
}

/// Overdue: [count] periods since [since].
class StatusOverdue extends ItemStatus {
  const StatusOverdue(this.count, this.since);
  final int count;
  final LocalDate since;
  @override
  String get kind => 'overdue';
  @override
  Map<String, Object?> get _fields => {'count': count, 'since': since.toIso()};
}

/// Logged when it happens (as-needed, a counter to avoid): last on
/// [lastDone], or never.
class StatusLastLogged extends ItemStatus {
  const StatusLastLogged(this.lastDone);
  final LocalDate? lastDone;
  @override
  String get kind => 'lastLogged';
  @override
  Map<String, Object?> get _fields => {'lastDone': ?lastDone?.toIso()};
}

/// A zero limit: days since the last slip, or null if there was none.
class StatusSinceSlip extends ItemStatus {
  const StatusSinceSlip(this.days);
  final int? days;
  @override
  String get kind => 'sinceSlip';
  @override
  Map<String, Object?> get _fields => {'days': ?days};
}

/// A limit: [left] still allowed this period; below zero is over.
class StatusLimit extends ItemStatus {
  const StatusLimit(this.left);
  final num left;
  @override
  String get kind => 'limit';
  @override
  Map<String, Object?> get _fields => {'left': left};
}

/// "N times a week": [done] of [target] this [period].
class StatusQuota extends ItemStatus {
  const StatusQuota(this.done, this.target, this.period);
  final num done;
  final num target;
  final QuotaPeriod period;
  @override
  String get kind => 'quota';
  @override
  Map<String, Object?> get _fields => {
    'done': done,
    'target': target,
    'period': period.name,
  };
}

/// A counted amount: [done] of [target] in the current period, measured as
/// [type] (a duration in seconds) in [unit], over [periodDays] days.
class StatusAmount extends ItemStatus {
  const StatusAmount({
    required this.done,
    required this.target,
    required this.type,
    this.unit,
    this.periodDays,
  });
  final num done;
  final num target;
  final MeasureType type;
  final String? unit;
  final int? periodDays;
  @override
  String get kind => 'amount';
  @override
  Map<String, Object?> get _fields => {
    'done': done,
    'target': target,
    'type': type.name,
    'unit': ?unit,
    'periodDays': ?periodDays,
  };
}

/// A chore due today, or soon on [next] (CH2), last done on [lastDone].
class StatusChore extends ItemStatus {
  const StatusChore({this.next, this.lastDone});

  /// Null when it is due today.
  final LocalDate? next;
  final LocalDate? lastDone;
  @override
  String get kind => 'chore';
  @override
  Map<String, Object?> get _fields => {
    'next': ?next?.toIso(),
    'lastDone': ?lastDone?.toIso(),
  };
}

/// A streak: [current] and [best]; both zero before it starts.
class StatusStreak extends ItemStatus {
  const StatusStreak(this.current, this.best);
  final int current;
  final int best;
  @override
  String get kind => 'streak';
  @override
  Map<String, Object?> get _fields => {'current': current, 'best': best};
}

/// When it is next due and when it was last done; either may be missing.
class StatusNextLast extends ItemStatus {
  const StatusNextLast({this.next, this.lastDone});
  final LocalDate? next;
  final LocalDate? lastDone;
  @override
  String get kind => 'nextLast';
  @override
  Map<String, Object?> get _fields => {
    'next': ?next?.toIso(),
    'lastDone': ?lastDone?.toIso(),
  };
}

/// The status of [v] right now.
ItemStatus statusOf(ItemView v) {
  final rule = v.version.schedule.rule;
  final policy = v.version.policy;
  final cur = v.current;
  final track = mainTrack(v.version);
  final target = cur == null || track == null
      ? track?.target
      : cur.occurrence.targets[track.id] ?? track.target;

  if (v.dropped) return const StatusSkipped();
  if (v.isOverdue) return StatusOverdue(v.overdueCount, v.overdueSince!);
  if (rule is AsNeeded) return StatusLastLogged(v.lastDone);

  if (policy.behaviour == Behaviour.avoidLimit && target != null) {
    if (target.value == 0) return StatusSinceSlip(v.daysSince);
    return StatusLimit(target.value - (cur?.result.progress ?? 0));
  }
  if (policy.behaviour == Behaviour.avoidCounter) {
    return StatusLastLogged(v.lastDone);
  }

  if (rule is PeriodQuota && track != null && target != null) {
    final done =
        cur?.result.progress ??
        (v.periods.isEmpty ? 0 : v.periods.last.result.progress);
    return StatusQuota(done, target.value, rule.period);
  }

  final counted =
      track != null &&
      target != null &&
      track.measurement.type != MeasureType.boolean &&
      track.measurement.type != MeasureType.rating &&
      cur != null;
  if (counted) {
    return StatusAmount(
      done: cur.result.progress,
      target: target.value,
      type: track.measurement.type,
      unit: track.measurement.unit,
      periodDays: cur.occurrence.lengthDays,
    );
  }

  // CH2: a chore says when it is coming up, then when it was last done.
  if (v.choreStatus == ChoreStatus.due) {
    return StatusChore(lastDone: v.lastDone);
  }
  if (v.choreStatus == ChoreStatus.dueSoon && v.nextDue != null) {
    return StatusChore(next: v.nextDue, lastDone: v.lastDone);
  }

  if (v.info.trackStreak) return StatusStreak(v.streak.current, v.streak.best);

  return StatusNextLast(
    next: cur == null ? v.nextDue : displayDate(cur.occurrence),
    lastDone: v.lastDone,
  );
}
