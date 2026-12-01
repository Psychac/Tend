import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:material_ui/material_ui.dart';

import 'state/controller.dart';
import 'state/files.dart';
import 'state/store.dart';
import 'state/zones.dart';
import 'ui/scope.dart';
import 'ui/shell.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final controller = TendController(
    store: PrefsStore(),
    timezone: await _deviceTimezone(),
  );
  // Paint first; Today shows a skeleton if reading storage takes a moment.
  runApp(TendApp(controller: controller, readZone: _deviceTimezone));
  await controller.load();
  controller.startClock();
}

Future<String> _deviceTimezone() async {
  try {
    return canonicalZone((await FlutterTimezone.getLocalTimezone()).identifier);
  } catch (_) {
    return 'UTC';
  }
}

class TendApp extends StatefulWidget {
  const TendApp({
    super.key,
    required this.controller,
    this.files = const PickerFiles(),
    this.readZone,
  });
  final TendController controller;
  final TendFiles files;

  /// Reads the device's zone again when the app comes back (N3).
  final Future<String> Function()? readZone;

  @override
  State<TendApp> createState() => _TendAppState();
}

class _TendAppState extends State<TendApp> with WidgetsBindingObserver {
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
    widget.controller.refresh();
    final read = widget.readZone;
    if (read != null) {
      read().then((zone) {
        if (mounted) widget.controller.setTimezone(zone);
      });
    }
  }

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
      child: MaterialApp(
        title: 'Tend',
        theme: tendTheme(Brightness.light, reduceMotion: _reduceMotion),
        darkTheme: tendTheme(Brightness.dark, reduceMotion: _reduceMotion),
        home: const Shell(),
      ),
    );
  }
}
