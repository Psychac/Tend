import 'local_date.dart';
import 'core.dart';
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
  final utc = DateTime.fromMillisecondsSinceEpoch(
    instant.millisecondsSinceEpoch,
    isUtc: true,
  );
  final local = utc
      .add(zones.offsetAt(zone, utc))
      .subtract(Duration(hours: settings.dayStartHour));
  return LocalDate(local.year, local.month, local.day);
}

/// The first instant after [instant] whose tracking date (T1) is the next
/// one: the next `dayStartHour` in [zone]. The app sets its day-rollover
/// timer for it (TX10). Daylight-saving jumps are followed: when the start
/// hour does not exist that night, the day turns at the first instant that
/// does.
DateTime nextDayStart(
  DateTime instant,
  String zone,
  ZoneResolver zones,
  UserSettings settings,
) {
  final now = instant.toUtc();
  final today = occurredOnFor(now, zone, zones, settings);
  final next = today.addDays(1);
  final wall = DateTime.utc(
    next.year,
    next.month,
    next.day,
    settings.dayStartHour,
  );
  var at = wall.subtract(zones.offsetAt(zone, now));
  at = wall.subtract(zones.offsetAt(zone, at));
  const step = Duration(minutes: 15);
  // Offsets move in whole quarter hours, so these settle within a few steps.
  for (
    var i = 0;
    i < 96 && occurredOnFor(at, zone, zones, settings) == today;
    i++
  ) {
    at = at.add(step);
  }
  for (
    var i = 0;
    i < 96 && occurredOnFor(at.subtract(step), zone, zones, settings) != today;
    i++
  ) {
    at = at.subtract(step);
  }
  return at;
}
