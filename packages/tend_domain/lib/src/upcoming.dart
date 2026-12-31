import 'counting.dart';
import 'entry.dart';
import 'evaluate.dart';
import 'item.dart';
import 'item_view.dart';
import 'list_walk.dart';
import 'local_date.dart';
import 'occurrences.dart';
import 'period.dart';
import 'schedule.dart';
import 'settings.dart';
import 'track.dart';

// What is coming up (DV2): the next due dates, as evaluation sees them.

/// The next [count] dates after [today] [item] is due: see
/// [_upcomingOccurrences].
List<LocalDate> upcomingDates(
  Item item,
  Iterable<Entry> effective,
  LocalDate today,
  Iterable<Pause> pauses,
  Iterable<OccurrenceOverride> overrides,
  UserSettings s, {
  required int count,
}) => [
  for (final o in _upcomingOccurrences(
    item,
    effective,
    today,
    pauses,
    overrides,
    s,
    count: count,
  ))
    displayDate(o),
];

/// The next [count] times after [today] [item] is due (DV2), from the
/// same occurrences evaluation uses: the week start history, overrides and
/// the chore chain (F12). A date inside a pause is left out, and an
/// open-ended pause means nothing is due (F20). A chore is projected ahead
/// as if each time is done on its due day, or today when that is past
/// (QS64).
List<Occurrence> _upcomingOccurrences(
  Item item,
  Iterable<Entry> effective,
  LocalDate today,
  Iterable<Pause> pauses,
  Iterable<OccurrenceOverride> overrides,
  UserSettings s, {
  required int count,
  ListWalk? Function()? walkFromToday,
}) {
  final mine = [
    for (final p in pauses)
      if (p.appliesTo(item.id)) p,
  ];
  if (mine.any((p) => p.to == null && !p.from.isAfter(today))) return const [];
  bool paused(LocalDate d) => mine.any((p) => p.covers(d));

  final completions = chainDates(effective);
  List<Occurrence> ahead(Iterable<Occurrence> os) {
    // Each look-ahead starts again from today, so it gets its own walk.
    final walk = walkFromToday?.call();
    return [
      for (final o in os)
        if (o.periodStart.isAfter(today))
          ?_onItsLine(walk, o, paused: paused(displayDate(o))),
    ];
  }

  // Fast path: with no overrides, the occurrences from tomorrow are exactly
  // the later part of those from the first start, so they are asked for
  // alone, further ahead each time. Only a chore's projection, below, can
  // add to what the longest look-ahead finds (QS58).
  if (!overrides.any((o) => o.itemId == item.id)) {
    var soon = const <Occurrence>[];
    for (final days in _lookAheadDays) {
      soon = ahead(
        occurrences(
          itemId: item.id,
          versions: item.versions,
          from: today.addDays(1),
          to: today.addDays(days),
          completions: completions,
          effective: effective,
          weeks: s.weeksOf(item),
        ),
      );
      if (soon.length >= count) return soon.take(count).toList();
    }
    final chore = item.versions.any((v) => v.schedule.rule is AfterCompletion);
    if (!chore) return soon;
  }

  final firstStart = item.firstStart;
  final out = <Occurrence>[];
  for (final horizon in _lookAheadDays) {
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
        effective: effective,
        weeks: s.weeksOf(item),
      );
      out
        ..clear()
        ..addAll(ahead(os));
      final last = os.isEmpty ? null : os.last;
      if (out.length >= count || last == null || last.periodEnd != null) break;
      // An overdue time is projected as done today: done on its past due
      // day, the next would be past too and the pass would add nothing.
      final due = last.dueOn ?? last.periodStart;
      final doneOn = due.isAfter(today) ? due : today;
      if (projected.contains(doneOn)) break;
      projected
        ..add(doneOn)
        ..sort();
    }
    if (out.length >= count) break;
  }
  return out.take(count).toList();
}

/// [o] for the line it will have if all before it is done (VR5), or null when
/// it is [paused]. A paused one still counts for a list that follows the
/// dates (VR6), so it is walked too.
Occurrence? _onItsLine(ListWalk? walk, Occurrence o, {required bool paused}) {
  final next =
      walk
          ?.take(
            o,
            const [],
            (_) => PeriodResult(
              state: paused ? PeriodState.skipped : PeriodState.upcoming,
              progress: 0,
              ratio: 0,
            ),
          )
          .$1 ??
      o;
  return paused ? null : next;
}

/// [view]'s list walked up to today, or null when it has none.
ListWalk? listWalkOf(ItemView view) {
  final walk = ListWalk.of(view.item, view.today);
  if (walk == null) return null;
  for (final p in view.periods) {
    walk.take(
      p.occurrence,
      entriesForOccurrence(view.log, p.occurrence),
      (_) => p.result,
    );
  }
  return walk;
}

/// "Next up" (VR8): the line of [view]'s list that is up now, or null when
/// it has no list.
String? nextLineOf(ItemView view) =>
    view.version.schedule.variations?.isList ?? false
    ? listWalkOf(view)?.nextLine
    : null;

/// The start to save when [lineId] is made next up on [view] (VR8): from
/// today, or from after what is already done, so that is left as it was. One
/// still waiting from before today takes it too: it is the one on show.
ListStart listStartFor(ItemView view, String lineId) {
  final today = view.today;
  LocalDate? waiting;
  for (final p in view.periods.reversed) {
    if (p.result.state != PeriodState.open) break;
    if (!p.occurrence.contains(today)) waiting = p.occurrence.periodStart;
  }
  if (waiting != null) return ListStart(waiting, lineId);
  for (final p in view.periods.reversed) {
    if (!p.occurrence.contains(today)) continue;
    if (p.result.state == PeriodState.open) {
      final quota = view.version.schedule.rule is PeriodQuota;
      final session =
          quota &&
          view.log.effective.any(
            (e) => countsAsDone(e) && e.occurredOn == today,
          );
      return ListStart(session ? today.addDays(1) : today, lineId);
    }
    return ListStart((p.occurrence.periodEnd ?? today).addDays(1), lineId);
  }
  return ListStart(today, lineId);
}

/// The lines of its list that [view]'s item was done for on [day], as recorded
/// (VR7), in the order done: one, but for two sessions of a quota on one day.
List<String> linesDoneOn(ItemView view, LocalDate day) {
  final quota = view.version.schedule.rule is PeriodQuota;
  final lines = <String>[];
  for (final e in view.log.effective) {
    if (e.occurredOn != day || !countsAsDone(e)) continue;
    var line = e.lineId;
    if (!quota) {
      // Its period has the line that counts, should its entries disagree.
      for (final p in view.periods) {
        final o = p.occurrence;
        final its = e.forPeriod == null
            ? o.contains(e.occurredOn)
            : o.key == e.forPeriod;
        if (its) line = o.lineId ?? line;
      }
    }
    if (line == null) continue;
    if (!quota) lines.clear(); // the latest counts
    if (!lines.contains(line)) lines.add(line);
  }
  return lines;
}

/// What is left to log for [lineId] on [view]'s current time, on an item with
/// an amount for each line (G3c); 0 when enough is already logged. Null when
/// it has none: one tap is all it takes.
num? leftForLine(ItemView view, String lineId) {
  if (ticksPerTime(view.version)) return null;
  final asks = mainTrack(view.version)?.target?.lineValues[lineId];
  if (asks == null) return null;
  final left = asks - (view.current?.result.progress ?? 0);
  return left < 0 ? 0 : left;
}

/// The next [count] dates something is due: the current one first when open
/// (UX 3.2). Projects from the view's own log, so a chore chain goes on from
/// its last completion (QS48).
List<LocalDate> nextDates(
  ItemView view, {
  int count = 5,
  Iterable<Pause> pauses = const [],
  Iterable<OccurrenceOverride> overrides = const [],
  UserSettings? settings,
}) => [
  for (final next in comingUp(
    view,
    count: count,
    pauses: pauses,
    overrides: overrides,
    settings: settings,
  ))
    next.date,
];

/// A date something is due, with what it is called and asks for that day
/// when those are the day's own (VR2, G3), and its times when they differ from
/// one time to the next (VR9).
typedef ComingUpDate = ({
  LocalDate date,
  String? name,
  (num, Measurement)? amount,
  List<String>? slots,
});

/// The dates of [nextDates], each with its name and amount.
List<ComingUpDate> comingUp(
  ItemView view, {
  int count = 5,
  Iterable<Pause> pauses = const [],
  Iterable<OccurrenceOverride> overrides = const [],
  UserSettings? settings,
}) {
  final current = view.current?.occurrence;
  final ahead = _upcomingOccurrences(
    view.item,
    view.log.effective,
    view.today,
    pauses,
    overrides,
    settings ?? UserSettings(),
    count: count,
    walkFromToday: () => listWalkOf(view),
  );
  return [
    ?current,
    for (final o in ahead)
      if (current == null || displayDate(o) != displayDate(current)) o,
  ].take(count).map((o) {
    final version = view.item.versions.firstWhere((v) => v.id == o.versionId);
    return (
      date: displayDate(o),
      name: o.name,
      amount: varyingAmountOn(o, version),
      slots: version.schedule.variesTimes ? o.slots : null,
    );
  }).toList();
}

/// [o]'s amount when its [version]'s differs from one time to the next (G3,
/// G3c), else null.
(num, Measurement)? varyingAmountOn(Occurrence o, ItemVersion version) {
  final track = mainTrack(version);
  if (track == null ||
      !(track.target?.varies ?? false) ||
      ticksPerTime(version)) {
    return null;
  }
  return (o.targetFor(track)!.value, track.measurement);
}

/// How far ahead, in days, the next dates are looked for: a few months
/// first, then about two years, then about eleven, for yearly and rare
/// schedules (QS58).
const _lookAheadDays = [120, 800, 4000];
