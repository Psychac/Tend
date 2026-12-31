import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';
import 'package:tend_domain/tend_domain.dart';

import '../palette.dart';
import '../state/controller.dart';
import '../words/words.dart';
import 'background.dart';

/// The home-screen widget's provider class (`TodayWidget.kt`).
const todayWidgetAndroidName = 'app.tend.tend.TodayWidget';

/// How many rows the widget has room for.
const todayWidgetRows = 5;

/// What the Today widget shows (stack spike item 6), in Today's look: the
/// date, how many are done, and a tile per thing, due ones first, then what
/// was done today (DV1a). Colours go as ARGB numbers for the Kotlin side.
Map<String, Object?> todayWidgetData(TendController c) {
  // Limits and things to stop are left out: a Done there would be a slip.
  final tiles = [
    for (final r in c.reads.todayTiles)
      if (!r.isWatched) r,
  ];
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
          'line': ?r.view.current?.occurrence.lineId,
          'on': ?r.view.current?.occurrence.key.toIso(),
          'meta': r.isDone
              ? doneLine(r.view)
              : [
                  // No names here: the widget does not know the people.
                  if (c.reads.turnsOf(r.view) case final t?)
                    t.now == c.userId ? 'Your turn' : 'Not your turn',
                  statusLine(r.view, slot: r.slot, h24: c.settings.clock24),
                ].join(' · '),
          'done': r.isDone,
          'icon': drawnIcon(r.view.item.icon),
          'colour': ItemPalette.of(r.view.item.colour).fill.toARGB32(),
          'tint': ItemPalette.of(r.view.item.colour).tint.toARGB32(),
          // The widget follows the phone's mode, so it gets both.
          if (ItemPalette.of(r.view.item.colour, dark: true)
              case final night) ...{
            'colourNight': night.fill.toARGB32(),
            'lineNight': night.line.toARGB32(),
            'tintNight': night.tint.toARGB32(),
          },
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

/// The link a row's Done button sends to [onTodayWidgetTap], as
/// `TodayWidget.kt` makes it from the row: [on] is the occurrence it showed.
Uri doneLink(String itemId, {String? slot, String? line, LocalDate? on}) => Uri(
  scheme: 'tend',
  host: 'done',
  queryParameters: {
    'item': itemId,
    'slot': ?slot,
    'line': ?line,
    'on': ?on?.toIso(),
  },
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

/// A Done tapped on the widget, with or without the app running (TX44). It
/// writes the same entry Today would, then redraws the widget and plans
/// reminders again (the one for this item is no longer needed).
@pragma('vm:entry-point')
Future<void> onTodayWidgetTap(Uri? uri) async {
  if (uri == null || uri.host != 'done') return;
  await runInBackground(
    'widget-done',
    (controller, _, trace) => replanAndRepublish(
      controller,
      write: () async {
        final wrote = await recordWidgetDone(controller, uri);
        trace(wrote ? 'entry written' : 'nothing written');
      },
    ),
  );
}

/// Records the Done of a row's [link] (see [doneLink]). Returns false if
/// nothing was written: the item is gone or done already, or the widget had
/// not been redrawn since an earlier day and what it showed is over (VR7).
Future<bool> recordWidgetDone(TendController controller, Uri link) async {
  final asked = link.queryParameters;
  final item = controller.reads.itemById(asked['item'] ?? '');
  if (item == null) return false;
  final view = controller.reads.viewFor(item);
  // Without one, the row is from a version that did not say.
  final on = switch (asked['on']) {
    final iso? => LocalDate.parse(iso),
    null => null,
  };
  if (on != null &&
      view.current?.occurrence.key != on &&
      !view.periods.any(
        (p) => p.occurrence.key == on && p.result.state == PeriodState.open,
      )) {
    return false;
  }
  final entry = await controller.markDone(
    view,
    slot: asked['slot'],
    occurrence: on,
    lineId: asked['line'], // the one it showed (VR7)
    // A row looks undone until this is over, so it is easily tapped twice.
    once: true,
  );
  return entry != null;
}
