import 'chore_chain.dart';
import 'entry.dart';
import 'item.dart';
import 'limits.dart';
import 'local_date.dart';
import 'schedule.dart';
import 'track.dart';
import 'week_grid.dart';

/// One expected instance of an item (6.3). Derived, never stored.
class Occurrence {
  const Occurrence({
    required this.itemId,
    required this.versionId,
    required this.periodStart,
    this.periodEnd,
    this.dueOn,
    this.originalPeriodStart,
    this.targets = const {},
    this.slots = const [],
    this.name,
    this.lineId,
  });

  final String itemId;
  final String versionId;

  /// First day of the period. Entries with `forPeriod` equal to this date
  /// count for it (FP1).
  final LocalDate periodStart;

  /// Last day of the period; null while open-ended (a one-off with no due
  /// date, or an after-completion item nothing has been done for yet).
  final LocalDate? periodEnd;

  /// The day it is expected (S3): the period start for chore-like
  /// occurrences, the period end for quotas, the due date for one-offs.
  final LocalDate? dueOn;

  /// Where the period started before an override moved it (6.5). Equal to
  /// [periodStart] when nothing moved it.
  final LocalDate? originalPeriodStart;

  /// Each track's target with weekday overrides applied (S7, G3).
  final Map<String, Target> targets;

  /// [track]'s target for this occurrence: its own override, or the track's
  /// (QS77).
  Target? targetFor(Track track) => targets[track.id] ?? track.target;

  /// Time-of-day slots from the schedule (6.4).
  final List<String> slots;

  /// What this one is called, when it has a name of its own (VR2).
  final String? name;

  /// The line of the item's list this one is for (VR5); null without one.
  final String? lineId;

  /// The date other code should use to refer to this occurrence: where it
  /// started before any move.
  LocalDate get key => originalPeriodStart ?? periodStart;

  /// Whether [date] is inside the period.
  bool contains(LocalDate date) =>
      !date.isBefore(periodStart) &&
      (periodEnd == null || !date.isAfter(periodEnd!));

  /// Number of days in the period, or null while open-ended.
  int? get lengthDays =>
      periodEnd == null ? null : periodStart.daysUntil(periodEnd!) + 1;

  /// The last day the period can still be met, after [grace] days (T3).
  LocalDate? lastOpenDay(int grace) => periodEnd?.addDays(grace);

  Occurrence _with({
    LocalDate? periodStart,
    LocalDate? periodEnd,
    LocalDate? dueOn,
    LocalDate? originalPeriodStart,
    Map<String, Target>? targets,
    List<String>? slots,
    String? name,
    String? lineId,
  }) => Occurrence(
    itemId: itemId,
    versionId: versionId,
    periodStart: periodStart ?? this.periodStart,
    periodEnd: periodEnd ?? this.periodEnd,
    dueOn: dueOn ?? this.dueOn,
    originalPeriodStart: originalPeriodStart ?? this.originalPeriodStart,
    targets: targets ?? this.targets,
    slots: slots ?? this.slots,
    name: name ?? this.name,
    lineId: lineId ?? this.lineId,
  );

  /// This occurrence for the line [id] of the item's list, called [name],
  /// with that line's amounts and times from [version] (VR5, G3c, VR9).
  Occurrence onLine(String id, String? name, ItemVersion version) => _with(
    lineId: id,
    name: name,
    slots: version.schedule.variations?.lines
        .where((l) => l.id == id)
        .firstOrNull
        ?.slots,
    targets: {
      for (final t in version.tracks)
        if (t.target case final target?)
          t.id: switch (target.lineValues[id]) {
            final own? => target.asking(own),
            null => targets[t.id] ?? target,
          },
    },
  );

  @override
  String toString() => 'Occurrence($periodStart..$periodEnd due $dueOn)';
}

/// Default grace for a period of [lengthDays] (P1): 0 for a day, 1 for 7 to
/// 27 days, 3 for 28 or more. Open-ended periods get 0.
int defaultGraceDays(int? lengthDays) {
  if (lengthDays == null || lengthDays < 7) return 0;
  return lengthDays >= 28 ? 3 : 1;
}

/// Grace for [occurrence] under [version]: the version's setting, or the
/// default for the period length (P1).
int graceDaysFor(ItemVersion version, Occurrence occurrence) =>
    version.policy.graceDays ??
    switch (kindOf(version)) {
      HabitKind.build => defaultGraceDays(occurrence.lengthDays),
      // The one day on which "yesterday: none?" is asked (AV5).
      HabitKind.limit => 1,
      HabitKind.stop => 0,
    };

/// The version in effect on [date] (V2): the latest whose `effectiveFrom` is
/// on or before it. Null when [date] is before every version.
ItemVersion? versionInEffect(List<ItemVersion> versions, LocalDate date) {
  ItemVersion? best;
  for (final v in versions) {
    if (v.effectiveFrom.isAfter(date)) continue;
    if (best == null ||
        v.effectiveFrom.isAfter(best.effectiveFrom) ||
        (v.effectiveFrom == best.effectiveFrom && _newer(v, best))) {
      best = v;
    }
  }
  return best;
}

/// The version to show now: the one in effect today, or the first if the item
/// has not started yet (V2).
ItemVersion currentVersion(Item item, LocalDate today) =>
    versionInEffect(item.versions, today) ??
    (item.versions.toList()
          ..sort((a, b) => a.effectiveFrom.compareTo(b.effectiveFrom)))
        .first;

/// The version an edit made now changes (V3b): one saved to start later, so
/// what it says is kept, else the current one.
ItemVersion editedVersion(Item item, LocalDate today) {
  var out = currentVersion(item, today);
  for (final v in item.versions) {
    if (!v.effectiveFrom.isAfter(today)) continue;
    final c = v.effectiveFrom.compareTo(out.effectiveFrom);
    if (c > 0 || (c == 0 && _newer(v, out))) out = v;
  }
  return out;
}

/// The date shown for an occurrence: the day it is due, moved or not, else
/// the day its period starts. The same day its reminder plans for (QS73).
LocalDate displayDate(Occurrence o) => o.dueOn ?? o.periodStart;

/// Whether [a] was made after [b] (V2); ids settle a tie.
bool isNewerVersion(ItemVersion a, ItemVersion b) => _newer(a, b);

bool _newer(ItemVersion a, ItemVersion b) {
  final byTime = a.createdAt.compareTo(b.createdAt);
  return byTime != 0 ? byTime > 0 : a.id.compareTo(b.id) > 0;
}

/// The completion dates of [entries] (effective `complete` entries for the
/// whole item, not sub-items), sorted and unique. Used to chain
/// `AfterCompletion` occurrences (S6).
List<LocalDate> completionDatesOf(Iterable<Entry> entries) => ({
  for (final e in entries)
    if (e.op == EntryOp.complete && e.subItemId == null) e.occurredOn,
}.toList()..sort());

/// The occurrences of [versions] whose period overlaps `from` to `to`
/// inclusive (S7), after overrides (6.5). Pure.
///
/// Each version generates the occurrences that start in its own span, from
/// its `effectiveFrom` up to the next version's. A period already open when
/// a new version starts finishes under the version it started with (V2).
///
/// [completions] are the dates that anchor an `AfterCompletion` chain
/// (`chainDates` in evaluate.dart: completions, and skips, cancels and
/// fails, CH4, S6). [effective], the entries that count, say when a counted
/// chore reached its target. The chain runs on over versions that follow each
/// other ([choreChain]), so an edit keeps the date it was last done.
/// [weeks] says where weeks fell over time (4.5, T2); weeks start on Monday
/// when it is not given.
List<Occurrence> occurrences({
  required String itemId,
  required List<ItemVersion> versions,
  required LocalDate from,
  required LocalDate to,
  List<OccurrenceOverride> overrides = const [],
  List<LocalDate> completions = const [],
  Iterable<Entry> effective = const [],
  WeekGrid? weeks,
}) {
  final grid = weeks ?? WeekGrid.monday;
  final ordered = [...versions]
    ..sort((a, b) {
      final c = a.effectiveFrom.compareTo(b.effectiveFrom);
      return c != 0 ? c : (_newer(a, b) ? 1 : -1);
    });
  // A later version with the same start replaces an earlier one.
  final spans = <ItemVersion>[];
  for (final v in ordered) {
    if (spans.isNotEmpty && spans.last.effectiveFrom == v.effectiveFrom) {
      spans.removeLast();
    }
    spans.add(v);
  }

  final latestOverride = <LocalDate, OccurrenceOverride>{};
  final byTime = [...overrides.where((o) => o.itemId == itemId)]
    ..sort((a, b) {
      final c = a.createdAt.compareTo(b.createdAt);
      return c != 0 ? c : a.id.compareTo(b.id);
    });
  for (final o in byTime) {
    latestOverride[o.originalPeriodStart] = o;
  }

  // An occurrence moved into the range from before it must still be
  // generated, so start from the earliest such original date (6.5, S7).
  var genFrom = from;
  for (final o in latestOverride.values) {
    final moved = o.newDate;
    if (o.action == OverrideAction.move &&
        moved != null &&
        !moved.isBefore(from) &&
        o.originalPeriodStart.isBefore(genFrom)) {
      genFrom = o.originalPeriodStart;
    }
  }

  final out = <Occurrence>[];
  var chain = const <ChoreLink>[];
  for (var i = 0; i < spans.length; i++) {
    final v = spans[i];
    final chore = _isChore(v);
    if (chore && (i == 0 || !_isChore(spans[i - 1]))) {
      chain = choreChain(
        [
          for (final next in spans.skip(i).takeWhile(_isChore))
            (next, _firstDay(next)),
        ],
        to: to,
        anchors: completions,
        effective: effective,
      );
    }
    final until = i + 1 < spans.length
        ? spans[i + 1].effectiveFrom.addDays(-1)
        : null;
    for (var o in _generate(v, genFrom, to, chain, grid)) {
      // A chore's next version takes over what was already waiting, so only
      // the last of a chain ends where another schedule begins.
      if (!chore && o.periodStart.isBefore(v.effectiveFrom)) continue;
      if (until != null &&
          o.periodStart.isAfter(until) &&
          !(chore && _isChore(spans[i + 1]))) {
        continue;
      }
      final override = latestOverride[o.periodStart];
      if (override != null) {
        if (override.action == OverrideAction.exclude) continue;
        o = _move(o, override.newDate);
      }
      if (_overlaps(o, from, to)) out.add(o);
    }
  }
  out.sort((a, b) => a.periodStart.compareTo(b.periodStart));
  return out;
}

bool _isChore(ItemVersion v) => v.schedule.rule is AfterCompletion;

/// The first day [v] can ask for anything.
LocalDate _firstDay(ItemVersion v) =>
    _max(v.schedule.startOn ?? v.effectiveFrom, v.effectiveFrom);

bool _overlaps(Occurrence o, LocalDate from, LocalDate to) =>
    !o.periodStart.isAfter(to) &&
    (o.periodEnd == null || !o.periodEnd!.isBefore(from));

/// Applies a `move` (6.5). A one-day period moves whole; a longer period
/// keeps its span, grows to include the new date and is due on it.
Occurrence _move(Occurrence o, LocalDate? newDate) {
  if (newDate == null) return o;
  if (o.lengthDays == 1) {
    return o._with(
      periodStart: newDate,
      periodEnd: newDate,
      dueOn: newDate,
      originalPeriodStart: o.periodStart,
    );
  }
  final start = newDate.isBefore(o.periodStart) ? newDate : o.periodStart;
  final end = o.periodEnd != null && o.periodEnd!.isAfter(newDate)
      ? o.periodEnd!
      : newDate;
  return o._with(
    periodStart: start,
    periodEnd: end,
    dueOn: newDate,
    originalPeriodStart: o.periodStart,
  );
}

/// The occurrence whose period contains [date], or null.
Occurrence? occurrenceContaining(List<Occurrence> list, LocalDate date) {
  for (final o in list) {
    if (o.contains(date)) return o;
  }
  return null;
}

/// The default `effectiveFrom` for a new version (V3): the start of the next
/// period (a weekly habit takes effect next week), or [today] for a schedule
/// with one-day periods. [current] is the version being replaced.
LocalDate defaultEffectiveFrom(
  ItemVersion current,
  LocalDate today, {
  WeekGrid? weeks,
  Schedule? next,
}) {
  // A chore has no period to wait for the end of: an edit applies today, and
  // what is next due counts from the last time (CH1).
  final grid = weeks ?? WeekGrid.monday;
  final here = _generate(
    current,
    today,
    today,
    const [],
    grid,
  ).where((o) => o.contains(today)).toList();
  var from = today;
  if (here.isNotEmpty) {
    final o = here.first;
    if (o.lengthDays != null && o.lengthDays != 1) {
      from = o.periodEnd!.addDays(1);
    }
  }
  // Only grids fixed by the calendar; a one-off or a chore has no grid.
  final rule = next?.rule;
  if (rule is! PeriodQuota && rule is! Every) return from;
  // V3: the new schedule starts on a period boundary of its own. When its
  // period around [from] began earlier (daily edited to "3 times a week" on
  // a Wednesday), the old schedule runs on to the end of that period, so no
  // day is left without an expectation.
  final probe = current.copyWith(
    id: '${current.id}~next',
    effectiveFrom: from.addDays(-400),
    schedule: next!,
  );
  for (final o in _generate(probe, from, from, const [], grid)) {
    if (!o.contains(from) || !o.periodStart.isBefore(from)) continue;
    final end = o.periodEnd;
    if (end != null) return end.addDays(1);
  }
  return from;
}

// ---------------------------------------------------------------------------
// Generation per schedule kind (6.1, 6.3). Candidates may start before `from`
// so a period that began earlier but still overlaps the range is found; the
// caller filters by overlap.

List<Occurrence> _generate(
  ItemVersion v,
  LocalDate from,
  LocalDate asked,
  List<ChoreLink> chain,
  WeekGrid weeks,
) {
  final s = v.schedule;
  final lower = _firstDay(v);
  final endOn = s.endOn;
  // No period starts after the schedule ends, so nothing past it is scanned
  // (QS58).
  final to = endOn != null && endOn.isBefore(asked) ? endOn : asked;
  final excluded = s.excludedDates.toSet();
  // With no weekday overrides every occurrence has the same targets.
  final sameTargets =
      v.tracks.any((t) => t.target?.dayOverrides.isNotEmpty ?? false)
      ? null
      : _resolveTargets(v.tracks, null);

  Occurrence build(
    LocalDate start,
    LocalDate? end,
    LocalDate? due, {
    bool daily = true,
  }) => Occurrence(
    itemId: v.itemId,
    versionId: v.id,
    periodStart: start,
    periodEnd: end,
    dueOn: due,
    targets: sameTargets ?? _resolveTargets(v.tracks, daily ? due : null),
    slots:
        (daily && due != null ? s.variations?.times[due.isoWeekday] : null) ??
        s.slots,
    name: daily && due != null ? s.variations?.names[due.isoWeekday] : null,
  );

  Occurrence day(LocalDate d) => build(d, d, d);

  // The days scanned for day-based rules: from the asked start, but never
  // before the schedule starts. A period already open at [from] was found
  // by the caller moving [from] back to its start.
  final scanFrom = _max(lower, from);
  final days = <LocalDate>[];
  List<LocalDate> eachDay(LocalDate a, LocalDate b) {
    final r = <LocalDate>[];
    for (var d = a; !d.isAfter(b); d = d.addDays(1)) {
      r.add(d);
    }
    return r;
  }

  List<Occurrence> result;
  switch (s.rule) {
    case final Every r:
      result = _every(v, r, from, to, build);
    case final Weekdays r:
      days.addAll(
        eachDay(scanFrom, to).where((d) => r.days.contains(d.isoWeekday)),
      );
      result = [for (final d in days) day(d)];
    case final MonthDays r:
      result = [
        for (final d in eachDay(scanFrom, to))
          if (_monthDayMatches(r.days, d)) day(d),
      ];
    case final NthWeekday r:
      result = [
        for (final d in eachDay(scanFrom, to))
          if (_nthWeekdayMatches(r, d)) day(d),
      ];
    case final YearDates r:
      result = [
        for (final d in eachDay(scanFrom, to))
          if (r.dates.any((yd) => _yearDateMatches(yd, d))) day(d),
      ];
    case final SpecificDates r:
      result = [
        for (final d in {...r.dates}.toList()..sort())
          if (!d.isBefore(scanFrom) && !d.isAfter(to)) day(d),
      ];
    case final PeriodQuota r:
      result = _quota(r, v, from, to, weeks, lower, build);
    case AfterCompletion():
      result = [
        for (final link in chain)
          if (link.version.id == v.id && !link.start.isAfter(to))
            build(link.start, link.end, link.start),
      ];
    case final OneTime r:
      result = [build(lower, r.dueOn, r.dueOn, daily: false)];
    case AsNeeded():
    case Usage():
    case Triggered():
    case AnyOf():
      // No expectation (AsNeeded) or reserved until v2.
      result = const [];
  }

  return [
    for (final o in result)
      if ((_isChore(v) || !o.periodStart.isBefore(lower)) &&
          (endOn == null || !o.periodStart.isAfter(endOn)) &&
          !excluded.contains(o.periodStart))
        o,
  ];
}

LocalDate _max(LocalDate a, LocalDate b) => a.isAfter(b) ? a : b;

/// Targets with the weekday override for [due] applied (G3, S7). A null [due]
/// (quotas, one-offs) uses the base value.
Map<String, Target> _resolveTargets(List<Track> tracks, LocalDate? due) => {
  for (final t in tracks)
    if (t.target != null)
      t.id: due != null && t.target!.dayOverrides.containsKey(due.isoWeekday)
          ? t.target!.asking(t.target!.dayOverrides[due.isoWeekday]!)
          : t.target!,
};

typedef _Build = Occurrence Function(
  LocalDate start,
  LocalDate? end,
  LocalDate? due, {
  bool daily,
});

/// The date [k] steps of [n] [unit]s after [anchor] (S1: month arithmetic
/// keeps the anchor day and clamps to month end).
LocalDate _step(LocalDate anchor, int n, EveryUnit unit, int k) =>
    unit.after(anchor, n * k);

List<Occurrence> _every(
  ItemVersion v,
  Every r,
  LocalDate from,
  LocalDate to,
  _Build build,
) {
  if (r.n < 1) return const [];
  // Start a step or two early so the period before `from` is included. The
  // longest month and year, not [EveryUnit.nominalDays], so the estimate
  // never overshoots.
  final approxDays = switch (r.unit) {
    EveryUnit.day => r.n,
    EveryUnit.week => r.n * 7,
    EveryUnit.month => r.n * 31,
    EveryUnit.year => r.n * 366,
  };
  var k = r.anchor.daysUntil(from) ~/ approxDays - 2;
  if (k < 0) k = 0;
  final out = <Occurrence>[];
  while (true) {
    final start = _step(r.anchor, r.n, r.unit, k);
    if (start.isAfter(to)) break;
    final next = _step(r.anchor, r.n, r.unit, k + 1);
    out.add(build(start, next.addDays(-1), start));
    k++;
  }
  return out;
}

bool _monthDayMatches(Set<int> days, LocalDate d) {
  final last = d.lastOfMonth.day;
  for (final m in days) {
    if (m == MonthDays.lastDay && d.day == last) return true;
    if (m > 0 && (m > last ? last : m) == d.day) return true;
  }
  return false;
}

bool _nthWeekdayMatches(NthWeekday r, LocalDate d) {
  if (d.isoWeekday != r.weekday) return false;
  if (r.n == -1) return d.addDays(7).month != d.month;
  return d.nthWeekdayInMonth == r.n;
}

bool _yearDateMatches(YearDate yd, LocalDate d) {
  if (yd.month != d.month) return false;
  if (yd.month == 2 && yd.day == 29) {
    final leap = d.lastOfMonth.day == 29;
    return leap ? d.day == 29 : d.day == 28; // S1
  }
  return yd.day == d.day;
}

List<Occurrence> _quota(
  PeriodQuota r,
  ItemVersion v,
  LocalDate from,
  LocalDate to,
  WeekGrid weeks,
  LocalDate lower,
  _Build build,
) {
  final out = <Occurrence>[];
  var start = r.period == QuotaPeriod.week
      ? weeks.weekOf(_max(lower, from)).$1
      : _max(lower, from).firstOfMonth;
  while (!start.isAfter(to)) {
    // A week stretched by a change of week start keeps its target (T2).
    final end = r.period == QuotaPeriod.week
        ? weeks.weekOf(start).$2
        : start.lastOfMonth;
    out.add(build(start, end, end, daily: false)); // S3: due at period end
    start = end.addDays(1);
  }
  return out;
}
