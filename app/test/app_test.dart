import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend/data/store.dart';
import 'package:tend/main.dart';
import 'package:tend/state/controller.dart';
import 'package:tend/ui/kit/dates.dart';
import 'package:tend/ui/kit/kit.dart';
import 'package:tend/ui/kit/primitives.dart';
import 'package:tend/ui/scope.dart';
import 'package:tend/ui/screens/item_detail_screen.dart';
import 'package:tend_domain/tend_domain.dart';

import 'support/fixtures.dart';

/// Tuesday 17 Nov 2026, 09:00 UTC.
/// Adds a preset the way a person would: picks its first-run tile and starts
/// with it, or, for a preset not on the first run (or once there are items),
/// adds it directly.
Future<void> addPreset(WidgetTester tester, String id) async {
  final tile = find.byKey(ValueKey('preset-$id'));
  if (tile.evaluate().isNotEmpty) {
    await tester.tap(tile);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('start')));
  } else {
    final c = TendScope.of(tester.element(find.byType(Scaffold).first));
    await c.addFromPreset(preset(id));
  }
  await tester.pumpAndSettle();
}

/// Taps the tab bar's [name] and settles.
Future<void> openTab(WidgetTester tester, String name) async {
  await tester.tap(find.text(name).last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('first run: pick presets, then start with them', (tester) async {
    final c = await pumpApp(tester);
    expect(find.text('Pick at least one'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('preset-plants')));
    await tapKey(tester, 'preset-gym');
    await tester.tap(find.text('Start with 2 things'));
    await tester.pumpAndSettle();
    expect(c.items, hasLength(2));
    expect(find.text('Go to the gym'), findsOneWidget);
  });

  testWidgets('done in one tap, then undo', (tester) async {
    final c = await pumpApp(tester);
    await addPreset(tester, 'walk');
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel(RegExp('^Mark done')));
    await tester.pumpAndSettle();
    expect(find.text(allDone), findsOneWidget);
    // The row's own tick is the undo: no message, no time limit.
    expect(find.text('Undo'), findsNothing);
    expect(c.data.entries, hasLength(1));

    await tester.tap(find.bySemanticsLabel('Undo Walk'));
    await tester.pumpAndSettle();
    expect(find.text(allDone), findsNothing);
    expect(find.text('Walk'), findsOneWidget);
    // History is append-only: the undo is a new entry, nothing is removed.
    expect(c.data.entries, hasLength(2));
  });

  testWidgets('UX 3.1 rows stay put, and fold the next time Today is opened', (
    tester,
  ) async {
    var now = t0;
    final c = await pumpApp(tester, clock: () => now);
    for (final p in ['plants', 'vitamins', 'walk']) {
      await c.addFromPreset(preset(p));
    }
    now = now.add(const Duration(days: 1)); // the plants are late now
    c.refresh();
    await tester.pumpAndSettle();
    List<String> names() => [
      for (final r in tester.widgetList<ItemRow>(find.byType(ItemRow))) r.name,
    ];
    final before = names();
    expect(before.first, 'Water plants');
    await tester.tap(circleOf('Water plants'));
    await tester.pumpAndSettle();
    await tester.tap(circleOf('Walk'));
    await tester.pumpAndSettle();
    expect(names(), before);

    await openTab(tester, 'Everything');
    await openTab(tester, 'Today');
    expect(names(), ['Vitamins']);
    expect(find.text('2 done today'), findsOneWidget);
    expect(find.text('Walk and Water plants'), findsOneWidget);
    await showFinished(tester);
    expect(names(), hasLength(3));
  });

  testWidgets('the item page shows its icon in a square', (tester) async {
    await pumpApp(tester);
    await addPreset(tester, 'walk');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Everything'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Walk').last);
    await tester.pumpAndSettle();
    final icon = find.descendant(
      of: find.byType(ItemDetailScreen),
      matching: find.byType(IconSquare),
    );
    expect(tester.getSize(icon.first), const Size(44, 44));
  });

  testWidgets('a count item adds one per tap', (tester) async {
    await pumpApp(tester);
    await addPreset(tester, 'water');
    await tester.pumpAndSettle();
    expect(find.text('0 of 8 glasses today'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel(RegExp('^Add one to')));
    await tester.pumpAndSettle();
    expect(find.text('Drink water: 1 of 8 glasses today'), findsOneWidget);
  });

  testWidgets('skip is neutral and undoable', (tester) async {
    final c = await pumpApp(tester);
    await addPreset(tester, 'walk');
    await tester.pumpAndSettle();
    await tester.longPress(find.text('Walk'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Not today'));
    await tester.pumpAndSettle();
    expect(find.text('Nothing due today'), findsOneWidget);
    expect(c.data.entries.single.op, EntryOp.skip);
  });

  testWidgets('G5 N5 an archived item is found under Archived and restored', (
    tester,
  ) async {
    final c = await pumpApp(tester);
    final walk = await c.addFromPreset(preset('walk'));
    await c.archive(walk);
    await tester.pumpAndSettle();
    await openTab(tester, 'Everything');
    expect(find.byKey(ValueKey('every-${walk.id}')), findsNothing);
    await tapKey(tester, 'toggle-finished');
    await tester.tap(find.byKey(ValueKey('every-${walk.id}')));
    await tester.pumpAndSettle();
    await tapKey(tester, 'restore');
    expect(isArchived(c.reads.itemById(walk.id)!.events), isFalse);
    expect(
      find.byKey(const ValueKey('item-done')),
      findsOneWidget,
    ); // the item page again, active
  });

  testWidgets('N4 QS50 the five-week calendar starts on the week-start day', (
    tester,
  ) async {
    var now = t0;
    final c = await pumpApp(tester, clock: () => now);
    final walk = await c.addFromPreset(preset('walk'));
    await c.saveSettings(c.settings.withWeekStart(DateTime.sunday, c.today));
    await tester.pumpAndSettle();
    Future<void> openWalk() async {
      await openTab(tester, 'Everything');
      await tester.tap(find.byKey(ValueKey('every-${walk.id}')));
      await tester.pumpAndSettle();
    }

    await openWalk();
    // Tue 17 Nov: the week in progress keeps its Monday start (T2), so the
    // rows still start on Monday, five weeks back from Mon 16 Nov.
    expect(find.byKey(const ValueKey('grid-2026-10-19')), findsOneWidget);
    expect(find.byKey(const ValueKey('grid-2026-10-18')), findsNothing);

    // Tue 1 Dec: weeks start on Sunday now (from Sun 29 Nov), so the grid
    // starts Sun 1 Nov.
    await tester.pageBack();
    await tester.pumpAndSettle();
    now = DateTime.utc(2026, 12, 1, 9);
    await tester.runAsync(c.load);
    await tester.pumpAndSettle();
    await openWalk();
    expect(find.byKey(const ValueKey('grid-2026-11-01')), findsOneWidget);
    expect(find.byKey(const ValueKey('grid-2026-10-31')), findsNothing);
  });

  testWidgets('Everything lists items and searches', (tester) async {
    final c = await pumpApp(tester);
    await c.addFromPreset(preset('vacuum'));
    await c.addFromPreset(preset('walk'));
    await tester.pumpAndSettle();
    await openTab(tester, 'Everything');
    expect(find.text('Vacuum'), findsOneWidget);
    expect(find.text('Walk'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('search')), 'vac');
    await tester.pumpAndSettle();
    expect(find.text('Walk'), findsNothing);
    expect(find.text('Vacuum'), findsOneWidget);
  });

  testWidgets(
    'TX10 coming back to the app the next morning shows the new day',
    (tester) async {
      var now = t0;
      await pumpApp(tester, clock: () => now);
      await addPreset(tester, 'walk');
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel(RegExp('^Mark done')));
      await tester.pumpAndSettle();
      expect(find.text(allDone), findsOneWidget);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      now = DateTime.utc(2026, 11, 18, 9); // next morning, no timer has run
      await tester.pumpAndSettle();
      expect(find.text(allDone), findsOneWidget);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text(allDone), findsNothing);
      expect(find.text('Walk'), findsOneWidget);
    },
  );

  testWidgets('small phone with the largest text size does not overflow', (
    tester,
  ) async {
    final c = await pumpApp(tester);
    tester.view.physicalSize = const Size(320, 640);
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await c.addFromPreset(preset('water'));
    await c.addFromPreset(preset('bedsheets'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    for (final tab in ['Everything', 'You', 'Today']) {
      await tester.tap(find.text(tab).last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: tab);
    }
  });

  testWidgets('a skeleton shows only if loading takes a moment', (
    tester,
  ) async {
    phoneSize(tester);
    final c = TendController(
      store: MemoryStore(),
      timezone: 'UTC',
      clock: () => t0,
    );
    await tester.pumpWidget(TendApp(controller: c));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(TodaySkeleton), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 400));
    await c.load();
    await tester.pumpAndSettle();
    expect(find.byType(TodaySkeleton), findsNothing);
    expect(find.text('Go to the gym'), findsOneWidget);
  });

  testWidgets('a failed save shows a quiet banner with a retry', (
    tester,
  ) async {
    final store = _FlakyStore();
    final c = await pumpApp(tester, store: store);
    await c.addFromPreset(preset('walk'));
    await tester.pumpAndSettle();
    expect(find.text('Couldn’t save your last change.'), findsOneWidget);
    expect(find.text('Walk'), findsOneWidget); // the change is still on screen
    store.fail = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Couldn’t save your last change.'), findsNothing);
  });

  testWidgets('F1 a damaged save says so and offers no way to write over it', (
    tester,
  ) async {
    final store = _DamagedStore();
    final c = await pumpApp(tester, store: store);
    expect(c.loadFailed, isTrue);
    expect(
      find.text('Couldn’t read your saved data. Nothing has been changed.'),
      findsOneWidget,
    );
    expect(find.text('Couldn’t read your things'), findsOneWidget);
    expect(find.byKey(const ValueKey('add')), findsNothing);
    store.damaged = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(c.loadFailed, isFalse);
    expect(find.byKey(const ValueKey('add')), findsOneWidget);
  });

  testWidgets('tapping the active tab scrolls back to the top', (tester) async {
    final c = await pumpApp(tester);
    tester.view.physicalSize = const Size(400, 700);
    for (final p in presets.take(14)) {
      await c.addFromPreset(p);
    }
    await openTab(tester, 'Everything');
    await tester.fling(find.byType(ListView), const Offset(0, -600), 2000);
    await tester.pumpAndSettle();
    final list = tester.state<ScrollableState>(find.byType(Scrollable).first);
    expect(list.position.pixels, greaterThan(0));
    await openTab(tester, 'Everything');
    expect(list.position.pixels, 0);
  });

  testWidgets('an item opens to its detail, with streak and coming dates', (
    tester,
  ) async {
    final c = await pumpApp(tester);
    await c.addFromPreset(preset('walk'));
    await tester.pumpAndSettle();
    await openTab(tester, 'Everything');
    await tester.tap(find.byKey(ValueKey('every-${c.items.single.id}')));
    await tester.pumpAndSettle();
    expect(find.text('Walk'), findsOneWidget);
    expect(find.text('Not started yet'), findsOneWidget);
    expect(find.byType(FiveWeeks), findsOneWidget);
    // Every day is no news: its dates are not listed.
    expect(find.text('Coming up'), findsNothing);
    await tester.tap(find.text('Done for today'));
    await tester.pumpAndSettle();
    expect(find.text('Day 1 of a new streak'), findsOneWidget);
  });

  testWidgets('editing an item keeps its history and saves the new name', (
    tester,
  ) async {
    final c = await pumpApp(tester);
    final item = await c.addFromPreset(preset('gym'));
    await c.markDone(c.reads.viewFor(item));
    await tester.pumpAndSettle();
    await openTab(tester, 'Everything');
    await tester.tap(find.byKey(ValueKey('every-${item.id}')));
    await tester.pumpAndSettle();
    await tapKey(tester, 'item-menu');
    await tapKey(tester, 'menu-edit');
    // The screen is filled from the item.
    expect(find.text('Go to the gym'), findsWidgets);
    await tester.enterText(find.byKey(const ValueKey('name-field')), 'Lift');
    await tester.pumpAndSettle();
    await tapKey(tester, 'save');
    expect(c.items.single.name, 'Lift');
    expect(c.items.single.versions, hasLength(1)); // nothing about it changed
    // Counting days, not taps, survives the edit (G2).
    expect(
      c.items.single.versions.single.tracks.single.target!.aggregation,
      Aggregation.distinctDays,
    );
    expect(c.data.entries, hasLength(1)); // history untouched
  });

  testWidgets(
    'a "3 times a week" item says what is left, and a tap is one time',
    (tester) async {
      await pumpApp(tester);
      await addPreset(tester, 'gym');
      await tester.pumpAndSettle();
      expect(find.text('3 more by Sunday'), findsOneWidget);
      await tester.tap(circleOf('Go to the gym'));
      await tester.pumpAndSettle();
      expect(find.text('Done. 2 more by Sunday'), findsOneWidget);
    },
  );
}

/// A store whose saved data cannot be read.
class _DamagedStore extends MemoryStore {
  bool damaged = true;

  @override
  Future<TendBackup> load() async {
    if (damaged) throw const FormatException('integrity check failed');
    return super.load();
  }
}

/// A store whose writes can be made to fail.
class _FlakyStore extends MemoryStore {
  bool fail = true;

  @override
  Future<void> save(TendBackup data, {TendBackup? base}) async {
    if (fail) throw StateError('disk full');
    return super.save(data);
  }
}
