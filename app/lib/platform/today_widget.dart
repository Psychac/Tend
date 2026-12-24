import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';
import 'package:tend_domain/tend_domain.dart';

import '../state/controller.dart';
import '../state/reminders.dart';
import '../ui/kit/tokens.dart' show ItemPalette;
import '../ui/screens/today_screen.dart' show dateLine;
import '../words/words.dart';
import 'background.dart';
import 'notifications.dart';

/// The home-screen widget's provider class (`TodayWidget.kt`).
const todayWidgetAndroidName = 'app.tend.tend.TodayWidget';

/// How many rows the widget has room for.
const todayWidgetRows = 5;

/// What the Today widget shows (stack spike item 6), in Today's look: the
/// date, how many are done, and a tile per thing, due ones first, then what
/// was done today (DV1a). Colours go as ARGB numbers for the Kotlin side.
Map<String, Object?> todayWidgetData(TendController c) {
  final tiles = c.todayTiles;
  final ordered = [
    for (final r in tiles)
      if (!r.isDone) r,
    for (final r in tiles)
      if (r.isDone) r,
  ];
  final done = tiles.where((r) => r.isDone).length;
  return {
    'date': dateLine(c.today),
    'count': tiles.isEmpty ? '' : '$done of ${tiles.length} done',
    'rows': [
      for (final r in ordered.take(todayWidgetRows))
        {
          'item': r.view.item.id,
          'name': r.view.item.name,
          if (r.slot != null) 'slot': r.slot,
          'meta': r.isDone
              ? 'Done'
              : statusLine(r.view, slot: r.slot, h24: c.settings.clock24),
          'done': r.isDone,
          'icon': drawnIcon(r.view.item.icon),
          'colour': ItemPalette.of(r.view.item.colour).toARGB32(),
          'tint': ItemPalette.tintOf(r.view.item.colour).toARGB32(),
        },
    ],
    'more': ordered.length > todayWidgetRows
        ? '${ordered.length - todayWidgetRows} more in Tend'
        : '',
    'empty': c.items.isEmpty
        ? 'Nothing here yet. Tap to add something in Tend.'
        : 'Nothing due today. Enjoy it.',
  };
}

/// The link a row's Done button sends to [onTodayWidgetTap].
Uri doneLink(String itemId, String? slot) => Uri(
  scheme: 'tend',
  host: 'done',
  queryParameters: {'item': itemId, 'slot': ?slot},
);

/// Hands the widget its rows and asks Android to redraw it. Never throws:
/// a widget that did not refresh must not take the app down.
Future<void> publishTodayWidget(TendController c) async {
  if (kIsWeb) return;
  try {
    await HomeWidget.saveWidgetData('today', jsonEncode(todayWidgetData(c)));
    await HomeWidget.updateWidget(qualifiedAndroidName: todayWidgetAndroidName);
  } catch (_) {
    // No widget on this platform, or none placed: nothing to redraw.
  }
}

/// Keeps the widget in step with the data, once things are quiet for a
/// moment, like [ReminderSync].
class TodayWidgetSync {
  TodayWidgetSync(this.controller);
  final TendController controller;
  TendBackup? _seen;
  LocalDate? _day;
  Timer? _timer;

  void start() {
    controller.addListener(_changed);
    unawaited(_publish());
  }

  void _changed() {
    // The day changing matters too, not only the data.
    if (identical(controller.data, _seen) && controller.today == _day) return;
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 400), _publish);
  }

  Future<void> _publish() async {
    if (!controller.canWrite) return;
    _seen = controller.data;
    _day = controller.today;
    await publishTodayWidget(controller);
  }
}

/// A Done tapped on the widget, with or without the app running (TX44). It
/// writes the same entry Today would, then redraws the widget and plans
/// reminders again (the one for this item is no longer needed).
@pragma('vm:entry-point')
Future<void> onTodayWidgetTap(Uri? uri) async {
  if (uri == null || uri.host != 'done') return;
  final itemId = uri.queryParameters['item'];
  if (itemId == null) return;
  final slot = uri.queryParameters['slot'];
  await runInBackground('widget-done', (controller, store, trace) async {
    final item = controller.itemById(itemId);
    if (item == null) return trace('item gone');
    final entry = await controller.markDone(
      controller.viewFor(item),
      slot: slot,
    );
    trace(entry == null ? 'nothing written' : 'entry written');
    await publishTodayWidget(controller);
    await reconcileReminders(
      store: store,
      port: LocalNotificationsPort(canAsk: false),
      data: controller.data,
      now: controller.now,
      zones: controller.zones,
      userId: controller.userId,
    );
  });
}
