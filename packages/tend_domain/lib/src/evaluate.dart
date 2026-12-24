import 'entry.dart';
import 'item.dart';
import 'local_date.dart';
import 'measure.dart';
import 'occurrences.dart';
import 'policy.dart';
import 'schedule.dart';
import 'settings.dart';
import 'track.dart';

// ---------------------------------------------------------------------------
// Profile (4.3)

/// The behaviour an item has, derived from how it was created and from its
/// current schedule (U1, U2). The person never picks one.
enum Profile { habit, task, recurringTask, chore, routine, goal }

/// What a version turns on: the profile and the two switches it carries
/// (U2, U3). An explicit [Policy.onMiss] or [Policy.trackStreak] overrides
/// the profile's default.
class ProfileInfo {
  const ProfileInfo({
    required this.profile,
    required this.onMiss,
    required this.trackStreak,
    required this.hasPeriods,
  });

  final Profile profile;

  /// `fail` judges a miss as failed or partial; `overdue` only marks it
  /// overdue (U4).
  final OnMiss onMiss;

  /// Whether a streak is kept (K6).
  final bool trackStreak;

  /// False for `AsNeeded` items, which have no periods (HB3).
  final bool hasPeriods;
}

/// Approximate length in days of the period a schedule produces: a day for
/// calendar kinds, the step for `Every` and `AfterCompletion` (a month is 30
/// days, a year 365), and a week or month for a quota. Used for the habit
/// cut-off (U3) and to suggest a grace default (P1).
int approxPeriodDays(ScheduleRule rule) => switch (rule) {
  Every r => _stepDays(r.n, r.unit),
  AfterCompletion r => _stepDays(r.n, r.unit),
  PeriodQuota r => r.period == QuotaPeriod.week ? 7 : 30,
  Weekdays() ||
  MonthDays() ||
  NthWeekday() ||
  YearDates() ||
  SpecificDates() ||
  OneTime() ||
  AsNeeded() ||
  Usage() ||
  Triggered() ||
  AnyOf() => 1,
};

/// Roughly how many days apart the occurrences of [rule] fall. This, not
/// the one-day period, decides habit or task for calendar kinds (U2): "the
/// last day of each month" recurs monthly, so it is a recurring task.
int approxRecurrenceDays(ScheduleRule rule) => switch (rule) {
  Weekdays r => r.days.isEmpty ? 7 : 7 ~/ r.days.length,
  MonthDays r => r.days.isEmpty ? 30 : 30 ~/ r.days.length,
  NthWeekday() => 30,
  YearDates r => r.dates.isEmpty ? 365 : 365 ~/ r.dates.length,
  Every() ||
  SpecificDates() ||
  PeriodQuota() ||
  AfterCompletion() ||
  OneTime() ||
  AsNeeded() ||
  Usage() ||
  Triggered() ||
  AnyOf() => approxPeriodDays(rule),
};

int _stepDays(int n, EveryUnit u) => switch (u) {
  EveryUnit.day => n,
  EveryUnit.week => n * 7,
  EveryUnit.month => n * 30,
  EveryUnit.year => n * 365,
};

/// Derives the profile and switches of [version] on [item] (4.3).
ProfileInfo profileOf(Item item, ItemVersion version) =>
    profileFor(item.structure, version);

/// [profileOf] for an item of [structure], before the item itself exists.
ProfileInfo profileFor(Structure structure, ItemVersion version) {
  final policy = version.policy;
  final rule = version.schedule.rule;

  Profile profile;
  if (structure == Structure.routine) {
    profile = Profile.routine;
  } else if (structure == Structure.goal) {
    profile = Profile.goal;
  } else if (policy.behaviour != Behaviour.build) {
    profile = Profile.habit;
  } else {
    profile = switch (rule) {
      OneTime() => Profile.task,
      AfterCompletion() || Usage() || Triggered() || AnyOf() => Profile.chore,
      PeriodQuota() || AsNeeded() => Profile.habit,
      Every() ||
      Weekdays() ||
      MonthDays() ||
      NthWeekday() ||
      YearDates() ||
      SpecificDates() =>
        approxRecurrenceDays(rule) <= policy.habitMaxPeriodDays
            ? Profile.habit
            : Profile.recurringTask,
    };
  }

  final habitLike = profile == Profile.habit || profile == Profile.routine;
  final hasPeriods = rule is! AsNeeded;
  // U3, P3, CH1: a one-off, a chore and "Just log" always wait, and never
  // keep a streak (TK2, CH6); a stored `onMiss: fail` or `trackStreak: true`
  // (from a preset or an import) never changes that.
  final alwaysWaits = switch (rule) {
    OneTime() ||
    AfterCompletion() ||
    Usage() ||
    Triggered() ||
    AnyOf() ||
    AsNeeded() => true,
    Every() ||
    Weekdays() ||
    MonthDays() ||
    NthWeekday() ||
    YearDates() ||
    SpecificDates() ||
    PeriodQuota() => false,
  };
  return ProfileInfo(
    profile: profile,
    onMiss: alwaysWaits
        ? OnMiss.overdue
        : policy.onMiss ?? (habitLike ? OnMiss.fail : OnMiss.overdue),
    trackStreak:
        !alwaysWaits &&
        (policy.trackStreak ??
            (habitLike &&
                hasPeriods &&
                policy.behaviour != Behaviour.avoidCounter)),
    hasPeriods: hasPeriods,
  );
}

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
  Policy policy,
) {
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
      slots.length > 1 &&
      target.comparator == Comparator.atLeast) {
    final each = target.value / slots.length;
    var met = 0;
    for (final slot in slots) {
      final inSlot = entries.where((e) => e.slot == slot).toList();
      final p = periodProgress(
        inSlot,
        trackId: track.id,
        defaultTrackId: defaultTrackId,
        aggregation: target.aggregation,
      );
      if (hasComplete(inSlot, trackId: track.id) || p >= each) met++;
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
    final target = occurrence.targets[t.id] ?? t.target;
    if (target == null) continue;
    evals.add(
      _evalTrack(t, target, entryList, defaultTrackId, occurrence, policy),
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
    final usedUp = lim > 0 && limitEval.progress == lim;
    met = !over && (confirmed || usedUp);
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

// ---------------------------------------------------------------------------
// Streak (7.4)

/// The current and best run of consecutive periods (K5).
class Streak {
  const Streak({required this.current, required this.best});
  final int current;
  final int best;

  @override
  String toString() => 'Streak(current $current, best $best)';
}

/// The streak over [results], oldest first (K1 to K5, K7).
///
/// `completed` extends it, `failed` breaks it, and `skipped`, `tracked`,
/// `unconfirmed`, `open` and `upcoming` are ignored (an open period never
/// breaks a streak, K5). `partial` follows `partialPolicy` (K3). A miss is
/// forgiven while fewer than `missTolerance` misses in a row have happened
/// (K4); the next one ends the streak. Tolerance 0 is a strict streak.
Streak streakOf(Iterable<PeriodResult> results, Policy policy) {
  var current = 0;
  var best = 0;
  var misses = 0;
  for (final r in results) {
    final kind = switch (r.state) {
      PeriodState.completed => _Step.done,
      PeriodState.failed => _Step.miss,
      PeriodState.partial => switch (policy.partialPolicy) {
        PartialPolicy.neutral => _Step.ignore,
        PartialPolicy.miss => _Step.miss,
        PartialPolicy.done => _Step.done,
      },
      _ => _Step.ignore,
    };
    switch (kind) {
      case _Step.ignore:
        break;
      case _Step.done:
        current++;
        misses = 0;
        if (current > best) best = current;
      case _Step.miss:
        misses++;
        if (misses > policy.missTolerance) {
          current = 0;
          misses = 0;
        }
    }
  }
  return Streak(current: current, best: best);
}

enum _Step { done, miss, ignore }

/// Days since the latest effective entry with progress on the track (AV1,
/// HB3), or null when there is none. For avoid and as-needed items.
int? daysSinceLast(
  Iterable<Entry> effective,
  LocalDate today, {
  Iterable<EntryOp> ops = const [EntryOp.add, EntryOp.set, EntryOp.complete],
}) {
  LocalDate? last;
  for (final e in effective) {
    if (!ops.contains(e.op)) continue;
    if (e.op != EntryOp.complete && (e.amount ?? 0) <= 0) continue;
    if (last == null || e.occurredOn.isAfter(last)) last = e.occurredOn;
  }
  return last?.daysUntil(today);
}

// ---------------------------------------------------------------------------
// Lifecycle (4.4)

/// The spans an item was archived for, from its events (L1): from the day an
/// `archive` event applies until the day before the next `restore`.
List<DateSpan> archivedSpans(Iterable<ItemEvent> events) {
  // Events recorded in the same instant keep the order they were given in
  // (the order they were appended), so list position breaks ties.
  final indexed =
      [
        for (final e in events)
          if (e.kind == ItemEventKind.archive ||
              e.kind == ItemEventKind.restore)
            e,
      ].asMap().entries.toList()..sort((a, b) {
        final c = a.value.recordedAt.compareTo(b.value.recordedAt);
        return c != 0 ? c : a.key.compareTo(b.key);
      });
  final spans = <DateSpan>[];
  LocalDate? openFrom;
  for (final entry in indexed) {
    final e = entry.value;
    if (e.kind == ItemEventKind.archive) {
      openFrom ??= e.onDate;
    } else if (openFrom != null) {
      // Archived through the day before the restore. Restoring on the day it
      // was archived leaves no archived day at all.
      final to = e.onDate.addDays(-1);
      if (!to.isBefore(openFrom)) spans.add(DateSpan(openFrom, to));
      openFrom = null;
    }
  }
  if (openFrom != null) spans.add(DateSpan(openFrom));
  return spans;
}

/// Whether the item is archived now: its latest archive or restore event is
/// an archive (4.4). Of two events in the same instant, the one later in
/// [events] (appended later) wins.
bool isArchived(Iterable<ItemEvent> events) {
  ItemEvent? latest;
  for (final e in events) {
    if (e.kind != ItemEventKind.archive && e.kind != ItemEventKind.restore) {
      continue;
    }
    if (latest == null || !e.recordedAt.isBefore(latest.recordedAt)) {
      latest = e;
    }
  }
  return latest?.kind == ItemEventKind.archive;
}

// ---------------------------------------------------------------------------
// Whole item

/// An occurrence with its result.
class EvaluatedPeriod {
  const EvaluatedPeriod(this.occurrence, this.result);
  final Occurrence occurrence;
  final PeriodResult result;
}

/// Evaluates every occurrence of [item] overlapping `from` to `to`, each
/// under the version in effect when it started (V2). Pure (Q2): the inputs
/// are the definitions, the entries, the settings and today.
///
/// [asOf] ignores entries recorded later, to explain a past result (E10).
List<EvaluatedPeriod> evaluateItem({
  required Item item,
  required Iterable<Entry> entries,
  required LocalDate today,
  required LocalDate from,
  required LocalDate to,
  UserSettings? settings,
  List<Pause> pauses = const [],
  List<OccurrenceOverride> overrides = const [],
  DateTime? asOf,
}) {
  final s = settings ?? UserSettings();
  final log = EntryLog(entries.where((e) => e.itemId == item.id), asOf: asOf);
  final itemPauses = [
    for (final p in pauses)
      if (p.itemId == null || p.itemId == item.id) p,
  ];
  final spans = archivedSpans(item.events);
  final versionsById = {for (final v in item.versions) v.id: v};

  final occs = occurrences(
    itemId: item.id,
    versions: item.versions,
    from: from,
    to: to,
    overrides: overrides,
    completions: chainDates(log.effective),
    weeks: s.weekGrid,
  );

  List<EvaluatedPeriod> run(int overdueCount) => [
    for (final o in occs)
      EvaluatedPeriod(o, () {
        final v = versionsById[o.versionId]!;
        return evaluatePeriod(
          occurrence: o,
          version: v,
          entries: entriesForOccurrence(log, o),
          today: today,
          profile: profileOf(item, v),
          pauses: itemPauses,
          archived: spans,
          overdueCount: overdueCount,
        );
      }()),
  ];

  final first = run(1);
  final overdue = first.where((p) => p.result.overdue).length;
  if (overdue <= 1) return first;
  return run(overdue);
}

LocalDate _farFuture() => LocalDate(9999, 12, 31);

/// [version] with its behaviour written in (U6): `onMiss` and `trackStreak`
/// set to what they resolve to now, so a later change to the default rule
/// (U2, `habitMaxPeriodDays`) never re-judges its periods. A version that
/// already has both set is returned as it is.
ItemVersion frozenVersion(Structure structure, ItemVersion version) {
  final p = version.policy;
  if (p.onMiss != null && p.trackStreak != null) return version;
  final info = profileFor(structure, version);
  return ItemVersion(
    id: version.id,
    itemId: version.itemId,
    effectiveFrom: version.effectiveFrom,
    tracks: version.tracks,
    schedule: version.schedule,
    policy: Policy.fromJson({
      ...p.toJson(),
      'onMiss': info.onMiss.name,
      'trackStreak': info.trackStreak,
    }),
    extra: version.extra,
    createdAt: version.createdAt,
    createdBy: version.createdBy,
  );
}

/// The dates that anchor an `AfterCompletion` chain: completions, and every
/// way of dropping this time (skip, cancel, and fail, which a chore treats
/// as dropping it), since "not needed this time" restarts the interval from
/// that date (CH4, S6). Without that, a dropped chore would have no next due.
List<LocalDate> chainDates(Iterable<Entry> effective) => ({
  for (final e in effective)
    if ((e.op == EntryOp.complete && e.subItemId == null) ||
        e.op == EntryOp.skip ||
        e.op == EntryOp.cancel ||
        e.op == EntryOp.fail)
      e.occurredOn,
}.toList()..sort());

/// The effective entries counting for [o] (FP1). An occurrence an override
/// moved is still named by its original start in `forPeriod` (6.5), so those
/// entries count for it too.
List<Entry> entriesForOccurrence(EntryLog log, Occurrence o) {
  final base = log.forPeriod(o.periodStart, o.periodEnd ?? _farFuture());
  if (o.key == o.periodStart) return base;
  return [
    ...base,
    for (final e in log.effective)
      if (e.forPeriod == o.key) e,
  ];
}
