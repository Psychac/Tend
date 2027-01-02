// "Does it change?": weekday amounts and names, from the add screen through
// to Today, Everything and the item page (UX spec 3.5).

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend/state/controller.dart';
import 'package:tend/state/item_draft.dart';
import 'package:tend/ui/screens/varies_screen.dart';
import 'package:tend_domain/tend_domain.dart';

import 'support/fixtures.dart';

/// Opens the add screen for "Run", counted in km, target 5, every day.
Future<ItemDraft> pumpVaries(
  WidgetTester tester, {
  bool counted = true,
  Size size = const Size(400, 900),
}) async {
  final c = await pumpApp(tester);
  phoneSize(tester, size);
  final draft = ItemDraft(today: c.today, name: 'Run')
    ..when = When(Every(1, EveryUnit.day, c.today));
  if (counted) {
    draft
      ..countBy(HowCounted.amount)
      ..target = 5
      ..unit = 'km';
  }
  Navigator.of(
    tester.element(find.byType(Scaffold).first),
  ).push(MaterialPageRoute<void>(builder: (_) => VariesScreen(draft: draft)));
  await tester.pumpAndSettle();
  return draft;
}

Finder key(String k) => find.byKey(ValueKey(k));

/// What the cell of [day] shows under its name.
bool cellShows(int day, String text) => find
    .descendant(of: key('day-$day'), matching: find.text(text))
    .evaluate()
    .isNotEmpty;

String heading(WidgetTester tester) =>
    tester.widget<Text>(key('varies-heading')).data!;

/// Saves a 5 km daily run whose Saturday is a 10 km "Long run".
Future<Item> addRun(TendController c, {LocalDate? from}) async {
  final draft = ItemDraft(today: c.today, name: 'Run')
    ..when = When(Every(1, EveryUnit.day, from ?? c.today))
    ..countBy(HowCounted.amount)
    ..target = 5
    ..unit = 'km'
    ..setTargetOn(6, 10)
    ..setNameOn(6, 'Long run');
  return (await c.addItem(
    name: draft.name,
    schedule: draft.schedule,
    tracks: draft.tracks,
    policy: draft.policy,
  ))!;
}

void main() {
  testWidgets('G3 the week: other days, one day, and back', (tester) async {
    final draft = await pumpVaries(tester);
    expect(key('day-6'), findsNothing);
    await tapKey(tester, 'varies-weekday');
    expect(heading(tester), 'Other days');
    expect([
      for (var i = 1; i <= 7; i++) cellShows(i, '5'),
    ], everyElement(true));

    await tapKey(tester, 'day-6');
    expect(heading(tester), 'Saturday');
    await tapKey(tester, 'day-target-more');
    expect(draft.ownTargets, {6: 6});
    expect(cellShows(6, '6'), isTrue);
    expect(cellShows(5, '5'), isTrue);

    // Tapped again it is let go, and what differs is said in words.
    await tapKey(tester, 'day-6');
    expect(heading(tester), 'Other days');
    expect(find.text('Sat: 6 km'), findsOneWidget);
    await tapKey(tester, 'day-target-less');
    expect(draft.target, 4);
    expect(cellShows(5, '4'), isTrue);
    expect(cellShows(6, '6'), isTrue);

    await tapKey(tester, 'day-6');
    await tapKey(tester, 'day-same');
    expect(draft.ownTargets, isEmpty);
    expect(cellShows(6, '4'), isTrue);
  });

  testWidgets('VR1 a day is named, and its name does not leak to others', (
    tester,
  ) async {
    final draft = await pumpVaries(tester, counted: false);
    await tapKey(tester, 'varies-weekday');
    expect(key('day-target-more'), findsNothing);
    await tapKey(tester, 'day-1');
    await tester.enterText(key('day-name'), 'Legs');
    await tapKey(tester, 'day-4');
    expect(tester.widget<TextField>(key('day-name')).controller!.text, '');
    await tester.enterText(key('day-name'), 'Arms');
    await tapKey(tester, 'day-1');
    expect(tester.widget<TextField>(key('day-name')).controller!.text, 'Legs');
    await tapKey(tester, 'day-1');
    expect(find.text('Mon: Legs'), findsOneWidget);
    expect(find.text('Thu: Arms'), findsOneWidget);
    expect(draft.ownNames, {1: 'Legs', 4: 'Arms'});

    // The same every time keeps what was set, in case of second thoughts.
    await tapKey(tester, 'varies-same');
    expect(draft.schedule.variations, isNull);
    await tapKey(tester, 'varies-weekday');
    expect(draft.ownNames, {1: 'Legs', 4: 'Arms'});
  });

  testWidgets('G3b a day is taken off and put back; the last one stays', (
    tester,
  ) async {
    final draft = await pumpVaries(tester);
    await tapKey(tester, 'varies-weekday');
    await tapKey(tester, 'day-7');
    await tapKey(tester, 'day-off');
    expect(cellShows(7, 'off'), isTrue);
    expect(heading(tester), 'Other days');
    expect(draft.daysOn, {1, 2, 3, 4, 5, 6});

    await tapKey(tester, 'day-7');
    expect(cellShows(7, '5'), isTrue);
    expect(heading(tester), 'Sunday');
    expect(draft.when.rule, isA<Every>());

    for (final day in [7, 1, 2, 3, 4, 5]) {
      if (heading(tester) != weekdayNames[day - 1]) {
        await tapKey(tester, 'day-$day');
      }
      await tapKey(tester, 'day-off');
    }
    await tapKey(tester, 'day-6');
    expect(key('day-off'), findsNothing);
    expect(draft.daysOn, {6});
  });

  testWidgets('a small phone at the largest text size wraps the week', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpVaries(tester, size: const Size(320, 640));
    await tester.scrollUntilVisible(
      key('varies-weekday'),
      100,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.ensureVisible(key('varies-weekday'));
    await tester.pumpAndSettle();
    await tapKey(tester, 'varies-weekday');
    await tester.scrollUntilVisible(
      key('day-6'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      tester.getTopLeft(key('day-7')).dy,
      greaterThan(tester.getTopLeft(key('day-1')).dy),
    );
    expect(tester.getSize(key('day-6')).width, greaterThanOrEqualTo(44));
    await tester.ensureVisible(key('day-6'));
    await tester.pumpAndSettle();
    await tapKey(tester, 'day-6');
    await tester.scrollUntilVisible(
      key('day-off'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a usual phone keeps the week in one row', (tester) async {
    await pumpVaries(tester, size: const Size(360, 740));
    await tapKey(tester, 'varies-weekday');
    expect(
      tester.getTopLeft(key('day-7')).dy,
      tester.getTopLeft(key('day-1')).dy,
    );
    expect(tester.getSize(key('day-6')).width, greaterThanOrEqualTo(44));
  });

  testWidgets('VR2 from the add screen to Today, Everything and the item', (
    tester,
  ) async {
    // Saturday 21 Nov 2026.
    final c = await pumpApp(tester, clock: () => DateTime.utc(2026, 11, 21, 9));
    await tapKey(tester, 'type-your-own');
    await tester.enterText(key('name-field'), 'Gym');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Every day'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(key('more-options'));
    await tapKey(tester, 'more-options');
    await tester.ensureVisible(key('more-row-varies'));
    expect(
      find.descendant(
        of: key('more-row-varies'),
        matching: find.text('Same every time'),
      ),
      findsOneWidget,
    );
    await tapKey(tester, 'more-row-varies');
    await tapKey(tester, 'varies-weekday');
    await tapKey(tester, 'day-6');
    await tester.enterText(key('day-name'), 'Legs');
    await tester.pumpAndSettle();
    await tapKey(tester, 'varies-done');
    expect(find.text('By weekday'), findsOneWidget);
    await tapKey(tester, 'save');

    final item = c.items.single;
    expect(item.versions.single.schedule.variations!.names, {6: 'Legs'});
    expect(find.textContaining('Legs'), findsOneWidget);

    await tester.tap(find.text('Everything').last);
    await tester.pumpAndSettle();
    expect(find.text('Every day · Legs on Sat'), findsOneWidget);
    await tapKey(tester, 'every-${item.id}');
    await tester.scrollUntilVisible(
      find.text('Coming up'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Legs'), findsWidgets);
  });

  testWidgets('G3 the amount sheet asks for that day’s own amount', (
    tester,
  ) async {
    final c = await pumpApp(tester, clock: () => DateTime.utc(2026, 11, 21, 9));
    await addRun(c);
    await tester.pumpAndSettle();
    expect(find.textContaining('of 10 km'), findsOneWidget);
    expect(find.textContaining('Long run'), findsOneWidget);
  });

  test('VR2 coming up says each date’s own name and amount', () async {
    final c = await make(clock: () => DateTime.utc(2026, 11, 20, 9));
    final item = await addRun(c);
    final next = c.reads.nextDatesOf(c.reads.viewFor(item), count: 3);
    expect(
      [for (final n in next) (n.date.toIso(), n.name, n.amount?.$1)],
      [
        ('2026-11-20', null, 5),
        ('2026-11-21', 'Long run', 10),
        ('2026-11-22', null, 5),
      ],
    );
  });

  test('V2 changing Saturday later leaves a closed Saturday alone', () async {
    var now = DateTime.utc(2026, 11, 21, 9); // Saturday
    final c = await make(clock: () => now);
    final item = await addRun(c);
    await c.markDone(c.reads.viewFor(item), amount: 10);
    now = DateTime.utc(2026, 11, 24, 9); // Tuesday
    await c.load();
    final e = c.reads.itemById(item.id)!;
    final draft = ItemDraft.of(e, today: c.today, reminder: null)
      ..setTargetOn(6, 15)
      ..setNameOn(6, 'Longer run');
    expect(
      await c.updateItem(
        e,
        name: draft.name,
        schedule: draft.schedule,
        tracks: draft.tracks,
        policy: draft.policy,
      ),
      isTrue,
    );
    final view = c.reads.viewFor(c.reads.itemById(item.id)!);
    final past = view.periods.firstWhere(
      (p) => p.occurrence.periodStart == d('2026-11-21'),
    );
    expect(past.occurrence.name, 'Long run');
    expect(past.occurrence.targets.values.single.value, 10);
    expect(past.result.state, PeriodState.completed);
    final next = c.reads.nextDatesOf(view, count: 5).last;
    expect(next.date, d('2026-11-28'));
    expect((next.name, next.amount?.$1), ('Longer run', 15));
  });

  test('VR1 changing only a name is a change, and is kept', () async {
    var now = DateTime.utc(2026, 11, 20, 9);
    final c = await make(clock: () => now);
    final item = await addRun(c);
    // Later that day: of two versions from one day, the newer one counts.
    now = now.add(const Duration(minutes: 1));
    final draft = ItemDraft.of(item, today: c.today, reminder: null)
      ..setNameOn(6, 'Hills');
    await c.updateItem(
      item,
      name: draft.name,
      schedule: draft.schedule,
      tracks: draft.tracks,
      policy: draft.policy,
    );
    final view = c.reads.viewFor(c.reads.itemById(item.id)!);
    expect(view.version.schedule.variations!.names, {6: 'Hills'});
    expect(c.reads.nextDatesOf(view, count: 2).last.name, 'Hills');
  });
}

const weekdayNames = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];
