import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:tend_domain/tend_domain.dart';

import '../platform/background.dart';
import '../platform/config.dart';
import '../platform/notifications.dart';
import '../platform/today_widget.dart';
import '../social/lately_text.dart';
import '../state/reminders.dart';
import 'app_sync.dart';

/// Push (tech spec TX45, TX45a). The server sends a data message that only
/// says "sync"; the phone runs a round and, for what arrived from others,
/// shows one line ("Sam did Gym", "Sam cheered you on Gym").
///
/// Needs `android/app/google-services.json` at build time; without it
/// Firebase does not start, and the app syncs without push (9.6: start,
/// resume, writes, network back, every 2 minutes in the foreground, and the
/// hourly task).

void _trace(String line) => debugPrint('tend/push: $line');

/// Starts Firebase, or returns false when this build has no Firebase
/// project or no server.
Future<bool> startFirebase(TendConfig config) async {
  if (!config.hasServer) return false;
  try {
    if (Firebase.apps.isEmpty) await Firebase.initializeApp();
    return true;
  } catch (e) {
    _trace('off: $e');
    return false;
  }
}

/// While the app runs: a push starts a round, and the token is kept on the
/// profile while signed in, and taken off on signing out.
class AppPush {
  AppPush._(this._sync);
  final AppSync _sync;
  final _subs = <StreamSubscription<Object?>>[];

  static Future<AppPush?> start(TendConfig config, AppSync? sync) async {
    if (sync == null || !await startFirebase(config)) return null;
    final push = AppPush._(sync);
    final messaging = FirebaseMessaging.instance;
    push._subs
      ..add(
        FirebaseMessaging.onMessage.listen((m) {
          _trace('arrived, app open');
          if (m.data['type'] == 'sync') sync.scheduler.roundNow('push');
        }),
      )
      // Registration tokens, which the push function sends to, still work;
      // firebase_messaging 17's register-by-installation-id is off by default
      // on Android and needs a different send target. Revisit if they go.
      // ignore: deprecated_member_use
      ..add(messaging.onTokenRefresh.listen((t) => push.register(token: t)));
    FirebaseMessaging.onBackgroundMessage(pushInBackground);
    unawaited(push.register());
    return push;
  }

  /// Puts this phone's token on the profile, if signed in. Right after a
  /// round, so the session is fresh (9.9). Never throws: the next start
  /// tries again.
  Future<void> register({String? token}) async {
    try {
      if (await _sync.account.signedInAs() == null) return;
      // ignore: deprecated_member_use
      token ??= await FirebaseMessaging.instance.getToken();
      if (token == null) return;
      await _sync.scheduler.roundNow('push token');
      await _sync.account.setPushToken(token);
      _trace('token registered');
    } catch (e) {
      _trace('token not registered: $e');
    }
  }

  /// Before signing out: no more pushes to this phone.
  Future<void> unregister() async {
    try {
      await _sync.scheduler.roundNow('push token');
      await _sync.account.setPushToken(null);
      _trace('token removed');
    } catch (e) {
      _trace('token not removed: $e');
    }
  }

  Future<void> dispose() async {
    for (final s in _subs) {
      await s.cancel();
    }
  }
}

/// A push with the app closed or in the background (Android starts an
/// isolate for it): a round, then a line for what arrived from others, then
/// reminders and the widget, as the hourly task does.
@pragma('vm:entry-point')
Future<void> pushInBackground(RemoteMessage message) async {
  if (message.data['type'] != 'sync') return;
  await runInBackground('push', (controller, store, trace) async {
    final config = TendConfig.fromEnvironment();
    if (!config.hasServer) return;
    final me = await store.account();
    if (me == null) return;
    Future<List<LatelyLine>> read() async => lately(
      social: await store.loadSocial(),
      myItems: controller.items,
      me: me,
      dayOf: controller.dayOf,
      limit: 20,
    );
    final before = await read();

    final (:account, :engine) = syncEngineFor(config, store, label: 'push');
    final result = await engine.sync();
    await engine.dispose();
    trace(
      'sync ${result.skipped ? 'skipped: the lease is held' : result.status.state.name}, '
      'pulled ${result.pulled}',
    );
    if (result.pulled == 0) return;
    await controller.load();

    final arrived = arrivedFromOthers(before, await read(), me);
    final port = LocalNotificationsPort(canAsk: false);
    if (arrived.isNotEmpty && await port.ensurePermission()) {
      await port.initialize();
      final newest = arrived.first;
      await port.showTogether(
        notificationIdFor('together:${newest.personId}'),
        latelyText(newest, me),
      );
      trace('shown ${arrived.length}');
    }
    // A partner's entry may change what is due (TX45).
    await reconcileReminders(
      store: store,
      port: port,
      data: controller.data,
      now: controller.now,
      zones: controller.zones,
      userId: controller.userId,
    );
    await publishTodayWidget(controller);
  });
}
