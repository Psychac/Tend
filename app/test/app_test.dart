import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend/data/store.dart';
import 'package:tend/main.dart';
import 'package:tend/state/controller.dart';
import 'package:tend/ui/kit/kit.dart';
import 'package:tend/ui/kit/primitives.dart';
import 'package:tend/ui/scope.dart';
import 'package:tend/ui/screens/icon_screen.dart';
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

/// Starts an item of one's own named [name] on the add screen, every day
/// unless [daily] is false: then how often is still to be chosen.
Future<void> startOwn(
  WidgetTester tester,
  String name, {
  bool daily = true,
}) async {
  await tapKey(tester, 'type-your-own');
  await tester.enterText(find.byKey(const ValueKey('name-field')), name);
  await tester.pumpAndSettle();
  if (daily) {
    await tester.tap(find.widgetWithText(TendChip, 'Every day'));
    await tester.pumpAndSettle();
  }
}

/// Opens the schedule word of the add screen's sentence (UX 3.5).
Future<void> openWhen(WidgetTester tester) async {
  await tapKey(tester, 'when-word');
}

/// Opens the time-of-day word of the add screen's sentence.
Future<void> openTime(WidgetTester tester) async {
  await tapKey(tester, 'time-word');
}

/// Unfolds "More options" and opens the More options screen.
Future<void> openMore(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const ValueKey('more-options')));
  await tapKey(tester, 'more-options');
  await tester.ensureVisible(find.byKey(const ValueKey('more-row-look')));
  await tapKey(tester, 'more-row-look');
}

/// Done on the More options screen, back to the sentence.
Future<void> closeMore(WidgetTester tester) async {
  await tapKey(tester, 'more-done');
}

/// Whether the radio card with [key] is the picked one.
bool radioOn(WidgetTester tester, String key) =>
    tester.widget<RadioCard>(find.byKey(ValueKey(key))).selected;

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
    expect(find.text('All done'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);
    expect(c.data.entries, hasLength(1));

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('All done'), findsNothing);
    expect(find.text('Walk'), findsOneWidget);
    // History is append-only: the undo is a new entry, nothing is removed.
    expect(c.data.entries, hasLength(2));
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
    expect(tester.getSize(icon.first), const Size(52, 52));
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
    await tester.tap(find.text('Skip today'));
    await tester.pumpAndSettle();
    expect(find.text('All done'), findsOneWidget);
    expect(c.data.entries.single.op, EntryOp.skip);
  });

  testWidgets('add from scratch: name, schedule pick, save', (tester) async {
    final c = await pumpApp(tester);
    await startOwn(tester, 'Call mum');
    await openWhen(tester);
    // Exactly three suggestions, plus Just once and Custom (UX 3.5), beside
    // the times of day and "Do it", "Limit it", "Stop it".
    bool isOther(Widget w) => RegExp('slot-|kind-').hasMatch('${w.key}');
    expect(
      find.byWidgetPredicate((w) => w is TendChip && !isOther(w)),
      findsNWidgets(3 + 2),
    );
    expect(find.byKey(const ValueKey('just-once')), findsOneWidget);
    expect(find.byKey(const ValueKey('custom-schedule')), findsOneWidget);
    await tester.tap(find.text('Every week on Tuesday'));
    await tester.pumpAndSettle();
    await tapKey(tester, 'save');
    expect(c.items.single.name, 'Call mum');
    expect(find.text('Call mum'), findsOneWidget);
  });

  testWidgets('AP1 More options sets colour, icon and a count', (tester) async {
    final c = await pumpApp(tester);
    await startOwn(tester, 'Read');
    await openMore(tester);
    await tester.tap(find.byKey(const ValueKey('colour-violet')));
    await tester.tap(find.byKey(const ValueKey('icon-book')));
    await tester.ensureVisible(find.byKey(const ValueKey('measure-count')));
    await tapKey(tester, 'measure-count');
    await tester.ensureVisible(find.byKey(const ValueKey('target-more')));
    await tapKey(tester, 'target-more');
    await tester.enterText(find.byKey(const ValueKey('unit-field')), 'pages');
    await tester.pumpAndSettle();
    await closeMore(tester);
    await tapKey(tester, 'save');
    final item = c.items.single;
    expect(item.colour, 'violet');
    expect(item.icon, 'book');
    final track = item.versions.single.tracks.single;
    expect(track.measurement.type, MeasureType.count);
    expect(track.measurement.unit, 'pages');
    expect(track.target!.value, 9);
  });

  testWidgets('AP1 any icon can be found and picked from all of them', (
    tester,
  ) async {
    final c = await pumpApp(tester);
    await startOwn(tester, 'Something');
    await openMore(tester);
    expect(find.byKey(const ValueKey('icon-chess')), findsNothing);
    await tester.ensureVisible(find.byKey(const ValueKey('all-icons')));
    await tapKey(tester, 'all-icons');
    expect(find.text('Health and self-care'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('icon-search')), 'zzzz');
    await tester.pumpAndSettle();
    expect(find.text('No icon for that. Try a simpler word.'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('icon-search')), 'chess');
    await tester.pumpAndSettle();
    await tapKey(tester, 'icon-chess');
    // Back on More options, shown with the common ones, and still there
    // after another is tried.
    await tapKey(tester, 'icon-book');
    await tapKey(tester, 'icon-chess');
    await closeMore(tester);
    await tapKey(tester, 'save');
    expect(c.items.single.icon, 'chess');
  });

  testWidgets('AP2 the icon on show follows the name and is what is saved', (
    tester,
  ) async {
    final c = await pumpApp(tester);
    await startOwn(tester, 'Practise guitar');
    await openMore(tester);
    expect(
      tester
          .widget<IconChoice>(find.byKey(const ValueKey('icon-music')))
          .selected,
      isTrue,
    );
    await closeMore(tester);
    await tapKey(tester, 'save');
    expect(c.items.single.icon, 'music');
  });

  testWidgets('custom schedule sentence and live preview', (tester) async {
    final c = await pumpApp(tester);
    await startOwn(tester, 'Water filter');
    await openWhen(tester);
    await tapKey(tester, 'custom-schedule');
    await tapKey(tester, 'kind-every');
    await tester.tap(find.bySemanticsLabel('More')); // every 2
    await tester.pumpAndSettle();
    // From "Every day": the sentence now reads "Every 2 days".
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('part-n')),
        matching: find.text('2'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('part-unit')),
        matching: find.text('days'),
      ),
      findsOneWidget,
    );
    await tapKey(tester, 'use-schedule');
    expect(find.byKey(const ValueKey('preview')), findsOneWidget);
    await tapKey(tester, 'save');
    expect(c.items.single.versions.single.schedule.rule, isA<Every>());
  });

  testWidgets('how often is asked, never guessed, for a name Tend does not '
      'know', (tester) async {
    final c = await pumpApp(tester);
    await startOwn(tester, 'Call the dentist', daily: false);
    // The picks are open with none picked, and nothing can be saved yet.
    expect(find.text('how often?'), findsOneWidget);
    final chips = tester.widgetList<TendChip>(
      find.byWidgetPredicate(
        (w) => w is TendChip && !'${w.key}'.contains('kind-'),
      ),
    );
    expect(chips.length, 3 + 2);
    expect(chips.where((w) => w.selected), isEmpty);
    expect(find.byKey(const ValueKey('more-options')), findsNothing);
    expect(find.byKey(const ValueKey('preview')), findsNothing);
    expect(find.text('Choose how often'), findsOneWidget);
    await tapKey(tester, 'save');
    expect(c.items, isEmpty);
    // Typing a schedule keeps its field open.
    await tester.enterText(
      find.byKey(const ValueKey('typed-schedule')),
      'every 3 days',
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('typed-schedule')), findsOneWidget);
    expect(find.text('Add “Call the dentist”'), findsOneWidget);
    await tapKey(tester, 'just-once');
    await tapKey(tester, 'save');
    expect(c.items.single.versions.single.schedule.rule, isA<OneTime>());
  });

  testWidgets('G1 a one-off can be added, with or without a due date', (
    tester,
  ) async {
    final c = await pumpApp(tester);
    await startOwn(tester, 'Renew passport');
    await openWhen(tester);
    await tapKey(tester, 'just-once');
    expect(find.text('No due date'), findsOneWidget);
    // The picker opens a week out (Tue 24 Nov); accept it.
    await tapKey(tester, 'pick-due');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('Due by Tue 24 Nov'), findsOneWidget);
    await tapKey(tester, 'save');
    final rule = c.items.single.versions.single.schedule.rule;
    expect(rule, isA<OneTime>());
    expect((rule as OneTime).dueOn, LocalDate(2026, 11, 24));
    expect(c.reads.viewFor(c.items.single).info.profile, Profile.task);
  });

  testWidgets('G1 a one-off with no date is due from today', (tester) async {
    final c = await pumpApp(tester);
    await startOwn(tester, 'Call the plumber');
    await openWhen(tester);
    await tapKey(tester, 'just-once');
    await tapKey(tester, 'save');
    expect(
      (c.items.single.versions.single.schedule.rule as OneTime).dueOn,
      isNull,
    );
    expect(dueNow(c).map((r) => r.view.item.name), ['Call the plumber']);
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

  testWidgets(
    'D1 U6 "If you miss one" starts on the default and can be changed',
    (tester) async {
      final c = await pumpApp(tester);
      await startOwn(tester, 'Pay rent');
      await openWhen(tester);
      await tester.enterText(
        find.byKey(const ValueKey('typed-schedule')),
        'monthly',
      );
      await tester.pumpAndSettle();
      await openMore(tester);
      // Monthly: by default it waits until done.
      expect(radioOn(tester, 'miss-overdue'), isTrue);
      await tester.ensureVisible(find.byKey(const ValueKey('miss-fail')));
      await tapKey(tester, 'miss-fail');
      expect(radioOn(tester, 'miss-fail'), isTrue);
      await closeMore(tester);
      await tapKey(tester, 'save');
      final p = c.items.single.versions.single.policy;
      expect(p.onMiss, OnMiss.fail);
      expect(p.trackStreak, isTrue);
    },
  );

  testWidgets('L2b "While paused" shows only while it waits, and is saved', (
    tester,
  ) async {
    final c = await pumpApp(tester);
    await startOwn(tester, 'Pay rent');
    await openWhen(tester);
    await tester.enterText(
      find.byKey(const ValueKey('typed-schedule')),
      'monthly',
    );
    await tester.pumpAndSettle();
    await openMore(tester);
    // Monthly waits by default, so the choice shows, on "Waits for me".
    expect(radioOn(tester, 'paused-waits'), isTrue);
    await tester.ensureVisible(find.byKey(const ValueKey('miss-fail')));
    await tapKey(tester, 'miss-fail');
    expect(find.byKey(const ValueKey('paused-deadline')), findsNothing);
    await tapKey(tester, 'miss-overdue');
    await tester.ensureVisible(find.byKey(const ValueKey('paused-deadline')));
    await tapKey(tester, 'paused-deadline');
    await closeMore(tester);
    await tapKey(tester, 'save');
    final p = c.items.single.versions.single.policy;
    expect(p.onMiss, OnMiss.overdue);
    expect(p.pauseLateness, PauseLateness.keepsDeadline);
  });

  testWidgets('D1 a schedule counted from the last time has no miss choice', (
    tester,
  ) async {
    await pumpApp(tester);
    await startOwn(tester, 'Call the plumber');
    await openWhen(tester);
    await tapKey(tester, 'just-once');
    await openMore(tester);
    expect(find.byKey(const ValueKey('miss-fail')), findsNothing);
    // A one-off always waits, so it still offers "While paused" (L2b).
    expect(find.byKey(const ValueKey('paused-waits')), findsOneWidget);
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
      expect(find.text('All done'), findsOneWidget);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      now = DateTime.utc(2026, 11, 18, 9); // next morning, no timer has run
      await tester.pumpAndSettle();
      expect(find.text('All done'), findsOneWidget);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('All done'), findsNothing);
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

  testWidgets('time of day is on the add screen, and a daily item can repeat', (
    tester,
  ) async {
    final c = await pumpApp(tester);
    await startOwn(tester, 'Take meds');
    // On the sentence, without opening "More options".
    await openTime(tester);
    expect(find.byKey(const ValueKey('slot-morning')), findsOneWidget);
    expect(find.byKey(const ValueKey('slot-specific')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('slot-evening')));
    await tapKey(tester, 'slot-morning');
    await tapKey(tester, 'save');
    expect(c.items.single.versions.single.schedule.slots, [
      'morning',
      'evening',
    ]);

    // One row per slot, in the right groups.
    expect(find.text('Take meds'), findsNWidgets(2));
    expect(find.textContaining('Morning'), findsWidgets);
    expect(find.textContaining('Evening'), findsWidgets);

    // Done on the first row finishes only the morning.
    await tester.tap(find.bySemanticsLabel(RegExp('^Mark done')).first);
    await tester.pumpAndSettle();
    expect(c.data.entries.single.slot, 'morning');
    expect(find.text('Take meds'), findsOneWidget);
    expect(dueNow(c).single.slot, 'evening');
  });

  testWidgets('the Reminder row tells the truth and opens the time choices', (
    tester,
  ) async {
    await pumpApp(tester);
    await startOwn(tester, 'Take meds');
    await tapKey(tester, 'more-options');

    // No time of day means no reminder, and the row says so.
    final row = find.byKey(const ValueKey('more-row-reminder'));
    expect(
      find.descendant(of: row, matching: find.text('None, pick a time')),
      findsOneWidget,
    );

    // Tapping it opens When in the day; morning turns the reminder on.
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.text('When in the day?'), findsOneWidget);
    await tapKey(tester, 'part-morning');
    await tapKey(tester, 'use-time');

    // Back on the add screen, the row now shows the chosen time.
    expect(
      find.descendant(of: row, matching: find.text('In the morning')),
      findsOneWidget,
    );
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
    expect(find.text('best streak'), findsOneWidget);
    expect(
      find.text('Tap a day to fix or note it'),
      findsOneWidget,
    ); // the calendar
    expect(find.text('day streak'), findsOneWidget);
    expect(find.text('Coming up'), findsOneWidget);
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

  testWidgets('QS54 a chore\'s "Due soon from" is saved', (tester) async {
    // The edit comes after the item was made, as on a phone; with a frozen
    // clock the two versions would tie and a random id would pick one.
    var now = t0;
    final c = await pumpApp(tester, clock: () => now);
    final item = await c.addFromPreset(preset('fridge'));
    now = t0.add(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await openTab(tester, 'Everything');
    await tester.tap(find.byKey(ValueKey('every-${item.id}')));
    await tester.pumpAndSettle();
    await tapKey(tester, 'item-menu');
    await tapKey(tester, 'menu-edit');
    await openMore(tester);
    final warn = find.byKey(const ValueKey('warn-14'));
    await tester.ensureVisible(warn);
    await tester.pumpAndSettle();
    expect(radioOn(tester, 'warn-default'), isTrue);
    await tester.tap(warn);
    await tester.pumpAndSettle();
    await closeMore(tester);
    await tapKey(tester, 'save');
    final saved = c.reads.itemById(item.id)!;
    expect(currentVersion(saved, saved.firstStart.addDays(400)).warnBefore, 14);
  });

  testWidgets('F17 Custom then Use this with no change keeps the dates', (
    tester,
  ) async {
    final c = await pumpApp(tester);
    final item = (await c.addItem(
      name: 'Wash the car',
      schedule: Schedule(Every(2, EveryUnit.week, LocalDate(2026, 11, 3))),
    ))!;
    await tester.pumpAndSettle();
    await openTab(tester, 'Everything');
    await tester.tap(find.byKey(ValueKey('every-${item.id}')));
    await tester.pumpAndSettle();
    await tapKey(tester, 'item-menu');
    await tapKey(tester, 'menu-edit');
    await openWhen(tester);
    await tapKey(tester, 'custom-schedule');
    await tapKey(tester, 'use-schedule');
    await tapKey(tester, 'save');
    expect(c.items.single.versions, hasLength(1));
    expect(
      (c.items.single.versions.single.schedule.rule as Every).anchor,
      LocalDate(2026, 11, 3),
    );
  });

  testWidgets('a "3 times a week" item shows its count and adds one per tap', (
    tester,
  ) async {
    await pumpApp(tester);
    await addPreset(tester, 'gym');
    await tester.pumpAndSettle();
    expect(find.text('0 of 3 this week'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel(RegExp('^Add one to')));
    await tester.pumpAndSettle();
    expect(find.text('Go to the gym: 1 of 3 this week'), findsOneWidget);
  });

  group('Custom: each month and each year', () {
    Future<void> openCustom(WidgetTester tester, String name) async {
      await startOwn(tester, name);
      await openWhen(tester);
      await tapKey(tester, 'custom-schedule');
    }

    Future<void> useAndSave(WidgetTester tester) async {
      await tapKey(tester, 'use-schedule');
      await tapKey(tester, 'save');
    }

    testWidgets('the last day of the month', (tester) async {
      final c = await pumpApp(tester);
      await openCustom(tester, 'Expense report');
      await tapKey(tester, 'kind-month');
      // Starts on today's date, the 17th.
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('part-mdays')),
          matching: find.text('17th'),
        ),
        findsOneWidget,
      );
      await tapKey(tester, 'month-day-last');
      await tapKey(tester, 'month-day-17');
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('part-mdays')),
          matching: find.text('last day'),
        ),
        findsOneWidget,
      );
      await useAndSave(tester);
      final v = c.items.single.versions.single;
      expect(v.schedule.rule, const MonthDays({MonthDays.lastDay}));
      // D1: monthly waits until done, stored with the version (U6).
      expect(v.policy.onMiss, OnMiss.overdue);
    });

    testWidgets('the only day left cannot be unpicked; late days get a note', (
      tester,
    ) async {
      await pumpApp(tester);
      await openCustom(tester, 'Rent');
      await tapKey(tester, 'kind-month');
      await tapKey(tester, 'month-day-17');
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('part-mdays')),
          matching: find.text('17th'),
        ),
        findsOneWidget,
      );
      expect(
        find.text('In shorter months, it falls on the last day.'),
        findsNothing,
      );
      await tapKey(tester, 'month-day-31');
      expect(
        find.text('In shorter months, it falls on the last day.'),
        findsOneWidget,
      );
    });

    testWidgets('QS33 the only weekday left cannot be unpicked', (
      tester,
    ) async {
      final c = await pumpApp(tester); // a Tuesday
      await openCustom(tester, 'Gym');
      await tapKey(tester, 'kind-days'); // opens on Monday, its days showing
      await tapKey(tester, 'weekday-1'); // the only day picked
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('part-days')),
          matching: find.text('Mon'),
        ),
        findsOneWidget,
      );
      await useAndSave(tester);
      expect(
        c.items.single.versions.single.schedule.rule,
        const Weekdays({DateTime.monday}),
      );
    });

    testWidgets('the last Friday of the month', (tester) async {
      final c = await pumpApp(tester);
      await openCustom(tester, 'Team lunch');
      await tapKey(tester, 'kind-month');
      await tapKey(tester, 'month-mode');
      // Today, Tuesday the 17th, is the third Tuesday.
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('part-nth')),
          matching: find.text('third'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('part-nthDay')),
          matching: find.text('Tue'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('last'));
      await tester.pumpAndSettle();
      await tapKey(tester, 'part-nthDay');
      await tester.tap(find.text('Fri'));
      await tester.pumpAndSettle();
      await useAndSave(tester);
      expect(
        c.items.single.versions.single.schedule.rule,
        const NthWeekday(-1, 5),
      );
    });

    testWidgets('a date each year, 29 February included', (tester) async {
      final c = await pumpApp(tester);
      await openCustom(tester, 'Renew insurance');
      await tapKey(tester, 'kind-year');
      await tester.tap(find.text('Feb'));
      await tester.pumpAndSettle();
      await tapKey(tester, 'part-yDay');
      // From the 17th up to 29; February stops there.
      for (var i = 0; i < 13; i++) {
        await tester.tap(find.bySemanticsLabel('More'));
        await tester.pumpAndSettle();
      }
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('part-yDay')),
          matching: find.text('29'),
        ),
        findsOneWidget,
      );
      expect(find.text('In other years, on 28 February.'), findsOneWidget);
      const rule = YearDates([YearDate(2, 29)]);
      await useAndSave(tester);
      expect(c.items.single.versions.single.schedule.rule, rule);
    });

    testWidgets('editing keeps every yearly date when the first is unchanged', (
      tester,
    ) async {
      final c = await pumpApp(tester);
      final item = (await c.addItem(
        name: 'Service the boiler',
        schedule: const Schedule(YearDates([YearDate(3, 4), YearDate(9, 10)])),
      ))!;
      await tester.pumpAndSettle();
      await openTab(tester, 'Everything');
      await tester.tap(find.byKey(ValueKey('every-${item.id}')));
      await tester.pumpAndSettle();
      await tapKey(tester, 'item-menu');
      await tapKey(tester, 'menu-edit');
      await openWhen(tester);
      await tapKey(tester, 'custom-schedule');
      expect(find.text('In other years, on 28 February.'), findsNothing);
      await useAndSave(tester);
      expect(c.items.single.versions, hasLength(1));
    });
  });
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
