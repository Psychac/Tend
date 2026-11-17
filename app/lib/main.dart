import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import 'state/controller.dart';
import 'state/store.dart';
import 'ui/scope.dart';
import 'ui/shell.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final controller = TendController(
    store: PrefsStore(),
    timezone: await _deviceTimezone(),
  );
  await controller.load();
  controller.startClock();
  runApp(TendApp(controller: controller));
}

Future<String> _deviceTimezone() async {
  try {
    return canonicalZone((await FlutterTimezone.getLocalTimezone()).identifier);
  } catch (_) {
    return 'UTC';
  }
}

class TendApp extends StatefulWidget {
  const TendApp({super.key, required this.controller});
  final TendController controller;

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

  // Coming back to the app after midnight shows the new day straight away.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) widget.controller.refresh();
  }

  @override
  Widget build(BuildContext context) {
    return TendScope(
      controller: widget.controller,
      child: MaterialApp(
        title: 'Tend',
        theme: tendTheme(Brightness.light),
        darkTheme: tendTheme(Brightness.dark),
        home: const Shell(),
      ),
    );
  }
}
