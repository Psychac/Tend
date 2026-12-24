import 'entry.dart';
import 'evaluate.dart';
import 'item.dart';
import 'lifecycle.dart';
import 'local_date.dart';
import 'measure.dart';
import 'occurrences.dart';
import 'period.dart';
import 'policy.dart';
import 'profile.dart';
import 'schedule.dart';
import 'sentence.dart';
import 'settings.dart';
import 'slots.dart';
import 'streak.dart';
import 'track.dart';
import 'write_target.dart';

// Views (11.1): what the app shows, derived from definitions and entries.
// Pure (Q2): the same inputs give the same views.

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
    this.log,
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

  /// The item's entries, folded (null when made by hand). Kept so Today
  /// can reuse it instead of folding them again (TX9).
  final EntryLog? log;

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
  final firstStart = item.versions
      .map((v) => v.effectiveFrom)
      .reduce((a, b) => a.isBefore(b) ? a : b);
  final periods = evaluateItem(
    item: item,
    entries: mine,
    today: today,
    from: firstStart,
    to: today,
    settings: s,
    pauses: pauses.toList(),
    overrides: overrides.toList(),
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
      : _openSlotsOf(item, info, current, log);

  final streak = info.trackStreak
      ? streakOf([
          for (final p in periods)
            if (p.result.isClosed) p.result,
        ], version.policy)
      : const Streak(current: 0, best: 0);

  final oneOff = _oneOffOutcome(version, periods);
  final nextDue = current != null
      ? null
      : _nextDue(item, log.effective, today, pauses, overrides, s);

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
    lastDone: _lastDone(log.effective),
    streak: streak,
    daysSince: daysSinceLast(log.effective, today),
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
      (p) =>
          p.result.state == PeriodState.skipped &&
          p.result.skipReason != SkipReason.pause &&
          p.result.skipReason != SkipReason.archived,
    ),
  );
}

/// Where a chore stands today (CH2): ok, then due soon (within the item's
/// `warnBefore`, or the `dueSoonDays` setting), then due, then overdue.
ChoreStatus _choreStatus(
  ItemVersion version,
  EvaluatedPeriod? current,
  LocalDate? nextDue,
  LocalDate today,
  UserSettings s,
) {
  final warn = switch (version.extra?['warnBefore']) {
    final int n when n >= 0 => n,
    _ => s.dueSoonDays,
  };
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

LocalDate? _lastDone(Iterable<Entry> effective) {
  LocalDate? last;
  for (final e in effective) {
    final counts =
        (e.op == EntryOp.complete && e.subItemId == null) ||
        ((e.op == EntryOp.add || e.op == EntryOp.set) && (e.amount ?? 0) > 0);
    if (counts && (last == null || e.occurredOn.isAfter(last))) {
      last = e.occurredOn;
    }
  }
  return last;
}

/// The open slots of [p] for an item due several times a day.
List<String> _openSlotsOf(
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
  final target = o.targets[track.id] ?? track.target;
  if (slots.length < 2 || target == null || !allowsManySlots(v.schedule.rule)) {
    return const [];
  }
  final defaultId = v.tracks.first.id;
  final n = slots.length;
  final share = target.value / n;
  if (v.policy.slotEvaluation == SlotEvaluation.perSlot) {
    return [
      for (final slot in slots)
        if (!_slotMet(entries, slot, track, defaultId, share, target)) slot,
    ];
  }
  final progress = periodProgress(
    entries,
    trackId: track.id,
    defaultTrackId: defaultId,
    aggregation: target.aggregation,
  );
  final filled = share <= 0 ? n : (progress / share).floor().clamp(0, n);
  return slots.sublist(filled);
}

bool _slotMet(
  List<Entry> entries,
  String slot,
  Track track,
  String defaultId,
  num share,
  Target target,
) {
  final inSlot = entries.where((e) => e.slot == slot).toList();
  if (hasComplete(inSlot, trackId: track.id)) return true;
  return periodProgress(
        inSlot,
        trackId: track.id,
        defaultTrackId: defaultId,
        aggregation: target.aggregation,
      ) >=
      share;
}

LocalDate? _nextDue(
  Item item,
  Iterable<Entry> effective,
  LocalDate today,
  Iterable<Pause> pauses,
  Iterable<OccurrenceOverride> overrides,
  UserSettings s,
) {
  final dates = _upcoming(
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

/// The next [count] dates after [today] something is due (DV2), from the
/// same occurrences evaluation uses: the week start history, overrides and
/// the chore chain (F12). A date inside a pause is left out, and an
/// open-ended pause means nothing is due (F20). A chore is projected ahead
/// as if each time is done on its due day.
List<LocalDate> _upcoming(
  Item item,
  Iterable<Entry> effective,
  LocalDate today,
  Iterable<Pause> pauses,
  Iterable<OccurrenceOverride> overrides,
  UserSettings s, {
  required int count,
}) {
  final mine = [
    for (final p in pauses)
      if (p.itemId == null || p.itemId == item.id) p,
  ];
  if (mine.any((p) => p.to == null && !p.from.isAfter(today))) return const [];
  bool paused(LocalDate d) => mine.any((p) => p.covers(d));

  final completions = chainDates(effective);
  final firstStart = item.versions
      .map((v) => v.effectiveFrom)
      .reduce((a, b) => a.isBefore(b) ? a : b);
  final out = <LocalDate>[];
  for (final horizon in const [120, 800, 4000]) {
    final projected = [...completions];
    final to = today.addDays(horizon);
    // Each pass adds one projected completion for an open-ended chore period.
    for (var pass = 0; pass <= count; pass++) {
      final os = occurrences(
        itemId: item.id,
        versions: item.versions,
        from: firstStart,
        to: to,
        overrides: overrides.toList(),
        completions: projected,
        weeks: s.weekGrid,
      );
      out
        ..clear()
        ..addAll([
          for (final o in os)
            if (o.periodStart.isAfter(today) && !paused(displayDate(o)))
              displayDate(o),
        ]);
      final last = os.isEmpty ? null : os.last;
      if (out.length >= count || last == null || last.periodEnd != null) break;
      final due = last.dueOn ?? last.periodStart;
      if (projected.contains(due)) break;
      projected
        ..add(due)
        ..sort();
    }
    if (out.length >= count) break;
  }
  return out.take(count).toList();
}

/// The next [count] dates something is due: the current one first when open
/// (UX 3.2).
List<LocalDate> nextDates(
  ItemView view, {
  int count = 5,
  Iterable<Entry> entries = const [],
  Iterable<Pause> pauses = const [],
  Iterable<OccurrenceOverride> overrides = const [],
  UserSettings? settings,
}) {
  final current = view.current;
  final log = EntryLog([
    for (final e in entries)
      if (e.itemId == view.item.id) e,
  ]);
  final ahead = _upcoming(
    view.item,
    log.effective,
    view.today,
    pauses,
    overrides,
    settings ?? UserSettings(),
    count: count,
  );
  return [
    if (current != null) displayDate(current.occurrence),
    for (final d in ahead)
      if (current == null || d != displayDate(current.occurrence)) d,
  ].take(count).toList();
}

// ---------------------------------------------------------------------------
// Today (DV1)

/// One row on Today: an item, or one open slot of an item due several times
/// a day. Overdue occurrences of one item collapse into one row (TK6).
class TodayRow {
  const TodayRow({
    required this.view,
    required this.group,
    this.slot,
    required this.overdueCount,
    this.overdueSince,
    required this.severity,
    this.doneEntry,
  });

  final ItemView view;
  final TodayGroup group;

  /// For a row of something already done today (DV1a): the entry a tap on
  /// it undoes, the latest that counts. Null for a row still to do.
  final Entry? doneEntry;

  /// Whether this row is something already done today (DV1a).
  bool get isDone => doneEntry != null;

  /// The slot this row is for; null for an item with one window a day.
  final String? slot;
  final int overdueCount;
  final LocalDate? overdueSince;
  final Severity severity;

  bool get isOverdue => group == TodayGroup.overdue;

  /// Unique among Today's rows: an item can have a row per open period and
  /// per slot.
  String get key {
    final o = view.current?.occurrence.key.toIso() ?? '';
    return '${view.item.id}|$o|${slot ?? ''}${isDone ? '|done' : ''}';
  }
}

/// Whether a one-off has reached the day it should appear (DV1): from its
/// start date, or [leadDays] before its due date.
bool _oneOffVisible(ItemView v, int leadDays) {
  final rule = v.version.schedule.rule;
  if (rule is! OneTime || rule.dueOn == null) return true;
  final showFrom = v.version.schedule.startOn ?? rule.dueOn!.addDays(-leadDays);
  return !v.today.isBefore(showFrom);
}

/// Everything due now: overdue first (by severity, then oldest), then
/// Morning, Afternoon, Evening and Anytime. An empty list means "All done for
/// today" (DV1).
///
/// With [includeDoneToday], things done today with nothing left open also
/// come back, as done rows in their part of the day, so Today can show them
/// filled and fold a finished group (DV1a).
List<TodayRow> buildToday(
  Iterable<Item> items, {
  required Iterable<Entry> entries,
  required LocalDate today,
  Iterable<Pause> pauses = const [],
  Iterable<OccurrenceOverride> overrides = const [],
  UserSettings? settings,
  bool includeDoneToday = false,
  ItemViewOf? viewOf,
}) {
  final s = settings ?? UserSettings();
  final byItem = <String, List<Entry>>{};
  for (final e in entries) {
    byItem.putIfAbsent(e.itemId, () => []).add(e);
  }
  final rows = <TodayRow>[];
  for (final item in items) {
    if (item.versions.isEmpty || isArchived(item.events)) continue;
    final itemEntries = byItem[item.id] ?? const <Entry>[];
    final v =
        viewOf?.call(item, itemEntries) ??
        buildItemView(
          item,
          entries: itemEntries,
          today: today,
          pauses: pauses,
          overrides: overrides,
          settings: s,
        );
    // The view's own fold when it has one (TX9); built here only for a view
    // made by hand, and only when a row needs it.
    EntryLog logOf() => v.log ?? EntryLog(itemEntries);
    if (!v.isDue || !_oneOffVisible(v, s.oneOffLeadDays)) {
      if (includeDoneToday) {
        final done = _doneRow(v, logOf(), today, s);
        if (done != null) rows.add(done);
      }
      continue;
    }
    rows.addAll(_dueRows(item, v, logOf(), today, s));
  }
  return rows..sort(_todayOrder(today, s));
}

/// The done row for something done today with nothing left open (DV1a), in
/// the part of the day it was done for; null if nothing was done today.
TodayRow? _doneRow(ItemView v, EntryLog log, LocalDate today, UserSettings s) {
  final done = _doneToday(log, today);
  if (done == null) return null;
  final slots = v.version.schedule.slots;
  final slot =
      done.slot ?? _firstSlot(v) ?? (slots.isEmpty ? null : slots.first);
  return TodayRow(
    view: v,
    group: groupOfSlot(slot, s),
    overdueCount: 0,
    severity: Severity.none,
    doneEntry: done,
  );
}

/// The rows of an item that is due now.
///
/// DV1: a row per open period. TK6: when a miss only goes overdue (a task,
/// a chore, or onMiss: overdue), all of the item is one row, and its Done
/// goes to the oldest overdue period. A habit's period still open in its
/// grace days keeps its own row next to the current one.
List<TodayRow> _dueRows(
  Item item,
  ItemView v,
  EntryLog log,
  LocalDate today,
  UserSettings s,
) {
  final open = [
    for (final p in v.periods)
      if (p.result.state == PeriodState.open) p,
  ];
  final overdue = [
    for (final p in open)
      if (p.result.overdue) p,
  ];
  final collapse = v.info.onMiss == OnMiss.overdue;
  if (overdue.isNotEmpty && collapse) {
    return [_collapsedOverdueRow(v, overdue.first)];
  }
  return [
    for (final p in overdue) _overdueRow(item, v, p, log),
    for (final p in open)
      if (!p.result.overdue) ..._openRows(item, v, p, log, today, s),
  ];
}

/// One row for all of an item's overdue periods, acting on [oldest] (TK6).
TodayRow _collapsedOverdueRow(ItemView v, EvaluatedPeriod oldest) => TodayRow(
  view: v.withCurrent(
    oldest,
    overdueCount: v.overdueCount,
    overdueSince: v.overdueSince,
    severity: v.severity,
  ),
  group: TodayGroup.overdue,
  overdueCount: v.overdueCount,
  overdueSince: v.overdueSince,
  severity: v.severity,
);

/// A row for one overdue period [p] of an item whose periods do not
/// collapse.
TodayRow _overdueRow(Item item, ItemView v, EvaluatedPeriod p, EntryLog log) {
  final since = p.occurrence.dueOn ?? p.occurrence.periodStart;
  return TodayRow(
    view: v.withCurrent(
      p,
      openSlots: _openSlotsOf(item, v.info, p, log),
      overdueCount: 1,
      overdueSince: since,
      severity: p.result.severity,
    ),
    group: TodayGroup.overdue,
    overdueCount: 1,
    overdueSince: since,
    severity: p.result.severity,
  );
}

/// The rows for one open period [p] that is not overdue: a row per open
/// slot, or one row in its part of the day.
List<TodayRow> _openRows(
  Item item,
  ItemView v,
  EvaluatedPeriod p,
  EntryLog log,
  LocalDate today,
  UserSettings s,
) {
  final end = p.occurrence.periodEnd;
  if (end != null && end.isBefore(today)) {
    // Ended, but still open in its grace days: last chance to log it.
    final since = p.occurrence.dueOn ?? end;
    return [
      TodayRow(
        view: v.withCurrent(
          p,
          openSlots: _openSlotsOf(item, v.info, p, log),
          overdueCount: 1,
          overdueSince: since,
        ),
        group: TodayGroup.overdue,
        overdueCount: 1,
        overdueSince: since,
        severity: Severity.none,
      ),
    ];
  }
  final pv = v.withCurrent(p, openSlots: _openSlotsOf(item, v.info, p, log));
  final slots = pv.openSlots.isEmpty
      ? [if (p.occurrence.slots.isNotEmpty) p.occurrence.slots.first]
      : pv.openSlots;
  if (slots.isEmpty) {
    return [
      TodayRow(
        view: pv,
        group: TodayGroup.anytime,
        overdueCount: 0,
        severity: Severity.none,
      ),
    ];
  }
  return [
    for (final slot in slots)
      TodayRow(
        view: pv,
        group: groupOfSlot(slot, s),
        slot: pv.openSlots.isEmpty ? null : slot,
        overdueCount: 0,
        severity: Severity.none,
      ),
  ];
}

/// Today's order (DV1): by group; overdue rows by severity, then oldest;
/// then by time of day, then by name.
int Function(TodayRow, TodayRow) _todayOrder(LocalDate today, UserSettings s) =>
    (a, b) {
      final g = a.group.index.compareTo(b.group.index);
      if (g != 0) return g;
      if (a.isOverdue) {
        final sev = b.severity.index.compareTo(a.severity.index);
        if (sev != 0) return sev;
        final since = (a.overdueSince ?? today).compareTo(
          b.overdueSince ?? today,
        );
        if (since != 0) return since;
      }
      final t = _rowClock(a, s).compareTo(_rowClock(b, s));
      if (t != 0) return t;
      return a.view.item.name.toLowerCase().compareTo(
        b.view.item.name.toLowerCase(),
      );
    };

/// The clock time a row sorts by: its slot's, or '' for an anytime row.
String _rowClock(TodayRow r, UserSettings s) {
  final slot = r.slot ?? _firstSlot(r.view);
  return slot == null ? '' : slotClock(slot, s);
}

/// The latest entry that counts and marks the item done or adds to it, with
/// [today] as its tracking date (DV1a); null if there is none. Undoing it is
/// what "tap to undo" on a done item does.
Entry? doneTodayEntry(Iterable<Entry> itemEntries, LocalDate today) =>
    _doneToday(EntryLog(itemEntries), today);

Entry? _doneToday(EntryLog log, LocalDate today) {
  Entry? last;
  for (final e in log.effective) {
    final doing =
        e.op == EntryOp.complete || e.op == EntryOp.add || e.op == EntryOp.set;
    if (doing && e.occurredOn == today) last = e;
  }
  return last;
}

String? _firstSlot(ItemView v) {
  final slots = v.current?.occurrence.slots ?? const <String>[];
  return slots.isEmpty ? null : slots.first;
}

// ---------------------------------------------------------------------------
// Everything (UX 3.2)

/// All active items by next due. Due-now items come first, then upcoming
/// ones; items with no schedule go last by most recent log. Finished one-offs
/// are left out: ask for them with [done].
List<ItemView> buildEverything(
  Iterable<Item> items, {
  required Iterable<Entry> entries,
  required LocalDate today,
  Iterable<Pause> pauses = const [],
  Iterable<OccurrenceOverride> overrides = const [],
  UserSettings? settings,
  bool done = false,
  ItemViewOf? viewOf,
}) {
  final byItem = <String, List<Entry>>{};
  for (final e in entries) {
    byItem.putIfAbsent(e.itemId, () => []).add(e);
  }
  final views = [
    for (final item in items)
      if (item.versions.isNotEmpty && !isArchived(item.events))
        viewOf?.call(item, byItem[item.id] ?? const <Entry>[]) ??
            buildItemView(
              item,
              entries: byItem[item.id] ?? const [],
              today: today,
              pauses: pauses,
              overrides: overrides,
              settings: settings,
            ),
  ].where((v) => v.done == done).toList();

  // Overdue items sort by their oldest overdue date (F20).
  LocalDate? due(ItemView v) => v.isOverdue
      ? v.overdueSince
      : v.current == null
      ? v.nextDue
      : displayDate(v.current!.occurrence);
  bool none(ItemView v) => v.version.schedule.rule is AsNeeded;

  views.sort((a, b) {
    if (none(a) != none(b)) return none(a) ? 1 : -1;
    if (none(a)) {
      final al = a.lastDone, bl = b.lastDone;
      if (al == null && bl == null) return a.item.name.compareTo(b.item.name);
      if (al == null) return 1;
      if (bl == null) return -1;
      return bl.compareTo(al);
    }
    final ad = due(a), bd = due(b);
    if (ad == null && bd == null) return a.item.name.compareTo(b.item.name);
    if (ad == null) return 1;
    if (bd == null) return -1;
    final c = ad.compareTo(bd);
    return c != 0 ? c : a.item.name.compareTo(b.item.name);
  });
  return views;
}

// ---------------------------------------------------------------------------
// Status line (UX 3.5, DV3)

String _num(num n) => n == n.roundToDouble() ? n.toInt().toString() : '$n';

/// The sentence for a schedule that also reads the target: "3 times a week".
String versionSentence(ItemVersion v) {
  final rule = v.schedule.rule;
  final track = mainTrack(v);
  final base = rule is PeriodQuota && track?.target != null
      ? quotaSentence(rule.period, track!.target!.value)
      : scheduleSentence(v.schedule);
  return base;
}

String _periodWord(Occurrence? o) {
  final days = o?.lengthDays;
  if (days == 1) return 'today';
  if (days != null && days >= 28) return 'this month';
  if (days != null && days >= 7) return 'this week';
  return 'this time';
}

String _amountText(Track t, num value) =>
    t.measurement.type == MeasureType.duration
    ? _num((value / 60).round())
    : _num(value);

String _unitText(Track t) => switch (t.measurement.type) {
  MeasureType.duration => 'min',
  _ => t.measurement.unit ?? '',
};

/// The one plain status line under an item's name. A row for one slot of a
/// several-times-a-day item starts with that slot ("Evening · Streak 4").
String statusLine(ItemView v, {String? slot}) {
  final line = _statusLine(v);
  return slot == null ? line : '${slotLabel(slot)} · $line';
}

String _statusLine(ItemView v) {
  final rule = v.version.schedule.rule;
  final policy = v.version.policy;
  final cur = v.current;
  final track = mainTrack(v.version);
  final target = cur == null || track == null
      ? track?.target
      : cur.occurrence.targets[track.id] ?? track.target;

  if (v.dropped) return 'Skipped';

  if (v.isOverdue) {
    final since = formatDate(v.overdueSince!, v.today);
    return v.overdueCount > 1
        ? 'Overdue ×${v.overdueCount}, since $since'
        : 'Overdue, was due $since';
  }

  if (rule is AsNeeded) {
    return v.lastDone == null
        ? 'Not logged yet'
        : 'Last: ${daysAgo(v.lastDone!, v.today)}';
  }

  if (policy.behaviour == Behaviour.avoidLimit && target != null) {
    final used = cur?.result.progress ?? 0;
    if (target.value == 0) {
      return v.daysSince == null
          ? 'No slips logged'
          : '${v.daysSince} days since the last slip';
    }
    final left = target.value - used;
    return left >= 0 ? '${_num(left)} left' : 'Over by ${_num(-left)}';
  }

  if (policy.behaviour == Behaviour.avoidCounter) {
    return v.lastDone == null
        ? 'Not logged yet'
        : 'Last: ${daysAgo(v.lastDone!, v.today)}';
  }

  if (rule is PeriodQuota && track != null && target != null) {
    final done = cur?.result.progress ?? _latestProgress(v);
    final per = rule.period == QuotaPeriod.week ? 'week' : 'month';
    return '${_num(done)} of ${_num(target.value)} this $per';
  }

  final counted =
      track != null &&
      target != null &&
      track.measurement.type != MeasureType.boolean &&
      track.measurement.type != MeasureType.rating &&
      cur != null;
  if (counted) {
    final unit = _unitText(track);
    final text =
        '${_amountText(track, cur.result.progress)} of '
        '${_amountText(track, target.value)}'
        '${unit.isEmpty ? '' : ' $unit'} ${_periodWord(cur.occurrence)}';
    return text;
  }

  // CH2: a chore says when it is coming up, then when it was last done.
  final last = v.lastDone == null
      ? ''
      : ' · last done ${formatDate(v.lastDone!, v.today)}';
  if (v.choreStatus == ChoreStatus.due) return 'Due today$last';
  if (v.choreStatus == ChoreStatus.dueSoon && v.nextDue != null) {
    return 'Due soon, ${formatDate(v.nextDue!, v.today)}$last';
  }

  if (v.info.trackStreak) {
    final st = v.streak;
    if (st.current == 0 && st.best == 0) return 'Start your streak';
    return 'Streak ${st.current} · best ${st.best}';
  }

  final next = cur == null ? v.nextDue : displayDate(cur.occurrence);
  final nextText = next == null ? '' : 'Next: ${formatDate(next, v.today)}';
  final lastText = v.lastDone == null
      ? ''
      : 'last done ${formatDate(v.lastDone!, v.today)}';
  return [nextText, lastText].where((e) => e.isNotEmpty).join(' · ');
}

num _latestProgress(ItemView v) =>
    v.periods.isEmpty ? 0 : v.periods.last.result.progress;

/// Gives the view of [item] from its own [itemEntries], in place of
/// [buildItemView] with the same day, settings, pauses and overrides: lets
/// the app reuse views of items that did not change (TX9).
typedef ItemViewOf = ItemView Function(Item item, List<Entry> itemEntries);
