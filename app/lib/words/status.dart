import 'package:tend_domain/tend_domain.dart';

import 'calendar.dart';
import 'clock.dart';
import 'limits.dart';
import 'schedules.dart';
import 'text.dart';

// The status under an item's name (UX spec 3.1), in words.

/// The words for [status], with dates relative to [today].
String statusText(ItemStatus status, LocalDate today) {
  String date(LocalDate d) => formatDate(d, today);
  String last(LocalDate? d, {String lead = ''}) =>
      d == null ? '' : '${lead}last done ${date(d)}';
  return switch (status) {
    StatusSkipped() => 'Skipped',
    StatusOverdue(:final count, :final since) =>
      count > 1
          ? '$count waiting, since ${date(since)}'
          : 'Waiting since ${date(since)}',
    StatusLastLogged(:final lastDone) =>
      lastDone == null ? 'Not logged yet' : 'Last: ${daysAgo(lastDone, today)}',
    StatusSinceSlip(:final days) =>
      (days ?? 0) < 1 ? 'Counting from today' : daysWord(days!),
    StatusLimit() => limitLeftWord(status),
    StatusQuota(:final done, :final target, :final period) =>
      '${formatAmount(done)} of ${formatAmount(target)} this '
          '${quotaPeriodWord(period)}',
    StatusAmount() => _amount(status),
    StatusChore(:final next, :final lastDone) =>
      next == null
          ? 'Due today${last(lastDone, lead: ' · ')}'
          : 'Due soon, ${date(next)}${last(lastDone, lead: ' · ')}',
    StatusStreak(:final current, :final best) =>
      current == 0 && best == 0
          ? 'Start your streak'
          : 'Streak $current · best $best',
    StatusNextLast(:final next, :final lastDone) => [
      if (next != null) 'Next: ${date(next)}',
      if (lastDone != null) last(lastDone),
    ].join(' · '),
  };
}

/// "1 left today", "None left this week", "10 min over today".
String limitLeftWord(StatusLimit s) {
  final when = s.period == null
      ? 'today'
      : 'this ${quotaPeriodWord(s.period!)}';
  if (s.left == 0) return 'None left $when';
  final unit = s.unit == null || s.unit == 'times' ? '' : ' ${s.unit}';
  return '${formatAmount(s.left.abs())}$unit '
      '${s.left > 0 ? 'left' : 'over'} $when';
}

String _amount(StatusAmount s) {
  // A time with no unit is in seconds (5.3); one with a unit ("min", as the
  // add screen saves it) is already in that unit.
  final seconds = s.type == MeasureType.duration && s.unit == null;
  String amount(num v) =>
      seconds ? formatAmount((v / 60).round()) : formatAmount(v);
  final unit = seconds ? 'min' : (s.unit ?? '');
  final days = s.periodDays;
  final period = switch (days) {
    1 => 'today',
    final d? when d >= 28 => 'this month',
    final d? when d >= 7 => 'this week',
    _ => 'this time',
  };
  return '${amount(s.done)} of ${amount(s.target)}'
      '${unit.isEmpty ? '' : ' $unit'} $period';
}

/// The one plain status line under an item's name. A row for one slot of a
/// several-times-a-day item starts with that slot ("Evening · Streak 4"),
/// and a day with a name of its own says it ("Long run · 0 of 10 km today").
String statusLine(ItemView v, {String? slot, bool h24 = false}) => [
  if (slot != null) slotLabel(slot, h24: h24),
  ?v.shownOccurrence?.name,
  statusText(statusOf(v), v.today),
].join(' · ');

/// The line of something done today: "Done", or "Long run · Done". Of a list
/// it is the one that was done, which on "3 times a week" is no longer the one
/// that is up.
String doneLine(ItemView v) =>
    [?doneLineWord(v, v.today) ?? v.shownOccurrence?.name, 'Done'].join(' · ');

/// What is counted: "glasses", or "times" when no unit was set.
String unitWord(ItemView view) => unitOf(view) ?? 'times';

/// Why a past day could not be logged, in words fit to show (UX spec 3.6).
String notLoggableText(NotLoggable reason) => switch (reason) {
  NotLoggable.future => 'That day hasn’t come yet.',
  NotLoggable.beforeStart => 'That day is before this started.',
  NotLoggable.notDue => 'It wasn’t due that day.',
  NotLoggable.other => 'Couldn’t log that day.',
};

/// "3 times a week": each time is a whole thing done, not one more of an
/// amount, so it is ticked rather than added to.
bool isOneOfSome(ItemView v) =>
    v.version.schedule.rule is PeriodQuota &&
    kindOf(v.version) == HabitKind.build &&
    unitOf(v) == null;
