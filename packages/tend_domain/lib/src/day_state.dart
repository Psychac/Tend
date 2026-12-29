import 'item.dart';
import 'local_date.dart';
import 'write.dart';

/// What a day is for one item on a calendar (UX 3.6): the same answer on the
/// item's calendar and in Log a day (QS74).
enum DayState {
  /// Something counted for it.
  done,

  /// Something was done, but not all the day asks for: 6 of 8 glasses.
  partly,

  /// Today, not done yet.
  today,

  /// A pause covered it (L2): nothing was due.
  paused,

  /// Later than today, or before the item started.
  coming,

  /// Past, not done and not paused: it can be fixed or logged.
  missed,
}

/// The [DayState] of [day] for the item [itemId], whose first day is
/// [firstStart], given the days [done], those only [partly] done
/// (`partlyDoneDays`) and the [pauses].
DayState dayStateOf(
  LocalDate day, {
  required String itemId,
  required LocalDate today,
  required LocalDate firstStart,
  required Set<LocalDate> done,
  required Iterable<Pause> pauses,
  Iterable<LocalDate> partly = const {},
}) {
  if (partly.contains(day)) return DayState.partly;
  if (done.contains(day)) return DayState.done;
  if (day == today) return DayState.today;
  if (pausesCovering(pauses, itemId, day).isNotEmpty) return DayState.paused;
  if (day.isAfter(today) || day.isBefore(firstStart)) return DayState.coming;
  return DayState.missed;
}
