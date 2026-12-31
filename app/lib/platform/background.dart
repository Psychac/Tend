import 'dart:ui';

import 'package:flutter/widgets.dart';
import 'package:tend_domain/tend_domain.dart';

import '../data/sqlite_store.dart';
import '../state/controller.dart';
import '../state/reminders.dart';
import 'isolates.dart';
import 'notifications.dart';
import 'today_widget.dart';
import 'zones.dart';

/// Runs [body] with no screen: opens the database, loads a controller over
/// it, runs, and closes the database so the app finds it free (and the
/// write-ahead log folded in) when it next opens. For a Done pressed on a
/// reminder and for the reminder top-up, both of which Android runs in a
/// background isolate, whether or not the app is open. If it is, it is told
/// to read the database again afterwards (TX44).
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
  tellOpenApp();
}

/// After a background sync, or with a [write] of its own: reminders planned
/// again and put on the OS, and the Today widget redrawn (QS81). [port]
/// defaults to one that never asks for permission, as nobody is there to
/// answer.
///
/// One job at a time, each from what is stored by then: two buttons pressed
/// close together would otherwise each plan without what the other wrote, and
/// the last to finish would put back what the first took away (RV14).
Future<PlanDiff> replanAndRepublish(
  TendController controller, {
  ReminderPort? port,
  Future<void> Function()? write,
}) => oneAtATime(() async {
  await controller.load();
  // Nothing could be read: a plan of nothing would cancel every reminder.
  if (!controller.canWrite) {
    return const PlanDiff(toSchedule: [], toCancel: [], unchanged: 0);
  }
  await write?.call();
  final diff = await replan(
    controller,
    port ?? LocalNotificationsPort(canAsk: false),
  );
  await publishTodayWidget(controller);
  return diff;
});
