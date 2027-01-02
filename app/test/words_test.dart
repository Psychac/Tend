import 'dart:io';

// QS12: everything the app says built from domain values. The domain
// returns values (ItemStatus, schedules, slots); these are the words.

import 'package:flutter_test/flutter_test.dart';
import 'package:tend/words/words.dart';
import 'package:tend_domain/tend_domain.dart';

import 'support/fixtures.dart' show d;

ItemVersion ver(Schedule schedule, {List<Track>? tracks}) => draftVersion(
  itemId: 'i',
  from: d('2026-11-01'),
  schedule: schedule,
  tracks: tracks ?? [Track.check()],
);

Track count(num v) => Track(
  id: 'main',
  measurement: const Measurement(MeasureType.count),
  target: Target(Comparator.atLeast, v),
);

Schedule daily({List<String> slots = const []}) =>
    Schedule(Every(1, EveryUnit.day, d('2026-11-01')), slots: slots);

void main() {
  group('days that differ', () {
    const sat = DateTime.saturday;
    final everyDay = Every(1, EveryUnit.day, d('2026-11-01'));
    String? amount(Map<int, num> byDay, {ScheduleRule? rule}) =>
        varyingAmount(rule ?? everyDay, amountTrack(5, 'km', byDay: byDay));
    String sentence(Map<int, String> names, {Track? track}) => versionSentence(
      ver(
        Schedule(everyDay, variations: Variations.byWeekday(names)),
        tracks: [track ?? Track.check()],
      ),
    );

    test('G3 one or two days are named, more are a range', () {
      expect(amount({}), isNull);
      expect(amount({sat: 10}), '5 km, 10 on Sat');
      expect(amount({2: 6, sat: 10}), '5 km, 6 on Tue, 10 on Sat');
      expect(amount({1: 7, 2: 6, sat: 10}), '5 to 10 km, varies by day');
    });

    test('G3 the usual amount is not said when no day has it', () {
      const two = Weekdays({2, sat});
      expect(amount({2: 6, sat: 10}, rule: two), '6 to 10 km, varies by day');
      expect(amount({2: 10, sat: 10}, rule: two), '10 km');
      expect(amount({1: 9}, rule: two), isNull); // Monday is off
    });

    test('G3 minutes and a plain count', () {
      expect(
        varyingAmount(everyDay, minutesTrack(20, byDay: {sat: 45})),
        '20 min, 45 on Sat',
      );
      expect(
        varyingAmount(everyDay, countTrack(3, byDay: {sat: 4})),
        '3 times, 4 on Sat',
      );
    });

    test('VR1 the schedule sentence says which days are named', () {
      expect(sentence({}), 'Every day');
      expect(sentence({sat: 'Long run'}), 'Every day · Long run on Sat');
      expect(sentence({1: 'A', 2: 'B', 3: 'C'}), 'Every day · varies by day');
      expect(
        sentence({
          sat: 'Long run',
        }, track: amountTrack(5, 'km', byDay: {sat: 10})),
        'Every day · 5 km, 10 on Sat · Long run on Sat',
      );
    });

    test('VR2 a reminder says the day\'s name and amount', () {
      const km = Measurement(MeasureType.quantity, unit: 'km');
      expect(
        reminderLine(
          daily(),
          clock: '08:00',
          name: 'Long run',
          amount: (10, km),
        ),
        'Long run · 10 km · 8:00 am',
      );
      expect(reminderLine(daily(), name: 'Long run'), 'Tomorrow: Long run');
    });
  });

  test('QS106 one way to say days before and a due date', () {
    expect(daysBeforeWord(0), 'On the day');
    expect(daysBeforeWord(1), 'A day before'); // never "1 days before"
    expect(daysBeforeWord(3), '3 days before');
    expect(daysBeforeWord(14), 'Two weeks before');
    expect(dueByWord(LocalDate(2026, 12, 1)), 'by Tue 1 Dec');
    final slips = <String>[
      for (final f in Directory('lib/ui').listSync(recursive: true))
        if (f is File &&
            f.path.endsWith('.dart') &&
            RegExp(r"days before'|label: \(p\) => p\.name")
                .hasMatch(f.readAsStringSync()))
          f.path,
    ];
    expect(slips, isEmpty);
  });

  group('shared pieces (QS41)', () {
    test('QS41 numbers, capitals, ordinals and units are written once', () {
      expect(formatAmount(3.0), '3');
      expect(formatAmount(2.5), '2.5');
      expect(capitalise('evening'), 'Evening');
      expect(lowerFirst('Morning and evening'), 'morning and evening');
      expect([1, 2, 3, 4, 11, 12, 13, 21, 22].map(ordinal), [
        '1st',
        '2nd',
        '3rd',
        '4th',
        '11th',
        '12th',
        '13th',
        '21st',
        '22nd',
      ]);
      expect(monthDayWord(MonthDays.lastDay), 'last day');
      expect(everyUnitWord(EveryUnit.week, 1), 'week');
      expect(everyUnitWord(EveryUnit.week, 3), 'weeks');
      expect(quotaPeriodWord(QuotaPeriod.month), 'month');
      expect(todaySectionTitle(TodaySection.now), 'Now');
      expect(dateLine(d('2026-12-04')), 'Friday 4 December');
    });

    test('UX 3.1 the title says what is for now, and the rest once', () {
      (String, String) head(
        int now,
        int later, {
        int total = 9,
        int anyDay = 0,
        bool evening = true,
      }) {
        final h = todayHeadline(
          now: now,
          later: later,
          total: total,
          anyDay: anyDay,
          evening: evening,
        );
        return (h.title, h.line);
      }

      expect(head(3, 2), ('3 things now', '2 more this evening'));
      expect(head(1, 0), ('1 thing now', 'Nothing after that'));
      expect(head(1, 1, evening: false), ('1 thing now', '1 more later today'));
      expect(head(0, 1), ('Nothing until evening', '1 thing then'));
      expect(head(0, 2, evening: false), (
        'Nothing right now',
        '2 things later today',
      ));
      expect(head(0, 0), (
        'That’s today done',
        'Nothing else needs you until tomorrow',
      ));
      expect(head(0, 0, total: 0, anyDay: 1), (
        'Nothing due today',
        '1 thing if you have the time',
      ));
    });

    test('UX 3.1 when it is back, and what else is taken care of', () {
      final thu = d('2026-12-10');
      expect(onDayWord(d('2026-12-11'), thu), 'tomorrow');
      expect(onDayWord(d('2026-12-13'), thu), 'on Sunday');
      expect(onDayWord(d('2026-12-19'), thu), 'on 19 December');
      expect(onDayWord(d('2027-02-01'), thu), 'on 1 February 2027');
      expect(byDayWord(d('2026-12-13'), thu), 'by Sunday');
      expect(takenCareOf(1, next: 'Vacuum', on: d('2026-12-12'), today: thu), (
        title: '1 other thing is taken care of',
        line: 'Next is Vacuum, on Saturday',
      ));
      expect(namesLine(['A']), 'A');
      expect(namesLine(['A', 'B', 'C', 'D']), 'A, B, C and D');
      expect(namesLine(['A', 'B', 'C', 'D', 'E']), 'A, B, C and 2 more');
    });

    test('QS41 the add screen time and reminder words', () {
      expect(timeWord(const []), 'anytime');
      expect(timeWord(const ['evening']), 'in the evening');
      expect(timeWord(const ['08:00']), 'at 8:00 am');
      const on = ReminderChoice();
      expect(
        reminderWord(on, const ['evening'], defaultTime: '09:00'),
        'In the evening',
      );
      expect(
        reminderWord(on, const [], defaultTime: '09:00', h24: true),
        'At 09:00',
      );
      expect(
        reminderWord(on.copyWith(lead: ReminderLead.quarterBefore), const [
          '08:00',
        ], defaultTime: '09:00'),
        '15 min before, at 8:00 am',
      );
    });
  });

  group('times of day', () {
    test('QS39 hours and parts of the day follow the clock and settings', () {
      expect(hourLabel(0), 'Midnight');
      expect(hourLabel(5), '5 am');
      expect(hourLabel(5, h24: true), '05:00');
      expect(hourLabel(12), 'Noon');
      expect(hourLabel(17), '5 pm');
      final s = UserSettings();
      expect(dayPartHours('morning', s), 'Before noon');
      expect(dayPartHours('afternoon', s), 'Noon to 5 pm');
      expect(dayPartHours('evening', s), 'After 5 pm');
      expect(dayPartHours('afternoon', s, h24: true), '12:00 to 17:00');
      final late = UserSettings(afternoonStartHour: 13, eveningStartHour: 18);
      expect(dayPartHours('morning', late), 'Before 1 pm');
      expect(dayPartHours('evening', late, h24: true), 'After 18:00');
    });

    test('S slot labels, on either clock', () {
      expect(slotLabel('morning'), 'Morning');
      expect(slotLabel('20:30'), '8:30 pm');
      expect(slotLabel('00:05'), '12:05 am');
      expect(slotLabel('20:30', h24: true), '20:30');
      expect(slotLabel('evening', h24: true), 'Evening');
    });

    test('6.4 a slots sentence reads naturally', () {
      expect(slotsSentence(['morning', 'evening']), 'Morning and evening');
      expect(
        slotsSentence(['08:00', '13:00', '20:30']),
        '8:00 am, 1:00 pm and 8:30 pm',
      );
      expect(slotsSentence([]), '');
    });

    test('a slots sentence on the 24-hour clock', () {
      expect(slotsSentence(['08:00', '20:30'], h24: true), '08:00 and 20:30');
    });

    test('RM3 the snooze button says how long', () {
      expect(snoozeLabel(60), 'In 1 hour');
      expect(snoozeLabel(120), 'In 2 hours');
      expect(snoozeLabel(30), 'In 30 min');
    });
  });

  group('calendar words', () {
    test('Sunday is 7 or 0; the rest match DateTime', () {
      expect(weekdayName(DateTime.monday), 'Monday');
      expect(weekdayShort(DateTime.sunday), 'Sun');
      expect(weekdayShort(0), 'Sun');
      expect(weekdayLetter(d('2026-11-18').weekday0), 'W');
      expect(weekdayLetter(8), 'M');
      expect(monthName(1), 'January');
      expect(monthShort(12), 'Dec');
    });
  });

  group('sentences (UX 3.5)', () {
    String s(ScheduleRule r) => scheduleSentence(Schedule(r));

    test('formatDate is relative when close and absolute otherwise', () {
      final today = d('2026-11-19');
      expect(formatDate(d('2026-11-19'), today), 'today');
      expect(formatDate(d('2026-11-20'), today), 'tomorrow');
      expect(formatDate(d('2026-11-18'), today), 'yesterday');
      expect(formatDate(d('2026-11-22'), today), 'Sun');
      expect(formatDate(d('2026-11-30'), today), 'Mon 30 Nov');
      expect(formatDate(d('2026-11-10'), today), '10 Nov');
    });

    test('daysAgo', () {
      expect(daysAgo(d('2026-11-19'), d('2026-11-19')), 'today');
      expect(daysAgo(d('2026-11-18'), d('2026-11-19')), 'yesterday');
      expect(daysAgo(d('2026-11-15'), d('2026-11-19')), '4 days ago');
    });

    test('Every reads in plain words', () {
      expect(s(Every(1, EveryUnit.day, d('2026-11-01'))), 'Every day');
      expect(
        s(Every(2, EveryUnit.week, d('2026-11-22'))),
        'Every 2 weeks on Sunday',
      );
      expect(
        s(Every(1, EveryUnit.month, d('2026-11-01'))),
        'Every month on the 1st',
      );
      expect(
        s(Every(2, EveryUnit.month, d('2026-01-31'))),
        'Every 2 months on the 31st',
      );
      expect(
        s(Every(1, EveryUnit.year, d('2026-03-14'))),
        'Every year on 14 Mar',
      );
      expect(s(Every(3, EveryUnit.day, d('2026-03-14'))), 'Every 3 days');
      expect(s(Every(3, EveryUnit.day, d('2026-11-01'))), 'Every 3 days');
    });

    test('Weekdays', () {
      expect(s(const Weekdays({1, 2, 3, 4, 5, 6, 7})), 'Every day');
      expect(s(const Weekdays({5, 1, 3})), 'Every Mon, Wed, Fri');
    });

    test('MonthDays, NthWeekday and YearDates', () {
      expect(s(const MonthDays({1, 15})), 'On the 1st, 15th of each month');
      expect(
        s(const MonthDays({22, MonthDays.lastDay})),
        'On the 22nd, last day of each month',
      );
      expect(
        s(const NthWeekday(2, DateTime.tuesday)),
        'The 2nd Tuesday of each month',
      );
      expect(
        s(const NthWeekday(-1, DateTime.friday)),
        'The last Friday of each month',
      );
      expect(s(const YearDates([YearDate(12, 25)])), 'Every year on 25 Dec');
    });

    test('the rest', () {
      expect(s(const PeriodQuota(QuotaPeriod.week)), 'Any days in the week');
      expect(
        s(const AfterCompletion(2, EveryUnit.week)),
        'Every 2 weeks, from the last time',
      );
      expect(
        s(const AfterCompletion(1, EveryUnit.month)),
        'Every month, from the last time',
      );
      expect(s(const OneTime()), 'Just once');
      expect(s(OneTime(d('2026-12-01'))), 'Just once, by Tue 1 Dec');
      expect(s(const AsNeeded()), 'No schedule');
      expect(s(SpecificDates([d('2026-12-01')])), 'On 1 date');
    });

    test('a count-per-period habit reads as its target', () {
      expect(quotaSentence(QuotaPeriod.week, 3), '3 times a week');
      expect(quotaSentence(QuotaPeriod.month, 1), 'Once a month');
      final v = ver(
        const Schedule(PeriodQuota(QuotaPeriod.week)),
        tracks: [count(3)],
      );
      expect(versionSentence(v), '3 times a week');
    });
  });

  test('N7 a typed "daily" reads as every day', () {
    expect(parseTypedSchedule('daily', d('2026-11-24'))!.sentence, 'Every day');
  });

  group('the line under a reminder (UX spec 4)', () {
    test('a set time shows the schedule and that time', () {
      expect(reminderLine(daily(), clock: '09:00'), 'Every day · 9:00 am');
      expect(reminderLine(daily(), clock: '18:30'), 'Every day · 6:30 pm');
      expect(
        reminderLine(daily(), clock: '18:30', h24: true),
        'Every day · 18:30',
      );
    });

    test('the day before says tomorrow, with no time', () {
      expect(
        reminderLine(const Schedule(Weekdays({3}))),
        'Tomorrow, every Wed',
      );
    });
  });

  group('status lines (UX spec 3.1)', () {
    final today = d('2026-11-16');
    String say(ItemStatus s) => statusText(s, today);

    test('each status in words', () {
      expect(say(const StatusSkipped()), 'Skipped');
      expect(say(StatusOverdue(6, d('2026-11-10'))), '6 waiting, since 10 Nov');
      expect(say(StatusOverdue(1, d('2026-11-14'))), 'Waiting since 14 Nov');
      expect(say(const StatusLastLogged(null)), 'Not logged yet');
      expect(say(StatusLastLogged(d('2026-11-12'))), 'Last: 4 days ago');
      expect(say(StatusLastLogged(today)), 'Last: today');
      expect(say(const StatusSinceSlip(0)), 'Counting from today');
      expect(say(const StatusSinceSlip(1)), '1 day');
      expect(say(const StatusSinceSlip(12)), '12 days');
      expect(say(const StatusLimit(2)), '2 left today');
      expect(say(const StatusLimit(0, unit: 'min')), 'None left today');
      expect(say(const StatusLimit(-1, unit: 'times')), '1 over today');
      expect(
        say(const StatusLimit(25, unit: 'min', period: QuotaPeriod.week)),
        '25 min left this week',
      );
      expect(
        say(const StatusQuota(2, 3, QuotaPeriod.week)),
        '2 of 3 this week',
      );
      expect(say(const StatusStreak(0, 0)), 'Start your streak');
      expect(say(const StatusStreak(2, 2)), 'Streak 2 · best 2');
    });

    test('an amount reads its unit and period', () {
      expect(
        say(
          const StatusAmount(
            done: 3,
            target: 8,
            type: MeasureType.quantity,
            unit: 'glasses',
            periodDays: 1,
          ),
        ),
        '3 of 8 glasses today',
      );
      expect(
        say(
          const StatusAmount(
            done: 600,
            target: 1800,
            type: MeasureType.duration,
            periodDays: 1,
          ),
        ),
        '10 of 30 min today',
      );
      // Minutes saved by the add screen are not divided again.
      expect(
        say(
          const StatusAmount(
            done: 10,
            target: 20,
            type: MeasureType.duration,
            unit: 'min',
            periodDays: 1,
          ),
        ),
        '10 of 20 min today',
      );
      expect(
        say(
          const StatusAmount(
            done: 1,
            target: 3,
            type: MeasureType.count,
            periodDays: 7,
          ),
        ),
        '1 of 3 this week',
      );
    });

    test('CH2 a chore says when it is coming up, then when it was done', () {
      expect(
        say(StatusChore(lastDone: d('2026-11-02'))),
        'Due today · last done 2 Nov',
      );
      expect(
        statusText(
          StatusChore(next: d('2026-05-30'), lastDone: d('2026-03-01')),
          d('2026-05-23'),
        ),
        'Due soon, Sat 30 May · last done 1 Mar',
      );
    });

    test('next and last, either may be missing', () {
      expect(
        say(StatusNextLast(next: d('2026-11-17'), lastDone: d('2026-11-15'))),
        'Next: tomorrow · last done yesterday',
      );
      expect(say(const StatusNextLast()), '');
    });

    test('a slot row starts with its slot', () {
      final item = Item(
        id: 'i',
        structure: Structure.simple,
        name: 'Thing',
        timezone: 'UTC',
        createdBy: 'u',
        createdAt: DateTime.utc(2026, 11),
        versions: [
          frozenVersion(Structure.simple, ver(daily(slots: ['evening']))),
        ],
      );
      final v = buildItemView(item, entries: const [], today: today);
      expect(statusLine(v, slot: 'evening'), 'Evening · Start your streak');
      expect(
        statusLine(v, slot: '20:30', h24: true),
        '20:30 · Start your streak',
      );
    });
  });
}
