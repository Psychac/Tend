import 'entry.dart';
import 'evaluate.dart';
import 'item.dart';
import 'lifecycle.dart';
import 'limits.dart';
import 'local_date.dart';
import 'measure.dart';
import 'occurrences.dart';
import 'period.dart';
import 'policy.dart';
import 'profile.dart';
import 'schedule.dart';
import 'settings.dart';
import 'streak.dart';
import 'track.dart';
import 'upcoming.dart';
import 'write_target.dart';

// The item view (11.1): one item as the app shows it, derived from its
// definition and entries. Pure (Q2): the same inputs give the same view.

/// Where a chore stands today (CH2).
enum ChoreStatus { ok, dueSoon, due, overdue }

/// Everything the app shows about one item right now.
class ItemView implements WriteTarget {
  const ItemView({
    required this.item,
    required this.version,
    required this.info,
    required this.periods,
    required this.current,
    required this.openSlots,
    required this.overdueCount,
    required this.overdueSince,
    required this.severity,
    required this.nextDue,
    required this.lastDone,
    required this.streak,
    required this.daysSince,
    required this.today,
    required this.archived,
    required this.done,
    this.dropped = false,
    this.choreStatus,
    this.unmatchedLogs = 0,
    required this.log,
  });

  @override
  final Item item;
  @override
  final ItemVersion version;
  final ProfileInfo info;

  /// Every period from the item's start to today, oldest first.
  final List<EvaluatedPeriod> periods;

  /// The open period the person can act on, or null if nothing is due now.
  @override
  final EvaluatedPeriod? current;

  /// The occurrence shown now: the one to act on, else today's once it is
  /// done. Null when nothing is due today.
  Occurrence? get shownOccurrence =>
      current?.occurrence ??
      periods.where((p) => p.occurrence.contains(today)).lastOrNull?.occurrence;

  /// For an item due several times a day, the slots not yet met, in day
  /// order. Empty for other items.
  final List<String> openSlots;

  /// How many open periods are overdue, and since when (TK6 collapse).
  final int overdueCount;
  final LocalDate? overdueSince;
  final Severity severity;

  /// The next date something is due when nothing is open now.
  final LocalDate? nextDue;

  /// The latest day with a completion or progress.
  final LocalDate? lastDone;

  /// Current and best streak; zero for items that keep none (K6).
  final Streak streak;

  /// Days since the last entry, for as-needed and avoid items (AV1, HB3).
  final int? daysSince;
  @override
  final LocalDate today;
  @override
  final bool archived;

  /// A finished one-off, done or dropped (it moves to the Done filter, DV2).
  final bool done;

  /// A finished one-off that was skipped, cancelled or marked not done
  /// rather than completed (TK1, TK2).
  final bool dropped;

  /// For a chore, where it stands today (CH2); null for other items.
  final ChoreStatus? choreStatus;

  /// Logs naming a day that is no longer on the schedule (FP3): kept, left
  /// out of results, and shown as a quiet note on the item.
  final int unmatchedLogs;

  /// The item's entries, folded. Kept so Today and the next dates reuse it
  /// instead of folding them again (TX9, QS48).
  final EntryLog log;

  /// This view acting on [period]: a Today row for one open period (DV1).
  /// Done, skip and the status line then apply to that period.
  ItemView withCurrent(
    EvaluatedPeriod period, {
    List<String> openSlots = const [],
    int overdueCount = 0,
    LocalDate? overdueSince,
    Severity severity = Severity.none,
  }) => ItemView(
    item: item,
    version: version,
    info: info,
    periods: periods,
    current: period,
    openSlots: openSlots,
    overdueCount: overdueCount,
    overdueSince: overdueSince,
    severity: severity,
    nextDue: nextDue,
    lastDone: lastDone,
    streak: streak,
    daysSince: daysSince,
    today: today,
    archived: archived,
    done: done,
    dropped: dropped,
    choreStatus: choreStatus,
    unmatchedLogs: unmatchedLogs,
    log: log,
  );

  bool get isDue => current != null;
  bool get isOverdue => overdueCount > 0;
  PeriodResult? get result => current?.result;
}

/// Builds the view of [item] from its own entries.
ItemView buildItemView(
  Item item, {
  required Iterable<Entry> entries,
  required LocalDate today,
  Iterable<Pause> pauses = const [],
  Iterable<OccurrenceOverride> overrides = const [],
  UserSettings? settings,
}) {
  final s = settings ?? UserSettings();
  final mine = [
    for (final e in entries)
      if (e.itemId == item.id) e,
  ];
  final version = currentVersion(item, today);
  final info = profileOf(item, version);
  final log = EntryLog(mine);
  final firstStart = item.firstStart;
  final periods = evaluateItem(
    item: item,
    entries: mine,
    today: today,
    from: firstStart,
    to: today,
    settings: s,
    pauses: pauses.toList(),
    overrides: overrides.toList(),
    log: log,
  );

  final open = [
    for (final p in periods)
      if (p.result.state == PeriodState.open) p,
  ];
  final current = open.isEmpty ? null : open.last;
  final overdue = [
    for (final p in open)
      if (p.result.overdue) p,
  ];
  final severity = overdue.isEmpty
      ? Severity.none
      : overdue
            .map((p) => p.result.severity)
            .reduce((a, b) => a.index >= b.index ? a : b);
  final since = overdue
      .map((p) => p.occurrence.dueOn ?? p.occurrence.periodStart)
      .fold<LocalDate?>(null, (a, b) => a == null || b.isBefore(a) ? b : a);

  final openSlots = current == null
      ? const <String>[]
      : openSlotsOf(item, info, current, log);

  final streak = info.trackStreak
      ? streakOf([
          for (final p in periods)
            if (p.result.isClosed) p.result,
        ], version.policy)
      : const Streak(current: 0, best: 0);

  final oneOff = _oneOffOutcome(version, periods);
  final kind = kindOf(version);
  // A limit's yesterday can still be open, waiting for an answer, on a day
  // that has no limit (AV5): what is next is still worth saying.
  final openNow =
      current != null &&
      (kind == HabitKind.build ||
          periods.any((p) => p.occurrence.contains(today)));
  final nextDue = openNow
      ? null
      : _nextDue(item, log.effective, today, pauses, overrides, s);

  // AV1: on something avoided the last time is the last use or slip, never
  // "none today"; with no slip, the count runs from the first day.
  final lastDone = kind == HabitKind.build
      ? lastDoneOn(log.effective)
      : lastDoneOn(log.effective.where(isUse));
  final countFrom = kind == HabitKind.stop && !firstStart.isAfter(today)
      ? lastDone ?? firstStart
      : lastDone;

  return ItemView(
    item: item,
    version: version,
    info: info,
    periods: periods,
    current: current,
    openSlots: openSlots,
    overdueCount: overdue.length,
    overdueSince: since,
    severity: severity,
    nextDue: nextDue,
    lastDone: lastDone,
    streak: streak,
    daysSince: countFrom?.daysUntil(today),
    today: today,
    archived: isArchived(item.events),
    done: oneOff.completed || oneOff.dropped,
    dropped: oneOff.dropped && !oneOff.completed,
    choreStatus: info.profile == Profile.chore
        ? _choreStatus(version, current, nextDue, today, s)
        : null,
    unmatchedLogs: _unmatchedLogs(log, periods, today),
    log: log,
  );
}

/// Whether a one-off was completed, and whether it was dropped. Both are
/// false for an item that is not a one-off.
///
/// DV2: a one-off is finished once completed, or once dropped (a skip, a
/// cancel, or "not done", which a task treats as a skip: TK1, TK2). A
/// pause only hides it for a while (L2a), so it is not dropped.
({bool completed, bool dropped}) _oneOffOutcome(
  ItemVersion version,
  List<EvaluatedPeriod> periods,
) {
  if (version.schedule.rule is! OneTime) {
    return (completed: false, dropped: false);
  }
  return (
    completed: periods.any((p) => p.result.state == PeriodState.completed),
    dropped: periods.any(
      (p) => p.result.state == PeriodState.skipped && !p.result.isSilenced,
    ),
  );
}

/// Where a chore stands today (CH2): ok, then due soon (within the item's
/// [ItemVersion.warnBefore], or the `dueSoonDays` setting), then due, then
/// overdue.
ChoreStatus _choreStatus(
  ItemVersion version,
  EvaluatedPeriod? current,
  LocalDate? nextDue,
  LocalDate today,
  UserSettings s,
) {
  final warn = version.warnBefore ?? s.dueSoonDays;
  if (current != null) {
    return current.result.overdue ? ChoreStatus.overdue : ChoreStatus.due;
  }
  if (nextDue != null && today.daysUntil(nextDue) <= warn) {
    return ChoreStatus.dueSoon;
  }
  return ChoreStatus.ok;
}

/// How many logs name a period that no longer exists (FP3).
int _unmatchedLogs(
  EntryLog log,
  List<EvaluatedPeriod> periods,
  LocalDate today,
) {
  final keys = {for (final p in periods) p.occurrence.key};
  return log.effective
      .where(
        (e) =>
            e.forPeriod != null &&
            !e.forPeriod!.isAfter(today) &&
            !keys.contains(e.forPeriod),
      )
      .length;
}

LocalDate? _nextDue(
  Item item,
  Iterable<Entry> effective,
  LocalDate today,
  Iterable<Pause> pauses,
  Iterable<OccurrenceOverride> overrides,
  UserSettings s,
) {
  final dates = upcomingDates(
    item,
    effective,
    today,
    pauses,
    overrides,
    s,
    count: 1,
  );
  return dates.isEmpty ? null : dates.first;
}

/// The open slots of [p] for an item due several times a day.
List<String> openSlotsOf(
  Item item,
  ProfileInfo info,
  EvaluatedPeriod p,
  EntryLog log,
) {
  final v = item.versions.firstWhere(
    (x) => x.id == p.occurrence.versionId,
    orElse: () => item.versions.first,
  );
  final track = mainTrack(v);
  if (track == null || info.profile == Profile.task) return const [];
  return _openSlots(
    p.occurrence,
    v,
    entriesForOccurrence(log, p.occurrence),
    track,
  );
}

List<String> _openSlots(
  Occurrence o,
  ItemVersion v,
  List<Entry> entries,
  Track track,
) {
  final slots = o.slots;
  final target = o.targetFor(track);
  // The same rule evaluation uses (QS36).
  if (target == null || !splitsBySlot(slots, v.schedule.rule, target)) {
    return const [];
  }
  final defaultId = v.tracks.first.id;
  final n = slots.length;
  if (v.policy.slotEvaluation == SlotEvaluation.perSlot) {
    return [
      for (final slot in slots)
        if (!slotMet(
          entries,
          slot,
          track: track,
          defaultTrackId: defaultId,
          target: target,
          slotCount: n,
        ))
          slot,
    ];
  }
  final share = target.value / n;
  final progress = periodProgress(
    entries,
    trackId: track.id,
    defaultTrackId: defaultId,
    aggregation: target.aggregation,
  );
  final filled = share <= 0 ? n : (progress / share).floor().clamp(0, n);
  return slots.sublist(filled);
}

/// Gives the view of [item] from its own [itemEntries], in place of
/// [buildItemView] with the same day, settings, pauses and overrides: lets
/// the app reuse views of items that did not change (TX9).
typedef ItemViewOf = ItemView Function(Item item, List<Entry> itemEntries);

/// How late a log on [day] was for [view]'s period holding it: 0 when on
/// time or the period has no due date, else the days after it was due.
/// Null when no period holds [day].
int? daysLateOn(ItemView view, LocalDate day) {
  for (final p in view.periods) {
    if (!p.occurrence.contains(day)) continue;
    final due = p.occurrence.dueOn;
    return due == null || !day.isAfter(due) ? 0 : due.daysUntil(day);
  }
  return null;
}
