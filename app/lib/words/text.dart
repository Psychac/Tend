import 'package:tend_domain/tend_domain.dart';

// Small pieces every other words file and screen shares (QS41): numbers,
// capitals and ordinals, written once.

/// A number as the app shows it: "3", "2.5", never "3.0".
String formatAmount(num n) =>
    n == n.roundToDouble() ? n.toInt().toString() : '$n';

/// "Morning" from "morning".
String capitalise(String s) =>
    s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// The start of [text] on one line, for a row that names it.
String oneLine(String text, [int most = 40]) {
  final flat = text.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (flat.runes.length <= most) return flat;
  return '${String.fromCharCodes(flat.runes.take(most - 1)).trimRight()}…';
}

/// "morning" from "Morning", for words in the middle of a sentence.
String lowerFirst(String s) =>
    s.isEmpty ? s : s[0].toLowerCase() + s.substring(1);

/// "1st", "2nd", "11th", "23rd".
String ordinal(int n) {
  final mod100 = n % 100;
  if (mod100 >= 11 && mod100 <= 13) return '${n}th';
  return switch (n % 10) {
    1 => '${n}st',
    2 => '${n}nd',
    3 => '${n}rd',
    _ => '${n}th',
  };
}

/// A day of the month in a schedule: "17th", or "last day".
String monthDayWord(int d) => d == MonthDays.lastDay ? 'last day' : ordinal(d);

/// "day" or "days", "week" or "weeks".
String everyUnitWord(EveryUnit u, int n) {
  final base = switch (u) {
    EveryUnit.day => 'day',
    EveryUnit.week => 'week',
    EveryUnit.month => 'month',
    EveryUnit.year => 'year',
  };
  return n == 1 ? base : '${base}s';
}

/// "week" or "month".
String quotaPeriodWord(QuotaPeriod p) => switch (p) {
  QuotaPeriod.week => 'week',
  QuotaPeriod.month => 'month',
};

/// What is wrong with [text] as an amount, or null when it is fine. [max]
/// is the most one entry may add.
String? amountProblem(String text, {required bool wholeOnly, num? max}) {
  final v = num.tryParse(text.trim().replaceAll(',', '.'));
  if (v == null || v.isNaN || v.isInfinite) return 'Type a number, like 2';
  if (v <= 0) return 'It needs to be more than 0';
  if (wholeOnly && v != v.roundToDouble()) return 'Whole numbers only';
  if (max != null && v > max) return 'That’s more than ${formatAmount(max)}';
  return null;
}
