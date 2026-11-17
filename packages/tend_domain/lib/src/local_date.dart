import 'package:timezone/data/latest_10y.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// A calendar date with no time or zone. Comparable and hashable.
class LocalDate implements Comparable<LocalDate> {
  LocalDate(this.year, this.month, this.day) {
    final check = DateTime.utc(year, month, day);
    if (check.year != year || check.month != month || check.day != day) {
      throw ArgumentError('Invalid date $year-$month-$day');
    }
  }

  factory LocalDate.parse(String iso) {
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(iso);
    if (m == null) throw FormatException('Not an ISO date: $iso');
    return LocalDate(
      int.parse(m.group(1)!),
      int.parse(m.group(2)!),
      int.parse(m.group(3)!),
    );
  }

  final int year;
  final int month;
  final int day;

  DateTime get _utc => DateTime.utc(year, month, day);

  /// Monday = 1 ... Sunday = 7 (ISO).
  int get isoWeekday => _utc.weekday;

  /// Sunday = 0 ... Saturday = 6, the numbering used by weekday schedules.
  int get weekday0 => _utc.weekday % 7;

  LocalDate addDays(int n) {
    final d = _utc.add(Duration(days: n));
    return LocalDate(d.year, d.month, d.day);
  }

  /// Adds months, keeping [anchorDay] where the month is long enough and
  /// clamping to the last day otherwise (31 Jan + 1 month = 28/29 Feb).
  LocalDate addMonths(int n, {int? anchorDay}) {
    final total = year * 12 + (month - 1) + n;
    final y = total ~/ 12;
    final m = total % 12 + 1;
    final want = anchorDay ?? day;
    final last = DateTime.utc(y, m + 1, 0).day;
    return LocalDate(y, m, want < last ? want : last);
  }

  LocalDate get mondayOfWeek => addDays(-(isoWeekday - 1));

  LocalDate get firstOfMonth => LocalDate(year, month, 1);

  LocalDate get lastOfMonth =>
      LocalDate(year, month, DateTime.utc(year, month + 1, 0).day);

  int daysUntil(LocalDate other) => other._utc.difference(_utc).inDays;

  bool isBefore(LocalDate o) => compareTo(o) < 0;
  bool isAfter(LocalDate o) => compareTo(o) > 0;

  @override
  int compareTo(LocalDate other) {
    if (year != other.year) return year.compareTo(other.year);
    if (month != other.month) return month.compareTo(other.month);
    return day.compareTo(other.day);
  }

  String toIso() =>
      '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';

  @override
  bool operator ==(Object other) =>
      other is LocalDate &&
      year == other.year &&
      month == other.month &&
      day == other.day;

  @override
  int get hashCode => Object.hash(year, month, day);

  @override
  String toString() => toIso();
}

bool _tzReady = false;

/// Old IANA names that browsers and phones still report, mapped to the
/// names the bundled timezone database knows.
const _zoneAliases = {
  'Asia/Calcutta': 'Asia/Kolkata',
  'Asia/Katmandu': 'Asia/Kathmandu',
  'Asia/Saigon': 'Asia/Ho_Chi_Minh',
  'Asia/Rangoon': 'Asia/Yangon',
  'Asia/Dacca': 'Asia/Dhaka',
  'Asia/Thimbu': 'Asia/Thimphu',
  'Asia/Istanbul': 'Europe/Istanbul',
  'Europe/Kiev': 'Europe/Kyiv',
  'America/Buenos_Aires': 'America/Argentina/Buenos_Aires',
  'America/Indianapolis': 'America/Indiana/Indianapolis',
  'Pacific/Samoa': 'Pacific/Pago_Pago',
  'Atlantic/Faeroe': 'Atlantic/Faroe',
};

void _ensureTz() {
  if (_tzReady) return;
  tzdata.initializeTimeZones();
  _tzReady = true;
}

/// A zone name the database knows. Maps old aliases, and falls back to UTC
/// for anything unknown so a strange device setting never crashes the app.
String canonicalZone(String zone) {
  _ensureTz();
  final name = _zoneAliases[zone] ?? zone;
  try {
    tz.getLocation(name);
    return name;
  } on tz.LocationNotFoundException {
    return 'UTC';
  }
}

/// The calendar date of the instant [at] in the IANA zone [zone].
///
/// Day boundaries always use the item's zone, never the device's current one.
LocalDate localDateOf(DateTime at, String zone) {
  final t = tz.TZDateTime.from(at.toUtc(), tz.getLocation(canonicalZone(zone)));
  return LocalDate(t.year, t.month, t.day);
}
