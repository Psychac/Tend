import 'package:tend_domain/tend_domain.dart';

import 'calendar.dart';
import 'text.dart';
import 'today.dart';
import 'wins.dart';

// What Looking back says about the last week (UX spec 3.8, domain spec DV6).

/// "30 November to 6 December", "9 to 15 November".
String weekSpan(LocalDate start, LocalDate end) {
  final to = '${end.day} ${monthName(end.month)}';
  return start.month == end.month
      ? '${start.day} to $to'
      : '${start.day} ${monthName(start.month)} to $to';
}

String _times(num n) => switch (n) {
  1 => 'once',
  2 => 'twice',
  _ => '${formatAmount(n)} times',
};

bool _byDay(ItemWeek i) =>
    streakUnitOf(i.view.version.schedule.rule) == EveryUnit.day;

/// How one thing's week went, in a few words: "all 7 days", "6 of 7 days",
/// "3 times", "done on time".
String weekOfItem(ItemWeek i) {
  final done = formatAmount(i.done);
  if (!i.isHabit) {
    final what = i.done == 1 ? 'done' : 'done ${_times(i.done)}';
    return i.onTime ? '$what${i.done == 1 ? '' : ','} on time' : what;
  }
  if (i.of == 1) return i.done > 0 ? 'done' : 'not this week';
  final of = formatAmount(i.of);
  if (i.times) return i.all ? _times(i.done) : '$done of $of times';
  final what = _byDay(i) ? 'days' : 'times';
  return i.all ? 'all $of $what' : '$done of $of $what';
}

/// The title and the line under it: what stands out most, and never a mark
/// out of ten. A habit that came back is the best news, then a week with
/// nothing missed, then a small win.
({String title, String? line}) lookingBackHead(WeekReview r) {
  if (r.cameBack case final back?) {
    final was = back.before == 0
        ? 'nothing'
        : back.times
        ? _times(back.before)
        : '${formatAmount(back.before)} '
              '${_byDay(back) ? (back.before == 1 ? 'day' : 'days') : (back.before == 1 ? 'time' : 'times')}';
    return (
      title: '${back.view.item.name} came back after a quiet week',
      line: '${capitalise(weekOfItem(back))}, after $was the week before.',
    );
  }
  final habits = [
    for (final i in r.items)
      if (i.isHabit) i,
  ];
  if (habits.isNotEmpty && habits.every((i) => i.all)) {
    return (
      title: habits.length == 1
          ? '${habits.single.view.item.name}, the whole week'
          : 'You kept everything going',
      line: habits.length == 1
          ? '${capitalise(weekOfItem(habits.single))}.'
          : 'All ${habits.length} habits, the whole week.',
    );
  }
  if (r.wins.firstOrNull case (:final view, :final win)?) {
    return (title: winLine(view, win), line: null);
  }
  if (r.done.firstOrNull case final best?) {
    return (
      title: best.isHabit
          ? '${best.view.item.name} went best'
          : '${best.view.item.name} got done',
      line: '${capitalise(weekOfItem(best))}.',
    );
  }
  return (title: 'A quiet week', line: 'This one is still open.');
}

/// A small win on its own line: "Walk: first full week", "Smoking: a month
/// without".
String winLine(ItemView view, SmallWin win) {
  final without = switch (win.kind) {
    SmallWinKind.week ||
    SmallWinKind.month ||
    SmallWinKind.hundredDays => ' without',
    _ => '',
  };
  return '${view.item.name}: ${lowerFirst(winName(win.kind))}$without';
}

/// The item the title is about, so it is not said twice.
ItemWeek? lookingBackLead(WeekReview r) {
  if (r.cameBack case final back?) return back;
  final habits = r.items.where((i) => i.isHabit).toList();
  if (habits.isNotEmpty && habits.every((i) => i.all)) {
    return habits.length == 1 ? habits.single : null;
  }
  if (r.wins.isNotEmpty) return null;
  return r.done.firstOrNull;
}

/// "Quiet last week: Walk, Stretch and Read": said once, with no numbers.
String? quietLine(WeekReview r) => r.quiet.isEmpty
    ? null
    : 'Quiet last week: '
          '${namesLine([for (final i in r.quiet) i.view.item.name])}.';
