/// A calendar date with no time or zone. Comparable and hashable.
class LocalDate implements Comparable<LocalDate> {
  LocalDate(this.year, this.month, this.day) {
    if (month < 1 || month > 12 || day < 1 || day > _monthLength(year, month)) {
      throw ArgumentError('Invalid date $year-$month-$day');
    }
  }

  // A date already known to be valid.
  LocalDate._(this.year, this.month, this.day);

  /// The date [days] days after 1970-01-01 (proleptic Gregorian).
  factory LocalDate._fromEpochDay(int days) {
    // Howard Hinnant's civil_from_days.
    final z = days + 719468;
    final era = (z >= 0 ? z : z - 146096) ~/ 146097;
    final doe = z - era * 146097;
    final yoe = (doe - doe ~/ 1460 + doe ~/ 36524 - doe ~/ 146096) ~/ 365;
    final doy = doe - (365 * yoe + yoe ~/ 4 - yoe ~/ 100);
    final mp = (5 * doy + 2) ~/ 153;
    final d = doy - (153 * mp + 2) ~/ 5 + 1;
    final m = mp < 10 ? mp + 3 : mp - 9;
    final y = yoe + era * 400 + (m <= 2 ? 1 : 0);
    return LocalDate._(y, m, d);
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

  /// Days since 1970-01-01, worked out once. Date arithmetic is plain
  /// integer arithmetic on it, with no `DateTime` made.
  late final int _epochDay = _daysFromCivil(year, month, day);

  /// Monday = 1 ... Sunday = 7 (ISO). 1970-01-01 was a Thursday.
  int get isoWeekday => (_epochDay + 3) % 7 + 1;

  /// Sunday = 0 ... Saturday = 6. Weekday schedules use [isoWeekday]; the
  /// app's day names take either, as Sunday is 0 or 7.
  int get weekday0 => isoWeekday % 7;

  LocalDate addDays(int n) =>
      n == 0 ? this : LocalDate._fromEpochDay(_epochDay + n);

  /// Adds months, keeping [anchorDay] where the month is long enough and
  /// clamping to the last day otherwise (31 Jan + 1 month = 28/29 Feb).
  LocalDate addMonths(int n, {int? anchorDay}) {
    final total = year * 12 + (month - 1) + n;
    final y = total ~/ 12;
    final m = total % 12 + 1;
    final want = anchorDay ?? day;
    final last = _monthLength(y, m);
    return LocalDate(y, m, want < last ? want : last);
  }

  LocalDate get firstOfMonth => LocalDate(year, month, 1);

  LocalDate get lastOfMonth =>
      LocalDate._(year, month, _monthLength(year, month));

  /// Which of its weekday in the month this is, counting from the first
  /// (1 to 5).
  int get nthWeekdayInMonth => (day - 1) ~/ 7 + 1;

  /// As [nthWeekdayInMonth], but a fifth is "the last" (-1): the n a
  /// monthly "nth weekday" schedule picked from this day uses.
  int get nthWeekdayOrLast {
    final n = nthWeekdayInMonth;
    return n > 4 ? -1 : n;
  }

  /// The most days [month] (1 to 12) ever has, counting February as 29 so 29
  /// February can be picked for a yearly date (S1).
  static int longestMonth(int month) => _monthLength(2024, month);

  int daysUntil(LocalDate other) => other._epochDay - _epochDay;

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

bool _isLeap(int y) => y % 4 == 0 && (y % 100 != 0 || y % 400 == 0);

int _monthLength(int y, int m) => switch (m) {
  2 => _isLeap(y) ? 29 : 28,
  4 || 6 || 9 || 11 => 30,
  _ => 31,
};

/// Howard Hinnant's days_from_civil: days from 1970-01-01 to [y]-[m]-[d].
int _daysFromCivil(int y, int m, int d) {
  final yy = m <= 2 ? y - 1 : y;
  final era = (yy >= 0 ? yy : yy - 399) ~/ 400;
  final yoe = yy - era * 400;
  final mp = m > 2 ? m - 3 : m + 9;
  final doy = (153 * mp + 2) ~/ 5 + d - 1;
  final doe = yoe * 365 + yoe ~/ 4 - yoe ~/ 100 + doy;
  return era * 146097 + doe - 719468;
}
