import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart' show PairGoal;

import 'data/sqlite_store.dart';
import 'data/store.dart';
import 'platform/config.dart';
import 'platform/device_settings.dart';
import 'platform/files.dart';
import 'platform/isolates.dart';
import 'platform/look.dart';
import 'platform/notifications.dart';
import 'platform/today_widget.dart';
import 'platform/top_up.dart';
import 'platform/zones.dart';
import 'social/account_controls.dart';
import 'social/app_social.dart';
import 'social/fake_social.dart';
import 'social/social_model.dart';
import 'social/social_server.dart';
import 'state/controller.dart';
import 'state/controller_watcher.dart';
import 'state/reminders.dart';
import 'sync/app_sync.dart';
import 'sync/push.dart';
import 'ui/kit/theme.dart';
import 'ui/scope.dart';
import 'ui/screens/item_detail_screen.dart';
import 'ui/screens/people/sign_in_screen.dart';
import 'ui/screens/reminder_checklist.dart';
import 'ui/screens/reminder_prompt.dart';
import 'ui/shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Read first: a build with a bad env file fails here, not at the first
  // sync (TX63). Without one, the app is solo only.
  final config = TendConfig.fromEnvironment();
  debugPrint('Tend: $config');
  // The browser has no file storage for SQLite; it keeps the data in
  // preferences, which is enough to look at the screens.
  final sqlite = kIsWeb ? null : await SqliteStore.open();
  // Writes start a sync round (9.6).
  final store = WriteWatchingStore(sqlite ?? PrefsStore());
  final controller = TendController(
    store: store,
    timezone: await deviceTimezone(),
    // Signed in, the person is the account; before, `local` (9.9).
    userId: await sqlite?.account() ?? TendController.localUser,
  );
  // Sync (9.6), when the build has a server. A pull reloads what it changed.
  late final SocialModel social;
  final sync = sqlite == null
      ? null
      : AppSync.start(
          config: config,
          store: sqlite,
          watched: store,
          reload: () {
            controller.load();
            social.load();
          },
        );
  social = _socialModel(controller, sqlite, sync, config);
  final controls = social.controls;
  // Paint first; Today shows a skeleton if reading storage takes a moment.
  runApp(
    TendApp(
      look: await LookSetting.load(),
      controller: controller,
      social: social,
      readZone: deviceTimezone,
      navigatorKey: _navigator,
    ),
  );
  await controller.load();
  await social.load();
  unawaited(resumeSignIn(_navigator.currentState, social));
  unawaited(social.finishSignIn());
  controller.startClock();
  // Push (TX45): a nudge to sync, and the token kept on the profile.
  final push = await AppPush.start(config, sync);
  if (push != null && controls is AppAccountControls) {
    controls
      ..onSignedIn = push.register
      ..onSigningOut = push.unregister;
  }
  if (social.server case final FakeSocial fake) {
    await _demoInvite(social, fake);
  }
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    // A reminder's button is handled outside the app even while it is open,
    // so its screens are told (TX44).
    hearBackgroundJobs(() {
      unawaited(controller.resumed());
      unawaited(social.load());
    });
    await _startReminders(controller);
  }
}

/// The social side (delivery step 18): over the server when the build has
/// one, solo only when it has none, and the in-memory fake in the browser,
/// which has no database, so the People screens can be looked at there.
SocialModel _socialModel(
  TendController controller,
  SqliteStore? sqlite,
  AppSync? sync,
  TendConfig config,
) {
  if (sqlite == null) {
    final fake = FakeSocial(me: controller.userId, store: controller.store);
    return SocialModel(
      controller: controller,
      source: fake,
      server: fake,
      sync: fake,
      prefs: MemorySocialPrefs(),
      controls: FakeAccountControls(fake),
      inviteSite: config.inviteSite,
    );
  }
  const none = NoServerSocial();
  return SocialModel(
    controller: controller,
    source: SqliteSocialSource(sqlite),
    server: sync == null ? none : SupabaseSocialServer(sync.account.client),
    sync: sync == null ? none : AppSocialSync(sync, sqlite),
    prefs: const SharedPrefsSocialPrefs(),
    controls: sync == null
        ? const NoServerAccountControls()
        : AppAccountControls(sync, sqlite, controller),
    inviteSite: config.inviteSite,
  );
}

/// In the browser: an invite from Sam for the first item, to look at.
Future<void> _demoInvite(SocialModel social, FakeSocial fake) async {
  final first = social.controller.items.firstOrNull;
  if (first == null) return;
  await social.open(fake.inviteFrom('Sam', first, goal: const PairGoal(20)));
}

/// Reminders (tech spec section 8): the plan is made from the controller's
/// data and handed to Android; a Done press is recorded either here or, with
/// the app closed, in a background isolate.
Future<void> _startReminders(TendController controller) async {
  void openItem(String itemId) {
    if (controller.reads.itemById(itemId) == null) return;
    _navigator.currentState?.push(
      MaterialPageRoute<void>(builder: (_) => ItemDetailScreen(itemId: itemId)),
    );
  }

  const device = PlatformDeviceSettings();
  var offering = false;
  final port = LocalNotificationsPort(
    explain: () async {
      final context = _navigator.currentContext;
      return context != null && await explainReminders(context);
    },
    // The first time a reminder can be shown, offer the checklist of phone
    // settings that hold reminders back (tech spec section 8), once.
    onReady: () async {
      if (offering || await device.offered()) return;
      offering = true;
      await device.setOffered();
      await _navigator.currentState?.push(
        MaterialPageRoute<void>(
          builder: (_) => const ReminderChecklistScreen(),
        ),
      );
    },
  );
  await port.initialize(
    onResponse: (response) =>
        handleResponseInApp(controller, response, openItem: openItem),
    onBackgroundResponse: onBackgroundNotificationResponse,
  );
  // A tap on a reminder that started the app opens its item (UX spec 4).
  final launch = await port.launchResponse();
  if (launch != null) {
    await handleResponseInApp(controller, launch, openItem: openItem);
  }
  // The OS's reminders and the home-screen widget, kept in step (QS82).
  ControllerWatcher(controller, replanner(controller, port)).start();
  ControllerWatcher(
    controller,
    () => publishTodayWidget(controller),
    alsoOnNewDay: true,
  ).start();
  // The widget's Done buttons heard.
  await HomeWidget.registerInteractivityCallback(onTodayWidgetTap);
  await scheduleTopUp();
}

final _navigator = GlobalKey<NavigatorState>();

class TendApp extends StatefulWidget {
  const TendApp({
    super.key,
    required this.controller,
    this.social,
    this.files = const PickerFiles(),
    this.device = const PlatformDeviceSettings(),
    this.readZone,
    this.navigatorKey,
    this.look,
  });
  final TendController controller;

  /// Light or dark; as the phone is when null.
  final LookSetting? look;

  /// The social side, for the People screens (3.9).
  final SocialModel? social;
  final TendFiles files;
  final DeviceSettings device;

  /// Reads the device's zone again when the app comes back (N3).
  final Future<String> Function()? readZone;

  /// Lets a reminder open a screen from outside the widget tree.
  final GlobalKey<NavigatorState>? navigatorKey;

  @override
  State<TendApp> createState() => _TendAppState();
}

class _TendAppState extends State<TendApp> with WidgetsBindingObserver {
  late final _look = widget.look ?? LookSetting();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Coming back to the app after midnight shows the new day straight away,
  // and after travelling, the new zone.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    // A Done pressed on a reminder while the app was closed was written by a
    // background isolate; read it back so the screens show it (TX44).
    unawaited(widget.controller.resumed());
    widget.controller.refresh();
    final read = widget.readZone;
    if (read != null) {
      read().then((zone) {
        if (mounted) widget.controller.setTimezone(zone);
      });
    }
  }

  Widget _withSocial(Widget child) => switch (widget.social) {
    final social? => SocialScope(social: social, child: child),
    null => child,
  };

  @override
  void didChangeAccessibilityFeatures() => setState(() {});

  bool get _reduceMotion => WidgetsBinding
      .instance
      .platformDispatcher
      .accessibilityFeatures
      .disableAnimations;

  @override
  Widget build(BuildContext context) {
    return TendScope(
      controller: widget.controller,
      files: widget.files,
      device: widget.device,
      look: _look,
      child: _withSocial(
        ValueListenableBuilder(
          valueListenable: _look,
          builder: (context, look, _) => MaterialApp(
            navigatorKey: widget.navigatorKey,
            title: 'Tend',
            theme: tendTheme(reduceMotion: _reduceMotion),
            darkTheme: tendTheme(reduceMotion: _reduceMotion, dark: true),
            themeMode: switch (look) {
              Look.phone => ThemeMode.system,
              Look.light => ThemeMode.light,
              Look.dark => ThemeMode.dark,
            },
            // For the screens with no app bar, which would set these.
            builder: (context, child) => AnnotatedRegion(
              value: systemBars(
                dark: Theme.of(context).brightness == Brightness.dark,
              ),
              child: child!,
            ),
            home: const Shell(),
          ),
        ),
      ),
    );
  }
}
