// Limits and things to stop on the screens (UX spec 3.10; domain spec AV1 to
// AV7): setting one up, its tile, its sheet and yesterday's question.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend/data/store.dart';
import 'package:tend/platform/notifications.dart';
import 'package:tend/platform/today_widget.dart';
import 'package:tend/state/controller.dart';
import 'package:tend/state/item_draft.dart';
import 'package:tend/state/reminders.dart';
import 'package:tend/ui/screens/add_item_screen.dart';
import 'package:tend/ui/screens/item_detail_screen.dart';
import 'package:tend/words/words.dart';
import 'package:tend_domain/tend_domain.dart';

import 'reminders_test.dart' show FakePort;
import 'support/fixtures.dart';

Finder key(String k) => find.byKey(ValueKey(k));

/// What is read out for [label] alone: its neighbours are read with it.
Finder said(String label) => find.byWidgetPredicate(
  (w) => w is Semantics && w.properties.label == label,
);

const avoid = Policy(behaviour: Behaviour.avoidLimit);

Future<Item> addLimit(
  TendController c, {
  String name = 'Coffee',
  num n = 2,
  ScheduleRule? rule,
}) async => (await c.addItem(
  name: name,
  schedule: Schedule(rule ?? Every(1, EveryUnit.day, c.today)),
  tracks: [countTrack(n, unit: 'times', atMost: true)],
  policy: avoid,
))!;

Future<Item> addStop(TendController c, {LocalDate? from}) async =>
    (await c.addItem(
      name: 'Smoking',
      schedule: Schedule(Every(1, EveryUnit.day, from ?? c.today)),
      tracks: [stopTrack()],
      policy: avoid,
      startedOn: from,
    ))!;

/// The app, with a clock a second on at each look, so no two taps are one
/// (E8). [ago] is how many days before 17 Nov it starts.
class Stage {
  late TendController c;
  DateTime now = t0;

  Future<void> start(WidgetTester tester, {int ago = 0}) async {
    now = t0.subtract(Duration(days: ago));
    c = await pumpApp(
      tester,
      clock: () => now = now.add(const Duration(seconds: 1)),
    );
  }

  Future<void> today(WidgetTester tester) async {
    now = t0;
    c.refresh();
    await tester.pumpAndSettle();
  }
}

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

Future<void> tapCircle(WidgetTester tester, String name) async {
  await tester.tap(circleOf(name));
  await tester.pumpAndSettle();
}

Future<void> hold(WidgetTester tester, String text) async {
  await tester.longPress(find.text(text));
  await tester.pumpAndSettle();
}

void main() {
  final today = d('2026-11-17');

  group('the draft', () {
    ItemDraft typed(String text) => ItemDraft(today: today)..typeName(text);

    test('AV6 typing fills in the kind, the number and how often', () {
      final x = typed('max 3 takeaways a week');
      expect((x.kind, x.name), (HabitKind.limit, 'Takeaways'));
      expect(x.schedule.rule, const PeriodQuota(QuotaPeriod.week));
      expect(x.tracks.single, countTrack(3, unit: 'times', atMost: true));
      expect(x.policy.behaviour, Behaviour.avoidLimit);
      x.typeName('max 1 hour of games a day');
      expect((x.name, x.howCounted, x.target), ('Games', HowCounted.time, 60));
      expect(x.limitPer, isNull);
      x.typeName('no smoking');
      expect((x.kind, x.name), (HabitKind.stop, 'Smoking'));
      expect(x.tracks.single, stopTrack());
      x.typeName('Walk');
      expect((x.kind, x.name), (HabitKind.build, 'Walk'));
      expect(x.policy.behaviour, Behaviour.build);
    });

    test('AV6 what was changed by hand stays as typing goes on', () {
      final x = typed('max 2 coffees')..target = 4;
      x.typeName('max 2 coffees ');
      expect(x.target, 4);
      // Not a limit after all: the whole text is the name, and stays so.
      final y = typed('no smoking')..pickKind(HabitKind.build);
      expect((y.kind, y.name), (HabitKind.build, 'no smoking'));
      y.typeName('no smoking area sign');
      expect((y.kind, y.name), (HabitKind.build, 'no smoking area sign'));
      // Picked first, typed after.
      final z = ItemDraft(today: today)..pickKind(HabitKind.limit);
      z.typeName('max 5 sweets a week');
      expect((z.target, z.limitPer), (5, QuotaPeriod.week));
    });

    test('going to a limit and back keeps what was set up', () {
      final x = typed('Run')
        ..edit((d) => d.countBy(HowCounted.amount))
        ..edit((d) => d.unit = 'km')
        ..edit((d) => d.setTargetOn(DateTime.saturday, 10))
        ..edit((d) => d.toggleSlot('morning'));
      final (schedule, tracks) = (x.schedule, x.tracks);
      x.pickKind(HabitKind.limit);
      expect(x.tracks.single, countTrack(2, unit: 'times', atMost: true));
      expect(x.schedule.slots, isEmpty);
      expect(x.missApplies || x.waits || x.canAlternate, isFalse);
      x.pickKind(HabitKind.build);
      expect(x.schedule, schedule);
      expect(x.tracks, tracks);
    });

    test('AV4 none on some days is a limit; none on every day is not', () {
      final x = typed('max 2 coffees')
        ..edit((d) => d.setTargetOn(DateTime.saturday, 4))
        ..edit((d) => d.target = 0);
      expect(x.target, 0);
      x.edit((d) => d.sameAsOtherDays(DateTime.saturday));
      expect(x.target, 1);
    });

    test(
      'an edit that changes nothing is no edit, and keeps the kind',
      () async {
        final c = await make();
        for (final item in [
          await addLimit(c),
          await addLimit(c, rule: const PeriodQuota(QuotaPeriod.week)),
          await addStop(c, from: d('2026-10-01')),
        ]) {
          final x = ItemDraft.of(
            item,
            today: today,
            reminder: c.reads.reminderChoiceFor(item),
          );
          expect(x.canPickKind, isFalse);
          expect(x.kind, kindOf(item.versions.single));
          await c.updateItem(
            item,
            name: 'Renamed',
            schedule: x.schedule,
            tracks: x.tracks,
            policy: x.policy,
            extra: x.extra,
          );
          final after = c.reads.itemById(item.id)!;
          expect(after.name, 'Renamed');
          expect(after.versions, hasLength(1));
        }
      },
    );
  });

  group('words', () {
    String say(ScheduleRule rule, Track track) => versionSentence(
      draftVersion(
        itemId: 'i',
        from: today,
        schedule: Schedule(rule),
        tracks: [track],
        policy: avoid,
      ),
    );
    final daily = Every(1, EveryUnit.day, today);

    test('what a limit is', () {
      Track cups(num n, [Map<int, num> byDay = const {}]) =>
          countTrack(n, unit: 'cups', byDay: byDay, atMost: true);
      expect(say(daily, countTrack(2, atMost: true)), 'At most 2 a day');
      expect(say(daily, cups(2)), 'At most 2 cups a day');
      expect(
        say(const PeriodQuota(QuotaPeriod.week), cups(3)),
        'At most 3 cups a week',
      );
      expect(
        say(daily, minutesTrack(60, atMost: true)),
        'At most 60 min a day',
      );
      expect(say(daily, cups(2, {6: 4})), 'At most 2 cups, 4 on Sat · A day');
      expect(say(daily, cups(0, {6: 2})), 'None, 2 on Sat · A day');
      expect(say(daily, stopTrack()), 'Counting the days');
    });
  });

  group('adding', () {
    Future<Stage> open(WidgetTester tester) async {
      final s = Stage();
      await s.start(tester);
      Navigator.of(tester.element(find.text('You')))
          .push(MaterialPageRoute<void>(builder: (_) => const AddItemScreen()));
      await tester.pumpAndSettle();
      return s;
    }

    testWidgets('AV6 a limit typed as a name', (tester) async {
      final s = await open(tester);
      await type(tester, 'name-field', 'max 2 coffees a day');
      expect(find.text('Add “Coffees”'), findsOneWidget);
      expect(said('The limit: At most 2 a day, tap to change'), findsOneWidget);
      await tapKey(tester, 'word-limit');
      await tapKey(tester, 'limit-more');
      await tapKey(tester, 'per-week');
      await tapKey(tester, 'save');
      final item = s.c.items.single;
      expect(item.name, 'Coffees');
      expect(versionSentence(item.versions.single), 'At most 3 a week');
      // It is not due, so nothing is said of a first one.
      expect(find.text('Added. Coffees. What else?'), findsOneWidget);
      await closeAdd(tester);
      expect(find.text('3 left this week'), findsOneWidget);
    });

    testWidgets('AV6a a limit with no number is asked, never guessed', (
      tester,
    ) async {
      final s = await open(tester);
      await type(tester, 'name-field', 'Snacks');
      await tapKey(tester, 'all-settings');
      await tapKey(tester, 'row-what');
      await tapKey(tester, 'kind-limit');
      expect(find.text('Choose a number'), findsOneWidget);
      await tapKey(tester, 'save');
      expect(s.c.items, isEmpty);
      await type(tester, 'limit-value', '3');
      await tapKey(tester, 'save');
      expect(
        versionSentence(s.c.items.single.versions.single),
        'At most 3 a day',
      );
    });

    testWidgets('AV6 typing on closes a panel that no longer fits', (
      tester,
    ) async {
      await open(tester);
      await type(tester, 'name-field', 'max 2 coffees a day');
      await tapKey(tester, 'word-limit');
      await type(tester, 'name-field', 'max 3 cups of tea');
      expect(find.text('cups'), findsWidgets); // the unit field follows
      await type(tester, 'name-field', 'no tea');
      expect(key('limit-unit'), findsNothing);
      expect(find.text('Add “Tea”'), findsOneWidget);
    });

    testWidgets('AV1 something to stop, counting from an earlier day', (
      tester,
    ) async {
      final s = await open(tester);
      await type(tester, 'name-field', 'quit smoking');
      expect(key('word-often'), findsNothing);
      await tapKey(tester, 'word-start');
      await tapKey(tester, 'start-pick');
      await tapText(tester, '5');
      await tapText(tester, 'OK');
      expect(said('Counting from: Counting from 5 Nov, open'), findsOneWidget);
      await tapKey(tester, 'all-settings');
      expect(key('row-miss'), findsNothing);
      expect(key('row-remind'), findsOneWidget);
      await tapKey(tester, 'save');
      expect(s.c.items.single.firstStart, d('2026-11-05'));
      await closeAdd(tester);
      expect(find.text('12 days'), findsOneWidget);
    });

    testWidgets('AV4 an edit shows the kind and cannot change it', (
      tester,
    ) async {
      final s = Stage();
      await s.start(tester);
      final item = await addLimit(s.c);
      Navigator.of(tester.element(find.text('You'))).push(
        MaterialPageRoute<void>(builder: (_) => AddItemScreen(existing: item)),
      );
      await tester.pumpAndSettle();
      expect(key('row-what'), findsNothing);
      expect(key('row-limit'), findsOneWidget);
      expect(find.textContaining('A limit stays a limit'), findsOneWidget);
    });

    testWidgets('AV4 a limit by weekday can be none on a day', (tester) async {
      final draft = ItemDraft(today: today)..typeName('max 1 coffee a day');
      phoneSize(tester);
      final s = Stage();
      await s.start(tester);
      await showPanel(tester, draft, Setup.vary);
      expect(key('varies-list'), findsNothing);
      await tapKey(tester, 'varies-weekday');
      expect(key('day-name'), findsNothing);
      await type(tester, 'amount-1', '0');
      expect(draft.targetOn(1), 0);
      // Emptied, the day has no limit at all.
      await type(tester, 'amount-2', '');
      expect(draft.daysOn, isNot(contains(2)));
    });
  });

  group('AV7 Today', () {
    testWidgets('a limit counts down, stays, and is not counted', (
      tester,
    ) async {
      final s = Stage();
      await s.start(tester);
      final item = await addLimit(s.c);
      await tester.pumpAndSettle();
      expect(find.text('Keeping an eye on'), findsOneWidget);
      expect(find.text('Nothing due today'), findsOneWidget);
      expect(find.text('2 left today'), findsOneWidget);
      await tapCircle(tester, 'Coffee');
      expect(find.text('Coffee: 1 left today'), findsOneWidget);
      await tapCircle(tester, 'Coffee');
      expect(find.text('Coffee: none left today'), findsOneWidget);
      await tapCircle(tester, 'Coffee');
      expect(find.text('Coffee: 1 over today'), findsOneWidget);
      expect(find.text('1 over today'), findsOneWidget);
      await tapText(tester, 'Undo');
      expect(find.text('None left today'), findsOneWidget);
      expect(s.c.reads.lastUseToday(s.c.reads.viewFor(item)), isNotNull);
    });

    testWidgets('AV5 over today, a tap still goes to today', (tester) async {
      final s = Stage();
      await s.start(tester, ago: 1);
      final item = await addLimit(s.c, n: 1);
      await s.today(tester);
      for (var i = 0; i < 3; i++) {
        await tapCircle(tester, 'Coffee');
      }
      expect(find.text('2 over today'), findsOneWidget);
      final days = {
        for (final e in s.c.reads.entriesOf(item)) (e.occurredOn, e.forPeriod),
      };
      expect(days, {(today, null)});
      expect(key('ask-${item.id}'), findsOneWidget);
    });

    testWidgets('a tap on something to stop logs nothing', (tester) async {
      final s = Stage();
      await s.start(tester);
      final item = await addStop(s.c, from: d('2026-11-05'));
      await tester.pumpAndSettle();
      await tapText(tester, 'Smoking');
      expect(s.c.reads.entriesOf(item), isEmpty);
      expect(key('action-skip'), findsNothing);
      expect(key('action-note'), findsNothing);
      await tapKey(tester, 'action-slipped');
      expect(find.text('Logged. That was 12 days.'), findsOneWidget);
      expect(find.text('Counting from today'), findsOneWidget);

      // The note is offered, and a slip logged by mistake can go.
      await tapText(tester, 'Smoking');
      expect(find.text('Add a note'), findsOneWidget);
      await tapKey(tester, 'action-takeBack');
      expect(find.text('12 days'), findsOneWidget);
      await tapText(tester, 'Undo');
      expect(find.text('Counting from today'), findsOneWidget);
    });

    testWidgets('a limit’s sheet: several, none today, another day', (
      tester,
    ) async {
      final s = Stage();
      await s.start(tester, ago: 3);
      final item = await addLimit(s.c, n: 4);
      await s.today(tester);
      await hold(tester, 'Coffee');
      expect(find.text('At most 4 a day'), findsOneWidget);
      expect(find.text('times today, at most 4'), findsOneWidget);
      expect(find.textContaining('Fill to'), findsNothing);
      await tapText(tester, '+2');
      await tapKey(tester, 'amount-save');
      expect(find.text('Coffee: 2 left today'), findsOneWidget);
      await hold(tester, 'Coffee');
      expect(key('action-none'), findsNothing); // some was had
      await tapKey(tester, 'action-earlier');
      await tapKey(tester, 'log-day-2026-11-15');
      await tapKey(tester, 'log-save');
      await tester.enterText(find.byType(TextField).last, '3');
      await tapText(tester, 'Add');
      expect(useDays(s.c.reads.viewFor(item)), [d('2026-11-15'), today]);
    });

    testWidgets('AV5 "None today" is not asked about tomorrow', (tester) async {
      final s = Stage();
      await s.start(tester, ago: 1);
      final item = await addLimit(s.c);
      await tester.pumpAndSettle();
      await hold(tester, 'Coffee');
      await tapKey(tester, 'action-none');
      expect(find.text('Coffee: none today'), findsOneWidget);
      expect(find.text('2 left today'), findsOneWidget);
      await s.today(tester);
      expect(key('ask-${item.id}'), findsNothing);
      expect(s.c.reads.viewFor(item).streak.current, 1);
    });
  });

  group('AV5 the question', () {
    testWidgets('None keeps yesterday, with Undo', (tester) async {
      final s = Stage();
      await s.start(tester, ago: 1);
      final item = await addLimit(s.c);
      await s.today(tester);
      expect(find.text('Coffee: none yesterday?'), findsOneWidget);
      await tapKey(tester, 'ask-none-${item.id}');
      expect(find.text('Coffee: none yesterday'), findsOneWidget);
      expect(find.text('Coffee: none yesterday?'), findsNothing);
      await tapText(tester, 'Undo');
      expect(find.text('Coffee: none yesterday?'), findsOneWidget);
    });

    testWidgets('I had some logs it on yesterday', (tester) async {
      final s = Stage();
      await s.start(tester, ago: 1);
      final item = await addLimit(s.c);
      await s.today(tester);
      await tapKey(tester, 'ask-some-${item.id}');
      await tester.enterText(find.byType(TextField), '3');
      await tapText(tester, 'Add');
      expect(useDays(s.c.reads.viewFor(item)), [d('2026-11-16')]);
      expect(find.text('2 left today'), findsOneWidget);
      expect(key('ask-${item.id}'), findsNothing);
    });

    testWidgets('a week’s limit asks about last week, then which day', (
      tester,
    ) async {
      final s = Stage();
      await s.start(tester, ago: 8); // Monday 9 Nov
      final item = await addLimit(
        s.c,
        name: 'Takeaway',
        rule: const PeriodQuota(QuotaPeriod.week),
      );
      s.now = t0.subtract(const Duration(days: 1)); // Monday 16 Nov
      s.c.refresh();
      await tester.pumpAndSettle();
      expect(find.text('Takeaway: none last week?'), findsOneWidget);
      await tapKey(tester, 'ask-some-${item.id}');
      expect(find.text('It was on another day'), findsOneWidget);
    });
  });

  testWidgets('AV7 the widget leaves them out, Everything says how it goes', (
    tester,
  ) async {
    final s = Stage();
    await s.start(tester);
    await addLimit(s.c);
    await addStop(s.c, from: d('2026-11-05'));
    await tester.pumpAndSettle();
    expect(todayWidgetData(s.c)['rows'], isEmpty);
    await tapText(tester, 'Everything');
    expect(find.text('2 left today'), findsOneWidget);
    expect(find.text('At most 2 a day'), findsOneWidget);
    expect(find.text('12 days'), findsOneWidget);
  });

  testWidgets('the item page’s button logs, in its own words', (tester) async {
    final s = Stage();
    await s.start(tester);
    final item = await addStop(s.c, from: d('2026-11-05'));
    Navigator.of(tester.element(find.text('You'))).push(
      MaterialPageRoute<void>(
        builder: (_) => ItemDetailScreen(itemId: item.id),
      ),
    );
    await tester.pumpAndSettle();
    await tapText(tester, 'I slipped');
    expect(find.text('Logged. That was 12 days.'), findsOneWidget);
  });

  group('the item page', () {
    Future<void> open(WidgetTester tester, Item item) async {
      Navigator.of(tester.element(find.text('You'))).push(
        MaterialPageRoute<void>(
          builder: (_) => ItemDetailScreen(itemId: item.id),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('AV8 a limit: its numbers, and a day put right', (
      tester,
    ) async {
      final s = Stage();
      await s.start(tester, ago: 4); // 13 Nov
      final item = await addLimit(s.c);
      await s.today(tester);
      ItemView view() => s.c.reads.viewFor(s.c.reads.itemById(item.id)!);
      await s.c.markDoneOn(view(), d('2026-11-13'), amount: 1);
      await s.c.markDoneOn(view(), d('2026-11-14'), amount: 4);
      await open(tester, item);
      expect(
        find.text('Stay within it today to keep your 1 day'),
        findsOneWidget,
      );
      expect(
        find.text('Within your limit 1 of 2 days so far. About 2.5 a day.'),
        findsOneWidget,
      );
      expect(said('13 November, kept'), findsOneWidget);
      expect(said('14 November, over'), findsOneWidget);
      expect(said('15 November, not known'), findsOneWidget);
      expect(find.text('Coming up'), findsNothing);

      // Nothing is logged by the tap itself.
      await tapKey(tester, 'grid-2026-11-15');
      expect(find.text('Coffee · Nothing logged'), findsOneWidget);
      await tapKey(tester, 'day-none');
      expect(find.text('Coffee: none for 15 Nov'), findsOneWidget);
      expect(said('15 November, kept'), findsOneWidget);

      await tapKey(tester, 'grid-2026-11-14');
      expect(find.text('Coffee · Over · 4'), findsOneWidget);
      expect(key('day-none'), findsNothing);
      await tapKey(tester, 'day-takeBack');
      expect(said('14 November, not known'), findsOneWidget);
    });

    testWidgets('AV8 something to stop: only the slips are marked', (
      tester,
    ) async {
      final s = Stage();
      await s.start(tester);
      final item = await addStop(s.c, from: d('2026-11-01'));
      await open(tester, item);
      expect(find.text('16 days'), findsOneWidget);
      await tapKey(tester, 'grid-2026-11-11');
      expect(find.text('Smoking · No slip'), findsOneWidget);
      await tapKey(tester, 'day-some');
      expect(find.text('6 days'), findsOneWidget);
      expect(
        find.text('Your longest was 10 days. 16 of the last 17 days without.'),
        findsOneWidget,
      );
      expect(said('11 November, slipped'), findsOneWidget);
      expect(said('12 November'), findsOneWidget);
      expect(find.text('Small wins'), findsOneWidget);
      expect(find.text('A week'), findsOneWidget);

      await tapKey(tester, 'grid-2026-11-11');
      expect(key('day-some'), findsNothing);
      expect(find.text('Add a note'), findsOneWidget);
      await tapKey(tester, 'day-takeBack');
      expect(find.text('16 days'), findsOneWidget);
    });
  });

  group('RM7 the reminder', () {
    testWidgets('is off, then daily at a time, with a word on the lock '
        'screen', (tester) async {
      final s = Stage();
      await s.start(tester);
      Navigator.of(tester.element(find.text('You')))
          .push(MaterialPageRoute<void>(builder: (_) => const AddItemScreen()));
      await tester.pumpAndSettle();
      await type(tester, 'name-field', 'No smoking');
      await tapKey(tester, 'all-settings');
      expect(said('Reminder: None, closed'), findsOneWidget);
      await tapKey(tester, 'row-remind');
      expect(key('lock-screen-note'), findsNothing);
      await tapKey(tester, 'lead-atTheTime');
      expect(key('lock-screen-note'), findsOneWidget);
      expect(find.text('1 day so far'), findsOneWidget);
      // Nothing to be done, so no buttons, and no asking again.
      expect(key('preview-snooze'), findsNothing);
      expect(key('repeat-once'), findsNothing);
      expect(
        find.bySemanticsLabel(RegExp('Reminder: Every day at')),
        findsOneWidget,
      );
      await tapKey(tester, 'save');
      final item = s.c.items.single;
      expect(s.c.reads.reminderChoiceFor(item), const ReminderChoice());
    });

    test(
      'says how it stands, has no buttons, and changes with a use',
      () async {
        var now = t0;
        final store = MemoryStore();
        final c = await make(
          store: store,
          clock: () => now = now.add(const Duration(seconds: 1)),
        );
        final item = await addLimit(c);
        await c.updateItem(
          item,
          name: item.name,
          schedule: item.versions.single.schedule,
          tracks: item.versions.single.tracks,
          policy: item.versions.single.policy,
          reminder: const ReminderChoice(time: '21:00'),
        );
        expect(
          c.reads.reminderChoiceFor(item),
          const ReminderChoice(time: '21:00'),
        );
        final port = FakePort();
        await replan(c, port);
        List<String> all() => [
          for (final id
              in (port.scheduled.keys.toList()..sort(
                (a, b) => port.scheduled[a]!.scheduledFor.compareTo(
                  port.scheduled[b]!.scheduledFor,
                ),
              )))
            '${port.scheduled[id]!.title}: ${port.bodies[id]}',
        ];
        expect(all().take(2), ['Coffee: 2 left today', 'Coffee: 2 left today']);
        expect(port.snoozeLabels.values, everyElement(isNull));
        expect(reminderActions(null), isEmpty);
        await c.markDone(c.reads.viewFor(item));
        await replan(c, port);
        expect(all().take(2), ['Coffee: 1 left today', 'Coffee: 2 left today']);
      },
    );

    test('the draft keeps it apart from the usual one', () {
      final x = ItemDraft(today: today)
        ..typeName('Run')
        ..edit(
          (d) =>
              d.reminder = const ReminderChoice(lead: ReminderLead.hourBefore),
        )
        ..pickKind(HabitKind.limit);
      expect(x.shownReminder, ReminderChoice.off);
      x.reminder = const ReminderChoice(time: '21:00');
      x.pickKind(HabitKind.build);
      expect(x.shownReminder.lead, ReminderLead.hourBefore);
      x.pickKind(HabitKind.stop);
      expect(x.shownReminder.time, '21:00');
    });
  });

  testWidgets('AV7 a look back does not count them, but says their wins', (
    tester,
  ) async {
    final s = Stage();
    await s.start(tester);
    await addStop(s.c, from: d('2026-11-04'));
    await tester.pumpAndSettle();
    await tapText(tester, 'You');
    expect(find.text('Smoking: a week without'), findsOneWidget);
  });
}
