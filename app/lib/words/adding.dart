import 'package:tend_domain/tend_domain.dart';

import '../state/item_draft.dart';
import 'words.dart';

// What the Add screen says (UX spec 3.5): the setup as one sentence, each
// setting as a row, and the question each panel answers. Apart from
// words.dart, since it reads the draft being built.

/// One phrase of the sentence, and the answer it opens.
typedef Phrase = ({Setup setup, String text});

/// "a", "a and b", "a, b and c".
String andList(List<String> words) => words.length < 2
    ? words.join()
    : '${words.sublist(0, words.length - 1).join(', ')} and ${words.last}';

const _nth = {1: 'first', 2: 'second', 3: 'third', 4: 'fourth', -1: 'last'};

/// "first" to "fourth", and "last" for -1.
String nthWord(int n) => _nth[n] ?? ordinal(n);

const nthChoices = [1, 2, 3, 4, -1];

String _span(int n, EveryUnit unit) =>
    n == 1 ? everyUnitWord(unit, 1) : '$n ${everyUnitWord(unit, n)}';

/// "Every 3 days", "Every Monday and Friday", "Monthly, on the 22nd": how
/// often, as the sentence says it.
String rhythmPhrase(ItemDraft d) {
  if (!d.hasSchedule) return 'Choose';
  return switch (d.when.rule) {
    Every(n: 1, unit: EveryUnit.day) => 'Every day',
    Every(:final n, unit: EveryUnit.week, :final anchor) =>
      'Every ${_span(n, EveryUnit.week)} on ${weekdayName(anchor.isoWeekday)}',
    Every(:final n, unit: EveryUnit.month, :final anchor) =>
      'Every ${_span(n, EveryUnit.month)} on the ${ordinal(anchor.day)}',
    Every(:final n, unit: EveryUnit.year, :final anchor) =>
      'Every ${_span(n, EveryUnit.year)} on ${anchor.day} '
          '${monthName(anchor.month)}',
    Every(:final n, :final unit) => 'Every ${_span(n, unit)} on fixed dates',
    AfterCompletion(:final n, :final unit) => 'Every ${_span(n, unit)}',
    Weekdays(:final days) when days.isEmpty => 'Every …',
    Weekdays(:final days) when days.length == 7 => 'Every day',
    Weekdays(:final days) =>
      'Every ${andList([for (final day in days.toList()..sort()) days.length > 2 ? weekdayShort(day) : weekdayName(day)])}',
    MonthDays(:final days) when days.isEmpty => 'Monthly, on the …',
    MonthDays(:final days) =>
      'Monthly, on the ${andList([for (final day in days.toList()..sort((a, b) => a == MonthDays.lastDay
          ? 1
          : b == MonthDays.lastDay
          ? -1
          : a - b)) monthDayWord(day)])}',
    NthWeekday(:final n, :final weekday) =>
      'Monthly, on the ${nthWord(n)} ${weekdayName(weekday)}',
    YearDates(:final dates) =>
      'Every year on '
          '${andList([for (final d in dates) '${d.day} ${monthName(d.month)}'])}',
    PeriodQuota(:final period) => quotaSentence(period, d.when.times ?? 1),
    OneTime(:final dueOn) when dueOn != null =>
      'Just once, ${byDayWord(dueOn, d.today)}',
    _ => scheduleSentence(Schedule(d.when.rule)),
  };
}

/// "any time", "after breakfast", "in the evening", "at 7:10 and 21:30".
String timePhrase(ItemDraft d, {bool h24 = false}) =>
    d.schedule.cue ??
    (d.shownSlots.isEmpty ? 'any time' : timeWord(d.shownSlots, h24: h24));

/// How much each time: "20 min", "5 km", "Just tick it".
String muchPhrase(ItemDraft d) => switch (d.howCounted) {
  HowCounted.check => 'Just tick it',
  _ when d.lineAmounts.isNotEmpty => 'Its own each time',
  _ => amountWord(d.target, d.tracks.first.measurement),
};

/// How one time differs from the next.
String varyPhrase(ItemDraft d, {bool h24 = false}) => d.isAvoided
    ? d.ownTargets.isEmpty
          ? 'Same every day'
          : limitWord(d.when.rule, d.tracks.first)
    : d.varies == VariesBy.list && !d.listReady
    ? 'Not filled in yet'
    : changesWord(d.schedule, d.tracks.first, h24: h24);

/// Whether the draft is different from one time to the next.
bool _differs(ItemDraft d) =>
    d.hasList || (d.variesByDay && d.daysOn.any(d.differs));

/// The reminder, as a row says it.
String remindPhrase(
  ItemDraft d, {
  required String defaultTime,
  bool h24 = false,
}) {
  final r = d.shownReminder;
  if (!r.on) return 'None';
  final word = d.isAvoided
      ? watchReminderWord(r, defaultTime: defaultTime, h24: h24)
      : reminderWord(
          r,
          d.shownSlots,
          defaultTime: defaultTime,
          h24: h24,
          varies: d.schedule.variesTimes,
        );
  return r.repeat == null ? word : '$word, then again';
}

/// "with a reminder", "with a reminder 15 min before".
String _remindSaid(ItemDraft d, String defaultTime, bool h24) {
  final r = d.shownReminder;
  if (!r.on) return 'no reminder';
  final before = r.minutesBefore != null
      ? beforeWord(r.minutesBefore!)
      : switch (r.lead) {
          ReminderLead.atTheTime => null,
          ReminderLead.quarterBefore => '15 min before',
          ReminderLead.hourBefore => '1 hour before',
          ReminderLead.dayBefore => 'the day before',
        };
  // Something any time is reminded at a time of its own, so that is said.
  final at = d.shownSlots.isEmpty && r.lead != ReminderLead.dayBefore
      ? 'at ${slotLabel(r.time ?? defaultTime, h24: h24)}'
      : null;
  return ['with a reminder', ?before, ?at].join(' ');
}

/// What was changed about missing it; empty while nothing was.
String _missSaid(ItemDraft d) => [
  if (d.missPicked) d.miss == OnMiss.fail ? 'counts as missed' : 'waits',
  if (d.grace case final n? when n != d.defaultGrace) '${daysWord(n)} extra',
  if (d.warnApplies && d.warnBefore != null)
    'shown ${daysWord(d.warnBefore!)} early',
  if (d.waits && d.pauseLateness == PauseLateness.keepsDeadline)
    'keeps its deadline in a pause',
].join(', ');

/// The whole setup as phrases to tap: the basics, then anything that is not
/// the usual answer (rule 25). [first] is the first day it comes round.
List<Phrase> setupSentence(
  ItemDraft d, {
  required LocalDate? first,
  required String defaultTime,
  bool h24 = false,
}) {
  Phrase say(Setup setup, String text) => (setup: setup, text: text);
  final remind =
      d.shownReminder.on || (d.reminder != null && d.isSaid(SetupPart.remind));
  final rest = [
    if (remind)
      say(
        Setup.remind,
        d.isAvoided && d.shownReminder.on
            ? 'with a reminder '
                  '${lowerFirst(remindPhrase(d, defaultTime: defaultTime, h24: h24))}'
            : _remindSaid(d, defaultTime, h24),
      ),
    if (d.notes.trim().isNotEmpty) say(Setup.note, 'with a note'),
  ];
  if (d.kind == HabitKind.stop) {
    return [
      say(
        Setup.start,
        capitalise(countingFrom(d.startedOn ?? d.today, d.today)),
      ),
      ...rest,
    ];
  }
  if (d.kind == HabitKind.limit) {
    return [
      if (d.limitKnown) say(Setup.limit, limitPhrase(d)),
      if (d.limitKnown && _differs(d))
        say(Setup.vary, 'different on some days'),
      if (d.limitKnown) ...rest,
    ];
  }
  if (!d.hasSchedule) return const [];
  final missed = _missSaid(d);
  return [
    say(Setup.often, rhythmPhrase(d)),
    if (!d.isLoggedOnly) say(Setup.time, timePhrase(d, h24: h24)),
    if (d.repeats && d.scheduleReady && first != null)
      say(
        Setup.start,
        d.when.isQuota
            ? 'starting ${onDayWord(first, d.today)}'
            : 'first one ${onDayWord(first, d.today)}',
      ),
    if (d.repeats && d.endOn != null)
      say(Setup.end, 'until ${dayAlone(d.endOn!, d.today)}'),
    if (d.hasAmounts && d.lineAmounts.isEmpty && !d.when.isQuota)
      say(Setup.much, muchPhrase(d)),
    if (_differs(d))
      say(
        Setup.vary,
        lowerFirst(changesWord(d.schedule, d.tracks.first, h24: h24)),
      ),
    if (missed.isNotEmpty) say(Setup.miss, missed),
    if (d.withSomeone) say(Setup.who, 'with someone'),
    ...rest,
  ];
}

/// "At most 2 cups a day", "At most 2 a day", "None a day".
String limitPhrase(ItemDraft d) {
  if (!d.limitKnown) return 'Choose';
  final m = d.tracks.first.measurement;
  final much = d.target == 0
      ? 'None'
      : 'At most ${m.unit == ItemDraft.startUnit ? formatAmount(d.target) : amountWord(d.target, m)}';
  return '$much ${limitPerWord(d.when.rule)}';
}

/// The name of a row in All settings.
String setupName(ItemDraft d, Setup s) => switch (s) {
  Setup.look => 'Colour and icon',
  Setup.what => 'What it is',
  Setup.often => 'How often',
  Setup.limit => 'The limit',
  Setup.time => 'Time of day',
  Setup.start =>
    d.kind == HabitKind.stop
        ? 'Counting from'
        : d.fromLastDone
        ? 'Last done'
        : 'Starts',
  Setup.end => 'Ends',
  Setup.remind => 'Reminder',
  Setup.much => 'How much',
  Setup.vary => 'Day to day',
  Setup.miss => 'If you miss it',
  Setup.who => 'Who does it',
  Setup.note => 'Notes',
};

/// The question a panel answers (rule 30).
String setupQuestion(ItemDraft d, Setup s) => switch (s) {
  Setup.look => 'What should it look like?',
  Setup.what => 'What is it?',
  Setup.often => 'How often?',
  Setup.limit => 'At most how much?',
  Setup.time => 'What time of day?',
  Setup.start =>
    d.kind == HabitKind.stop
        ? 'Counting from when?'
        : d.fromLastDone
        ? 'When did you last do it?'
        : 'When does it start?',
  Setup.end => 'When does it end?',
  Setup.remind => 'Remind you when?',
  Setup.much => 'How much each time?',
  Setup.vary => 'Is it different some days?',
  Setup.miss => 'What if you miss it?',
  Setup.who => 'Who does it?',
  Setup.note => 'Anything to remember?',
};

/// What a row in All settings says is chosen.
String setupValue(
  ItemDraft d,
  Setup s, {
  required String defaultTime,
  bool h24 = false,
}) => switch (s) {
  Setup.look => '',
  Setup.what => kindWord(d.kind),
  Setup.often =>
    d.fromLastDone ? '${rhythmPhrase(d)}, from the last time' : rhythmPhrase(d),
  Setup.limit => limitPhrase(d),
  Setup.time => capitalise(timePhrase(d, h24: h24)),
  Setup.start => switch (d.kind == HabitKind.stop
      ? d.startedOn ?? d.today
      : d.fromLastDone
      ? d.lastDone
      : d.countsFrom) {
    null => 'Not sure, so it starts today',
    final day => dayWord(day, d.today),
  },
  Setup.end => d.endOn == null ? 'Never' : dayWord(d.endOn!, d.today),
  Setup.remind => remindPhrase(d, defaultTime: defaultTime, h24: h24),
  Setup.much => muchPhrase(d),
  Setup.vary => varyPhrase(d, h24: h24),
  Setup.miss => [
    d.waits ? 'It waits' : 'Counts as missed',
    if (d.grace case final n? when n > 0) '${daysWord(n)} extra',
  ].join(', '),
  Setup.who => d.withSomeone ? 'With someone' : 'Just me',
  Setup.note => d.notes.trim().isEmpty ? 'None' : oneLine(d.notes.trim()),
};

String kindWord(HabitKind kind) => switch (kind) {
  HabitKind.build => 'Something to do',
  HabitKind.limit => 'A limit',
  HabitKind.stop => 'Something to stop',
};

/// "Today", "Yesterday", "Sat 28 Nov": a day on its own.
String dayWord(LocalDate day, LocalDate today) =>
    switch (today.daysUntil(day)) {
      0 => 'Today',
      1 => 'Tomorrow',
      -1 => 'Yesterday',
      _ =>
        '${weekdayShort(day.isoWeekday)} ${day.day} ${monthShort(day.month)}'
            '${day.year == today.year ? '' : ' ${day.year}'}',
    };

/// What to expect of something that is never due.
String howItWorks(HabitKind kind) => kind == HabitKind.limit
    ? 'Counts down as you log it, and is never on your list of things to do.'
    : 'The days count by themselves. You only log a slip.';

/// What the main button says: what is missing, or what it will save.
String saveLabel(
  ItemDraft d, {
  required bool editing,
  required bool endsEarly,
}) {
  final name = d.name.trim();
  if (name.isEmpty) return editing ? 'Save' : 'Add';
  if (!d.hasSchedule) return 'Choose how often';
  if (!d.scheduleReady) return 'Pick a day';
  if (!d.limitKnown) return 'Choose a number';
  if (d.varies == VariesBy.list && !d.listReady) return 'Name at least two';
  if (endsEarly) return 'Change the end date';
  return '${editing ? 'Save' : 'Add'} “${oneLine(name, 28)}”';
}

/// "Added. Water plants, first one today. What else?"
String addedLine(String name, LocalDate? first, LocalDate today) =>
    first == null
    ? 'Added. $name. What else?'
    : 'Added. $name, first one ${onDayWord(first, today)}. What else?';
