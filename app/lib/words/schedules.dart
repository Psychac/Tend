import 'package:tend_domain/tend_domain.dart';

import 'calendar.dart';
import 'clock.dart';
import 'limits.dart';
import 'text.dart';

// Schedules in plain words, never internal terms (UX spec 3.5).

/// Plain-words description of a schedule, never internal terms (UX 3.5).
String scheduleSentence(Schedule schedule) {
  final rule = schedule.rule;
  switch (rule) {
    case Every():
      final base = rule.n == 1
          ? 'Every ${everyUnitWord(rule.unit, 1)}'
          : 'Every ${rule.n} ${everyUnitWord(rule.unit, rule.n)}';
      final a = rule.anchor;
      return switch (rule.unit) {
        EveryUnit.week => '$base on ${weekdayName(a.isoWeekday)}',
        // N6: say which day, so "Every year" is not left without its date.
        EveryUnit.month => '$base on the ${ordinal(a.day)}',
        EveryUnit.year => '$base on ${a.day} ${monthShort(a.month)}',
        EveryUnit.day => base,
      };
    case Weekdays():
      if (rule.days.length == 7) return 'Every day';
      final days = rule.days.toList()..sort();
      return 'Every ${days.map(weekdayShort).join(', ')}';
    case MonthDays():
      final days = rule.days.toList()
        ..sort((a, b) {
          if (a == MonthDays.lastDay) return 1;
          if (b == MonthDays.lastDay) return -1;
          return a.compareTo(b);
        });
      final text = days.map(monthDayWord).join(', ');
      return 'On the $text of each month';
    case NthWeekday():
      final n = rule.n == -1 ? 'last' : ordinal(rule.n);
      return 'The $n ${weekdayName(rule.weekday)} of each month';
    case YearDates():
      final dates = rule.dates
          .map((d) => '${d.day} ${monthShort(d.month)}')
          .join(', ');
      return 'Every year on $dates';
    case SpecificDates():
      final n = rule.dates.length;
      return n == 1 ? 'On 1 date' : 'On $n dates';
    case PeriodQuota():
      final per = quotaPeriodWord(rule.period);
      return 'Any days in the $per';
    case AfterCompletion():
      return '${everyWord(rule)}, from the last time';
    case OneTime():
      return rule.dueOn == null
          ? 'Just once'
          : 'Just once, ${dueByWord(rule.dueOn!)}';
    case AsNeeded():
      return 'No schedule';
    case Usage():
      return 'Every ${rule.every} units of use';
    case Triggered():
      return 'After ${rule.eventName}';
    case AnyOf():
      return 'Whichever comes first';
  }
}

/// "3 times a week", "Once a month": the sentence for a count-per-period
/// habit, given its target value.
String quotaSentence(QuotaPeriod period, num times) {
  final per = quotaPeriodWord(period);
  if (times == 1) return 'Once a $per';
  return '${formatAmount(times)} times a $per';
}

/// "5 km", "20 min": an amount with what it is counted in. A time with no
/// unit is in seconds (5.3).
String amountWord(num value, Measurement m) =>
    m.type == MeasureType.duration && m.unit == null
    ? '${formatAmount((value / 60).round())} min'
    : '${formatAmount(value)} ${m.unit ?? 'times'}';

/// What a day has of its own, amount first: "10 km" and "Long run".
List<String> ownWords(
  String? name,
  (num, Measurement)? amount, {
  List<String>? slots,
  bool h24 = false,
}) => [
  if (amount case (final value, final m)) amountWord(value, m),
  ?name,
  if (slots != null) timesWord(slots, h24: h24),
];

/// The "Does it change?" row: "Same every time", or what differs.
String changesWord(Schedule schedule, Track? track, {bool h24 = false}) {
  final parts = [
    ?variesLine(schedule, track),
    ?ownTimesLine(schedule, h24: h24),
  ];
  return parts.isEmpty ? 'Same every time' : parts.join(' · ');
}

/// The times that are not the usual ones (VR9): "10:00 am on Sat and Sun",
/// or "9:00 am or 6:00 pm" for the lines of a list. Null when there are none.
String? ownTimesLine(Schedule schedule, {bool h24 = false}) {
  final varies = schedule.variations;
  if (varies == null || !varies.hasTimes) return null;
  if (varies.isList) {
    final all = {
      for (final l in varies.lines)
        timesWord(l.slots ?? schedule.slots, h24: h24),
    };
    return all.length > 2 ? 'different times' : all.join(' or ');
  }
  // Days at the same time are said together.
  final days = <String, List<String>>{};
  for (final day in varies.times.keys.toList()..sort()) {
    if (!weekdaysOf(schedule.rule).contains(day)) continue;
    days
        .putIfAbsent(timesWord(varies.times[day]!, h24: h24), () => [])
        .add(weekdayShort(day));
  }
  if (days.isEmpty) return null;
  if (days.length > 2) return 'different times on some days';
  return [
    for (final MapEntry(key: time, value: on) in days.entries)
      '$time on ${_and(on)}',
  ].join(', ');
}

String _and(List<String> words) => words.length == 1
    ? words.single
    : '${words.sublist(0, words.length - 1).join(', ')} and ${words.last}';

/// When in the day it is, own times included: "7:00 am, 10:00 am on Sat and
/// Sun". Null for something anytime.
String? timesLine(Schedule schedule, {bool h24 = false}) {
  final own = ownTimesLine(schedule, h24: h24);
  final cue = schedule.cue;
  if (own == null) {
    return cue ??
        (schedule.slots.isEmpty ? null : timesWord(schedule.slots, h24: h24));
  }
  return schedule.variations!.isList
      ? own
      : '${cue ?? timesWord(schedule.slots, h24: h24)}, $own';
}

const _variesByDay = 'varies by day';

/// The amount of an item whose days differ (G3): "5 km, 10 on Sat", or
/// "5 to 10 km, varies by day" when more than two do or no day has the usual
/// one. For a list that alternates (G3c), "5 to 10 km". Null when every time
/// asks for the same.
String? varyingAmount(ScheduleRule rule, Track? track) {
  final target = track?.target;
  if (target == null) return null;
  if (target.lineValues.isNotEmpty) {
    final all = target.lineValues.values.toList()..sort();
    final most = amountWord(all.last, track!.measurement);
    return all.first == all.last ? null : '${formatAmount(all.first)} to $most';
  }
  final days = weekdaysOf(rule).toList()..sort();
  num on(int day) => target.dayOverrides[day] ?? target.value;
  final own = [
    for (final day in days)
      if (on(day) != target.value) day,
  ];
  if (own.isEmpty) return null;
  if (own.length <= 2 && own.length < days.length) {
    return [
      amountWord(target.value, track!.measurement),
      for (final day in own) '${formatAmount(on(day))} on ${weekdayShort(day)}',
    ].join(', ');
  }
  final all = days.map(on).toList()..sort();
  final most = amountWord(all.last, track!.measurement);
  return all.first == all.last
      ? most
      : '${formatAmount(all.first)} to $most, $_variesByDay';
}

/// A line of a list by its name, or by its amount when it has none.
String lineWord(VariationLine line, Track? track) =>
    line.name ?? lineAmount(line.id, track) ?? '';

/// What a line asks for, when each has an amount of its own: "10 km".
String? lineAmount(String lineId, Track? track) =>
    switch (track?.target?.lineValues[lineId]) {
      final value? => amountWord(value, track!.measurement),
      null => null,
    };

/// What the line [lineId] of [view]'s list is called, one no longer in it
/// included. Null when nothing is known of it.
String? lineWordOf(ItemView view, String lineId) =>
    lineNameOf(view.item, lineId) ??
    lineAmount(lineId, mainTrack(view.version));

/// What was done of [view]'s list on [day] (VR7): "Quick clean".
String? doneLineWord(ItemView view, LocalDate day) {
  final words = [
    for (final id in linesDoneOn(view, day)) ?lineWordOf(view, id),
  ];
  return words.isEmpty ? null : words.join(', ');
}

/// The lines of a list in turn: "Deep clean, then Quick clean", or "5 that
/// alternate" when they are too many to say.
String _listLine(Variations list, Track? track) => list.lines.length > 3
    ? '${list.lines.length} that alternate'
    : [for (final l in list.lines) lineWord(l, track)].join(', then ');

/// What differs by weekday, in one line: "5 km, 10 on Sat · Long run on
/// Sat"; or a list in turn. Null when nothing does.
String? variesLine(Schedule schedule, Track? track) {
  if (schedule.variations case final list? when list.isList) {
    return _listLine(list, track);
  }
  // On something only ticked, a target that varies is how many times that day
  // has, which its times already say (VR9).
  final ticks =
      schedule.variesTimes &&
      track?.measurement.type == MeasureType.count &&
      track?.measurement.unit == null;
  final amount = ticks ? null : varyingAmount(schedule.rule, track);
  final days = weekdaysOf(schedule.rule);
  final names = {
    for (final MapEntry(:key, :value)
        in (schedule.variations?.names ?? const <int, String>{}).entries)
      if (days.contains(key)) key: value,
  };
  final named = names.isEmpty
      ? null
      : names.length > 2
      ? _variesByDay
      : [
          for (final day in names.keys.toList()..sort())
            '${names[day]} on ${weekdayShort(day)}',
        ].join(', ');
  if (amount == null) return named;
  if (named == null || amount.endsWith(_variesByDay) && named == _variesByDay) {
    return amount;
  }
  return '$amount · $named';
}

/// The sentence for a version, reading the target for "3 times a week", and
/// saying what differs from one time to the next.
String versionSentence(ItemVersion v) =>
    avoidedSentence(v) ??
    [_rhythm(v), ?variesLine(v.schedule, mainTrack(v))].join(' · ');

String _rhythm(ItemVersion v) {
  final rule = v.schedule.rule;
  final target = mainTrack(v)?.target;
  return rule is PeriodQuota && target != null
      ? quotaSentence(rule.period, target.value)
      : scheduleSentence(v.schedule);
}

/// [versionSentence] for a list of items: one that alternates says what is
/// next, "Every week · Next: Deep clean", not the whole list.
String itemSentence(ItemView view) {
  final next = nextLineOf(view);
  final word = next == null ? null : lineWordOf(view, next);
  return word == null
      ? versionSentence(view.version)
      : '${_rhythm(view.version)} · Next: $word';
}

/// Plain words for a pick under "When": "Every week on Tuesday",
/// "3 times a week".
extension WhenWords on When {
  String get sentence {
    final r = rule;
    final n = times;
    return r is PeriodQuota && n != null
        ? quotaSentence(r.period, n)
        : scheduleSentence(Schedule(r));
  }
}

/// The line a reminder shows under the item's name (UX spec 4): the
/// schedule and the item's time, "Every day · 8:00 am". A warning the day
/// before has no [clock]: "Tomorrow, every day". An occurrence that has its
/// own [name] or [amount] says those instead of the schedule: "Long run ·
/// 10 km · 8:00 am".
String reminderLine(
  Schedule schedule, {
  String? clock,
  bool h24 = false,
  String? name,
  (num, Measurement)? amount,
  bool myTurn = false,
}) {
  if (myTurn) {
    final line = reminderLine(
      schedule,
      clock: clock,
      h24: h24,
      name: name,
      amount: amount,
    );
    return 'Your turn · $line';
  }
  final own = [
    ?name,
    if (amount case (final value, final m)) amountWord(value, m),
  ].join(' · ');
  if (own.isNotEmpty) {
    return clock == null
        ? 'Tomorrow: $own'
        : '$own · ${slotLabel(clock, h24: h24)}';
  }
  final sentence = scheduleSentence(schedule);
  if (clock == null) {
    return 'Tomorrow, ${sentence[0].toLowerCase()}${sentence.substring(1)}';
  }
  return '$sentence · ${slotLabel(clock, h24: h24)}';
}

/// "Every 5 days", "Every month": how often alone.
String everyWord(AfterCompletion rule) => rule.n == 1
    ? 'Every ${everyUnitWord(rule.unit, 1)}'
    : 'Every ${rule.n} ${everyUnitWord(rule.unit, rule.n)}';

/// "It’s been about every 5 days lately" (DV4d): what is, with no word on
/// what should have been.
String rhythmLine(AfterCompletion to) =>
    'It’s been about ${lowerFirst(everyWord(to))} lately';
