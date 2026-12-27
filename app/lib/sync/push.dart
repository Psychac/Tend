import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:tend_data/tend_data.dart' show SyncResult;
import 'package:tend_domain/tend_domain.dart';

import '../platform/background.dart';
import '../platform/config.dart';
import '../platform/notifications.dart';
import '../social/lately_text.dart';
import '../state/controller.dart';
import '../state/reminders.dart';
import 'app_sync.dart';

// Push (tech spec TX45, TX45a). The server sends a data message that only
// says "sync"; the phone runs a round and, for what arrived from others,
// shows one line ("Sam did Gym", "Sam cheered you on Gym"). On a Shared item
// it only clears the reminder, and says nothing.
//
// Needs `android/app/google-services.json` at build time; without it
// Firebase does not start, and the app syncs without push (9.6: start,
// resume, writes, network back, every 2 minutes in the foreground, and the
// hourly task).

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
/// isolate for it): [pushRound] over the phone's database and the server.
@pragma('vm:entry-point')
Future<void> pushInBackground(RemoteMessage message) async {
  if (message.data['type'] != 'sync') return;
  await runInBackground('push', (controller, store, trace) async {
    final config = TendConfig.fromEnvironment();
    if (!config.hasServer) return;
    final me = await store.account();
    if (me == null) return;
    final port = LocalNotificationsPort(canAsk: false);
    await pushRound(
      controller,
      me: me,
      loadSocial: store.loadSocial,
      sync: () => syncOnce(config, store, label: 'push', trace: trace),
      port: port,
      show: (id, text) async {
        await port.initialize();
        await port.showTogether(id, text);
      },
      trace: trace,
    );
  });
}

/// What a push does with the app closed: a [sync] round, then reminders and
/// the widget as the hourly task does, so what another member of a Shared
/// item did clears this person's reminder for it (RM2, TX45), then a line
/// for what a Together partner did or a cheer, through [show].
///
/// A Shared item says nothing when somebody does it: it only takes the
/// reminder away (decided 26 Dec 2026). Reminders go first, so a line that
/// cannot be shown never leaves one behind.
Future<void> pushRound(
  TendController controller, {
  required String me,
  required Future<SocialData> Function() loadSocial,
  required Future<SyncResult> Function() sync,
  required ReminderPort port,
  required Future<void> Function(int id, String text) show,
  required void Function(String step) trace,
}) async {
  Future<List<LatelyLine>> read() async => lately(
    social: await loadSocial(),
    myItems: [
      for (final i in controller.items)
        if (i.mode != ItemMode.shared) i,
    ],
    me: me,
    dayOf: controller.dayOf,
    limit: 20,
  );
  final before = await read();

  final result = await sync();
  if (result.pulled == 0) return;
  await controller.load();

  final diff = await replanAndRepublish(controller, port: port);
  trace('cancelled ${diff.toCancel.length} reminders');

  final arrived = arrivedFromOthers(before, await read(), me);
  if (arrived.isEmpty || !await port.ensurePermission()) return;
  final newest = arrived.first;
  await show(
    notificationIdFor('together:${newest.personId}'),
    latelyText(newest, me),
  );
  trace('shown ${arrived.length}');
}
