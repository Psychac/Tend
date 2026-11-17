import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend/main.dart';
import 'package:tend_domain/tend_domain.dart';
import 'package:tend/state/controller.dart';
import 'package:tend/state/store.dart';

/// Tuesday 17 Nov 2026, 09:00 UTC.
final _t0 = DateTime.utc(2026, 11, 17, 9);

Future<TendController> pumpApp(WidgetTester tester, {DateTime Function()? clock, MemoryStore? store}) async {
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

void main() {
  testWidgets('first run shows presets, not a blank list', (tester) async {
    await pumpApp(tester);
    expect(find.text('Go to the gym'), findsOneWidget);
    expect(find.text('Drink water'), findsOneWidget);
  });

  testWidgets('tapping a preset adds it to Today in one tap', (tester) async {
    final c = await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('preset-vacuum')));
    await tester.pumpAndSettle();
    expect(c.items, hasLength(1));
    expect(find.text('Vacuum'), findsOneWidget);
  });

  testWidgets('done in one tap, then undo', (tester) async {
    final c = await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('preset-walk')));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Done'));
    await tester.pumpAndSettle();
    expect(find.text('All done for today'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);
    expect(c.facts, hasLength(1));

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('All done for today'), findsNothing);
    expect(find.text('Walk'), findsOneWidget);
    // History is append-only: the undo is a new fact, nothing is removed.
    expect(c.facts, hasLength(2));
  });

  testWidgets('a count item adds one per tap', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('preset-water')));
    await tester.pumpAndSettle();
    expect(find.text('0 of 8 glasses today'), findsOneWidget);
    await tester.tap(find.byTooltip('Add one'));
    await tester.pumpAndSettle();
    expect(find.text('Drink water: 1 of 8 glasses today'), findsOneWidget);
  });

  testWidgets('skip is neutral and undoable', (tester) async {
    final c = await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('preset-walk')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Skip this time'));
    await tester.pumpAndSettle();
    expect(find.text('All done for today'), findsOneWidget);
    expect(c.facts.single.kind.name, 'skipped');
  });

  testWidgets('add from scratch: name, schedule pick, save', (tester) async {
    final c = await pumpApp(tester);
    await tester.tap(find.text('Add your own'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('name-field')), 'Call mum');
    await tester.pumpAndSettle();
    // Exactly three suggestions plus Custom.
    expect(find.byType(ChoiceChip), findsNWidgets(3));
    expect(find.byKey(const ValueKey('custom-schedule')), findsOneWidget);
    await tester.tap(find.text('Every week on Tuesday'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('save')));
    await tester.pumpAndSettle();
    expect(c.items.single.name, 'Call mum');
    expect(find.text('Call mum'), findsOneWidget);
  });

  testWidgets('custom schedule sentence and live preview', (tester) async {
    final c = await pumpApp(tester);
    await tester.tap(find.text('Add your own'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('name-field')), 'Water filter');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('custom-schedule')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Every…'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More')); // every 2
    await tester.pumpAndSettle();
    expect(find.text('Every 2 weeks on Tuesday'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('use-schedule')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('preview')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('save')));
    await tester.pumpAndSettle();
    expect(c.items.single.schedule.runtimeType.toString(), 'IntervalSchedule');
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
    await tester.enterText(find.byType(SearchBar), 'vac');
    await tester.pumpAndSettle();
    expect(find.text('Walk'), findsNothing);
    expect(find.text('Vacuum'), findsOneWidget);
  });

  testWidgets('the screens refresh when the date changes', (tester) async {
    var now = _t0;
    final c = await pumpApp(tester, clock: () => now);
    await tester.tap(find.byKey(const ValueKey('preset-walk')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Done'));
    await tester.pumpAndSettle();
    expect(find.text('All done for today'), findsOneWidget);

    now = DateTime.utc(2026, 11, 18, 9); // next morning
    c.refresh();
    await tester.pumpAndSettle();
    expect(find.text('All done for today'), findsNothing);
    expect(find.text('Walk'), findsOneWidget);
  });

  testWidgets('data saved by one session loads in the next', (tester) async {
    final store = MemoryStore();
    final c = await pumpApp(tester, store: store);
    await tester.tap(find.byKey(const ValueKey('preset-gym')));
    await tester.pumpAndSettle();
    expect(c.items, hasLength(1));
    final again = TendController(store: store, timezone: 'UTC', clock: () => _t0);
    await again.load();
    expect(again.items.single.name, 'Go to the gym');
  });
}
