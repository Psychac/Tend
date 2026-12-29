import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend/main.dart';
import 'package:tend/ui/item_detail_screen.dart';
import 'package:tend_domain/tend_domain.dart';
import 'package:tend/state/controller.dart';
import 'package:tend/state/store.dart';
import 'package:tend/ui/kit.dart';
import 'package:tend/ui/scope.dart';
import 'package:tend/ui/widgets.dart';

/// Tuesday 17 Nov 2026, 09:00 UTC.
final _t0 = DateTime.utc(2026, 11, 17, 9);

Future<TendController> pumpApp(
  WidgetTester tester, {
  DateTime Function()? clock,
  MemoryStore? store,
}) async {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final c = TendController(
    store: store ?? MemoryStore(),
    timezone: 'UTC',
    clock: clock ?? () => _t0,
  );
  await c.load();
  await tester.pumpWidget(TendApp(controller: c));
  await tester.pumpAndSettle();
  return c;
}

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
    await c.addFromPreset(presets.firstWhere((p) => p.id == id));
  }
  await tester.pumpAndSettle();
}

/// Opens the schedule word of the add screen's sentence (UX 3.5).
Future<void> openWhen(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('when-word')));
  await tester.pumpAndSettle();
}

/// Opens the time-of-day word of the add screen's sentence.
Future<void> openTime(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('time-word')));
  await tester.pumpAndSettle();
}

/// Unfolds "More options" and opens the More options screen.
Future<void> openMore(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const ValueKey('more-options')));
  await tester.tap(find.byKey(const ValueKey('more-options')));
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.byKey(const ValueKey('more-row-look')));
  await tester.tap(find.byKey(const ValueKey('more-row-look')));
  await tester.pumpAndSettle();
}

/// Done on the More options screen, back to the sentence.
Future<void> closeMore(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('more-done')));
  await tester.pumpAndSettle();
}

/// Whether the radio card with [key] is the picked one.
bool radioOn(WidgetTester tester, String key) =>
    tester.widget<RadioCard>(find.byKey(ValueKey(key))).selected;

void main() {
  testWidgets('first run shows presets, not a blank list', (tester) async {
    await pumpApp(tester);
    expect(find.text('Go to the gym'), findsOneWidget);
    expect(find.text('Drink water'), findsOneWidget);
  });

  testWidgets('first run: pick presets, then start with them', (tester) async {
    final c = await pumpApp(tester);
    expect(find.text('Pick at least one'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('preset-plants')));
    await tester.tap(find.byKey(const ValueKey('preset-gym')));
    await tester.pumpAndSettle();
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
    expect(c.entries, hasLength(1));

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('All done'), findsNothing);
    expect(find.text('Walk'), findsOneWidget);
    // History is append-only: the undo is a new entry, nothing is removed.
    expect(c.entries, hasLength(2));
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
    expect(c.entries.single.op, EntryOp.skip);
  });

  testWidgets('add from scratch: name, schedule pick, save', (tester) async {
    final c = await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('type-your-own')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('name-field')),
      'Call mum',
    );
    await tester.pumpAndSettle();
    await openWhen(tester);
    // Exactly three suggestions, plus Just once and Custom (UX 3.5).
    bool isSlotChip(Widget w) =>
        w is TendChip && w.key.toString().contains('slot-');
    expect(
      find.byWidgetPredicate((w) => w is TendChip && !isSlotChip(w)),
      findsNWidgets(3 + 2),
    );
    expect(find.byKey(const ValueKey('just-once')), findsOneWidget);
    expect(find.byKey(const ValueKey('custom-schedule')), findsOneWidget);
    await tester.tap(find.text('Every week on Tuesday'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('save')));
    await tester.pumpAndSettle();
    expect(c.items.single.name, 'Call mum');
    expect(find.text('Call mum'), findsOneWidget);
  });

  testWidgets('AP1 More options sets colour, icon and a count', (tester) async {
    final c = await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('type-your-own')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('name-field')), 'Read');
    await tester.pumpAndSettle();
    await openMore(tester);
    await tester.tap(find.byKey(const ValueKey('colour-violet')));
    await tester.tap(find.byKey(const ValueKey('icon-book')));
    await tester.ensureVisible(find.byKey(const ValueKey('measure-count')));
    await tester.tap(find.byKey(const ValueKey('measure-count')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('target-more')));
    await tester.tap(find.byKey(const ValueKey('target-more')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('unit-field')), 'pages');
    await tester.pumpAndSettle();
    await closeMore(tester);
    await tester.tap(find.byKey(const ValueKey('save')));
    await tester.pumpAndSettle();
    final item = c.items.single;
    expect(item.colour, 'violet');
    expect(item.icon, 'book');
    final track = item.versions.single.tracks.single;
    expect(track.measurement.type, MeasureType.count);
    expect(track.measurement.unit, 'pages');
    expect(track.target!.value, 9);
  });

  testWidgets('custom schedule sentence and live preview', (tester) async {
    final c = await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('type-your-own')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('name-field')),
      'Water filter',
    );
    await tester.pumpAndSettle();
    await openWhen(tester);
    await tester.tap(find.byKey(const ValueKey('custom-schedule')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('kind-every')));
    await tester.pumpAndSettle();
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
    await tester.tap(find.byKey(const ValueKey('use-schedule')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('preview')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('save')));
    await tester.pumpAndSettle();
    expect(c.items.single.versions.single.schedule.rule, isA<Every>());
  });

  testWidgets('G1 a one-off can be added, with or without a due date', (
    tester,
  ) async {
    final c = await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('type-your-own')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('name-field')),
      'Renew passport',
    );
    await tester.pumpAndSettle();
    await openWhen(tester);
    await tester.tap(find.byKey(const ValueKey('just-once')));
    await tester.pumpAndSettle();
    expect(find.text('No due date'), findsOneWidget);
    // The picker opens a week out (Tue 24 Nov); accept it.
    await tester.tap(find.byKey(const ValueKey('pick-due')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('Due Tue 24 Nov'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('save')));
    await tester.pumpAndSettle();
    final rule = c.items.single.versions.single.schedule.rule;
    expect(rule, isA<OneTime>());
    expect((rule as OneTime).dueOn, LocalDate(2026, 11, 24));
    expect(c.viewFor(c.items.single).info.profile, Profile.task);
  });

  testWidgets('G1 a one-off with no date is due from today', (tester) async {
    final c = await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('type-your-own')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('name-field')),
      'Call the plumber',
    );
    await tester.pumpAndSettle();
    await openWhen(tester);
    await tester.tap(find.byKey(const ValueKey('just-once')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('save')));
    await tester.pumpAndSettle();
    expect(
      (c.items.single.versions.single.schedule.rule as OneTime).dueOn,
      isNull,
    );
    expect(c.todayRows.map((r) => r.view.item.name), ['Call the plumber']);
  });

  testWidgets('G5 N5 an archived item is found under Archived and restored', (
    tester,
  ) async {
    final c = await pumpApp(tester);
    final walk = await c.addFromPreset(
      presets.firstWhere((p) => p.id == 'walk'),
    );
    await c.archive(walk);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Everything').last);
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('every-${walk.id}')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('toggle-finished')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('every-${walk.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('restore')));
    await tester.pumpAndSettle();
    expect(isArchived(c.itemById(walk.id)!.events), isFalse);
    expect(
      find.byKey(const ValueKey('item-done')),
      findsOneWidget,
    ); // the item page again, active
  });

  testWidgets('N4 the five-week calendar starts on the week-start day', (
    tester,
  ) async {
    final c = await pumpApp(tester);
    final walk = await c.addFromPreset(
      presets.firstWhere((p) => p.id == 'walk'),
    );
    await c.saveSettings(c.settings.copyWith(weekStart: DateTime.sunday));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Everything').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('every-${walk.id}')));
    await tester.pumpAndSettle();
    // Tue 17 Nov: this week began Sun 15 Nov, so the grid starts Sun 25 Oct.
    expect(find.byKey(const ValueKey('grid-2026-10-18')), findsOneWidget);
    expect(find.byKey(const ValueKey('grid-2026-10-17')), findsNothing);
  });

  testWidgets(
    'D1 U6 "If you miss one" starts on the default and can be changed',
    (tester) async {
      final c = await pumpApp(tester);
      await tester.tap(find.byKey(const ValueKey('type-your-own')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('name-field')),
        'Pay rent',
      );
      await tester.pumpAndSettle();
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
      await tester.tap(find.byKey(const ValueKey('miss-fail')));
      await tester.pumpAndSettle();
      expect(radioOn(tester, 'miss-fail'), isTrue);
      await closeMore(tester);
      await tester.tap(find.byKey(const ValueKey('save')));
      await tester.pumpAndSettle();
      final p = c.items.single.versions.single.policy;
      expect(p.onMiss, OnMiss.fail);
      expect(p.trackStreak, isTrue);
    },
  );

  testWidgets('L2b "While paused" shows only while it waits, and is saved', (
    tester,
  ) async {
    final c = await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('type-your-own')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('name-field')),
      'Pay rent',
    );
    await tester.pumpAndSettle();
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
    await tester.tap(find.byKey(const ValueKey('miss-fail')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('paused-deadline')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('miss-overdue')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('paused-deadline')));
    await tester.tap(find.byKey(const ValueKey('paused-deadline')));
    await tester.pumpAndSettle();
    await closeMore(tester);
    await tester.tap(find.byKey(const ValueKey('save')));
    await tester.pumpAndSettle();
    final p = c.items.single.versions.single.policy;
    expect(p.onMiss, OnMiss.overdue);
    expect(p.pauseLateness, PauseLateness.keepsDeadline);
  });

  testWidgets('L2b a one-off offers "While paused"', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('type-your-own')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('name-field')),
      'Renew passport',
    );
    await tester.pumpAndSettle();
    await openWhen(tester);
    await tester.tap(find.byKey(const ValueKey('just-once')));
    await tester.pumpAndSettle();
    await openMore(tester);
    expect(find.byKey(const ValueKey('paused-waits')), findsOneWidget);
  });

  testWidgets('D1 a schedule counted from the last time has no miss choice', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('type-your-own')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('name-field')),
      'Call the plumber',
    );
    await tester.pumpAndSettle();
    await openWhen(tester);
    await tester.tap(find.byKey(const ValueKey('just-once')));
    await tester.pumpAndSettle();
    await openMore(tester);
    expect(find.byKey(const ValueKey('miss-fail')), findsNothing);
  });

  testWidgets('Everything lists items and searches', (tester) async {
    final c = await pumpApp(tester);
    await c.addFromPreset(presets.firstWhere((p) => p.id == 'vacuum'));
    await c.addFromPreset(presets.firstWhere((p) => p.id == 'walk'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Everything').last);
    await tester.pumpAndSettle();
    expect(find.text('Vacuum'), findsOneWidget);
    expect(find.text('Walk'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('search')), 'vac');
    await tester.pumpAndSettle();
    expect(find.text('Walk'), findsNothing);
    expect(find.text('Vacuum'), findsOneWidget);
  });

  testWidgets('the screens refresh when the date changes', (tester) async {
    var now = _t0;
    final c = await pumpApp(tester, clock: () => now);
    await addPreset(tester, 'walk');
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel(RegExp('^Mark done')));
    await tester.pumpAndSettle();
    expect(find.text('All done'), findsOneWidget);

    now = DateTime.utc(2026, 11, 18, 9); // next morning
    c.refresh();
    await tester.pumpAndSettle();
    expect(find.text('All done'), findsNothing);
    expect(find.text('Walk'), findsOneWidget);
  });

  testWidgets(
    'TX10 coming back to the app the next morning shows the new day',
    (tester) async {
      var now = _t0;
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
    await c.addFromPreset(presets.firstWhere((p) => p.id == 'water'));
    await c.addFromPreset(presets.firstWhere((p) => p.id == 'bedsheets'));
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
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final c = TendController(
      store: MemoryStore(),
      timezone: 'UTC',
      clock: () => _t0,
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
    await c.addFromPreset(presets.firstWhere((p) => p.id == 'walk'));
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
    await tester.tap(find.text('Everything').last);
    await tester.pumpAndSettle();
    await tester.fling(find.byType(ListView), const Offset(0, -600), 2000);
    await tester.pumpAndSettle();
    final list = tester.state<ScrollableState>(find.byType(Scrollable).first);
    expect(list.position.pixels, greaterThan(0));
    await tester.tap(find.text('Everything').last);
    await tester.pumpAndSettle();
    expect(list.position.pixels, 0);
  });

  testWidgets('data saved by one session loads in the next', (tester) async {
    final store = MemoryStore();
    final c = await pumpApp(tester, store: store);
    await addPreset(tester, 'gym');
    await tester.pumpAndSettle();
    expect(c.items, hasLength(1));
    final again = TendController(
      store: store,
      timezone: 'UTC',
      clock: () => _t0,
    );
    await again.load();
    expect(again.items.single.name, 'Go to the gym');
  });

  testWidgets('time of day is on the add screen, and a daily item can repeat', (
    tester,
  ) async {
    final c = await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('type-your-own')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('name-field')),
      'Take meds',
    );
    await tester.pumpAndSettle();
    // On the sentence, without opening "More options".
    await openTime(tester);
    expect(find.byKey(const ValueKey('slot-morning')), findsOneWidget);
    expect(find.byKey(const ValueKey('slot-specific')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('slot-evening')));
    await tester.tap(find.byKey(const ValueKey('slot-morning')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('save')));
    await tester.pumpAndSettle();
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
    expect(c.entries.single.slot, 'morning');
    expect(find.text('Take meds'), findsOneWidget);
    expect(c.todayRows.single.slot, 'evening');
  });

  testWidgets('the Reminder row tells the truth and opens the time choices', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('type-your-own')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('name-field')),
      'Take meds',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('more-options')));
    await tester.pumpAndSettle();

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
    await tester.tap(find.byKey(const ValueKey('part-morning')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('use-time')));
    await tester.pumpAndSettle();

    // Back on the add screen, the row now shows the chosen time.
    expect(
      find.descendant(of: row, matching: find.text('In the morning')),
      findsOneWidget,
    );
  });

  testWidgets('a weekly item keeps one time of day', (tester) async {
    final c = await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('type-your-own')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('name-field')),
      'Call mum',
    );
    await tester.pumpAndSettle();
    await openWhen(tester);
    await tester.tap(find.text('Every week on Tuesday'));
    await tester.pumpAndSettle();
    await openTime(tester);
    await tester.tap(find.byKey(const ValueKey('slot-morning')));
    await tester.tap(find.byKey(const ValueKey('slot-evening')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('save')));
    await tester.pumpAndSettle();
    expect(c.items.single.versions.single.schedule.slots, ['evening']);
  });

  testWidgets('an item opens to its detail, with streak and coming dates', (
    tester,
  ) async {
    final c = await pumpApp(tester);
    await c.addFromPreset(presets.firstWhere((p) => p.id == 'walk'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Everything').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('every-${c.items.single.id}')));
    await tester.pumpAndSettle();
    expect(find.text('Walk'), findsOneWidget);
    expect(find.text('best streak'), findsOneWidget);
    expect(find.text('Tap a day to fix it'), findsOneWidget); // the calendar
    expect(find.text('day streak'), findsOneWidget);
    expect(find.text('Coming up'), findsOneWidget);
  });

  testWidgets('editing an item keeps its history and saves the new name', (
    tester,
  ) async {
    final c = await pumpApp(tester);
    final item = await c.addFromPreset(
      presets.firstWhere((p) => p.id == 'gym'),
    );
    await c.markDone(c.viewFor(item));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Everything').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('every-${item.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('item-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('menu-edit')));
    await tester.pumpAndSettle();
    // The screen is filled from the item.
    expect(find.text('Go to the gym'), findsWidgets);
    await tester.enterText(find.byKey(const ValueKey('name-field')), 'Lift');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('save')));
    await tester.pumpAndSettle();
    expect(c.items.single.name, 'Lift');
    expect(c.items.single.versions, hasLength(1)); // nothing about it changed
    // Counting days, not taps, survives the edit (G2).
    expect(
      c.items.single.versions.single.tracks.single.target!.aggregation,
      Aggregation.distinctDays,
    );
    expect(c.entries, hasLength(1)); // history untouched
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
    await tester.tap(find.text('Everything').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('every-${item.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('item-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('menu-edit')));
    await tester.pumpAndSettle();
    await openWhen(tester);
    await tester.tap(find.byKey(const ValueKey('custom-schedule')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('use-schedule')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('save')));
    await tester.pumpAndSettle();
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
      await tester.tap(find.byKey(const ValueKey('type-your-own')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('name-field')), name);
      await tester.pumpAndSettle();
      await openWhen(tester);
      await tester.tap(find.byKey(const ValueKey('custom-schedule')));
      await tester.pumpAndSettle();
    }

    Future<void> useAndSave(WidgetTester tester) async {
      await tester.tap(find.byKey(const ValueKey('use-schedule')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('save')));
      await tester.pumpAndSettle();
    }

    testWidgets('the last day of the month', (tester) async {
      final c = await pumpApp(tester);
      await openCustom(tester, 'Expense report');
      await tester.tap(find.byKey(const ValueKey('kind-month')));
      await tester.pumpAndSettle();
      // Starts on today's date, the 17th.
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('part-mdays')),
          matching: find.text('17th'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('month-day-last')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('month-day-17')));
      await tester.pumpAndSettle();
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
      await tester.tap(find.byKey(const ValueKey('kind-month')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('month-day-17')));
      await tester.pumpAndSettle();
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
      await tester.tap(find.byKey(const ValueKey('month-day-31')));
      await tester.pumpAndSettle();
      expect(
        find.text('In shorter months, it falls on the last day.'),
        findsOneWidget,
      );
    });

    testWidgets('the last Friday of the month', (tester) async {
      final c = await pumpApp(tester);
      await openCustom(tester, 'Team lunch');
      await tester.tap(find.byKey(const ValueKey('kind-month')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('month-mode')));
      await tester.pumpAndSettle();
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
      await tester.tap(find.byKey(const ValueKey('part-nthDay')));
      await tester.pumpAndSettle();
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
      await tester.tap(find.byKey(const ValueKey('kind-year')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Feb'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('part-yDay')));
      await tester.pumpAndSettle();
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
      final rule = YearDates([const YearDate(2, 29)]);
      await useAndSave(tester);
      expect(c.items.single.versions.single.schedule.rule, rule);
    });

    testWidgets('editing keeps every yearly date when the first is unchanged', (
      tester,
    ) async {
      final c = await pumpApp(tester);
      final item = (await c.addItem(
        name: 'Service the boiler',
        schedule: Schedule(
          YearDates([const YearDate(3, 4), const YearDate(9, 10)]),
        ),
      ))!;
      await tester.pumpAndSettle();
      await tester.tap(find.text('Everything').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('every-${item.id}')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('item-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('menu-edit')));
      await tester.pumpAndSettle();
      await openWhen(tester);
      await tester.tap(find.byKey(const ValueKey('custom-schedule')));
      await tester.pumpAndSettle();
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
