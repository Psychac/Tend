import 'dart:ui';

import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:tend_domain/tend_domain.dart';
import 'package:timezone/timezone.dart' as tz;

import 'controller.dart';
import 'powersync_store.dart';
import 'reminders.dart';
import 'zones.dart';

/// The id of the Done button on a reminder.
const doneActionId = 'done';

// A new id whenever the channel's importance or sound must change: Android
// freezes a channel's settings once it exists.
const _channelId = 'reminders_v2';

/// Reminders on Android, through `flutter_local_notifications` (tech spec
/// section 8). It only does what the plan says; it decides nothing.
class LocalNotificationsPort implements ReminderPort {
  LocalNotificationsPort({
    FlutterLocalNotificationsPlugin? plugin,
    this.canAsk = true,
  }) : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  /// False in a background isolate, where there is no screen to ask on: it
  /// can only check what the person already allowed.
  final bool canAsk;

  final FlutterLocalNotificationsPlugin _plugin;

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  /// Sets the plugin up. [onResponse] hears taps and Done presses while the
  /// app is running; [onBackgroundResponse] hears them when it is not.
  Future<void> initialize({
    DidReceiveNotificationResponseCallback? onResponse,
    DidReceiveBackgroundNotificationResponseCallback? onBackgroundResponse,
  }) async {
    await _plugin.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('@drawable/ic_stat_tend'),
      ),
      onDidReceiveNotificationResponse: onResponse,
      onDidReceiveBackgroundNotificationResponse: onBackgroundResponse,
    );
  }

  /// Notifications first, then exact alarms. Without the exact-alarm
  /// permission reminders still work, a little late (see [schedule]).
  @override
  Future<bool> ensurePermission() async {
    final android = _android;
    if (android == null) return false;
    // With no screen to ask on, only check (asking needs an activity).
    if (!canAsk) return await android.areNotificationsEnabled() ?? false;
    final notify = await android.requestNotificationsPermission() ?? false;
    if (!notify) return false;
    if (!(await android.canScheduleExactNotifications() ?? false)) {
      await android.requestExactAlarmsPermission();
    }
    return true;
  }

  @override
  Future<void> schedule(PlannedNotification n) async {
    final exact = await _android?.canScheduleExactNotifications() ?? false;
    await _plugin.zonedSchedule(
      n.id,
      n.title,
      _dueText(n.scheduledFor),
      tz.TZDateTime.from(n.scheduledFor, tz.UTC),
      const NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          'Reminders',
          channelDescription: 'Things you asked Tend to remind you about',
          importance: Importance.high,
          priority: Priority.high,
          category: AndroidNotificationCategory.reminder,
          icon: '@drawable/ic_stat_tend',
          color: Color(0xFFD4462A),
          ticker: 'Reminder',
          actions: [
            AndroidNotificationAction(
              doneActionId,
              'Done',
              // Records the entry without opening the app (TX44).
              showsUserInterface: false,
              cancelNotification: true,
            ),
          ],
        ),
      ),
      androidScheduleMode: exact
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      payload: ReminderPayload.of(n).encode(),
    );
  }

  @override
  Future<void> cancel(int id) => _plugin.cancel(id);
}

/// "Due 8:00 am", in the device's own zone.
String _dueText(DateTime instant) {
  final t = instant.toLocal();
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final m = t.minute.toString().padLeft(2, '0');
  return 'Due $h:$m ${t.hour < 12 ? 'am' : 'pm'}';
}

/// A Done press while the app is running: the live controller records it.
Future<void> handleResponseInApp(
  TendController controller,
  NotificationResponse response,
) async {
  if (response.actionId != doneActionId) return;
  final payload = ReminderPayload.decode(response.payload);
  if (payload == null) return;
  await recordDone(controller, payload);
}

/// A Done press with the app not running (TX44). Android starts a background
/// isolate for this; it opens the database itself, writes the same entry the
/// screens would, plans again, and closes the database so the app finds it
/// free when it next opens.
@pragma('vm:entry-point')
Future<void> onBackgroundNotificationResponse(
  NotificationResponse response,
) async {
  if (response.actionId != doneActionId) return;
  final payload = ReminderPayload.decode(response.payload);
  if (payload == null) return;

  // Short trace lines with no content, to tell where a failure is: this runs
  // where nobody can see it. Read them with `adb logcat -s flutter`.
  void trace(String step) => debugPrint('tend/reminder-done: $step');
  trace('started');
  try {
    WidgetsFlutterBinding.ensureInitialized();
    DartPluginRegistrant.ensureInitialized();
    final store = await PowerSyncStore.open();
    trace('database open');
    try {
      final controller = TendController(
        store: store,
        timezone: await deviceTimezone(),
      );
      await controller.load();
      trace('loaded ${controller.items.length} items');
      final wrote = await recordDone(controller, payload);
      trace(wrote ? 'entry written' : 'nothing written');
      await reconcileReminders(
        store: store,
        port: LocalNotificationsPort(canAsk: false),
        data: controller.data,
        now: controller.now,
        zones: controller.zones,
      );
      trace('planned again');
    } finally {
      await store.close();
      trace('database closed');
    }
  } catch (e, s) {
    trace('FAILED ${e.runtimeType}: $e\n$s');
  }
}
