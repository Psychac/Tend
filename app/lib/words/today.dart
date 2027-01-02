import 'package:tend_domain/tend_domain.dart';

import 'calendar.dart';
import 'clock.dart';
import 'status.dart';
import 'text.dart';
import 'wins.dart';

// Today's and You's own words (UX spec 3.1, 3.8).

/// The title over a section of Today. [thisWeek] when everything in "any day"
/// ends with this week.
String todaySectionTitle(TodaySection s, {bool thisWeek = true}) => switch (s) {
  TodaySection.now => 'Now',
  TodaySection.later => 'Later today',
  TodaySection.anyDay => thisWeek ? 'Any day this week' : 'With days to spare',
  TodaySection.watched => 'Keeping an eye on',
};

String _things(int n) => '$n ${n == 1 ? 'thing' : 'things'}';

/// Today's title and the line under it: what is for now, then the rest of
/// the day, once. [now] and [later] are still to do; [total] is all that
/// today asked for, done or not. [evening] when all of [later] is for the
/// evening, and [anyDay] is how many could be done but need not.
({String title, String line}) todayHeadline({
  required int now,
  required int later,
  required int total,
  required int anyDay,
  required bool evening,
}) {
  final rest = evening ? 'this evening' : 'later today';
  if (now > 0) {
    return (
      title: '${_things(now)} now',
      line: later == 0 ? 'Nothing after that' : '$later more $rest',
    );
  }
  if (later > 0) {
    return (
      title: evening ? 'Nothing until evening' : 'Nothing right now',
      line: evening ? '${_things(later)} then' : '${_things(later)} $rest',
    );
  }
  if (total > 0) {
    return (
      title: 'That’s today done',
      line: 'Nothing else needs you until tomorrow',
    );
  }
  return (
    title: 'Nothing due today',
    line: anyDay == 0
        ? 'Nothing needs you until tomorrow'
        : '${_things(anyDay)} if you have the time',
  );
}

/// The widget's one line for the day: "1 thing now, 2 later". [open] is where
/// each thing still to do sits, and [total] all that today asked for.
String widgetHeadline(List<TodaySection> open, {required int total}) {
  final now = open.where((s) => s == TodaySection.now).length;
  final later = open.length - now;
  if (now > 0) return '${_things(now)} now${later > 0 ? ', $later later' : ''}';
  if (later > 0) return '${_things(later)} later today';
  return total > 0 ? 'That’s today done' : 'Nothing due today';
}

/// "on Sunday", "tomorrow", "on 19 December": when something is back.
String onDayWord(LocalDate date, LocalDate today) {
  final days = today.daysUntil(date);
  if (days == 0) return 'today';
  if (days == 1) return 'tomorrow';
  if (days > 1 && days < 7) return 'on ${weekdayName(date.isoWeekday)}';
  final year = date.year == today.year ? '' : ' ${date.year}';
  return 'on ${date.day} ${monthName(date.month)}$year';
}

/// "Sunday", "tomorrow", "19 December": the same with no "on".
String dayAlone(LocalDate date, LocalDate today) =>
    onDayWord(date, today).replaceFirst('on ', '');

/// "by Sunday", "by tomorrow", "by 19 December".
String byDayWord(LocalDate date, LocalDate today) =>
    'by ${dayAlone(date, today)}';

/// "today", "yesterday", "on Monday", "on 6 December": a day gone by.
String onDayPast(LocalDate date, LocalDate today) {
  final days = date.daysUntil(today);
  if (days <= 0) return 'today';
  if (days == 1) return 'yesterday';
  if (days < 7) return 'on ${weekdayName(date.isoWeekday)}';
  return 'on ${date.day} ${monthName(date.month)}';
}

/// "since Sunday", "since yesterday", "since 6 December".
String sinceWord(LocalDate date, LocalDate today) {
  final days = date.daysUntil(today);
  if (days == 1) return 'since yesterday';
  if (days > 1 && days < 7) return 'since ${weekdayName(date.isoWeekday)}';
  return 'since ${date.day} ${monthName(date.month)}';
}

/// What a row of Today says about something still to do: how long it has
/// waited, how far along it is, or when it is for. Never a streak: that is
/// what Done answers with.
String todayLine(TodayRow row, {bool h24 = false}) {
  final v = row.view;
  final name = v.shownOccurrence?.name;
  String line;
  if (row.isOverdue && row.overdueSince != null) {
    final since = sinceWord(row.overdueSince!, v.today);
    line = row.overdueCount > 1
        ? '${row.overdueCount} waiting, $since'
        : 'Waiting $since';
  } else {
    final status = statusOf(v);
    final slot = row.slot ?? v.shownOccurrence?.slots.firstOrNull;
    final spare = spareUntil(row);
    line = switch (status) {
      StatusQuota(:final done, :final target) when spare != null =>
        '${formatAmount(target - done)} more ${byDayWord(spare, v.today)}',
      StatusAmount() when row.slot == null => statusText(status, v.today),
      StatusLimit() || StatusSinceSlip() => statusText(status, v.today),
      _ when spare != null => capitalise(byDayWord(spare, v.today)),
      _ when v.version.schedule.cue != null && row.slot == null => capitalise(
        v.version.schedule.cue!,
      ),
      _ when slot != null => slotLabel(slot, h24: h24),
      _ when v.lastDone != null && v.choreStatus != null =>
        'Last done ${daysAgo(v.lastDone!, v.today)}',
      _ => 'Any time today',
    };
  }
  return [?name, line].join(' · ');
}

/// What a row of Today says once it is done: a small win, the streak it
/// keeps going, or when it is back. Always starts with "Done".
String todayDoneLine(TodayRow row, {Iterable<LocalDate> next = const []}) {
  final v = row.view;
  final done = doneLine(v);
  if (v.current != null && row.slot != null) return done; // more today
  final win = smallWinsOf(v).where((w) => w.on == v.today).lastOrNull;
  if (win != null) {
    return andThen(
      done,
      winSentence(win, streakUnitOf(v.version.schedule.rule)),
    );
  }
  final spare = spareUntil(row);
  if (v.current != null && spare != null) {
    if (statusOf(v) case StatusQuota(:final done, :final target)) {
      return andThen(
        doneLine(v),
        '${formatAmount(target - done)} more ${byDayWord(spare, v.today)}',
      );
    }
  }
  if (streakGoing(v) case final going?) return andThen(done, going);
  final back = next.where((d) => d.isAfter(v.today)).firstOrNull ?? v.nextDue;
  return back == null
      ? done
      : andThen(done, 'Back ${onDayWord(back, v.today)}');
}

/// "12 days going", "5 weeks going": a streak worth saying, from 2. Null for
/// a chore, or when there is none.
String? streakGoing(ItemView v) {
  final n = v.streak.current;
  if (n < 2) return null;
  final unit = streakUnitOf(v.version.schedule.rule);
  return unit == null ? '$n in a row' : '$n ${everyUnitWord(unit, n)} going';
}

/// "Vitamins, Walk, Read and 3 more", for the line finished things fold to.
String namesLine(List<String> names, {int most = 3}) {
  if (names.length <= 1) return names.join();
  final shown = names.length > most + 1 ? most : names.length - 1;
  final rest = names.length - shown;
  return '${names.take(shown).join(', ')} and '
      '${rest == 1 ? names.last : '$rest more'}';
}

/// What Tend looks after without being asked: "7 other things are taken care
/// of", over "Next is Change bedsheets, on Saturday".
({String title, String? line}) takenCareOf(
  int others, {
  String? next,
  LocalDate? on,
  required LocalDate today,
}) => (
  title:
      '$others other ${others == 1 ? 'thing is' : 'things are'} '
      'taken care of',
  line: next == null || on == null
      ? null
      : 'Next is $next, ${onDayWord(on, today)}',
);

/// The right side of a row on Everything (UX spec 3.3): when it is next for,
/// or how it stands. [minutes] is the clock, for what is not yet today's.
String everythingWhen(
  ItemView v, {
  required int minutes,
  required UserSettings settings,
}) {
  final today = v.today;
  if (v.archived) return 'Archived';
  if (v.dropped) return 'Skipped';
  if (v.done && v.current == null) return 'Done';
  if (v.isOverdue && v.overdueSince != null) {
    return capitalise(sinceWord(v.overdueSince!, today));
  }
  final status = statusOf(v);
  if (isAvoided(v.item)) return statusText(status, today);
  if (v.isDue) {
    if (spareUntilOf(v) case final last?) {
      return capitalise(byDayWord(last, today));
    }
    if (status case StatusAmount(:final done, :final target)) {
      return '${formatAmount(done)} of ${formatAmount(target)}';
    }
    final slot =
        v.openSlots.firstOrNull ?? v.shownOccurrence?.slots.firstOrNull;
    return slotHasCome(slot, minutes, settings)
        ? 'Now'
        : slotLabel(slot!, h24: settings.clock24);
  }
  if (v.nextDue case final next?) {
    return today.daysUntil(next) < 7
        ? capitalise(dayAlone(next, today))
        : formatDate(next, today);
  }
  return '';
}
