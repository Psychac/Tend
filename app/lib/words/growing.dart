import 'package:tend_domain/tend_domain.dart';

import 'calendar.dart';
import 'schedules.dart';
import 'text.dart';

// Offers to change a target, in words (domain spec DV4a and DV4c, UX spec
// 3.4).

/// "21 in a row. Go up a little?", "6 weeks in a row. Go up a little?", or
/// "Make this a little easier?".
String offerQuestion(TargetOffer offer, ScheduleRule rule) => switch (offer) {
  RaiseOffer(:final inARow) =>
    '$inARow ${switch (rule) {
      PeriodQuota(:final period) => '${quotaPeriodWord(period)}s in a row',
      _ => 'in a row',
    }}. Go up a little?',
  ShrinkOffer() => 'Make this a little easier?',
};

/// Why this much: only an easier target needs it said.
String? offerReason(TargetOffer offer) => switch (offer) {
  RaiseOffer() => null,
  ShrinkOffer() => 'It’s about what usually gets done.',
};

/// What an amount is for, where an item has several: "Sat", a line's name,
/// "Other days". Null where it has one.
String? amountFor(Object? key, Schedule schedule, Track track) {
  if (key is int) return weekdayName(key);
  if (key is String) {
    final lines = schedule.variations?.lines ?? const <VariationLine>[];
    return lines.where((l) => l.id == key).firstOrNull?.name;
  }
  final target = track.target!;
  if (target.lineValues.isNotEmpty) return 'The others';
  return amountsOf(track, schedule).length > 1 ? 'Other days' : null;
}

/// [value] of [track] under [rule]: "6 km", "4 times a week".
String targetWord(num value, ScheduleRule rule, Track track) => switch (rule) {
  PeriodQuota(:final period) => quotaSentence(period, value),
  _ => amountWord(value, track.measurement),
};

/// What going from [from] to [to] changes, a line for each amount that is
/// another: "5 km → 6 km", "Saturday: 10 km → 11 km".
List<String> offerLines(Track from, Track to, Schedule schedule) {
  final now = amountsOf(from, schedule);
  final next = amountsOf(to, schedule);
  String word(num n) => targetWord(n, schedule.rule, from);
  return [
    for (final MapEntry(:key, :value) in next.entries)
      if (value != now[key])
        [
          ?amountFor(key, schedule, from),
          '${word(now[key]!)} → ${lowerFirst(word(value))}',
        ].join(': '),
  ];
}

/// What is said once a target is changed to [to] from [on]: "From today: 6
/// glasses", or without the amount where there are several.
String changedLine(Track to, Schedule schedule, LocalDate on, LocalDate today) {
  final amounts = amountsOf(to, schedule);
  final day = formatDate(on, today);
  return amounts.length == 1
      ? 'From $day: '
            '${lowerFirst(targetWord(amounts.values.single, schedule.rule, to))}'
      : 'Changed from $day';
}

/// "From tomorrow: 6 km", while a change to [view]'s item waits to start;
/// null when none does, or it changes nothing that is said.
String? waitingLine(ItemView view) {
  final next = editedVersion(view.item, view.today);
  final now = view.version;
  if (next.id == now.id) return null;
  final track = mainTrack(next);
  final was = mainTrack(now);
  final amounts = track?.target == null
      ? const <Object?, num>{}
      : amountsOf(track!, next.schedule);
  // One amount is said by itself; the sentence says the rest.
  final word =
      amounts.length == 1 &&
          was?.target != null &&
          next.schedule.rule == now.schedule.rule &&
          track!.measurement.type != MeasureType.boolean &&
          amounts.values.single !=
              amountsOf(was!, now.schedule).values.firstOrNull
      ? targetWord(amounts.values.single, next.schedule.rule, track)
      : versionSentence(next) == versionSentence(now)
      ? null
      : versionSentence(next);
  return word == null
      ? null
      : 'From ${formatDate(next.effectiveFrom, view.today)}: '
            '${lowerFirst(word)}';
}
