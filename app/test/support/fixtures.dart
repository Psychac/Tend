// Shared setup for app tests: a controller over a memory store, and the app
// pumped at phone size.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend/data/store.dart';
import 'package:tend/main.dart';
import 'package:tend/platform/files.dart';
import 'package:tend/state/controller.dart';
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

/// What is due now on Today: its tiles less those already done today
/// (DV1, QS91).
List<TodayRow> dueNow(TendController c) => [
  for (final r in c.reads.todayTiles)
    if (!r.isDone) r,
];
