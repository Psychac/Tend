import '../local_date.dart';
import 'entry.dart';
import 'evaluate.dart';
import 'item.dart';
import 'measure.dart';
import 'occurrences.dart';
import 'policy.dart';
import 'schedule.dart';
import 'sentence.dart';
import 'settings.dart';
import 'slots.dart';
import 'track.dart';

// Views (11.1): what the app shows, derived from definitions and entries.
// Pure (Q2): the same inputs give the same views.

/// The first required track that has a target: the one the status line and
/// the quick actions are about.
Track? mainTrack(ItemVersion v) {
  for (final t in v.tracks) {
    if (t.required && t.target != null) return t;
  }
  return null;
}

/// The version to show now: the one in effect today, or the first if the item
/// has not started yet (V2).
ItemVersion currentVersion(Item item, LocalDate today) =>
    versionInEffect(item.versions, today) ??
    (item.versions.toList()
          ..sort((a, b) => a.effectiveFrom.compareTo(b.effectiveFrom)))
        .first;

/// Everything the app shows about one item right now.
class ItemView {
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
  });

  final Item item;
  final ItemVersion version;
  final ProfileInfo info;

  /// Every period from the item's start to today, oldest first.
  final List<EvaluatedPeriod> periods;

  /// The open period the person can act on, or null if nothing is due now.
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
  final LocalDate today;
  final bool archived;

  /// A finished one-off (it moves to the Done filter).
  final bool done;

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

  var openSlots = const <String>[];
  final track = mainTrack(version);
  if (current != null && track != null && info.profile != Profile.task) {
    openSlots = _openSlots(
      current.occurrence,
      version,
      entriesForOccurrence(log, current.occurrence),
      track,
    );
  }

  final streak = info.trackStreak
      ? streakOf([
          for (final p in periods)
            if (p.result.isClosed) p.result,
        ], version.policy)
      : const Streak(current: 0, best: 0);

  final lastDone = _lastDone(log.effective);
  final isOneOff = version.schedule.rule is OneTime;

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
    nextDue: current != null
        ? null
        : _nextDue(item, log.effective, today, pauses, overrides, s),
    lastDone: lastDone,
    streak: streak,
    daysSince: daysSinceLast(log.effective, today),
    today: today,
    archived: isArchived(item.events),
    done:
        isOneOff && periods.any((p) => p.result.state == PeriodState.completed),
  );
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

/// The date shown for an occurrence: a one-off's due date, otherwise the day
/// its period starts.
LocalDate displayDate(Occurrence o) =>
    o.dueOn != null && o.periodEnd == o.dueOn ? o.dueOn! : o.periodStart;

LocalDate? _nextDue(
  Item item,
  Iterable<Entry> effective,
  LocalDate today,
  Iterable<Pause> pauses,
  Iterable<OccurrenceOverride> overrides,
  UserSettings s,
) {
  final completions = _chain(effective);
  for (final horizon in const [120, 800, 4000]) {
    final os = occurrences(
      itemId: item.id,
      versions: item.versions,
      from: today.addDays(1),
      to: today.addDays(horizon),
      overrides: overrides.toList(),
      completions: completions,
      weekStart: s.weekStart,
    );
    for (final o in os) {
      if (o.periodStart.isAfter(today)) return displayDate(o);
    }
  }
  return null;
}

List<LocalDate> _chain(Iterable<Entry> effective) => ({
  for (final e in effective)
    if ((e.op == EntryOp.complete && e.subItemId == null) ||
        e.op == EntryOp.skip)
      e.occurredOn,
}.toList()..sort());

/// The next [count] dates something is due: the current one first when open
/// (UX 3.2).
List<LocalDate> nextDates(ItemView view, {int count = 5}) {
  final dates = <LocalDate>[];
  if (view.current != null) dates.add(displayDate(view.current!.occurrence));
  final from = view.today.addDays(1);
  for (final horizon in const [120, 800, 4000]) {
    final os = occurrences(
      itemId: view.item.id,
      versions: view.item.versions,
      from: from,
      to: view.today.addDays(horizon),
    );
    dates
      ..clear()
      ..addAll([
        if (view.current != null) displayDate(view.current!.occurrence),
        for (final o in os)
          if (o.periodStart.isAfter(view.today)) displayDate(o),
      ]);
    if (dates.length >= count) break;
  }
  return dates.take(count).toList();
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
  });

  final ItemView view;
  final TodayGroup group;

  /// The slot this row is for; null for an item with one window a day.
  final String? slot;
  final int overdueCount;
  final LocalDate? overdueSince;
  final Severity severity;

  bool get isOverdue => group == TodayGroup.overdue;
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
List<TodayRow> buildToday(
  Iterable<Item> items, {
  required Iterable<Entry> entries,
  required LocalDate today,
  Iterable<Pause> pauses = const [],
  Iterable<OccurrenceOverride> overrides = const [],
  UserSettings? settings,
}) {
  final s = settings ?? UserSettings();
  final byItem = <String, List<Entry>>{};
  for (final e in entries) {
    byItem.putIfAbsent(e.itemId, () => []).add(e);
  }
  final rows = <TodayRow>[];
  for (final item in items) {
    if (item.versions.isEmpty || isArchived(item.events)) continue;
    final v = buildItemView(
      item,
      entries: byItem[item.id] ?? const [],
      today: today,
      pauses: pauses,
      overrides: overrides,
      settings: s,
    );
    if (!v.isDue || !_oneOffVisible(v, s.oneOffLeadDays)) continue;

    if (v.isOverdue) {
      rows.add(
        TodayRow(
          view: v,
          group: TodayGroup.overdue,
          overdueCount: v.overdueCount,
          overdueSince: v.overdueSince,
          severity: v.severity,
        ),
      );
      continue;
    }
    final slots = v.openSlots.isEmpty
        ? [
            if (v.current!.occurrence.slots.isNotEmpty)
              v.current!.occurrence.slots.first,
          ]
        : v.openSlots;
    if (slots.isEmpty) {
      rows.add(
        TodayRow(
          view: v,
          group: TodayGroup.anytime,
          overdueCount: 0,
          severity: Severity.none,
        ),
      );
    } else {
      for (final slot in slots) {
        rows.add(
          TodayRow(
            view: v,
            group: groupOfSlot(slot),
            slot: v.openSlots.isEmpty ? null : slot,
            overdueCount: 0,
            severity: Severity.none,
          ),
        );
      }
    }
  }

  String clock(TodayRow r) {
    final slot = r.slot ?? _firstSlot(r.view);
    return slot == null ? '' : slotClock(slot);
  }

  rows.sort((a, b) {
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
    final t = clock(a).compareTo(clock(b));
    if (t != 0) return t;
    return a.view.item.name.toLowerCase().compareTo(
      b.view.item.name.toLowerCase(),
    );
  });
  return rows;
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
}) {
  final byItem = <String, List<Entry>>{};
  for (final e in entries) {
    byItem.putIfAbsent(e.itemId, () => []).add(e);
  }
  final views = [
    for (final item in items)
      if (item.versions.isNotEmpty && !isArchived(item.events))
        buildItemView(
          item,
          entries: byItem[item.id] ?? const [],
          today: today,
          pauses: pauses,
          overrides: overrides,
          settings: settings,
        ),
  ].where((v) => v.done == done).toList();

  LocalDate? due(ItemView v) =>
      v.current == null ? v.nextDue : displayDate(v.current!.occurrence);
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
