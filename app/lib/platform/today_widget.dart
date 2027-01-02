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

/// The most rows the widget draws; fewer when it is made small.
const todayWidgetRows = 5;

/// What the Today widget shows, in Today's look (Widget.dc.html): the day in
/// a line over its bar, then a row per thing, those still to do first, then
/// what was done today (DV1a). Once the day is done there are no rows left
/// of it, only what comes next. Colours go as ARGB numbers for the Kotlin
/// side.
Map<String, Object?> todayWidgetData(TendController c) {
  final minutes = c.minutesNow;
  // Limits and things to stop are left out: Done would be a slip.
  final tiles = [
    for (final r in c.reads.todayTiles)
      if (!r.isWatched) r,
  ];
  TodaySection sectionAt(TodayRow r, int at) => sectionOf(r, at, c.settings);
  final need = [
    for (final r in tiles)
      if (sectionAt(r, minutes) != TodaySection.anyDay) r,
  ];
  final done = need.where((r) => r.isDone).length;
  final settled = need.isNotEmpty && done == need.length;
  final rows = [
    for (final s in [TodaySection.now, TodaySection.later, TodaySection.anyDay])
      for (final r in tiles)
        if (!r.isDone && sectionAt(r, minutes) == s) r,
    if (!settled)
      for (final r in tiles)
        if (r.isDone) r,
  ];
  return {
    'heads': [
      for (final at in _changesFrom(need, minutes, c.settings))
        {
          'at': c.now
              .add(Duration(minutes: at - minutes))
              .millisecondsSinceEpoch,
          'title': c.reads.activeItems.isEmpty
              ? 'Nothing here yet'
              : widgetHeadline([
                  for (final r in need)
                    if (!r.isDone) sectionAt(r, at),
                ], total: need.length),
        },
    ],
    'done': done,
    'of': need.length,
    'next': c.reads.activeItems.isEmpty
        ? 'Tap to add something in Tend.'
        : _nextLine(c),
    'total': rows.length,
    'rows': [
      for (final r in rows.take(todayWidgetRows))
        {
          'item': r.view.item.id,
          'name': r.view.item.name,
          if (r.slot != null) 'slot': r.slot,
          'line': ?r.view.current?.occurrence.lineId,
          'on': ?r.view.current?.occurrence.key.toIso(),
          'meta': r.isDone
              ? doneLine(r.view)
              : [
                  // No names here: the widget does not know people.
                  if (c.reads.turnsOf(r.view) case final t?)
                    t.now == c.userId ? 'Your turn' : 'Not your turn',
                  todayLine(r, h24: c.settings.clock24),
                ].join(' · '),
          'done': r.isDone,
          // A tap adds one, where there is more than one to do.
          'count':
              !r.isDone &&
              countsEachTap(r.view, slot: r.slot) &&
              !isOneOfSome(r.view),
          'icon': drawnIcon(r.view.item.icon),
          'colour': ItemPalette.of(r.view.item.colour).fill.toARGB32(),
          'tint': ItemPalette.of(r.view.item.colour).tint.toARGB32(),
          // The widget follows the phone's mode, so it gets both.
          if (ItemPalette.of(r.view.item.colour, dark: true)
              case final night) ...{
            'lineNight': night.line.toARGB32(),
            'tintNight': night.tint.toARGB32(),
          },
        },
    ],
  };
}

/// The minutes of the day from [now] on when something in [rows] becomes for
/// now. The widget is drawn by the clock between two visits of Tend, so it is
/// told ahead what to say from each of them.
List<int> _changesFrom(List<TodayRow> rows, int now, UserSettings s) {
  final out = {now};
  for (final r in rows) {
    final slot = r.slot ?? r.view.shownOccurrence?.slots.firstOrNull;
    if (r.isDone || slotHasCome(slot, now, s)) continue;
    for (var at = now + 1; at < now + 1440; at++) {
      if (!slotHasCome(slot, at, s)) continue;
      out.add(at);
      break;
    }
  }
  return out.toList()..sort();
}

/// "Next: Vitamins, tomorrow": the first thing to come back after today.
String _nextLine(TendController c) {
  ItemView? next;
  for (final v in c.reads.everything) {
    final on = v.nextDue;
    if (on == null || !on.isAfter(c.today) || c.reads.isPaused(v.item)) {
      continue;
    }
    if (next == null || on.isBefore(next.nextDue!)) next = v;
  }
  return next == null
      ? 'Nothing else is waiting'
      : 'Next: ${next.item.name}, ${dayAlone(next.nextDue!, c.today)}';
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
