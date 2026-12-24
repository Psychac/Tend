import 'package:workmanager/workmanager.dart';

import '../state/reminders.dart';
import '../sync/app_sync.dart';
import 'background.dart';
import 'config.dart';
import 'notifications.dart';
import 'today_widget.dart';

/// The periodic top-up of reminders (tech spec TX41, TX42), with a sync
/// round first when the build has a server (9.6).
///
/// The plan holds only the next occurrence of each item, so something has to
/// plan the one after once the first has fired, even when the app stays
/// closed. This runs about hourly, and again after a reboot (WorkManager
/// remembers it), and only touches what the plan says has changed.
const topUpTaskName = 'topUpReminders';
const _topUpUniqueName = 'tend-reminder-top-up';

/// Syncs, then plans again and puts the difference on the OS, with the app
/// closed (9.6: the periodic task is also a sync trigger).
Future<void> topUpReminders() => runInBackground('top-up', (
  controller,
  store,
  trace,
) async {
  final config = TendConfig.fromEnvironment();
  if (config.hasServer) {
    final (:account, :engine) = syncEngineFor(config, store, label: 'top-up');
    final result = await engine.sync();
    await engine.dispose();
    trace(
      'sync ${result.skipped ? 'skipped: the lease is held' : result.status.state.name}, '
      'pushed ${result.pushed}, pulled ${result.pulled}',
    );
    // What was pulled is planned too.
    if (result.pulled > 0) await controller.load();
  }
  final diff = await reconcileReminders(
    store: store,
    port: LocalNotificationsPort(canAsk: false),
    data: controller.data,
    now: controller.now,
    zones: controller.zones,
    userId: controller.userId,
  );
  trace(
    'scheduled ${diff.toSchedule.length}, '
    'cancelled ${diff.toCancel.length}, unchanged ${diff.unchanged}',
  );
  // The widget moves to the new day even if the app is not opened.
  await publishTodayWidget(controller);
});

/// What WorkManager starts in the background (its entry point).
@pragma('vm:entry-point')
void backgroundDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    if (task == topUpTaskName) await topUpReminders();
    // Never "failed": the next run plans again from scratch anyway.
    return true;
  });
}

/// Registers the periodic top-up. Safe to call at every start: an existing
/// registration is updated, not doubled.
Future<void> scheduleTopUp() async {
  await Workmanager().initialize(backgroundDispatcher);
  await Workmanager().registerPeriodicTask(
    _topUpUniqueName,
    topUpTaskName,
    frequency: const Duration(hours: 1),
    existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
  );
}
