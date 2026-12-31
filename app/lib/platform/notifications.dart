import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:tend_domain/tend_domain.dart';
import 'package:timezone/timezone.dart' as tz;

import '../palette.dart';
import '../state/controller.dart';
import '../state/reminders.dart';
import 'background.dart';

/// The id of the Done button on a reminder.
const doneActionId = 'done';

/// The id of the snooze button ("In 1 hour") on a reminder.
const snoozeActionId = 'snooze';

// A new id whenever the channel's importance or sound must change: Android
// freezes a channel's settings once it exists. MainActivity.kt reads it too.
const _channelId = 'reminders_v2';

/// The buttons of a reminder whose snooze is worded [snooze]; none without
/// one (RM7). Both write without opening the app (TX44, RM3).
List<AndroidNotificationAction> reminderActions(String? snooze) => [
  if (snooze != null) ...[
    const AndroidNotificationAction(
      doneActionId,
      'Done',
      showsUserInterface: false,
      cancelNotification: true,
    ),
    AndroidNotificationAction(
      snoozeActionId,
      snooze,
      showsUserInterface: false,
      cancelNotification: true,
    ),
  ],
];

/// Reminders on Android, through `flutter_local_notifications` (tech spec
/// section 8). It only does what the plan says; it decides nothing.
class LocalNotificationsPort implements ReminderPort {
  LocalNotificationsPort({
    FlutterLocalNotificationsPlugin? plugin,
    this.canAsk = true,
    this.explain,
    this.onReady,
  }) : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  /// False in a background isolate, where there is no screen to ask on: it
  /// can only check what the person already allowed.
  final bool canAsk;

  /// Says in a plain sentence why Tend wants to notify, before Android asks
  /// (UX spec 4). Returns whether the person wants to go on.
  final Future<bool> Function()? explain;

  /// Called each time reminders may be shown, on the screen side, so the
  /// first-run checklist can be offered once (tech spec section 8).
  final void Function()? onReady;

  /// Explained once per run at most, so a "Not now" is not asked again at
  /// every change.
  bool _explained = false;

  final FlutterLocalNotificationsPlugin _plugin;

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  /// Sets the plugin up. [onResponse] hears taps and button presses while the
  /// app is running; [onBackgroundResponse] hears button presses when it is
  /// not.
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

  /// The reminder whose tap opened the app, if one did.
  Future<NotificationResponse?> launchResponse() async {
    final details = await _plugin.getNotificationAppLaunchDetails();
    if (details == null || !details.didNotificationLaunchApp) return null;
    return details.notificationResponse;
  }

  /// Notifications first, then exact alarms. Without the exact-alarm
  /// permission reminders still work, a little late (see [schedule]).
  @override
  Future<bool> ensurePermission() async {
    final android = _android;
    if (android == null) return false;
    final enabled = await android.areNotificationsEnabled() ?? false;
    // With no screen to ask on, only check (asking needs an activity).
    if (!canAsk) return enabled;
    if (!enabled) {
      if (_explained) return false;
      _explained = true;
      final explain = this.explain;
      if (explain != null && !await explain()) return false;
      final notify = await android.requestNotificationsPermission() ?? false;
      if (!notify) return false;
    }
    if (!(await android.canScheduleExactNotifications() ?? false)) {
      await android.requestExactAlarmsPermission();
    }
    onReady?.call();
    return true;
  }

  @override
  Future<void> schedule(
    PlannedNotification n, {
    required String body,
    required String? snooze,
  }) async {
    final exact = await _android?.canScheduleExactNotifications() ?? false;
    await _plugin.zonedSchedule(
      n.id,
      n.title,
      body,
      tz.TZDateTime.from(n.scheduledFor, tz.UTC),
      NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          'Reminders',
          channelDescription: 'Things you asked Tend to remind you about',
          importance: Importance.high,
          priority: Priority.high,
          category: AndroidNotificationCategory.reminder,
          icon: '@drawable/ic_stat_tend',
          color: brandAccent,
          ticker: 'Reminder',
          actions: reminderActions(snooze),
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

  /// Shows what a partner did or a cheer at once (TX45), on its own
  /// channel, so the person can quiet it apart from reminders. [id] keeps
  /// one notification per pairing: a newer one replaces it. A tap opens the
  /// app (it carries no reminder payload).
  Future<void> showTogether(int id, String text) => _plugin.show(
    id,
    text,
    null,
    const NotificationDetails(
      android: AndroidNotificationDetails(
        _togetherChannelId,
        'Together',
        channelDescription:
            'When someone you do things with did one, or '
            'cheered you on',
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
        category: AndroidNotificationCategory.social,
        icon: '@drawable/ic_stat_tend',
        color: brandAccent,
      ),
    ),
  );
}

const _togetherChannelId = 'together_v1';

/// A tap or a button press while the app is running. Done and "In 1 hour"
/// are recorded by the live controller; a tap on the reminder itself opens
/// the item through [openItem].
Future<void> handleResponseInApp(
  TendController controller,
  NotificationResponse response, {
  required void Function(String itemId) openItem,
}) async {
  final payload = ReminderPayload.decode(response.payload);
  if (payload == null) return;
  switch (response.actionId) {
    case doneActionId:
      await recordDone(controller, payload);
    case snoozeActionId:
      await recordSnooze(controller, payload);
    case null || '':
      openItem(payload.itemId);
  }
}

/// Done or "In 1 hour" pressed (TX44). Android runs this in a background
/// isolate, even with the app open; it opens the database itself, writes the
/// same entry the screens would, plans again, and closes the database.
@pragma('vm:entry-point')
Future<void> onBackgroundNotificationResponse(
  NotificationResponse response,
) async {
  final action = response.actionId;
  if (action != doneActionId && action != snoozeActionId) return;
  final payload = ReminderPayload.decode(response.payload);
  if (payload == null) return;

  await runInBackground('reminder-$action', (controller, _, trace) async {
    await recordPress(controller, action!, payload, trace: trace);
    trace('planned again');
  });
}

/// Writes what the button [action] means and plans again, as one job.
Future<void> recordPress(
  TendController controller,
  String action,
  ReminderPayload payload, {
  ReminderPort? port,
  void Function(String step)? trace,
}) => replanAndRepublish(
  controller,
  port: port,
  write: () async {
    final wrote = action == doneActionId
        ? await recordDone(controller, payload)
        : await recordSnooze(controller, payload);
    trace?.call(wrote ? 'entry written' : 'nothing written');
  },
);
