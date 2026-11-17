import 'derive.dart';
import 'due.dart';
import 'local_date.dart';
import 'model.dart';
import 'slots.dart';

const _weekdayLong = [
  'Sunday',
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
];
const _weekdayShort = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec', //
];

/// Relative when close ("today", "tomorrow", "Tue"), absolute otherwise.
String formatDate(LocalDate date, LocalDate today) {
  final diff = today.daysUntil(date);
  if (diff == 0) return 'today';
  if (diff == 1) return 'tomorrow';
  if (diff == -1) return 'yesterday';
  if (diff > 1 && diff <= 6) return _weekdayShort[date.weekday0];
  final md = '${date.day} ${_months[date.month - 1]}';
  if (diff > 0) return '${_weekdayShort[date.weekday0]} $md';
  return md;
}

String _unitWord(IntervalUnit u, int n) {
  final base = switch (u) {
    IntervalUnit.day => 'day',
    IntervalUnit.week => 'week',
    IntervalUnit.month => 'month',
    IntervalUnit.year => 'year',
  };
  return n == 1 ? base : '${base}s';
}

/// Plain-words description of a schedule, never internal terms.
String scheduleSentence(Schedule s) {
  switch (s) {
    case IntervalSchedule():
      final base = s.every == 1
          ? 'Every ${_unitWord(s.unit, 1)}'
          : 'Every ${s.every} ${_unitWord(s.unit, s.every)}';
      if (s.countFrom == CountFrom.lastDone) {
        return '$base, from when I last did it';
      }
      if (s.unit == IntervalUnit.week) {
        return '$base on ${_weekdayLong[s.start.weekday0]}';
      }
      return base;
    case WeekdaysSchedule():
      if (s.days.length == 7) return 'Every day';
      final days = s.days.toList()..sort();
      return 'Every ${days.map((d) => _weekdayShort[d]).join(', ')}';
    case PerPeriodSchedule():
      final per = s.period == Period.week ? 'week' : 'month';
      return s.times == 1 ? 'Once a $per' : '${s.times} times a $per';
    case NoSchedule():
      return 'No schedule';
  }
}

/// The next [count] due dates (the current one first if something is due).
List<LocalDate> nextDates(
  Item item, {
  required List<Fact> facts,
  required LocalDate today,
  int count = 5,
}) {
  final itemFacts = facts.where((f) => f.itemId == item.id).toList();
  final dates = <LocalDate>[];
  final state = stateOf(item, facts: itemFacts, today: today);
  if (state.current != null) dates.add(state.current!.window.key);
  for (final horizon in const [120, 800, 4000]) {
    dates.clear();
    if (state.current != null) dates.add(state.current!.window.key);
    for (final w in windowsFor(
      item,
      until: today.addDays(horizon),
      facts: itemFacts,
    )) {
      if (w.key.isAfter(today)) dates.add(w.key);
    }
    if (dates.length >= count) break;
  }
  return dates.take(count).toList();
}

String _daysAgo(LocalDate then, LocalDate today) {
  final n = then.daysUntil(today);
  if (n <= 0) return 'today';
  if (n == 1) return 'yesterday';
  return '$n days ago';
}

String _num(num n) => n == n.roundToDouble() ? n.toInt().toString() : '$n';

/// The one plain status line shown under an item's name. A row for one slot of
/// a several-times-a-day item starts with that slot ("Evening · Streak 4").
String statusLine(ItemState s) {
  final slot = s.current?.window.slot;
  final line = _statusLine(s);
  return slot == null ? line : '${slotLabel(slot)} · $line';
}

String _statusLine(ItemState s) {
  final item = s.item;
  final schedule = item.schedule;
  final measure = item.measure;
  final cur = s.current;

  if (schedule is NoSchedule) {
    return s.lastDone == null
        ? 'Not logged yet'
        : 'Last: ${_daysAgo(s.lastDone!, s.today)}';
  }
  if (schedule is PerPeriodSchedule) {
    final per = schedule.period == Period.week ? 'week' : 'month';
    final progress = s.results.isEmpty ? 0 : s.results.last.progress;
    return '${_num(progress)} of ${schedule.times} this $per';
  }
  if (measure is CountMeasure && cur != null) {
    final when =
        schedule is WeekdaysSchedule ||
            (schedule is IntervalSchedule &&
                schedule.unit == IntervalUnit.day &&
                schedule.every == 1)
        ? 'today'
        : 'this time';
    return '${_num(cur.progress)} of ${_num(measure.target)} ${measure.unit} $when';
  }
  if (isFrequent(schedule)) {
    final st = s.streak;
    if (st.current == 0 && st.best == 0) return 'Start your streak';
    return 'Streak ${st.current} · best ${st.best}';
  }
  final next = cur?.window.key ?? s.nextDue;
  final nextText = next == null ? '' : 'Next: ${formatDate(next, s.today)}';
  final lastText = s.lastDone == null
      ? ''
      : 'last done ${formatDate(s.lastDone!, s.today)}';
  return [nextText, lastText].where((e) => e.isNotEmpty).join(' · ');
}
