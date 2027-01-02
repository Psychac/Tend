// "Is it different some days?": weekday amounts and names, from the add screen through
// to Today, Everything and the item page (UX spec 3.5).

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend/state/controller.dart';
import 'package:tend/state/item_draft.dart';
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
  await showPanel(tester, draft, Setup.vary);
  return draft;
}

Finder key(String k) => find.byKey(ValueKey(k));

/// The amount typed for [day]; empty when it is off.
String amountOf(WidgetTester tester, int day) =>
    tester.widget<TextField>(key('amount-$day')).controller!.text;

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
  testWidgets('G3 each day is typed on its own', (tester) async {
    final draft = await pumpVaries(tester);
    expect(key('amount-6'), findsNothing);
    await tapKey(tester, 'varies-weekday');
    await type(tester, 'amount-6', '10');
    expect(draft.ownTargets, {6: 10});
    await type(tester, 'amount-7', '7.5');
    expect(draft.ownTargets, {6: 10, 7: 7.5});
    // The usual number changes the days that are not special.
    draft.edit((d) => d.target = 4);
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    expect(amountOf(tester, 5), '4');
    expect(amountOf(tester, 6), '10');
    // Back to an ordinary day.
    await type(tester, 'amount-6', '4');
    expect(draft.ownTargets, {7: 7.5});
  });

  testWidgets('VR1 a day is named, and its name does not leak to others', (
    tester,
  ) async {
    final draft = await pumpVaries(tester, counted: false);
    await tapKey(tester, 'varies-weekday');
    expect(key('amount-1'), findsNothing);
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

  testWidgets('G3b emptied, a day is off; typed again, it is back with its '
      'name; the last one stays', (tester) async {
    final draft = await pumpVaries(tester);
    await tapKey(tester, 'varies-weekday');
    draft.edit((d) => d.setNameOn(7, 'Long run'));
    await type(tester, 'amount-7', '');
    expect(draft.daysOn, {1, 2, 3, 4, 5, 6});
    expect(draft.ownNames, isEmpty);
    await type(tester, 'amount-7', '12');
    expect(draft.when.rule, isA<Every>());
    expect(draft.ownTargets, {7: 12});
    expect(draft.ownNames, {7: 'Long run'});
    for (final day in [7, 1, 2, 3, 4, 5, 6]) {
      await type(tester, 'amount-$day', '');
    }
    expect(draft.daysOn, {6});
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    expect(amountOf(tester, 6), '5');
  });

  testWidgets('G3b a day only ticked is taken off and put back', (
    tester,
  ) async {
    final draft = await pumpVaries(tester, counted: false);
    await tapKey(tester, 'varies-weekday');
    await tapKey(tester, 'day-7');
    await tapKey(tester, 'day-off');
    expect(draft.daysOn, {1, 2, 3, 4, 5, 6});
    await tapKey(tester, 'day-7');
    expect(draft.when.rule, isA<Every>());
    expect(heading(tester), 'Sunday');
  });

  testWidgets('a small phone at the largest text wraps the week', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final counted in [true, false]) {
      await pumpVaries(tester, size: const Size(320, 640), counted: counted);
      await tapShown(tester, 'varies-weekday');
      expect(
        tester.getTopLeft(key('day-7')).dy,
        greaterThan(tester.getTopLeft(key('day-1')).dy),
      );
      expect(tester.getSize(key('day-6')).width, greaterThanOrEqualTo(44));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('a usual phone keeps the week in one row', (tester) async {
    await pumpVaries(tester, size: const Size(390, 844));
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
    await tester.enterText(key('name-field'), 'Gym daily');
    await tester.pumpAndSettle();
    await tapKey(tester, 'all-settings');
    await tapShown(tester, 'row-vary');
    await tapShown(tester, 'varies-weekday');
    await tapShown(tester, 'day-6');
    await type(tester, 'day-name', 'Legs');
    expect(find.text('Legs on Sat'), findsOneWidget);
    await tapKey(tester, 'save');
    await closeAdd(tester);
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
