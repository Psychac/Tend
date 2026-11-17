import 'local_date.dart';
import 'model.dart';

/// The span in which one completion is expected. [start] and [end] are
/// inclusive. For "from when I last did it" schedules the window is open until
/// done; [end] is then the nominal end (one interval after [start]), used only
/// to decide when it has been missed.
///
/// An item due more than once a day has one window per slot, all with the same
/// [key] and dates and told apart by [slot].
class Window {
  const Window({
    required this.key,
    required this.start,
    required this.end,
    this.slot,
  });
  final LocalDate key;
  final LocalDate start;
  final LocalDate end;

  /// The slot of the day this window is for; null when there is one a day.
  final String? slot;

  @override
  String toString() =>
      'Window($key${slot == null ? "" : " $slot"}: $start..$end)';
}

enum Outcome { done, skipped, paused, missed, open }

class WindowResult {
  const WindowResult({
    required this.window,
    required this.outcome,
    required this.progress,
  });
  final Window window;
  final Outcome outcome;

  /// Count measures: amount logged. perPeriod: distinct days done. Check: 0 or 1.
  final num progress;
}

class Streak {
  const Streak({required this.current, required this.best});
  final int current;
  final int best;
}

/// Facts that still count: undone ones are removed. An undo only cancels a
/// fact written by the same user.
List<Fact> effectiveFacts(Iterable<Fact> facts) {
  final all = facts.toList();
  final undone = <String>{};
  final byId = {for (final f in all) f.id: f};
  for (final f in all) {
    if (f.kind != FactKind.undo || f.undoes == null) continue;
    final target = byId[f.undoes!];
    if (target != null && target.userId == f.userId) undone.add(target.id);
  }
  final kept =
      all
          .where((f) => f.kind != FactKind.undo && !undone.contains(f.id))
          .toList()
        ..sort(_byAtThenId);
  return kept;
}

int _byAtThenId(Fact a, Fact b) {
  final c = a.at.compareTo(b.at);
  return c != 0 ? c : a.id.compareTo(b.id);
}

LocalDate _addUnit(LocalDate d, IntervalUnit u, int n, {int? anchorDay}) =>
    switch (u) {
      IntervalUnit.day => d.addDays(n),
      IntervalUnit.week => d.addDays(7 * n),
      IntervalUnit.month => d.addMonths(n, anchorDay: anchorDay),
      IntervalUnit.year => d.addMonths(12 * n, anchorDay: anchorDay),
    };

/// Whether [f] belongs to [slot]. No slot means every fact of the window
/// counts. A fact logged before the item had slots counts for the first one.
bool _inSlot(Item item, Fact f, String? slot) =>
    slot == null ||
    f.slot == slot ||
    (f.slot == null &&
        item.activeSlots.isNotEmpty &&
        slot == item.activeSlots.first);

/// The local day on which a window's requirement was first met, or null.
LocalDate? completionDate(
  Item item,
  LocalDate key,
  List<Fact> effective, {
  String? slot,
}) {
  final inWindow = effective
      .where(
        (f) =>
            f.kind == FactKind.done &&
            f.windowKey == key &&
            _inSlot(item, f, slot),
      )
      .toList();
  final schedule = item.schedule;
  if (schedule is PerPeriodSchedule) {
    final days = <LocalDate>{};
    for (final f in inWindow) {
      days.add(localDateOf(f.at, item.timezone));
      if (days.length >= schedule.times) {
        return localDateOf(f.at, item.timezone);
      }
    }
    return null;
  }
  final measure = item.measure;
  if (measure is CountMeasure) {
    num sum = 0;
    for (final f in inWindow) {
      sum += f.amount ?? 1;
      if (sum >= measure.target) return localDateOf(f.at, item.timezone);
    }
    return null;
  }
  return inWindow.isEmpty
      ? null
      : localDateOf(inWindow.first.at, item.timezone);
}

/// All windows whose start is on or before [until], oldest first.
List<Window> windowsFor(
  Item item, {
  required LocalDate until,
  List<Fact> facts = const [],
}) {
  final schedule = item.schedule;
  final created = localDateOf(item.createdAt, item.timezone);
  final out = <Window>[];

  switch (schedule) {
    case NoSchedule():
      return out;

    case WeekdaysSchedule():
      for (var d = created; !d.isAfter(until); d = d.addDays(1)) {
        if (schedule.days.contains(d.weekday0)) {
          out.add(Window(key: d, start: d, end: d));
        }
      }

    case PerPeriodSchedule():
      if (schedule.period == Period.week) {
        for (
          var m = created.mondayOfWeek;
          !m.isAfter(until);
          m = m.addDays(7)
        ) {
          out.add(Window(key: m, start: m, end: m.addDays(6)));
        }
      } else {
        for (
          var f = created.firstOfMonth;
          !f.isAfter(until);
          f = f.addMonths(1)
        ) {
          out.add(Window(key: f, start: f, end: f.lastOfMonth));
        }
      }

    case IntervalSchedule():
      final effective = effectiveFacts(facts);
      if (schedule.countFrom == CountFrom.fixed) {
        for (var k = 0; ; k++) {
          final due = _addUnit(
            schedule.start,
            schedule.unit,
            k * schedule.every,
            anchorDay: schedule.start.day,
          );
          if (due.isAfter(until)) break;
          final next = _addUnit(
            schedule.start,
            schedule.unit,
            (k + 1) * schedule.every,
            anchorDay: schedule.start.day,
          );
          out.add(Window(key: due, start: due, end: next.addDays(-1)));
        }
      } else {
        var due = schedule.start;
        while (!due.isAfter(until)) {
          final nominalNext = _addUnit(due, schedule.unit, schedule.every);
          out.add(Window(key: due, start: due, end: nominalNext.addDays(-1)));
          final doneOn = completionDate(item, due, effective);
          due = doneOn != null
              ? _addUnit(doneOn, schedule.unit, schedule.every)
              : nominalNext;
        }
      }
  }
  if (!item.isMultiSlot) return out;
  return [
    for (final w in out)
      for (final slot in item.activeSlots)
        Window(key: w.key, start: w.start, end: w.end, slot: slot),
  ];
}

bool _inPause(Window w, Iterable<Pause> pauses) => pauses.any(
  (p) => !w.start.isBefore(p.from) && (p.to == null || !w.end.isAfter(p.to!)),
);

/// The outcome of one window as of [today] (a date in the item's zone).
WindowResult evaluateWindow(
  Item item,
  Window window,
  List<Fact> effective,
  Iterable<Pause> pauses,
  LocalDate today,
) {
  final forWindow = effective
      .where((f) => f.windowKey == window.key && _inSlot(item, f, window.slot))
      .toList();
  final schedule = item.schedule;

  num progress;
  if (schedule is PerPeriodSchedule) {
    progress = forWindow
        .where((f) => f.kind == FactKind.done)
        .map((f) => localDateOf(f.at, item.timezone))
        .toSet()
        .length;
  } else if (item.measure is CountMeasure) {
    progress = forWindow
        .where((f) => f.kind == FactKind.done)
        .fold<num>(0, (s, f) => s + (f.amount ?? 1));
  } else {
    progress = forWindow.any((f) => f.kind == FactKind.done) ? 1 : 0;
  }

  final met =
      completionDate(item, window.key, effective, slot: window.slot) != null;
  if (met) {
    return WindowResult(
      window: window,
      outcome: Outcome.done,
      progress: progress,
    );
  }
  if (forWindow.any((f) => f.kind == FactKind.skipped)) {
    return WindowResult(
      window: window,
      outcome: Outcome.skipped,
      progress: progress,
    );
  }
  if (_inPause(window, pauses)) {
    return WindowResult(
      window: window,
      outcome: Outcome.paused,
      progress: progress,
    );
  }
  final finalDay = window.end.addDays(item.graceDays);
  final outcome = today.isAfter(finalDay) ? Outcome.missed : Outcome.open;
  return WindowResult(window: window, outcome: outcome, progress: progress);
}

/// Every window up to [today] with its outcome.
List<WindowResult> resultsFor(
  Item item, {
  required List<Fact> facts,
  Iterable<Pause> pauses = const [],
  required LocalDate today,
}) {
  final effective = effectiveFacts(facts.where((f) => f.itemId == item.id));
  final itemPauses = pauses.where((p) => p.itemId == item.id).toList();
  return [
    for (final w in windowsFor(item, until: today, facts: facts))
      evaluateWindow(item, w, effective, itemPauses, today),
  ];
}

/// One result per day for items due several times a day, so a streak counts
/// days, not slots. A day is missed if any slot was missed, open while any
/// slot can still be done, done if at least one was done, otherwise neutral.
List<WindowResult> dayResults(List<WindowResult> results) {
  if (results.every((r) => r.window.slot == null)) return results;
  final out = <WindowResult>[];
  var i = 0;
  while (i < results.length) {
    var j = i;
    while (j < results.length &&
        results[j].window.key == results[i].window.key) {
      j++;
    }
    final day = results.sublist(i, j);
    bool has(Outcome o) => day.any((r) => r.outcome == o);
    final outcome = has(Outcome.missed)
        ? Outcome.missed
        : has(Outcome.open)
        ? Outcome.open
        : has(Outcome.done)
        ? Outcome.done
        : has(Outcome.skipped)
        ? Outcome.skipped
        : Outcome.paused;
    out.add(
      WindowResult(
        window: Window(
          key: day.first.window.key,
          start: day.first.window.start,
          end: day.first.window.end,
        ),
        outcome: outcome,
        progress: day.fold<num>(0, (s, r) => s + r.progress),
      ),
    );
    i = j;
  }
  return out;
}

/// "Never miss twice": one missed window keeps the streak, a second in a row
/// ends it. Skipped and paused windows are neutral. Open windows are ignored.
Streak streakOf(Iterable<WindowResult> results) {
  var current = 0;
  var best = 0;
  var lastWasMiss = false;
  for (final r in results) {
    switch (r.outcome) {
      case Outcome.done:
        current++;
        lastWasMiss = false;
        if (current > best) best = current;
      case Outcome.missed:
        if (lastWasMiss) current = 0;
        lastWasMiss = true;
      case Outcome.skipped || Outcome.paused || Outcome.open:
        break;
    }
  }
  return Streak(current: current, best: best);
}

/// Streaks are shown only for items expected at least once a week.
bool isFrequent(Schedule s) => switch (s) {
  IntervalSchedule() => switch (s.unit) {
    IntervalUnit.day => s.every <= 7,
    IntervalUnit.week => s.every == 1,
    _ => false,
  },
  WeekdaysSchedule() => true,
  PerPeriodSchedule() => s.period == Period.week,
  NoSchedule() => false,
};
