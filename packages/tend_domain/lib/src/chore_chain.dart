import 'entry.dart';
import 'item.dart';
import 'local_date.dart';
import 'measure.dart';
import 'schedule.dart';
import 'track.dart';

/// One period of a chore: from the day it is due until the day before it is
/// next due, or open-ended while it waits to be done.
typedef ChoreLink = ({ItemVersion version, LocalDate start, LocalDate? end});

/// The periods of a chore (`AfterCompletion`, S6, CH1) that are due by [to],
/// walked once over all of [run]: versions that follow each other, each with
/// the first day it applies.
///
/// It is one walk because the date it was last done outlives an edit. A new
/// version does not start over: what is next due counts from the last time,
/// by the new interval, and one that was already waiting goes on waiting
/// since the same day (RV1).
///
/// [anchors] are the days that restart the interval (`chainDates`). Something
/// counted has none for being done, so [effective], the entries that count,
/// say on which day its target was reached (RV2).
List<ChoreLink> choreChain(
  List<(ItemVersion, LocalDate)> run, {
  required LocalDate to,
  required Iterable<LocalDate> anchors,
  Iterable<Entry> effective = const [],
}) {
  final out = <ChoreLink>[];
  var (version, due) = run.first;
  if (_rule(version).n < 1) return out;
  var next = 1; // the version that comes after [version] in [run]

  // The last time it was done, and the period that was done then. It ends
  // the day before the next is due, which is not known until then.
  LocalDate? last;
  ({ItemVersion version, LocalDate start})? doneOne;

  final totals = _Totals(effective);
  final restarts = anchors.toSet();
  num soFar = 0;
  LocalDate? soFarOn;

  void done(LocalDate on) {
    if (!on.isBefore(due)) {
      if (doneOne case final p?) {
        out.add((version: p.version, start: p.start, end: due.addDays(-1)));
      }
      doneOne = (version: version, start: due);
    }
    last = on;
    due = _rule(version).unit.after(on, _rule(version).n);
    soFar = 0;
    soFarOn = null;
  }

  void takeOver() {
    final (v, from) = run[next++];
    if (mainTrack(v)?.id != mainTrack(version)?.id) {
      soFar = 0;
      soFarOn = null;
    }
    version = v;
    final byNew = last == null ? due : _rule(v).unit.after(last!, _rule(v).n);
    // A shorter interval never makes it late for days on which it was not
    // yet due.
    final atLeast = due.isBefore(from) ? due : from;
    due = byNew.isBefore(atLeast) ? atLeast : byNew;
    // Only its start day, picked by hand, can hold it back.
    final startOn = v.schedule.startOn;
    if (startOn != null && startOn.isAfter(due)) due = startOn;
    // Asking for less can be met by what is there already.
    if (soFarOn case final on?
        when !on.isBefore(due) && totals.reached(v, on, soFar)) {
      done(on);
    }
  }

  final days = {
    ...restarts,
    for (final (v, _) in run) ...totals.of(v).keys,
  }.toList()..sort();
  for (final day in days) {
    while (next < run.length &&
        !run[next].$2.isAfter(day) &&
        !run[next].$2.isAfter(to)) {
      takeOver();
    }
    if (totals.of(version)[day] case final amount?) {
      // What was logged before it was due belongs to the one before.
      if (!day.isBefore(due) && (soFarOn?.isBefore(due) ?? false)) soFar = 0;
      soFar += amount;
      soFarOn = day;
    }
    if (!restarts.contains(day) &&
        !(soFarOn == day && totals.reached(version, day, soFar))) {
      continue;
    }
    // Before it was ever due there is no interval to restart.
    if (last == null && day.isBefore(due)) continue;
    done(day);
  }
  while (next < run.length && !run[next].$2.isAfter(to)) {
    takeOver();
  }

  if (doneOne case final p?) {
    out.add((version: p.version, start: p.start, end: due.addDays(-1)));
  }
  out.add((version: version, start: due, end: null));
  return [
    for (final link in out)
      if (!link.start.isAfter(to)) link,
  ];
}

AfterCompletion _rule(ItemVersion v) => v.schedule.rule as AfterCompletion;

/// What was logged each day on the main track of a counted chore.
class _Totals {
  _Totals(this._effective);
  final Iterable<Entry> _effective;
  final _byTrack = <String, Map<LocalDate, num>>{};

  Track? _counted(ItemVersion v) {
    final track = mainTrack(v);
    if (track?.target?.comparator != Comparator.atLeast) return null;
    return switch (track!.measurement.type) {
      MeasureType.count ||
      MeasureType.quantity ||
      MeasureType.duration => track,
      MeasureType.boolean || MeasureType.rating => null,
    };
  }

  Map<LocalDate, num> of(ItemVersion v) {
    final track = _counted(v);
    if (track == null) return const {};
    return _byTrack[track.id] ??= dailyProgress(
      _effective,
      trackId: track.id,
      defaultTrackId: v.tracks.first.id,
    );
  }

  /// Whether [soFar] meets what [v] asks for, by [day]. With a list, that is
  /// the amount of the line the day was logged for (G3c).
  bool reached(ItemVersion v, LocalDate day, num soFar) {
    final target = _counted(v)?.target;
    if (target == null) return false;
    var asked = target;
    if (target.lineValues.isNotEmpty) {
      for (final e in _effective) {
        if (e.occurredOn != day || e.lineId == null) continue;
        final own = target.lineValues[e.lineId];
        asked = own == null ? target : target.asking(own);
      }
    }
    return targetMet(asked, soFar);
  }
}
