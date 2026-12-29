import 'entry.dart';
import 'item.dart';
import 'local_date.dart';
import 'measure.dart';
import 'occurrences.dart';
import 'policy.dart';
import 'profile.dart';
import 'schedule.dart';
import 'slots.dart';
import 'track.dart';

// ---------------------------------------------------------------------------
// Period result (7.2)

enum PeriodState {
  upcoming,
  open,
  completed,
  partial,
  failed,
  skipped,
  tracked,
  unconfirmed,
}

/// Why a period is `skipped` (7.2).
enum SkipReason { user, pause, archived, cancelled }

/// How overdue something is (S4a). Changes display and sort order only.
enum Severity { none, mild, elevated, high, critical }

/// The result of judging one occurrence (7.2).
class PeriodResult {
  const PeriodResult({
    required this.state,
    this.progress = 0,
    this.target,
    this.ratio = 0,
    this.skipReason,
    this.overdue = false,
    this.daysLate = 0,
    this.severity = Severity.none,
  });

  final PeriodState state;

  /// Progress on the first evaluated track.
  final num progress;

  /// That track's resolved target value, if it has one.
  final num? target;

  /// `min(progress / target, 1)`, used for display (7.2).
  final double ratio;
  final SkipReason? skipReason;

  /// Open, not met, and due before today (S4). A display flag, not a state.
  final bool overdue;
  final int daysLate;
  final Severity severity;

  PeriodResult withSeverity(Severity s) => PeriodResult(
    state: state,
    progress: progress,
    target: target,
    ratio: ratio,
    skipReason: skipReason,
    overdue: overdue,
    daysLate: daysLate,
    severity: s,
  );

  /// Skipped by a pause or an archive, not by the person: nothing to remind
  /// about, and not a drop (L2, K5).
  bool get isSilenced =>
      state == PeriodState.skipped &&
      (skipReason == SkipReason.pause || skipReason == SkipReason.archived);

  /// Whether the period is over and judged (not upcoming or open).
  bool get isClosed =>
      state != PeriodState.upcoming && state != PeriodState.open;

  @override
  String toString() => 'PeriodResult($state, $progress/$target)';
}

/// A range of dates, inclusive. A null [to] is open-ended.
class DateSpan {
  const DateSpan(this.from, [this.to]);
  final LocalDate from;
  final LocalDate? to;

  bool covers(LocalDate d) =>
      !d.isBefore(from) && (to == null || !d.isAfter(to!));
}

/// Severity of being [daysLate] days late (S4a). [overdueCount] is the number
/// of overdue occurrences, used by the `occurrences` basis. Thresholds are the
/// policy's four values for mild, elevated, high and critical.
Severity severityFor(Policy policy, int daysLate, int overdueCount) {
  final measure = policy.severityBasis == SeverityBasis.daysLate
      ? daysLate
      : overdueCount;
  final t = policy.severityThresholds;
  if (measure <= 0 || t.length < 4) return Severity.none;
  if (measure >= t[3]) return Severity.critical;
  if (measure >= t[2]) return Severity.high;
  if (measure >= t[1]) return Severity.elevated;
  if (measure >= t[0]) return Severity.mild;
  return Severity.none;
}

/// Whether an occurrence with [slots] is judged slot by slot: several
/// slots, a schedule that allows them, and an at-least [target] to share
/// between them (S8, S9). Evaluation and Today both ask this, so a slot
/// Today shows as open is one evaluation still needs (QS36).
bool splitsBySlot(List<String> slots, ScheduleRule rule, Target? target) =>
    slots.length > 1 &&
    target != null &&
    target.comparator == Comparator.atLeast &&
    allowsManySlots(rule);

/// How a new version on [schedule] judges [target]: slot by slot when any day
/// or line splits by slot and each that does splits evenly (S9, G3a, VR9),
/// else as a total (QS79).
SlotEvaluation slotEvaluationFor(Schedule schedule, Target? target) =>
    target != null &&
        _asked(
          schedule,
          target,
        ).any((a) => splitsBySlot(a.$1, schedule.rule, target)) &&
        sharesEvenly(schedule, target)
    ? SlotEvaluation.perSlot
    : SlotEvaluation.total;

/// Whether [target] divides evenly between the times of every day or line of
/// [schedule] (S9, VR9).
bool sharesEvenly(Schedule schedule, Target target) => _asked(
  schedule,
  target,
).every((a) => a.$1.length < 2 || a.$2 % a.$1.length == 0);

/// The times and the amount each kind of day, or each line, asks for.
Iterable<(List<String>, num)> _asked(Schedule s, Target t) {
  final varies = s.variations;
  if (varies != null && varies.isList) {
    return [
      for (final l in varies.lines)
        (l.slots ?? s.slots, t.lineValues[l.id] ?? t.value),
    ];
  }
  final times = varies?.times ?? const <int, List<String>>{};
  return [
    (s.slots, t.value),
    for (final day in {...t.dayOverrides.keys, ...times.keys})
      (times[day] ?? s.slots, t.dayOverrides[day] ?? t.value),
  ];
}

/// Whether [slot] has its share of [target] (S9): an entry in it that
/// completes the track, or progress in it of at least target ÷ [slotCount].
bool slotMet(
  Iterable<Entry> entries,
  String slot, {
  required Track track,
  required String defaultTrackId,
  required Target target,
  required int slotCount,
}) {
  final inSlot = entries.where((e) => e.slot == slot).toList();
  if (hasComplete(inSlot, trackId: track.id)) return true;
  return periodProgress(
        inSlot,
        trackId: track.id,
        defaultTrackId: defaultTrackId,
        aggregation: target.aggregation,
      ) >=
      target.value / slotCount;
}

class _TrackEval {
  _TrackEval(this.track, this.target, this.progress, this.met, this.ratio);
  final Track track;
  final Target target;
  final num progress;
  final bool met;
  final double ratio;
}

double _ratio(num progress, num target) {
  if (target <= 0) return 1;
  final r = progress / target;
  return r > 1 ? 1.0 : r.toDouble();
}

_TrackEval _evalTrack(
  Track track,
  Target target,
  Iterable<Entry> entries,
  String defaultTrackId,
  Occurrence occurrence,
  ItemVersion version,
) {
  final policy = version.policy;
  final progress = periodProgress(
    entries,
    trackId: track.id,
    defaultTrackId: defaultTrackId,
    aggregation: target.aggregation,
  );
  final all = hasComplete(entries, trackId: track.id);

  // S9: with per-slot evaluation each slot is its own requirement.
  final slots = occurrence.slots;
  if (policy.slotEvaluation == SlotEvaluation.perSlot &&
      splitsBySlot(slots, version.schedule.rule, target)) {
    var met = 0;
    for (final slot in slots) {
      final ok = slotMet(
        entries,
        slot,
        track: track,
        defaultTrackId: defaultTrackId,
        target: target,
        slotCount: slots.length,
      );
      if (ok) met++;
    }
    return _TrackEval(
      track,
      target,
      progress,
      all || met == slots.length,
      all ? 1.0 : met / slots.length,
    );
  }

  return _TrackEval(
    track,
    target,
    progress,
    all || targetMet(target, progress),
    all ? 1.0 : _ratio(progress, target.value),
  );
}

/// Judges one occurrence (7.3). [entries] are the effective entries that
/// count for this period (see `EntryLog.forPeriod`); the state follows them,
/// never the other way round (8.1).
///
/// Order: a met target wins (E9, P2); then the latest `skip`, `fail` or
/// `cancel`; then a covering pause or archive; then closure after grace.
/// With `onMiss: overdue` a closed, unmet period stays open and is flagged
/// overdue instead of failing (U4), and a `fail` entry is treated as a skip,
/// since a task or chore is never failed (TK2, CH1).
PeriodResult evaluatePeriod({
  required Occurrence occurrence,
  required ItemVersion version,
  required Iterable<Entry> entries,
  required LocalDate today,
  required ProfileInfo profile,
  List<Pause> pauses = const [],
  List<DateSpan> archived = const [],
  int overdueCount = 1,
}) {
  final policy = version.policy;
  final entryList = entries.toList();
  final defaultTrackId = version.tracks.isEmpty ? '' : version.tracks.first.id;

  final evals = <_TrackEval>[];
  for (final t in version.tracks) {
    if (!t.required) continue;
    final target = occurrence.targetFor(t);
    if (target == null) continue;
    evals.add(
      _evalTrack(t, target, entryList, defaultTrackId, occurrence, version),
    );
  }

  final first = evals.isEmpty ? null : evals.first;
  final progress = first?.progress ?? 0;
  final targetValue = first?.target.value;

  PeriodResult result(
    PeriodState state, {
    SkipReason? reason,
    double? ratio,
    bool overdue = false,
    int daysLate = 0,
  }) => PeriodResult(
    state: state,
    progress: progress,
    target: targetValue,
    ratio:
        ratio ??
        (evals.isEmpty
            ? 0
            : evals.map((e) => e.ratio).reduce((a, b) => a + b) / evals.length),
    skipReason: reason,
    overdue: overdue,
    daysLate: daysLate,
    severity: overdue
        ? severityFor(policy, daysLate, overdueCount)
        : Severity.none,
  );

  // 7.3 step 4: an avoid counter, or nothing to evaluate, is only tracked.
  if (policy.behaviour == Behaviour.avoidCounter || evals.isEmpty) {
    return result(PeriodState.tracked);
  }

  final start = occurrence.periodStart;
  final end = occurrence.periodEnd;
  final grace = graceDaysFor(version, occurrence);
  final lastOpen = occurrence.lastOpenDay(grace);
  final closed = lastOpen != null && today.isAfter(lastOpen);
  final upcoming = today.isBefore(start);
  // L2 judges a period by its last day. An open-ended period (a chore not
  // yet done) has no last day; while open, today stands in, so a pause
  // hides it only while the pause lasts and it is due again afterwards.
  // Anything that waits to be done (onMiss: overdue) and is past its last
  // day works the same way (L2a): a pause over the due day hides it only
  // until the pause ends; then it is overdue again. Something that fails on
  // a miss keeps L2: a pause over its last day skips it.
  final waitingLate =
      profile.onMiss == OnMiss.overdue && end != null && today.isAfter(end);
  final lastDay = end == null
      ? (upcoming ? start : today)
      : (waitingLate ? today : end);

  final limit = policy.behaviour == Behaviour.avoidLimit;
  final limitEval = limit ? first! : null;

  // Is the target met?
  final bool met;
  if (limit) {
    final lim = limitEval!.target.value;
    final over = limitEval.progress > lim;
    final confirmed = hasComplete(entryList, trackId: limitEval.track.id);
    // Kept is known once the period is over; until then more can be used. A
    // period with nothing logged waits for an answer.
    final ended = end != null && today.isAfter(end);
    met = !over && (confirmed || (ended && limitEval.progress > 0));
  } else {
    met = evals.every((e) => e.met);
  }
  if (met) return result(PeriodState.completed, ratio: 1);

  // E9: the latest resolution.
  final resolution = latestResolution(entryList);
  if (resolution != null) {
    if (resolution.op == EntryOp.fail && profile.onMiss == OnMiss.fail) {
      return result(PeriodState.failed);
    }
    return result(
      PeriodState.skipped,
      reason: resolution.op == EntryOp.cancel
          ? SkipReason.cancelled
          : SkipReason.user,
    );
  }

  // L2, L1: a pause or archive covering the period's last day.
  if (pauses.any((p) => p.covers(lastDay))) {
    return result(PeriodState.skipped, reason: SkipReason.pause);
  }
  // L1: closed while archived. A period closes after its grace days, so an
  // archive that starts during grace counts too.
  if (archived.any(
    (a) => a.covers(lastDay) || (lastOpen != null && a.covers(lastOpen)),
  )) {
    return result(PeriodState.skipped, reason: SkipReason.archived);
  }

  if (limit && limitEval!.progress > limitEval.target.value) {
    return result(PeriodState.failed); // over the limit, immediately
  }

  if (upcoming) return result(PeriodState.upcoming);

  if (closed) {
    if (limit) {
      return policy.limitResolution == LimitResolution.auto
          ? result(PeriodState.completed, ratio: 1)
          : result(PeriodState.unconfirmed);
    }
    if (profile.onMiss == OnMiss.overdue) {
      return _overdueOpen(result, occurrence, today, policy, pauses);
    }
    final anyProgress =
        evals.any((e) => e.progress > 0) || hasComplete(entryList);
    return result(anyProgress ? PeriodState.partial : PeriodState.failed);
  }

  if (profile.onMiss == OnMiss.overdue) {
    return _overdueOpen(result, occurrence, today, policy, pauses);
  }
  return result(PeriodState.open);
}

/// An open period under `onMiss: overdue`: overdue when its due day is past
/// (S4, P3). With `pauseLateness: waits` days inside a pause are not counted
/// as late (L2b).
PeriodResult _overdueOpen(
  PeriodResult Function(
    PeriodState state, {
    SkipReason? reason,
    double? ratio,
    bool overdue,
    int daysLate,
  })
  result,
  Occurrence occurrence,
  LocalDate today,
  Policy policy,
  List<Pause> pauses,
) {
  final due = occurrence.dueOn;
  if (due == null || !due.isBefore(today)) {
    return result(PeriodState.open);
  }
  var late = due.daysUntil(today);
  if (policy.pauseLateness == PauseLateness.waits && pauses.isNotEmpty) {
    for (var d = due.addDays(1); !d.isAfter(today); d = d.addDays(1)) {
      if (pauses.any((p) => p.covers(d))) late--;
    }
  }
  return result(PeriodState.open, overdue: late > 0, daysLate: late);
}
