import 'core.dart';
import 'local_date.dart';

/// Unit for `Every` and `AfterCompletion` (6.1).
enum EveryUnit {
  day,
  week,
  month,
  year;

  /// The date [n] of these units after [from] (S1: month arithmetic keeps
  /// [anchorDay], [from]'s day by default, and clamps to month end).
  LocalDate after(LocalDate from, int n, {int? anchorDay}) => switch (this) {
    day => from.addDays(n),
    week => from.addDays(7 * n),
    month => from.addMonths(n, anchorDay: anchorDay ?? from.day),
    year => from.addMonths(12 * n, anchorDay: anchorDay ?? from.day),
  };

  /// [n] of these units as a nominal number of days (30 a month, 365 a
  /// year), for sizing periods.
  int nominalDays(int n) => switch (this) {
    day => n,
    week => n * 7,
    month => n * 30,
    year => n * 365,
  };
}

/// Period of a `PeriodQuota` (6.1).
enum QuotaPeriod { week, month }

/// When something is expected (6.1 and 6.2). The kinds that v0.1 does not
/// generate occurrences for are still modelled so stored data round trips
/// (SP, spec 3.3): `Usage`, `Triggered` and `AnyOf` reach the UI in v2.
///
/// A switch over the kinds names every kind, with no `_` fallback, so adding
/// a kind makes the compiler point at each place that must decide for it.
sealed class ScheduleRule with JsonEquality {
  const ScheduleRule();

  @override
  Map<String, Object?> toJson();

  factory ScheduleRule.fromJson(Map<String, Object?> json) {
    final kind = field<String>(json, 'kind');
    switch (kind) {
      case 'every':
        return Every(
          field<int>(json, 'n'),
          enumByName(EveryUnit.values, json['unit'], 'unit'),
          LocalDate.parse(field<String>(json, 'anchor')),
        );
      case 'weekdays':
        return Weekdays(_intSet(json, 'days'));
      case 'monthDays':
        return MonthDays(_intSet(json, 'days'));
      case 'nthWeekday':
        return NthWeekday(field<int>(json, 'n'), field<int>(json, 'weekday'));
      case 'yearDates':
        return YearDates([
          for (final s in field<List<Object?>>(json, 'dates'))
            YearDate.parse(s as String),
        ]);
      case 'specificDates':
        return SpecificDates([
          for (final s in field<List<Object?>>(json, 'dates'))
            LocalDate.parse(s as String),
        ]);
      case 'periodQuota':
        return PeriodQuota(
          enumByName(QuotaPeriod.values, json['period'], 'period'),
        );
      case 'afterCompletion':
        return AfterCompletion(
          field<int>(json, 'n'),
          enumByName(EveryUnit.values, json['unit'], 'unit'),
        );
      case 'oneTime':
        final due = json['dueOn'] as String?;
        return OneTime(due == null ? null : LocalDate.parse(due));
      case 'asNeeded':
        return const AsNeeded();
      case 'usage':
        return Usage(field<String>(json, 'meterId'), field<num>(json, 'every'));
      case 'triggered':
        return Triggered(field<String>(json, 'eventName'));
      case 'anyOf':
        return AnyOf([
          for (final s in field<List<Object?>>(json, 'schedules'))
            Schedule.fromJson(s as Map<String, Object?>),
        ]);
      default:
        throw FormatException('Unknown schedule kind: $kind');
    }
  }

  static Set<int> _intSet(Map<String, Object?> json, String key) => {
    for (final v in field<List<Object?>>(json, key)) v as int,
  };
}

/// Every [n] [unit]s counted from [anchor]. Daily is `Every(1, day)`.
class Every extends ScheduleRule {
  const Every(this.n, this.unit, this.anchor);
  final int n;
  final EveryUnit unit;
  final LocalDate anchor;

  @override
  Map<String, Object?> toJson() => {
    'kind': 'every',
    'n': n,
    'unit': unit.name,
    'anchor': anchor.toIso(),
  };
}

/// On the chosen weekdays, ISO numbering (Monday 1 to Sunday 7).
class Weekdays extends ScheduleRule {
  const Weekdays(this.days);
  final Set<int> days;

  @override
  Map<String, Object?> toJson() => {
    'kind': 'weekdays',
    'days': days.toList()..sort(),
  };
}

/// Chosen days of the month; [lastDay] stands for the last day (-1).
class MonthDays extends ScheduleRule {
  const MonthDays(this.days);
  final Set<int> days;
  static const lastDay = -1;

  @override
  Map<String, Object?> toJson() => {
    'kind': 'monthDays',
    'days': days.toList()..sort(),
  };
}

/// For example the second Tuesday: [n] 1 to 5, or -1 for the last.
class NthWeekday extends ScheduleRule {
  const NthWeekday(this.n, this.weekday);
  final int n;
  final int weekday;

  @override
  Map<String, Object?> toJson() => {
    'kind': 'nthWeekday',
    'n': n,
    'weekday': weekday,
  };
}

/// A month and day, with no year (for `YearDates`). Text form is `MM-DD`.
class YearDate with JsonEquality {
  const YearDate(this.month, this.day);
  final int month;
  final int day;

  factory YearDate.parse(String text) {
    final m = RegExp(r'^(\d{2})-(\d{2})$').firstMatch(text);
    if (m == null) throw FormatException('Not a month and day: $text');
    return YearDate(int.parse(m.group(1)!), int.parse(m.group(2)!));
  }

  @override
  String toJson() =>
      '${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
}

/// Chosen month and day pairs, every year.
class YearDates extends ScheduleRule {
  const YearDates(this.dates);
  final List<YearDate> dates;

  @override
  Map<String, Object?> toJson() => {
    'kind': 'yearDates',
    'dates': [for (final d in dates) d.toJson()],
  };
}

/// An explicit list of dates.
class SpecificDates extends ScheduleRule {
  const SpecificDates(this.dates);
  final List<LocalDate> dates;

  @override
  Map<String, Object?> toJson() => {
    'kind': 'specificDates',
    'dates': [for (final d in dates) d.toIso()],
  };
}

/// Anywhere in a week or month, no fixed day ("3 times a week").
class PeriodQuota extends ScheduleRule {
  const PeriodQuota(this.period);
  final QuotaPeriod period;

  @override
  Map<String, Object?> toJson() => {
    'kind': 'periodQuota',
    'period': period.name,
  };
}

/// [n] units after the last completion.
class AfterCompletion extends ScheduleRule {
  const AfterCompletion(this.n, this.unit);
  final int n;
  final EveryUnit unit;

  @override
  Map<String, Object?> toJson() => {
    'kind': 'afterCompletion',
    'n': n,
    'unit': unit.name,
  };
}

/// A single occurrence, optionally due on a date.
class OneTime extends ScheduleRule {
  const OneTime([this.dueOn]);
  final LocalDate? dueOn;

  @override
  Map<String, Object?> toJson() => {
    'kind': 'oneTime',
    if (dueOn != null) 'dueOn': dueOn!.toIso(),
  };
}

/// No expectation; the person logs it when it happens.
class AsNeeded extends ScheduleRule {
  const AsNeeded();

  @override
  Map<String, Object?> toJson() => {'kind': 'asNeeded'};
}

/// Due when [meterId] advances [every] units since the last completion (v2).
class Usage extends ScheduleRule {
  const Usage(this.meterId, this.every);
  final String meterId;
  final num every;

  @override
  Map<String, Object?> toJson() => {
    'kind': 'usage',
    'meterId': meterId,
    'every': every,
  };
}

/// A `trigger` entry opens an occurrence due immediately (v2).
class Triggered extends ScheduleRule {
  const Triggered(this.eventName);
  final String eventName;

  @override
  Map<String, Object?> toJson() => {
    'kind': 'triggered',
    'eventName': eventName,
  };
}

/// Due when the first of several schedules is due (v2).
class AnyOf extends ScheduleRule {
  const AnyOf(this.schedules);
  final List<Schedule> schedules;

  @override
  Map<String, Object?> toJson() => {
    'kind': 'anyOf',
    'schedules': [for (final s in schedules) s.toJson()],
  };
}

/// A rule plus the modifiers common to every kind (6.1): when it starts and
/// ends, dates to skip, and the times of day it is due (6.4).
class Schedule with JsonEquality {
  const Schedule(
    this.rule, {
    this.startOn,
    this.endOn,
    this.excludedDates = const [],
    this.slots = const [],
    this.cue,
    this.variations,
  });

  final ScheduleRule rule;
  final LocalDate? startOn;
  final LocalDate? endOn;
  final List<LocalDate> excludedDates;

  /// Day parts or "HH:mm" times, in day order (6.4). Empty means anytime.
  final List<String> slots;

  /// What it comes right after, in the person's words (CU1): "after
  /// breakfast". [slots] then hold the part of the day it belongs to, if one.
  final String? cue;

  /// What differs from one time to the next (6.6); null when nothing does.
  /// An amount that differs is on the track's target (G3).
  final Variations? variations;

  /// Whether the times of day differ from one time to the next (VR9).
  bool get variesTimes => variations?.hasTimes ?? false;

  factory Schedule.fromJson(Map<String, Object?> json) => Schedule(
    ScheduleRule.fromJson(field<Map<String, Object?>>(json, 'rule')),
    startOn: _date(json['startOn']),
    endOn: _date(json['endOn']),
    excludedDates: [
      for (final d in (json['excludedDates'] as List<Object?>? ?? const []))
        LocalDate.parse(d as String),
    ],
    slots: [
      for (final s in (json['slots'] as List<Object?>? ?? const []))
        s as String,
    ],
    cue: json['cue'] as String?,
    variations: switch (json['variations']) {
      final Map<String, Object?> v => Variations.fromJson(v),
      _ => null,
    },
  );

  static LocalDate? _date(Object? v) =>
      v == null ? null : LocalDate.parse(v as String);

  @override
  Map<String, Object?> toJson() => {
    'rule': rule.toJson(),
    if (startOn != null) 'startOn': startOn!.toIso(),
    if (endOn != null) 'endOn': endOn!.toIso(),
    if (excludedDates.isNotEmpty)
      'excludedDates': [for (final d in excludedDates) d.toIso()],
    if (slots.isNotEmpty) 'slots': slots,
    if (cue != null) 'cue': cue,
    if (variations != null) 'variations': variations!.toJson(),
  };
}

/// What decides which variation a time gets (6.6).
enum VariesBy { weekday, list }

/// What a list does after a time that was missed (VR5, VR6).
enum OnMissedLine {
  /// The same line stays up until it is done.
  again,

  /// The list follows the dates alone.
  carryOn,
}

/// One line of a list that alternates: "Deep clean". Its [id] never changes,
/// so entries keep pointing at it when it is renamed or moved.
class VariationLine with JsonEquality {
  const VariationLine(this.id, [this.name, this.slots]);
  final String id;

  /// Null on a counted item whose line is only an amount.
  final String? name;

  /// Its own times of day (VR9), empty for anytime; null for the item's.
  final List<String>? slots;

  @override
  Map<String, Object?> toJson() => {
    'id': id,
    if (name != null) 'name': name,
    if (slots != null) 'slots': slots,
  };
}

/// "Next up" (VR8): from the date [on], [lineId] is up.
class ListStart with JsonEquality {
  const ListStart(this.on, this.lineId);
  final LocalDate on;
  final String lineId;

  @override
  Map<String, Object?> toJson() => {'on': on.toIso(), 'lineId': lineId};
}

/// How an item differs from one time to the next (6.6): by weekday, with
/// the days that have a name of their own ("Long run" on Saturday; a day not
/// here goes by the item's name alone, VR1), or by a list that alternates
/// ("Deep clean", then "Quick clean", VR4).
class Variations with JsonEquality {
  const Variations.byWeekday(this.names, {this.times = const {}})
    : by = VariesBy.weekday,
      lines = const [],
      start = null,
      onMissed = OnMissedLine.again;

  const Variations.list(
    this.lines, {
    required ListStart this.start,
    this.onMissed = OnMissedLine.again,
  }) : by = VariesBy.list,
       names = const {},
       times = const {};

  final VariesBy by;

  /// Names by ISO weekday, 1 (Monday) to 7. Empty for a list.
  final Map<int, String> names;

  /// Times of day by ISO weekday, for the days with their own (VR9); empty
  /// for anytime. A list keeps them on its lines.
  final Map<int, List<String>> times;

  /// The list, in order. Empty when it is by weekday.
  final List<VariationLine> lines;

  /// Where the list starts; never null for a list.
  final ListStart? start;
  final OnMissedLine onMissed;

  bool get isList => by == VariesBy.list;

  /// Whether any day or line has times of its own (VR9).
  bool get hasTimes => times.isNotEmpty || lines.any((l) => l.slots != null);

  factory Variations.fromJson(Map<String, Object?> json) {
    final by = enumByName(VariesBy.values, json['by'], 'variation');
    final lines = field<List<Object?>>(json, 'lines');
    if (by == VariesBy.weekday) {
      return Variations.byWeekday(
        {
          for (final line in lines)
            if (line case {'id': final String id, 'name': final String name})
              int.parse(id): name,
        },
        times: {
          for (final line in lines)
            if (line case {
              'id': final String id,
              'slots': final List<Object?> s,
            })
              int.parse(id): s.cast<String>().toList(),
        },
      );
    }
    final start = field<Map<String, Object?>>(json, 'start');
    return Variations.list(
      [
        for (final line in lines)
          if (line case {'id': final String id})
            VariationLine(
              id,
              (line as Map)['name'] as String?,
              (line['slots'] as List<Object?>?)?.cast<String>().toList(),
            ),
      ],
      start: ListStart(
        LocalDate.parse(field<String>(start, 'on')),
        field<String>(start, 'lineId'),
      ),
      onMissed: enumByName(
        OnMissedLine.values,
        json['onMissed'] ?? 'again',
        'onMissed',
      ),
    );
  }

  @override
  Map<String, Object?> toJson() => {
    'by': by.name,
    'lines': isList
        ? [for (final l in lines) l.toJson()]
        : [
            for (final day in {...names.keys, ...times.keys}.toList()..sort())
              VariationLine('$day', names[day], times[day]).toJson(),
          ],
    if (start != null) 'start': start!.toJson(),
    if (onMissed != OnMissedLine.again) 'onMissed': onMissed.name,
  };
}
