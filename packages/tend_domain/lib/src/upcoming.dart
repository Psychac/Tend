import 'entry.dart';
import 'evaluate.dart';
import 'item.dart';
import 'item_view.dart';
import 'local_date.dart';
import 'occurrences.dart';
import 'schedule.dart';
import 'settings.dart';

// What is coming up (DV2): the next due dates, as evaluation sees them.

/// The next [count] dates after [today] [item] is due (DV2), from the
/// same occurrences evaluation uses: the week start history, overrides and
/// the chore chain (F12). A date inside a pause is left out, and an
/// open-ended pause means nothing is due (F20). A chore is projected ahead
/// as if each time is done on its due day, or today when that is past
/// (QS64).
List<LocalDate> upcomingDates(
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
      if (p.appliesTo(item.id)) p,
  ];
  if (mine.any((p) => p.to == null && !p.from.isAfter(today))) return const [];
  bool paused(LocalDate d) => mine.any((p) => p.covers(d));

  final completions = chainDates(effective);
  List<LocalDate> ahead(Iterable<Occurrence> os) => [
    for (final o in os)
      if (o.periodStart.isAfter(today) && !paused(displayDate(o)))
        displayDate(o),
  ];

  // Fast path: with no overrides, the occurrences from tomorrow are exactly
  // the later part of those from the first start, so they are asked for
  // alone, further ahead each time. Only a chore's projection, below, can
  // add to what the longest look-ahead finds (QS58).
  if (!overrides.any((o) => o.itemId == item.id)) {
    var soon = const <LocalDate>[];
    for (final days in _lookAheadDays) {
      soon = ahead(
        occurrences(
          itemId: item.id,
          versions: item.versions,
          from: today.addDays(1),
          to: today.addDays(days),
          completions: completions,
          weeks: s.weekGrid,
        ),
      );
      if (soon.length >= count) return soon.take(count).toList();
    }
    final chore = item.versions.any((v) => v.schedule.rule is AfterCompletion);
    if (!chore) return soon;
  }

  final firstStart = item.firstStart;
  final out = <LocalDate>[];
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
        weeks: s.weekGrid,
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

/// The next [count] dates something is due: the current one first when open
/// (UX 3.2). Projects from the view's own log, so a chore chain goes on from
/// its last completion (QS48).
List<LocalDate> nextDates(
  ItemView view, {
  int count = 5,
  Iterable<Pause> pauses = const [],
  Iterable<OccurrenceOverride> overrides = const [],
  UserSettings? settings,
}) {
  final current = view.current;
  final ahead = upcomingDates(
    view.item,
    view.log.effective,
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

/// How far ahead, in days, the next dates are looked for: a few months
/// first, then about two years, then about eleven, for yearly and rare
/// schedules (QS58).
const _lookAheadDays = [120, 800, 4000];
