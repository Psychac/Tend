import '../local_date.dart';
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
