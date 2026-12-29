import 'entry.dart';
import 'item.dart';
import 'local_date.dart';
import 'occurrences.dart';
import 'period.dart';
import 'schedule.dart';
import 'track.dart';

// Whose turn it is in a list that alternates (6.6, VR5 to VR8).

/// Walks an item's periods from its start, in order, and says which line of
/// its list each one is for. What comes next follows what was last done
/// (VR5), so a period can only be told its line once those before it are
/// judged: [take] does both, one period at a time.
class ListWalk {
  ListWalk._(this._item, this._starts, this._today);

  /// Null for an item that never had a list: it needs no walk.
  static ListWalk? of(Item item, LocalDate today) {
    final starts = _startsOf(item.versions);
    return starts.isEmpty ? null : ListWalk._(item, starts, today);
  }

  final Item _item;
  final List<_Start> _starts;
  final LocalDate _today;
  late final _versions = {for (final v in _item.versions) v.id: v};

  /// The start in force: the last one reached, and the list it is for.
  _Start? _start;
  int _reached = 0;

  /// The line that is up; null before the first start.
  String? _up;

  /// The line of the latest period still open, taken as done when looking
  /// ahead.
  String? _open;

  /// The line that is up now, once every period up to today was taken; null
  /// when no list is in force and none is to come.
  String? get nextLine {
    if (_open != null) return _open;
    return _reached < _starts.length ? _starts.last.line : _up;
  }

  /// [o] with its line, and its result. [entries] are those counting for it
  /// and [judge] evaluates it. A period still to come is given the line it
  /// has if everything before it is done.
  (Occurrence, PeriodResult) take(
    Occurrence o,
    List<Entry> entries,
    PeriodResult Function(Occurrence o) judge,
  ) {
    final version = _versions[o.versionId]!;
    final variations = version.schedule.variations;
    if (variations == null || !variations.isList) return (o, judge(o));
    if (version.schedule.rule is PeriodQuota) {
      return _takeQuota(o, version, entries, judge);
    }

    if (_open != null && o.periodStart.isAfter(_today)) {
      if (!_carriesOn) _up = _after(_open!);
      _open = null;
    }
    final before = _up;
    final was = _start;
    _reach(o.periodEnd);
    final recorded = _recorded(entries);
    var line = recorded ?? _up;
    var forLine = _onLine(o, version, line);
    final result = judge(forLine);

    if (result.state == PeriodState.completed && _start != was) {
      // Done before the new start was set: it does not move that start.
      final done = _doneOn(entries) ?? o.periodEnd;
      if (done != null && done.isBefore(_start!.on)) {
        line = recorded ?? before;
        forLine = _onLine(o, version, line);
        return (forLine, judge(forLine));
      }
    }

    if (_carriesOn) {
      // VR6: one date, one line, whatever happened on it.
      if (_up != null) _up = _after(_up!);
      _open = null;
      if (result.state == PeriodState.open) _open = line;
      return (forLine, result);
    }
    switch (result.state) {
      case PeriodState.completed || PeriodState.upcoming when line != null:
        _up = _after(line);
      case PeriodState.open:
        _open = line;
      case _:
        break; // VR5: a miss or a skip keeps the same one up
    }
    return (forLine, result);
  }

  /// "N times a week": the list moves on with each session, and the period
  /// is for the line that is up next, or the last one done once it is over.
  (Occurrence, PeriodResult) _takeQuota(
    Occurrence o,
    ItemVersion version,
    List<Entry> entries,
    PeriodResult Function(Occurrence o) judge,
  ) {
    _open = null;
    String? last;
    for (final e in _sessions(entries, mainTrack(version)?.target)) {
      _reach(e.occurredOn);
      last = e.lineId ?? _up;
      if (last != null && _up != null) _up = _after(last);
    }
    _reach(o.periodEnd);
    final result = judge(o);
    final ahead =
        result.state == PeriodState.open ||
        result.state == PeriodState.upcoming;
    return (_onLine(o, version, ahead ? _up : last ?? _up), result);
  }

  bool get _carriesOn => _start?.list.onMissed == OnMissedLine.carryOn;

  /// Brings in every start from on or before [end]; an open-ended period
  /// reaches them all.
  void _reach(LocalDate? end) {
    while (_reached < _starts.length &&
        (end == null || !_starts[_reached].on.isAfter(end))) {
      _start = _starts[_reached++];
      _up = _start!.line;
    }
  }

  /// The line after [line], round to the first. A line that is no longer in
  /// the list leaves the one that was up.
  String _after(String line) {
    final lines = _start?.list.lines ?? const <VariationLine>[];
    final i = lines.indexWhere((l) => l.id == line);
    return i < 0 ? _up ?? line : lines[(i + 1) % lines.length].id;
  }

  Occurrence _onLine(Occurrence o, ItemVersion version, String? line) =>
      line == null
      ? o
      : o.onLine(line, lineNameOf(_item, line), version.tracks);

  /// VR7: the line the latest of [entries] was logged for.
  static String? _recorded(List<Entry> entries) {
    String? line;
    for (final e in entries) {
      if (e.lineId != null) line = e.lineId;
    }
    return line;
  }

  static LocalDate? _doneOn(List<Entry> entries) {
    LocalDate? last;
    for (final e in entries) {
      if (!countsAsDone(e)) continue;
      if (last == null || e.occurredOn.isAfter(last)) last = e.occurredOn;
    }
    return last;
  }

  /// Each session among [entries], oldest first. Where days are counted,
  /// not taps, a day is one session and its latest entry says which.
  static List<Entry> _sessions(List<Entry> entries, Target? target) {
    final done =
        [
          for (final (i, e) in entries.indexed)
            if (countsAsDone(e)) (i, e),
        ]..sort((a, b) {
          final byDay = a.$2.occurredOn.compareTo(b.$2.occurredOn);
          return byDay != 0 ? byDay : a.$1.compareTo(b.$1);
        });
    if (target?.aggregation != Aggregation.distinctDays) {
      return [for (final (_, e) in done) e];
    }
    return {for (final (_, e) in done) e.occurredOn: e}.values.toList();
  }
}

/// What the line [id] of [item]'s list is called: its name in the newest
/// version that has the line, so a rename reaches history too (VR8). Null
/// when it has no name.
String? lineNameOf(Item item, String id) {
  ItemVersion? newest;
  String? name;
  for (final v in item.versions) {
    final line = v.schedule.variations?.lines
        .where((l) => l.id == id)
        .firstOrNull;
    if (line == null) continue;
    if (newest != null && !isNewerVersion(v, newest)) continue;
    newest = v;
    name = line.name;
  }
  return name;
}

/// A place in time from which [line] of [list] is up (VR8).
class _Start {
  const _Start(this.on, this.line, this.list);
  final LocalDate on;
  final String line;
  final Variations list;
}

/// The starts of [versions], in order. A newer version's start takes the
/// place of every older one from the same day on.
List<_Start> _startsOf(List<ItemVersion> versions) {
  final listed = [
    for (final v in versions)
      if (v.schedule.variations case final l? when l.isList) v,
  ]..sort((a, b) => isNewerVersion(a, b) ? 1 : -1);
  final out = <_Start>[];
  for (final v in listed) {
    final list = v.schedule.variations!;
    final start = list.start!;
    out
      ..removeWhere((s) => !s.on.isBefore(start.on))
      ..add(_Start(start.on, start.lineId, list));
  }
  return out;
}
