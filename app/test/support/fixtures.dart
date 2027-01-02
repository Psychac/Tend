// Shared setup for app tests: a controller over a memory store, and the app
// pumped at phone size.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend/data/store.dart';
import 'package:tend/main.dart';
import 'package:tend/platform/files.dart';
import 'package:tend/state/controller.dart';
import 'package:tend/state/item_draft.dart';
import 'package:tend/ui/kit/kit.dart';
import 'package:tend/ui/screens/setup_panels.dart';
import 'package:tend_domain/tend_domain.dart';

LocalDate d(String iso) => LocalDate.parse(iso);

/// Tuesday 17 Nov 2026, 09:00 UTC: "now" unless a test says otherwise.
final t0 = DateTime.utc(2026, 11, 17, 9);

/// The built-in preset [id].
Preset preset(String id) => presets.firstWhere((p) => p.id == id);

/// A loaded controller over [store] (a fresh memory store by default).
Future<TendController> make({
  DateTime Function()? clock,
  TendStore? store,
  String timezone = 'UTC',
}) async {
  final c = TendController(
    store: store ?? MemoryStore(),
    timezone: timezone,
    clock: clock ?? () => t0,
  );
  await c.load();
  return c;
}

/// Sets the test view to [size] at 1:1, reset when the test ends.
void phoneSize(WidgetTester tester, [Size size = const Size(800, 1600)]) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// The app at phone size over a new controller, settled.
Future<TendController> pumpApp(
  WidgetTester tester, {
  DateTime Function()? clock,
  TendStore? store,
  TendFiles? files,
}) async {
  phoneSize(tester);
  final c = await make(clock: clock, store: store);
  await tester.pumpWidget(
    files == null
        ? TendApp(controller: c)
        : TendApp(controller: c, files: files),
  );
  await tester.pumpAndSettle();
  return c;
}

/// Taps the widget with [key] and settles.
Future<void> tapKey(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

/// Scrolls the widget with [key] into view, taps it and settles.
Future<void> tapShown(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
  await tapKey(tester, key);
}

/// Types [text] into the field with [key].
Future<void> type(WidgetTester tester, String key, String text) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.enterText(find.byKey(ValueKey(key)), text);
  await tester.pumpAndSettle();
}

/// Leaves the Add screen, which stays open for the next thing.
Future<void> closeAdd(WidgetTester tester) async {
  await tester.tap(find.bySemanticsLabel('Close').last);
  await tester.pumpAndSettle();
}

/// One panel of the Add screen on its own page, over the app, changing
/// [draft].
Future<void> showPanel(
  WidgetTester tester,
  ItemDraft draft,
  Setup setup,
) async {
  Navigator.of(tester.element(find.byType(Scaffold).first)).push(
    MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ListenableBuilder(
            listenable: draft,
            builder: (_, _) => SetupPanel(draft: draft, setup: setup),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// What is due now on Today: its tiles less those already done today
/// (DV1, QS91).
List<TodayRow> dueNow(TendController c) => [
  for (final r in c.reads.todayTiles)
    if (!r.isDone) r,
];

/// The row of [name] on Today.
Finder rowOf(String name) =>
    find.byWidgetPredicate((w) => w is ItemRow && w.name == name);

/// The circle at the end of that row, which finishes it or takes it back.
Finder circleOf(String name) =>
    find.descendant(of: rowOf(name), matching: find.byType(DoneCircle));

/// Opens what was finished before Today was opened.
Future<void> showFinished(WidgetTester tester) =>
    tapKey(tester, 'finished-line');

/// Today's title once everything it asked for is done.
const allDone = 'That’s today done';
