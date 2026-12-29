import 'core.dart';
import 'limits.dart';
import 'schedule.dart';
import 'track.dart';

/// A limit or something to stop, as typed in the name field (AV6).
class TypedLimit with JsonEquality {
  const TypedLimit.stop(this.name)
    : kind = HabitKind.stop,
      amount = 0,
      type = MeasureType.count,
      unit = null,
      per = null;
  const TypedLimit.limit(
    this.name, {
    required this.amount,
    this.type = MeasureType.count,
    this.unit,
    this.per,
  }) : kind = HabitKind.limit;

  final HabitKind kind;

  /// The item's name, without the words that set the rest: "Coffees".
  final String name;

  /// At most this much, in minutes for a time.
  final num amount;

  /// Counted, an amount, or a time.
  final MeasureType type;

  /// What is counted, when it was said: "cups".
  final String? unit;

  /// In a week or a month; null for a day.
  final QuotaPeriod? per;

  @override
  Map<String, Object?> toJson() => {
    'kind': kind.name,
    'name': name,
    'amount': amount,
    'type': type.name,
    'unit': ?unit,
    'per': ?per?.name,
  };

  @override
  String toString() => 'TypedLimit${toJson()}';
}

const _numbers = {
  'a': 1,
  'an': 1,
  'one': 1,
  'two': 2,
  'three': 3,
  'four': 4,
  'five': 5,
  'six': 6,
  'seven': 7,
  'eight': 8,
  'nine': 9,
  'ten': 10,
};

/// Units that are measured, not counted one by one.
final _measured = RegExp(
  r'^(litres?|liters?|l|ml|km|kilometres?|kilometers?|miles?|kg|g|grams?)$',
  caseSensitive: false,
);
final _minutes = RegExp(r'^(minutes?|mins?)$', caseSensitive: false);
final _hours = RegExp(r'^(hours?|hrs?)$', caseSensitive: false);

const _number =
    r'(\d+(?:[.,]\d+)?|an?|one|two|three|four|five|six|seven|eight|nine|ten)';

/// "max 2 coffees a day": the limit comes first.
final _limitFirst = RegExp(
  '^(?:max(?:imum)?|at most|no more than|limit)(?: of)? $_number (.+)\$',
  caseSensitive: false,
);

/// "coffee, max 2 a day": the name comes first. "max" is small here, since
/// "Call Max 2 times a week" is about Max.
final _nameFirst = RegExp(
  '^(.+?),? (?:max|at most|no more than) $_number(?: (.+))?\$',
);

final _period = RegExp(
  r'^(.*?)(?:^| )(?:(?:an?|per|each|every) (day|week|month)|(daily|weekly|monthly))$',
  caseSensitive: false,
);

/// "no smoking", "quit smoking". After "stop" only an -ing word counts:
/// "Stop the newspaper" is something to do.
final _stop = RegExp(
  r'^(?:(?:no more|no|quit|give up) (\p{L}.+)|stop (\p{L}+ing\b.*))$',
  caseSensitive: false,
  unicode: true,
);

/// On some days only is a schedule, which something to stop has not.
final _someDays = RegExp(
  r'\bon (?:the )?(?:week|mon|tue|wed|thu|fri|sat|sun)',
  caseSensitive: false,
);

/// Reads a limit or something to stop from the name typed for a new item
/// (AV6), or null for anything else. What it finds only fills in the add
/// screen, where it can be seen and changed.
TypedLimit? parseTypedLimit(String input) {
  final s = input.trim().replaceAll(RegExp(r'\s+'), ' ');

  if (_limitFirst.firstMatch(s) case final m?) {
    return _limit(m.group(1)!, m.group(2)!);
  }
  if (_nameFirst.firstMatch(s) case final m?) {
    return _limit(m.group(2)!, m.group(3) ?? '', name: m.group(1));
  }
  final stop = _stop.firstMatch(s);
  final what = stop?.group(1) ?? stop?.group(2);
  if (what == null || _someDays.hasMatch(what)) return null;
  return TypedLimit.stop(_capital(what));
}

/// A limit of [number] of what [rest] says. [rest] holds the unit alone when
/// the [name] was typed first.
TypedLimit? _limit(String number, String rest, {String? name}) {
  num? amount =
      _numbers[number.toLowerCase()] ??
      num.tryParse(number.replaceAll(',', '.'));
  if (amount == null) return null;

  QuotaPeriod? per;
  var words = rest.trim();
  if (_period.firstMatch(words) case final m?) {
    words = m.group(1)!.trim();
    per = switch ((m.group(2) ?? m.group(3)!).toLowerCase()) {
      'week' || 'weekly' => QuotaPeriod.week,
      'month' || 'monthly' => QuotaPeriod.month,
      _ => null,
    };
  }

  // "cups of coffee", "hours of games", "30 min TV".
  final parts = words.split(' ');
  var unit = parts.first;
  final of = parts.length > 2 && parts[1].toLowerCase() == 'of';
  final timed = _minutes.hasMatch(unit) || _hours.hasMatch(unit);
  final hasUnit = name != null || of || timed || _measured.hasMatch(unit);
  final what = name ?? parts.skip(!hasUnit ? 0 : (of ? 2 : 1)).join(' ');
  if (what.trim().isEmpty) return null;
  if (name != null) unit = words;
  if (amount == 0) return TypedLimit.stop(_capital(what));

  var type = MeasureType.count;
  if (timed) {
    type = MeasureType.duration;
    if (_hours.hasMatch(parts.first)) amount = amount * 60;
    if (amount == amount.round()) amount = amount.round();
  } else if (hasUnit && _measured.hasMatch(unit) || amount is! int) {
    type = MeasureType.quantity;
  }
  final said = hasUnit && !timed && unit.isNotEmpty && unit != 'times';
  return TypedLimit.limit(
    _capital(what),
    amount: amount,
    type: type,
    unit: said ? unit : null,
    per: per,
  );
}

String _capital(String s) {
  final t = s.trim();
  return t[0].toUpperCase() + t.substring(1);
}
