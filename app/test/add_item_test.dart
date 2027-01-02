// Adding an item, and changing one (UX spec 3.5): one sentence, a panel for
// each answer, and All settings.

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend/state/controller.dart';
import 'package:tend/ui/kit/kit.dart';
import 'package:tend/ui/screens/icon_screen.dart';
import 'package:tend_domain/tend_domain.dart';

import 'support/fixtures.dart';

Finder key(String k) => find.byKey(ValueKey(k));

/// The app on Tuesday 17 Nov 2026 with Add open and [name] typed.
Future<TendController> adding(
  WidgetTester tester,
  String name, {
  DateTime Function()? clock,
}) async {
  final c = await pumpApp(tester, clock: clock);
  await tapKey(tester, 'type-your-own');
  await type(tester, 'name-field', name);
  return c;
}

/// The sentence as it reads.
String sentence(WidgetTester tester) => [
  for (final w in tester.widgetList<SentenceWord>(find.byType(SentenceWord)))
    '${w.text}${w.after}',
].join(' ');

/// What a row of All settings says.
String row(WidgetTester tester, String name) => tester
    .widget<CardRow>(key('row-$name'))
    .semanticLabel!
    .replaceAll(RegExp(', (open|closed)\$'), '');

ItemVersion saved(TendController c) => c.items.single.versions.last;

/// Opens the editor of the only item.
Future<void> edit(WidgetTester tester, Item item) async {
  await tester.pumpAndSettle();
  await tester.tap(find.text('Everything').last);
  await tester.pumpAndSettle();
  await tapKey(tester, 'every-${item.id}');
  await tapKey(tester, 'item-menu');
  await tapKey(tester, 'menu-edit');
}

bool radioOn(WidgetTester tester, String k) =>
    tester.widget<RadioCard>(key(k)).selected;

void main() {
  group('the sentence', () {
    testWidgets('a known name is ready to add, and the page stays for the '
        'next thing', (tester) async {
      final c = await adding(tester, 'Water plants');
      expect(sentence(tester), 'Every 3 days, any time, first one today.');
      expect(key('note-tip'), findsOneWidget);
      await tapKey(tester, 'save');
      expect(c.items.single.name, 'Water plants');
      expect(
        find.text('Added. Water plants, first one today. What else?'),
        findsOneWidget,
      );
      expect(
        tester.widget<TendField>(key('name-field')).controller.text,
        isEmpty,
      );
      await tapKey(tester, 'idea-1');
      expect(find.text('Add “Change bedsheets”'), findsOneWidget);
    });

    testWidgets('how often is asked, never guessed, for a name Tend does not '
        'know', (tester) async {
      final c = await adding(tester, 'Call the dentist');
      expect(find.byType(SentenceWord), findsNothing);
      expect(find.text('How often?'), findsOneWidget);
      expect(find.text('Choose how often'), findsOneWidget);
      await tapKey(tester, 'save');
      expect(c.items, isEmpty);
      await tapKey(tester, 'rhythm-once');
      expect(find.text('By when?'), findsOneWidget);
      await tapKey(tester, 'save');
      expect(saved(c).schedule.rule, const OneTime());
    });

    testWidgets('every 15 days: tap the phrase, type the number', (
      tester,
    ) async {
      final c = await adding(tester, 'Water plants');
      await tapKey(tester, 'word-often');
      expect(key('note-tip'), findsNothing);
      await type(tester, 'every-value', '15');
      expect(sentence(tester), startsWith('Every 15 days,'));
      await tapKey(tester, 'panel-done');
      expect(key('every-value'), findsNothing);
      await tapKey(tester, 'save');
      expect(saved(c).schedule.rule, const AfterCompletion(15, EveryUnit.day));
    });

    testWidgets('AV6a the words that set it up leave the name, or stay', (
      tester,
    ) async {
      final c = await adding(tester, 'Gym every mon, wed and fri at 7:10');
      expect(find.text('It’ll be called “Gym”.'), findsOneWidget);
      expect(
        sentence(tester),
        'Every Mon, Wed and Fri, at 7:10 am, first one tomorrow, '
        'with a reminder.',
      );
      await tapKey(tester, 'note-renamed-action');
      await tapKey(tester, 'save');
      expect(c.items.single.name, 'Gym every mon, wed and fri at 7:10');
      expect(saved(c).schedule.rule, const Weekdays({1, 3, 5}));
      expect(saved(c).schedule.slots, ['07:10']);
    });

    testWidgets('one that is there already says so, and opens', (tester) async {
      final c = await pumpApp(tester);
      final walk = await c.addFromPreset(preset('walk'));
      await tester.pumpAndSettle();
      await tapKey(tester, 'add');
      await type(tester, 'name-field', 'walk');
      await tapKey(tester, 'note-same-action');
      expect(key('name-field'), findsNothing);
      expect(key('item-done'), findsOneWidget);
      expect(c.items.single.id, walk.id);
    });

    testWidgets('closed by accident, it is there next time', (tester) async {
      await adding(tester, 'Water plants');
      await tapKey(tester, 'word-often');
      await type(tester, 'every-value', '9');
      await closeAdd(tester);
      await tapKey(tester, 'type-your-own');
      expect(sentence(tester), startsWith('Every 9 days,'));
      await type(tester, 'name-field', '');
      await closeAdd(tester);
      await tapKey(tester, 'type-your-own');
      expect(find.byType(SentenceWord), findsNothing);
    });
  });

  group('how often', () {
    /// Opens "How often?" on [name] with every kind showing.
    Future<TendController> kinds(
      WidgetTester tester,
      String name,
      String kind,
    ) async {
      final c = await adding(tester, name);
      await tapKey(tester, 'rhythm-more');
      await tapKey(tester, 'rhythm-$kind');
      return c;
    }

    testWidgets('QS33 days of the week start empty and need one', (
      tester,
    ) async {
      final c = await adding(tester, 'Mop');
      await tapKey(tester, 'rhythm-weekdays');
      expect(find.text('Pick a day'), findsOneWidget);
      await tapKey(tester, 'save');
      expect(c.items, isEmpty);
      await tapKey(tester, 'weekday-1');
      await tapKey(tester, 'weekday-4');
      expect(sentence(tester), startsWith('Every Monday and Thursday,'));
      await tapKey(tester, 'save');
      expect(saved(c).schedule.rule, const Weekdays({1, 4}));
    });

    testWidgets('D1 the last day of the month, which waits until done', (
      tester,
    ) async {
      final c = await kinds(tester, 'Library books', 'monthly');
      await tapKey(tester, 'month-day-31');
      expect(key('late-days'), findsOneWidget);
      await tapKey(tester, 'month-day-31');
      expect(key('late-days'), findsNothing);
      await tapKey(tester, 'month-day-last');
      expect(sentence(tester), startsWith('Monthly, on the last day,'));
      await tapKey(tester, 'save');
      expect(saved(c).schedule.rule, const MonthDays({MonthDays.lastDay}));
      expect(saved(c).policy.onMiss, OnMiss.overdue);
    });

    testWidgets('the last Friday of the month', (tester) async {
      final c = await kinds(tester, 'Team lunch', 'monthly');
      await tapKey(tester, 'month-by-weekday');
      await tapKey(tester, 'nth--1');
      await tapKey(tester, 'nth-day-5');
      expect(sentence(tester), startsWith('Monthly, on the last Friday,'));
      await tapKey(tester, 'save');
      expect(saved(c).schedule.rule, const NthWeekday(-1, 5));
    });

    testWidgets('a date each year, 29 February included', (tester) async {
      final c = await kinds(tester, 'Renew the licence', 'yearly');
      await tapKey(tester, 'month-2');
      // February stops at 29.
      await type(tester, 'year-day-value', '31');
      expect(find.text('In other years, on 28 February.'), findsOneWidget);
      await tapKey(tester, 'save');
      expect(saved(c).schedule.rule, const YearDates([YearDate(2, 29)]));
    });

    testWidgets('twice a month', (tester) async {
      final c = await kinds(tester, 'See the folks', 'quota');
      await type(tester, 'times-value', '2');
      await tapKey(tester, 'per-month');
      await tapKey(tester, 'save');
      expect(saved(c).schedule.rule, const PeriodQuota(QuotaPeriod.month));
      expect(saved(c).tracks.single.target!.value, 2);
    });

    testWidgets('G1 a one-off can have a day to do it by', (tester) async {
      final c = await adding(tester, 'Renew passport');
      await tapKey(tester, 'rhythm-once');
      await tapKey(tester, 'once-pick');
      // The calendar opens a week out (Tue 24 Nov); accept it.
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(sentence(tester), startsWith('Just once, by 24 November,'));
      await tapKey(tester, 'save');
      expect(saved(c).schedule.rule, OneTime(d('2026-11-24')));
      expect(c.reads.viewFor(c.items.single).info.profile, Profile.task);
    });

    testWidgets('G1 a one-off with no date is due from today', (tester) async {
      final c = await adding(tester, 'Call the plumber');
      await tapKey(tester, 'rhythm-once');
      await tapKey(tester, 'save');
      expect(dueNow(c).map((r) => r.view.item.name), ['Call the plumber']);
    });
  });

  group('first and last', () {
    testWidgets('CH1a last done a week ago: the next follows from it, and it '
        'is in the history', (tester) async {
      final c = await adding(tester, 'Change bedsheets every 2 weeks');
      await tapKey(tester, 'word-start');
      expect(find.text('When did you last do it?'), findsOneWidget);
      await tapKey(tester, 'start-week');
      expect(sentence(tester), contains('first one on 24 November'));
      await tapKey(tester, 'save');
      final v = c.reads.viewFor(c.items.single);
      expect(v.lastDone, d('2026-11-10'));
      expect(v.isDue, isFalse);
      expect(c.reads.nextDatesOf(v).first.date, d('2026-11-24'));
    });

    testWidgets('it can start later, and end', (tester) async {
      final c = await adding(tester, 'Antibiotics every 8 hours for 7 days');
      expect(c.items, isEmpty);
      expect(sentence(tester), contains('until Monday'));
      await tapKey(tester, 'save');
      expect(saved(c).schedule.endOn, d('2026-11-23'));
      expect(saved(c).schedule.slots, hasLength(3));
    });

    testWidgets('an end before the first one cannot be saved', (tester) async {
      final c = await adding(tester, 'Yoga every sunday until 20 nov');
      expect(find.text('This ends before the first one.'), findsOneWidget);
      expect(find.text('Change the end date'), findsOneWidget);
      await tapKey(tester, 'save');
      expect(c.items, isEmpty);
      expect(find.text('When does it end?'), findsOneWidget);
      await tapKey(tester, 'end-never');
      await tapKey(tester, 'save');
      expect(saved(c).schedule.endOn, isNull);
    });
  });

  group('time of day and the reminder', () {
    testWidgets('parts go together, and a typed time replaces them', (
      tester,
    ) async {
      final c = await adding(tester, 'Take meds daily');
      await tapKey(tester, 'word-time');
      await tapKey(tester, 'slot-evening');
      await tapKey(tester, 'slot-morning');
      expect(sentence(tester), contains('in the morning and evening'));
      await type(tester, 'time-0', '7:');
      expect(sentence(tester), contains('in the morning and evening'));
      await type(tester, 'time-0', '710');
      await tapKey(tester, 'time-add');
      await type(tester, 'time-1', '9pm');
      expect(sentence(tester), contains('at 7:10 am and 9:00 pm'));
      await tapKey(tester, 'time-remove-0');
      expect(sentence(tester), contains('at 9:00 pm'));
      await tapKey(tester, 'save');
      expect(saved(c).schedule.slots, ['21:00']);
    });

    testWidgets('CU1 after something, in the person’s own words', (
      tester,
    ) async {
      final c = await adding(tester, 'Stretch daily');
      await tapKey(tester, 'word-time');
      await tapKey(tester, 'cue-after breakfast');
      expect(sentence(tester), contains('after breakfast'));
      await tapKey(tester, 'cue-own');
      await type(tester, 'cue-words', 'the gym');
      expect(sentence(tester), contains('after the gym'));
      await tapKey(tester, 'save');
      expect(saved(c).schedule.cue, 'after the gym');
      await closeAdd(tester);
      expect(find.textContaining('After the gym'), findsOneWidget);
    });

    testWidgets('one a day at a time for both parts gives a row for each', (
      tester,
    ) async {
      final c = await adding(tester, 'Take meds morning and evening');
      await tapKey(tester, 'save');
      expect(saved(c).schedule.slots, ['morning', 'evening']);
      await closeAdd(tester);
      expect(find.text('Take meds'), findsNWidgets(2));
      await tester.tap(find.bySemanticsLabel(RegExp('^Mark done')).first);
      await tester.pumpAndSettle();
      expect(c.data.entries.single.slot, 'morning');
      expect(dueNow(c).single.slot, 'evening');
    });

    List<Reminder> reminders(TendController c) => c.data.reminders.toList();

    testWidgets('RM1a 45 minutes before, asking again', (tester) async {
      final c = await adding(tester, 'Pills daily at 8am');
      await tapKey(tester, 'word-remind');
      await tapKey(tester, 'lead-other');
      await type(tester, 'before-value', '45');
      await tapKey(tester, 'repeat-keep');
      await type(tester, 'again-value', '20');
      await type(tester, 'again-times-value', '2');
      expect(sentence(tester), contains('with a reminder 45 min before'));
      expect(find.text('Every day · 8:00 am'), findsOneWidget);
      await tapKey(tester, 'save');
      final r = reminders(c).single;
      expect(r.rule, const AtSlot('08:00', offsetMinutes: -45));
      expect(r.repeat, const ReminderRepeat(everyMinutes: 20, times: 2));
    });

    testWidgets('any time has none until asked, then a time of its own', (
      tester,
    ) async {
      final c = await adding(tester, 'Read daily');
      await tapKey(tester, 'all-settings');
      expect(row(tester, 'remind'), 'Reminder: None');
      await tapKey(tester, 'row-remind');
      expect(key('reminder-preview'), findsNothing);
      await tapKey(tester, 'lead-atTheTime');
      expect(row(tester, 'remind'), 'Reminder: At 9:00 am');
      // Nothing to be a while before, with no time of day.
      expect(key('lead-hourBefore'), findsNothing);
      await type(tester, 'remind-at-0', '8:30pm');
      await tapKey(tester, 'save');
      expect(reminders(c).single.rule, const AtTime('20:30'));
    });

    testWidgets('the day before', (tester) async {
      final c = await adding(tester, 'Bins every tuesday');
      await tapKey(tester, 'all-settings');
      await tapKey(tester, 'row-remind');
      await tapKey(tester, 'lead-dayBefore');
      expect(find.textContaining('Tomorrow, '), findsOneWidget);
      await tapKey(tester, 'save');
      expect(reminders(c).single.rule, isA<DayBefore>());
    });

    testWidgets('turned off by hand, it stays off when the time changes', (
      tester,
    ) async {
      final c = await adding(tester, 'Read daily at 9pm');
      await tapKey(tester, 'word-remind');
      await tapKey(tester, 'lead-none');
      await tapKey(tester, 'word-time');
      await tapKey(tester, 'slot-morning');
      expect(sentence(tester), contains('no reminder'));
      await tapKey(tester, 'save');
      expect(reminders(c), isEmpty);
    });

    testWidgets('QS93 the preview snooze says the snooze setting', (
      tester,
    ) async {
      final c = await adding(tester, 'Teeth daily at 9pm');
      await c.saveSettings(c.settings.copyWith(snoozeMinutes: 30));
      await tester.pumpAndSettle();
      await tapKey(tester, 'word-remind');
      expect(tester.widget<Text>(key('preview-snooze')).data, 'In 30 min');
    });
  });

  group('the look', () {
    testWidgets('AP1 colour, icon, a count and a note', (tester) async {
      final c = await adding(tester, 'Read daily');
      await tapKey(tester, 'look');
      await tapKey(tester, 'colour-violet');
      await tapKey(tester, 'icon-book');
      await tapKey(tester, 'all-settings');
      await tapKey(tester, 'row-much');
      await tapKey(tester, 'measure-count');
      await type(tester, 'target-value', '30');
      await type(tester, 'unit-field', 'pages');
      await tapShown(tester, 'row-note');
      await type(tester, 'note-field', 'The blue book');
      await tapKey(tester, 'save');
      final item = c.items.single;
      expect((item.colour, item.icon), ('violet', 'book'));
      expect(item.notes, 'The blue book');
      final track = saved(c).tracks.single;
      expect(track.measurement.type, MeasureType.count);
      expect(track.measurement.unit, 'pages');
      expect(track.target!.value, 30);
    });

    testWidgets('AP1 any icon can be found and picked from all of them', (
      tester,
    ) async {
      final c = await adding(tester, 'Something daily');
      await tapKey(tester, 'look');
      expect(key('icon-chess'), findsNothing);
      await tapKey(tester, 'all-icons');
      expect(find.text('Health and self-care'), findsOneWidget);
      await type(tester, 'icon-search', 'zzzz');
      expect(
        find.text('No icon for that. Try a simpler word.'),
        findsOneWidget,
      );
      await type(tester, 'icon-search', 'chess');
      await tapKey(tester, 'icon-chess');
      // Shown with the common ones, and still there after another is tried.
      await tapKey(tester, 'icon-book');
      await tapKey(tester, 'icon-chess');
      await tapKey(tester, 'save');
      expect(c.items.single.icon, 'chess');
    });

    testWidgets('AP2 the icon on show follows the name and is what is saved', (
      tester,
    ) async {
      final c = await adding(tester, 'Practise guitar daily');
      await tapKey(tester, 'look');
      expect(tester.widget<IconChoice>(key('icon-music')).selected, isTrue);
      await tapKey(tester, 'save');
      expect(c.items.single.icon, 'music');
    });
  });

  group('if you miss it', () {
    Future<TendController> miss(WidgetTester tester, String name) async {
      final c = await adding(tester, name);
      await tapKey(tester, 'all-settings');
      await tapShown(tester, 'row-miss');
      return c;
    }

    testWidgets('D1 U6 it starts on the default and can be changed', (
      tester,
    ) async {
      final c = await miss(tester, 'Library books monthly');
      // Monthly: by default it waits until done.
      expect(radioOn(tester, 'miss-overdue'), isTrue);
      await tapShown(tester, 'miss-fail');
      expect(row(tester, 'miss'), 'If you miss it: Counts as missed');
      await tapKey(tester, 'save');
      expect(saved(c).policy.onMiss, OnMiss.fail);
      expect(saved(c).policy.trackStreak, isTrue);
    });

    testWidgets('L2b while paused shows only while it waits, and is saved', (
      tester,
    ) async {
      final c = await miss(tester, 'Library books monthly');
      expect(key('paused-waits'), findsOneWidget);
      await tapShown(tester, 'miss-fail');
      expect(key('paused-deadline'), findsNothing);
      await tapShown(tester, 'miss-overdue');
      await tapShown(tester, 'paused-deadline');
      await tapKey(tester, 'save');
      expect(saved(c).policy.pauseLateness, PauseLateness.keepsDeadline);
    });

    testWidgets('D1 a one-off always waits, so there is no miss to choose', (
      tester,
    ) async {
      final c = await miss(tester, 'Call the plumber once');
      expect(key('miss-fail'), findsNothing);
      expect(key('paused-waits'), findsOneWidget);
      await type(tester, 'grace-value', '4');
      await tapKey(tester, 'save');
      expect(saved(c).policy.graceDays, 4);
    });
  });

  group('changing an item', () {
    testWidgets('every setting is on one page, and a plain save changes '
        'nothing', (tester) async {
      final c = await pumpApp(tester);
      final item = (await c.addItem(
        name: 'Service the boiler',
        schedule: const Schedule(YearDates([YearDate(3, 4), YearDate(9, 10)])),
      ))!;
      await edit(tester, item);
      expect(find.text('Change'), findsOneWidget);
      expect(key('row-what'), findsNothing);
      expect(
        row(tester, 'often'),
        'How often: Every year on 4 March and 10 September',
      );
      await tapKey(tester, 'save');
      expect(c.items.single.versions, hasLength(1));
    });

    testWidgets('F17 picking the same rhythm again keeps its dates', (
      tester,
    ) async {
      final c = await pumpApp(tester);
      final item = (await c.addItem(
        name: 'Wash the car',
        schedule: Schedule(Every(2, EveryUnit.week, LocalDate(2026, 11, 3))),
      ))!;
      await edit(tester, item);
      await tapKey(tester, 'row-often');
      await tapKey(tester, 'from-last');
      await tapKey(tester, 'from-fixed');
      await type(tester, 'every-value', '3');
      await type(tester, 'every-value', '2');
      await tapKey(tester, 'save');
      expect(c.items.single.versions, hasLength(1));
      expect((saved(c).schedule.rule as Every).anchor, d('2026-11-03'));
    });

    testWidgets('QS54 a chore shown early is saved', (tester) async {
      // The edit comes after the item was made, as on a phone; with a frozen
      // clock the two versions would tie and a random id would pick one.
      var now = t0;
      final c = await pumpApp(tester, clock: () => now);
      final item = await c.addFromPreset(preset('fridge'));
      now = t0.add(const Duration(seconds: 5));
      await edit(tester, item);
      await tapShown(tester, 'row-miss');
      await type(tester, 'warn-value', '14');
      await tapKey(tester, 'save');
      final after = c.reads.itemById(item.id)!;
      expect(
        currentVersion(after, after.firstStart.addDays(400)).warnBefore,
        14,
      );
    });

    testWidgets('its note and its last day can be changed, and its page says '
        'them', (tester) async {
      var now = t0;
      final c = await pumpApp(tester, clock: () => now);
      final item = await c.addFromPreset(preset('walk'));
      now = t0.add(const Duration(seconds: 5));
      await edit(tester, item);
      await tapShown(tester, 'row-note');
      await type(tester, 'note-field', 'Round the lake');
      await tapShown(tester, 'row-end');
      await tapShown(tester, 'end-month');
      await tapKey(tester, 'save');
      expect(c.items.single.notes, 'Round the lake');
      expect(saved(c).schedule.endOn, d('2026-12-16'));
      expect(find.text('Round the lake'), findsOneWidget);
    });
  });

  testWidgets('every panel fits a small phone at the largest text', (
    tester,
  ) async {
    await adding(tester, 'Run 5 km every mon, wed and fri at 7:10');
    phoneSize(tester, const Size(320, 640));
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tapKey(tester, 'all-settings');
    for (final s in [
      'what',
      'often',
      'time',
      'start',
      'end',
      'remind',
      'much',
      'vary',
      'miss',
      'note',
    ]) {
      await tester.scrollUntilVisible(
        key('row-$s'),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await tapShown(tester, 'row-$s');
      expect(tester.takeException(), isNull, reason: s);
      expect(key('panel-$s'), findsOneWidget, reason: s);
      await tapShown(tester, 'row-$s');
    }
  });
}
