import 'item.dart';
import 'item_view.dart';
import 'track.dart';

/// The track an item counts on, if it is counted rather than just checked:
/// a count, amount or duration with a target.
/// A day with one time of an item that is ticked once per time (VR9) is a
/// plain tick, like any item done once a day.
Track? countedTrack(ItemView view) {
  final t = mainTrack(view.version);
  if (t == null) return null;
  final o = view.shownOccurrence;
  if (ticksPerTime(view.version) && o != null && o.slots.length < 2) {
    return null;
  }
  return switch (t.measurement.type) {
    MeasureType.count || MeasureType.quantity || MeasureType.duration => t,
    _ => null,
  };
}

/// Whether [v]'s times differ (VR9) and it is only ticked, once per time: its
/// target is how many times that day has, which is no amount to show.
bool ticksPerTime(ItemVersion v) {
  final m = mainTrack(v)?.measurement;
  return v.schedule.variesTimes &&
      m != null &&
      m.type == MeasureType.count &&
      m.unit == null;
}

/// Whether one tap on this item's row adds to a count ("Add one") rather than
/// ticking it done. A row for one slot of an item due several times a day is
/// always a tick: it finishes that slot.
bool countsEachTap(ItemView view, {String? slot}) =>
    slot == null && countedTrack(view) != null;

/// What is counted ("glasses"), or null when no unit was set.
String? unitOf(ItemView view) => countedTrack(view)?.measurement.unit;

/// The track for "N times a week": a count with a target of [times], one tap
/// adds one (spec S2).
Track quotaTrack(int times) => Track(
  id: 'main',
  measurement: const Measurement(MeasureType.count, step: 1),
  target: Target(Comparator.atLeast, times),
  inputMethod: InputMethod.increment,
);

/// The track for "count the times": a count of [target] [unit], one tap
/// adds one. With [atMost] it is a limit (AV2). [byDay] holds the weekdays with a target of their own (G3), and
/// [byLine] the lines of a list that alternates (G3c), here and below.
Track countTrack(
  num target, {
  String? unit,
  Map<int, num> byDay = const {},
  Map<String, num> byLine = const {},
  bool atMost = false,
}) => Track(
  id: 'main',
  measurement: Measurement(MeasureType.count, unit: unit, step: 1),
  target: _target(target, byDay, byLine, atMost: atMost),
  inputMethod: InputMethod.increment,
);

Target _target(
  num value,
  Map<int, num> byDay,
  Map<String, num> byLine, {
  bool atMost = false,
}) => Target(
  atMost ? Comparator.atMost : Comparator.atLeast,
  value,
  dayOverrides: byDay,
  lineValues: byLine,
);

/// The track for something to stop (AV1): at most none, one tap is a slip.
Track stopTrack() => countTrack(0, atMost: true);

/// The track for "time spent": [target] minutes, one tap adds [step].
Track minutesTrack(
  num target, {
  num step = 5,
  Map<int, num> byDay = const {},
  Map<String, num> byLine = const {},
  bool atMost = false,
}) => Track(
  id: 'main',
  measurement: Measurement(MeasureType.duration, unit: 'min', step: step),
  target: _target(target, byDay, byLine, atMost: atMost),
  inputMethod: InputMethod.increment,
);

/// The track for "count a number each time": an amount with a unit and a
/// target, one tap adds one.
Track amountTrack(
  num target,
  String unit, {
  Map<int, num> byDay = const {},
  Map<String, num> byLine = const {},
  bool atMost = false,
}) => Track(
  id: 'main',
  measurement: Measurement(MeasureType.quantity, unit: unit, step: 1),
  target: _target(target, byDay, byLine, atMost: atMost),
  inputMethod: InputMethod.increment,
);

/// The track for an item due several times a day that is only checked: it is
/// done once per slot, so it counts to the number of slots (spec section 16,
/// "meds twice daily"). [byDay] and [byLine] are how many the days and lines
/// with their own times have (VR9).
Track perSlotTrack(
  int slots, {
  Map<int, num> byDay = const {},
  Map<String, num> byLine = const {},
}) => Track(
  id: 'main',
  measurement: const Measurement(MeasureType.count, step: 1),
  target: _target(slots, byDay, byLine),
  inputMethod: InputMethod.increment,
);

/// How far a counted row is, 0 to 1, for its bar; null for a row that is
/// only ticked.
double? progressOf(ItemView view, {String? slot}) {
  if (!countsEachTap(view, slot: slot)) return null;
  final track = countedTrack(view)!;
  final cur = view.current;
  final target = cur == null ? track.target : cur.occurrence.targetFor(track);
  if (target == null || target.value <= 0) return null;
  final done = cur?.result.progress ?? 0;
  return (done / target.value).clamp(0.0, 1.0).toDouble();
}
