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
import 'track.dart';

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
        rows.addAll(_doneRows(v, v.log, today, s));
      }
      continue;
    }
    rows.addAll(_dueRows(item, v, v.log, today, s, withDone: includeDoneToday));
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

/// The done rows for something done today with nothing left open (DV1a): one
/// in the part of the day it was done for, or one for each time of day when
/// it has several and each was ticked. Empty if nothing was done today.
List<TodayRow> _doneRows(
  ItemView v,
  EntryLog log,
  LocalDate today,
  UserSettings s,
) {
  final done = _doneToday(log, today);
  if (done == null) return const [];
  final slots = v.shownOccurrence?.slots ?? v.version.schedule.slots;
  if (slots.length > 1) {
    final each = _metSlotRows(v, slots, log, today, s);
    if (each.length == slots.length) return each;
  }
  final slot =
      done.slot ?? _firstSlot(v) ?? (slots.isEmpty ? null : slots.first);
  return [_doneRow(v, done, groupOfSlot(slot, s))];
}

TodayRow _doneRow(ItemView v, Entry done, TodayGroup group, {String? slot}) =>
    TodayRow(
      view: v,
      group: group,
      slot: slot,
      overdueCount: 0,
      severity: Severity.none,
      doneEntry: done,
    );

/// A done row for each of [slots] ticked today, so a tick stays where it was
/// made and can be taken back there.
List<TodayRow> _metSlotRows(
  ItemView v,
  Iterable<String> slots,
  EntryLog log,
  LocalDate today,
  UserSettings s,
) => [
  for (final slot in slots)
    if (_doneToday(log, today, slot: slot) case final done?)
      _doneRow(v, done, groupOfSlot(slot, s), slot: slot),
];

/// Whether [v] is done one time at a time over a week or a month ("3 times a
/// week"): a time done today is all of it that today can ask for.
bool _onceADay(ItemView v) =>
    v.version.schedule.rule is PeriodQuota &&
    switch (mainTrack(v.version)) {
      final t? =>
        t.measurement.type == MeasureType.count && t.measurement.unit == null,
      null => true,
    };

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
  UserSettings s, {
  required bool withDone,
}) {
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
      if (!p.result.overdue)
        ..._openRows(item, v, p, log, today, s, withDone: withDone),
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
  UserSettings s, {
  required bool withDone,
}) {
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
  if (withDone && _onceADay(v)) {
    final done = _doneToday(log, today);
    if (done != null) {
      return [_doneRow(pv, done, groupOfSlot(slots.firstOrNull, s))];
    }
  }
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
    if (withDone && pv.openSlots.isNotEmpty)
      ..._metSlotRows(
        pv,
        p.occurrence.slots.where((slot) => !pv.openSlots.contains(slot)),
        log,
        today,
        s,
      ),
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

Entry? _doneToday(EntryLog log, LocalDate today, {String? slot}) {
  Entry? last;
  for (final e in log.effective) {
    if (!countsAsDone(e) || e.occurredOn != today) continue;
    if (slot == null || e.slot == slot) last = e;
  }
  return last;
}

String? _firstSlot(ItemView v) {
  final slots = v.current?.occurrence.slots ?? const <String>[];
  return slots.isEmpty ? null : slots.first;
}

/// Where a row sits on the Today screen (DV1b): what is for now, what comes
/// later today, what has days to spare, and what is only watched.
enum TodaySection { now, later, anyDay, watched }

/// How long before its time something set for a clock time is for now.
const _nowFromMinutes = 60;

/// The section of [row] when the clock reads [minutes] after midnight of its
/// day, past 1440 after midnight while the day goes on (DV1b).
TodaySection sectionOf(TodayRow row, int minutes, [UserSettings? settings]) {
  if (row.isWatched) return TodaySection.watched;
  if (row.isOverdue) return TodaySection.now;
  if (_hasDaysToSpare(row)) return TodaySection.anyDay;
  final s = settings ?? UserSettings();
  final slot =
      row.slot ??
      row.doneEntry?.slot ??
      row.view.shownOccurrence?.slots.firstOrNull;
  return slotHasCome(slot, minutes, s) ? TodaySection.now : TodaySection.later;
}

/// Whether the time of day [slot] has come when the clock reads [minutes]
/// after midnight (DV1b). With no slot it always has.
bool slotHasCome(String? slot, int minutes, UserSettings s) {
  final from = switch (slot) {
    null || 'morning' => 0,
    'afternoon' => s.afternoonStartHour * 60,
    'evening' => s.eveningStartHour * 60,
    _ when isTimeSlot(slot) => minutesOfClock(slot) - _nowFromMinutes,
    _ => 0,
  };
  return minutes >= from;
}

/// The last day [row]'s thing can be done without being late, when that is
/// after today; null when it ends today or has no end.
LocalDate? spareUntil(TodayRow row) => spareUntilOf(row.view);

/// [spareUntil], for what [v] is showing now.
LocalDate? spareUntilOf(ItemView v) {
  final o = v.shownOccurrence;
  if (o == null) return null;
  final rule = v.version.schedule.rule;
  final last = switch (rule) {
    PeriodQuota() => o.periodEnd,
    OneTime() => o.dueOn,
    _ => null,
  };
  return last != null && last.isAfter(v.today) ? last : null;
}

/// Whether today can pass without [row]'s thing being late: a one-off due on
/// a later day, or "3 times a week" with more days left than times.
bool _hasDaysToSpare(TodayRow row) =>
    // Counted as it was before today's, so that a tick does not move the row.
    hasDaysToSpare(row.view, leaveOut: row.isDone ? 1 : 0);

/// Whether today can pass without [v] being late (DV1b), with [leaveOut] of
/// the times done not counted.
bool hasDaysToSpare(ItemView v, {int leaveOut = 0}) {
  final last = spareUntilOf(v);
  if (last == null) return false;
  if (!_onceADay(v)) return true;
  final o = v.shownOccurrence!;
  final track = mainTrack(v.version);
  final target = track == null ? 1 : o.targetFor(track)?.value ?? 1;
  final p = v.periods.where((p) => p.occurrence.key == o.key).lastOrNull;
  final before = (p?.result.progress ?? 0) - leaveOut;
  return target - before < v.today.daysUntil(last) + 1;
}
