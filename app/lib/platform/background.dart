import 'dart:ui';

import 'package:flutter/widgets.dart';

import '../data/sqlite_store.dart';
import '../state/controller.dart';
import 'zones.dart';

/// Runs [body] with no screen: opens the database, loads a controller over
/// it, runs, and closes the database so the app finds it free (and the
/// write-ahead log folded in) when it next opens. For a Done pressed on a
/// reminder and for the reminder top-up, both of which Android runs in a
/// background isolate with the app closed.
///
/// Never throws: nobody could handle it. Short trace lines with no content
/// say where a failure is; read them with `adb logcat -s flutter`.
Future<void> runInBackground(
  String label,
  Future<void> Function(
    TendController controller,
    SqliteStore store,
    void Function(String step) trace,
  )
  body,
) async {
  void trace(String step) => debugPrint('tend/$label: $step');
  trace('started');
  try {
    WidgetsFlutterBinding.ensureInitialized();
    DartPluginRegistrant.ensureInitialized();
    final store = await SqliteStore.open();
    trace('database open');
    try {
      final controller = TendController(
        store: store,
        timezone: await deviceTimezone(),
        userId: await store.account() ?? TendController.localUser,
      );
      await controller.load();
      trace('loaded ${controller.items.length} items');
      await body(controller, store, trace);
    } finally {
      await store.close();
      trace('database closed');
    }
  } catch (e, s) {
    trace('FAILED ${e.runtimeType}: $e\n$s');
  }
}
