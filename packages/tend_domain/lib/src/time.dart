import 'core.dart';
import 'local_date.dart';
import 'settings.dart';

/// The tracking date of [instant] for an item in [zone] (T1):
/// `date(localTime(instant, zone) - dayStartHour)`. Computed once at write
/// time and stored; changing the zone or day start never re-buckets history
/// (T2).
LocalDate occurredOnFor(
  DateTime instant,
  String zone,
  ZoneResolver zones,
  UserSettings settings,
) {
  final local = wallClockAt(
    instant,
    zone,
    zones,
  ).subtract(Duration(hours: settings.dayStartHour));
  return LocalDate(local.year, local.month, local.day);
}

/// The local date of [instant] in [zone].
LocalDate localDateInZone(DateTime instant, String zone, ZoneResolver zones) {
  final local = wallClockAt(instant, zone, zones);
  return LocalDate(local.year, local.month, local.day);
}

/// What the clock on the wall reads at [instant] in [zone], as a UTC
/// [DateTime] holding the local fields.
DateTime wallClockAt(DateTime instant, String zone, ZoneResolver zones) {
  final utc = DateTime.fromMillisecondsSinceEpoch(
    instant.millisecondsSinceEpoch,
    isUtc: true,
  );
  return utc.add(zones.offsetAt(zone, utc));
}

/// The instant the wall clock in [zone] reads [hour]:[minute] on [date]
/// (TX38). A time that happens twice (clocks go back) is the first; a time
/// that does not exist (clocks go forward) is the instant the clock jumps
/// over it (QS72).
DateTime instantOfWallClock(
  LocalDate date,
  int hour,
  int minute,
  String zone,
  ZoneResolver zones,
) {
  final wall = DateTime.utc(date.year, date.month, date.day, hour, minute);
  // The offsets either side of any change that day.
  final before = zones.offsetAt(zone, wall.subtract(const Duration(days: 1)));
  final after = zones.offsetAt(zone, wall.add(const Duration(days: 1)));
  final real = <DateTime>[
    for (final o in {before, after})
      if (zones.offsetAt(zone, wall.subtract(o)) == o) wall.subtract(o),
  ]..sort();
  if (real.isNotEmpty) return real.first;
  // Skipped: the jump lies between the two readings. Offsets change on a
  // whole minute, so the search is in whole minutes.
  var lo = wall.subtract(after);
  var hi = wall.subtract(before);
  while (hi.difference(lo).inMinutes > 1) {
    final mid = lo.add(Duration(minutes: hi.difference(lo).inMinutes ~/ 2));
    if (zones.offsetAt(zone, mid) == before) {
      lo = mid;
    } else {
      hi = mid;
    }
  }
  return hi;
}

/// The first instant after [instant] whose tracking date (T1) is the next
/// one: the next `dayStartHour` in [zone]. The app sets its day-rollover
/// timer for it (TX10). Daylight-saving jumps are followed: when the start
/// hour does not exist that night, the day turns at the jump.
DateTime nextDayStart(
  DateTime instant,
  String zone,
  ZoneResolver zones,
  UserSettings settings,
) {
  final today = occurredOnFor(instant, zone, zones, settings);
  return instantOfWallClock(
    today.addDays(1),
    settings.dayStartHour,
    0,
    zone,
    zones,
  );
}
