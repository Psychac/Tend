import 'local_date.dart';

/// One change of the week start (T2): from [from] on, weeks start on ISO
/// weekday [weekStart]; before it they started on [before]. [from] always
/// falls on a [weekStart] day.
class WeekStartChange {
  const WeekStartChange({
    required this.from,
    required this.weekStart,
    required this.before,
  });

  final LocalDate from;
  final int weekStart;
  final int before;

  Map<String, Object?> toJson() => {
    'from': from.toIso(),
    'weekStart': weekStart,
    'before': before,
  };

  factory WeekStartChange.fromJson(Map<String, Object?> j) => WeekStartChange(
    from: LocalDate.parse(j['from'] as String),
    weekStart: j['weekStart'] as int,
    before: j['before'] as int,
  );

  @override
  bool operator ==(Object other) =>
      other is WeekStartChange &&
      other.from == from &&
      other.weekStart == weekStart &&
      other.before == before;

  @override
  int get hashCode => Object.hash(from, weekStart, before);
}

/// Where weeks fall over time (4.5, T2). A change of week start never moves
/// a past week: the week in progress when it was made keeps its start and is
/// stretched until the day before the first week on the new start, so no day
/// is lost and closed weeks are never re-judged. The stretched week (8 to 13
/// days) keeps the same target.
class WeekGrid {
  WeekGrid(int weekStart, [List<WeekStartChange> changes = const []])
    : _changes = [...changes]..sort((a, b) => a.from.compareTo(b.from)),
      _initial = changes.isEmpty
          ? weekStart
          : ([
              ...changes,
            ]..sort((a, b) => a.from.compareTo(b.from))).first.before;

  /// A grid whose weeks always start on [weekStart].
  WeekGrid.fixed(int weekStart) : this(weekStart);

  /// Weeks from Monday, never changed: the grid when no settings are given.
  static final monday = WeekGrid.fixed(DateTime.monday);

  final int _initial;
  final List<WeekStartChange> _changes;

  List<WeekStartChange> get changes => List.unmodifiable(_changes);

  /// The week start in effect on [date].
  int weekStartOn(LocalDate date) {
    var ws = _initial;
    for (final c in _changes) {
      if (c.from.isAfter(date)) break;
      ws = c.weekStart;
    }
    return ws;
  }

  /// The first and last day of the week containing [date].
  (LocalDate, LocalDate) weekOf(LocalDate date) {
    var ws = _initial;
    WeekStartChange? next;
    for (final c in _changes) {
      if (c.from.isAfter(date)) {
        next = c;
        break;
      }
      ws = c.weekStart;
    }
    final start = _startOf(date, ws);
    if (next != null) {
      // The last week before a change runs on to the day before it.
      final lastOldStart = _startOf(next.from, ws).addDays(-7);
      if (!date.isBefore(lastOldStart)) {
        return (lastOldStart, next.from.addDays(-1));
      }
    }
    return (start, start.addDays(6));
  }

  /// The first day of the seven-day row holding [date] in a calendar laid
  /// out on the week start in effect that day. Unlike [weekOf], never
  /// stretched: for drawing weeks, not judging them.
  LocalDate rowStartOf(LocalDate date) => _startOf(date, weekStartOn(date));

  /// The grid after changing the week start to [weekStart] on [today]. The
  /// week containing today keeps going until the first [weekStart] day after
  /// its normal end. A change still waiting to take effect is replaced.
  WeekGrid change(int weekStart, LocalDate today) {
    final kept = [
      for (final c in _changes)
        if (!c.from.isAfter(today)) c,
    ];
    final now = WeekGrid(_initial, kept);
    final current = now.weekStartOn(today);
    if (current == weekStart) return now._withCurrent(weekStart);
    final (_, end) = now.weekOf(today);
    final from = _firstOnOrAfter(end.addDays(1), weekStart);
    return WeekGrid(weekStart, [
      ...kept,
      WeekStartChange(from: from, weekStart: weekStart, before: current),
    ]);
  }

  WeekGrid _withCurrent(int weekStart) =>
      _changes.isEmpty ? WeekGrid(weekStart) : WeekGrid(weekStart, _changes);

  static LocalDate _startOf(LocalDate date, int weekStart) =>
      date.addDays(-((date.isoWeekday - weekStart) % 7));

  static LocalDate _firstOnOrAfter(LocalDate date, int weekday) =>
      date.addDays((weekday - date.isoWeekday) % 7);
}
