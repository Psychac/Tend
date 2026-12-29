import 'entry.dart';
import 'evaluate.dart';
import 'item.dart';
import 'item_view.dart';
import 'lifecycle.dart';
import 'limits.dart';
import 'local_date.dart';
import 'measure.dart';
import 'names.dart';
import 'period.dart';
import 'policy.dart';
import 'schedule.dart';
import 'settings.dart';
import 'slots.dart';

// Today (DV1): the rows of the Today screen.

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

  /// Whether this is a limit or something to stop (AV7): there to look at and
  /// log on, not something left to do.
  bool get isWatched => group == TodayGroup.watched;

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
/// Morning, Afternoon, Evening and Anytime. Nothing left to do means "All
/// done for today" (DV1). Limits and things to stop come last (AV7).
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
  final byItem = entriesByItem(entries);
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
    if (kindOf(v.version) != HabitKind.build) {
      // AV7: one row all day, for the period today is in.
      final now = periodNow(v);
      if (now != null && !now.result.isSilenced) rows.add(_watchedRow(v, now));
      continue;
    }
    if (!v.isDue || !_oneOffVisible(v, s.oneOffLeadDays)) {
      if (includeDoneToday) {
        final done = _doneRow(v, v.log, today, s);
        if (done != null) rows.add(done);
      }
      continue;
    }
    rows.addAll(_dueRows(item, v, v.log, today, s));
  }
  return rows..sort(_todayOrder(today, s));
}

/// The row of a limit or something to stop (AV7), acting on [now].
TodayRow _watchedRow(ItemView v, EvaluatedPeriod now) => TodayRow(
  view: v.withCurrent(now),
  group: TodayGroup.watched,
  overdueCount: 0,
  severity: Severity.none,
);

/// The done row for something done today with nothing left open (DV1a), in
/// the part of the day it was done for; null if nothing was done today.
TodayRow? _doneRow(ItemView v, EntryLog log, LocalDate today, UserSettings s) {
  final done = _doneToday(log, today);
  if (done == null) return null;
  final slots = v.shownOccurrence?.slots ?? v.version.schedule.slots;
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
      openSlots: openSlotsOf(item, v.info, p, log),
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
          openSlots: openSlotsOf(item, v.info, p, log),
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
  final pv = v.withCurrent(p, openSlots: openSlotsOf(item, v.info, p, log));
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
      return compareNames(a.view.item.name, b.view.item.name);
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
    if (countsAsDone(e) && e.occurredOn == today) last = e;
  }
  return last;
}

String? _firstSlot(ItemView v) {
  final slots = v.current?.occurrence.slots ?? const <String>[];
  return slots.isEmpty ? null : slots.first;
}
