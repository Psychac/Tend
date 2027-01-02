import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tend/platform/today_widget.dart';
import 'package:tend/state/controller.dart';
import 'package:tend/ui/kit/tokens.dart';
import 'package:tend_domain/tend_domain.dart';

import 'support/fixtures.dart';

Schedule _daily({List<String> slots = const []}) =>
    Schedule(Every(1, EveryUnit.day, LocalDate(2026, 11, 17)), slots: slots);

/// What the widget says at the moment it is written.
String _title(Map<String, Object?> data) =>
    ((data['heads']! as List).first as Map)['title'] as String;

void main() {
  group('Today widget (stack spike item 6)', () {
    test('nothing yet invites adding something', () async {
      final c = await make();
      final d = todayWidgetData(c);
      expect(d['rows'], isEmpty);
      expect(_title(d), 'Nothing here yet');
      expect(d['next'], startsWith('Tap to add'));
    });

    test('a tile carries Today\'s look: icon, colour, status', () async {
      final c = await make();
      await c.addItem(
        name: 'Walk',
        schedule: _daily(slots: const ['evening']),
        colour: 'blue',
        icon: 'walk',
      );
      final row = (todayWidgetData(c)['rows']! as List).single as Map;
      expect(row['name'], 'Walk');
      expect(row['icon'], 'walk');
      expect(row['colour'], ItemPalette.of('blue').fill.toARGB32());
      expect(row['tint'], ItemPalette.of('blue').tint.toARGB32());
      final night = ItemPalette.of('blue', dark: true);
      expect(row['lineNight'], night.line.toARGB32());
      expect(row['tintNight'], night.tint.toARGB32());
      expect(row['done'], isFalse);
      expect(row['meta'], isNotEmpty);
    });

    test('done stays, filled, after the due ones; the count moves', () async {
      final c = await make();
      final a = (await c.addItem(name: 'Plants', schedule: _daily()))!;
      await c.addItem(name: 'Read', schedule: _daily());
      expect(todayWidgetData(c)['of'], 2);
      expect(_title(todayWidgetData(c)), '2 things now');

      await c.markDone(c.reads.viewFor(a));
      final d = todayWidgetData(c);
      expect(d['done'], 1);
      expect(_title(d), '1 thing now');
      final rows = [for (final r in d['rows']! as List) r as Map];
      expect(rows.map((r) => r['name']), ['Read', 'Plants']);
      expect(rows.last['done'], isTrue);
      expect(rows.last['meta'], 'Done');
    });

    test('at most five tiles, and how many more', () async {
      final c = await make();
      for (var i = 0; i < 7; i++) {
        await c.addItem(name: 'Thing $i', schedule: _daily());
      }
      final d = todayWidgetData(c);
      expect(d['rows'], hasLength(todayWidgetRows));
      expect(d['total'], 7);
    });

    test('the day done: only what comes next', () async {
      final c = await make();
      final a = (await c.addItem(name: 'Plants', schedule: _daily()))!;
      await c.markDone(c.reads.viewFor(a));
      final d = todayWidgetData(c);
      expect(_title(d), 'That’s today done');
      expect(d['rows'], isEmpty);
      expect(d['next'], 'Next: Plants, tomorrow');
    });

    test('what comes later is told ahead, for when its time comes', () async {
      var clock = t0;
      final c = await make(clock: () => clock);
      await c.addItem(name: 'Plants', schedule: _daily());
      await c.addItem(
        name: 'Read',
        schedule: _daily(slots: const ['evening']),
      );
      final heads = [
        for (final h in todayWidgetData(c)['heads']! as List) h as Map,
      ];
      expect(heads.map((h) => h['title']), [
        '1 thing now, 1 later',
        '2 things now',
      ]);
      // And once it has come, the app says the same.
      clock = DateTime.fromMillisecondsSinceEpoch(
        heads.last['at'] as int,
        isUtc: true,
      );
      expect(_title(todayWidgetData(c)), '2 things now');
    });

    test('something counted adds one', () async {
      final c = await make();
      await c.addItem(
        name: 'Water',
        schedule: _daily(),
        tracks: const [
          Track(
            id: 'main',
            measurement: Measurement(MeasureType.count, unit: 'glasses'),
            target: Target(Comparator.atLeast, 8),
          ),
        ],
      );
      final row = (todayWidgetData(c)['rows']! as List).single as Map;
      expect(row['count'], isTrue);
    });

    test('an unknown icon draws as the fallback', () async {
      final c = await make();
      await c.addItem(name: 'Odd', schedule: _daily(), icon: 'nope');
      final row = (todayWidgetData(c)['rows']! as List).single as Map;
      expect(row['icon'], drawnIcon('nope'));
    });

    test('the Done link names the item, slot, line and occurrence', () {
      final link = doneLink('abc', slot: 'evening');
      expect(link.toString(), 'tend://done?item=abc&slot=evening');
      expect(doneLink('abc').queryParameters, {'item': 'abc'});
      final whole = doneLink('abc', slot: 's', line: 'l1', on: d('2026-11-17'));
      expect(whole.queryParameters['line'], 'l1');
      expect(whole.queryParameters['on'], '2026-11-17');

      // The widget makes the link itself, in Kotlin.
      final kotlin = File(
        'android/app/src/main/kotlin/app/tend/tend/TodayWidget.kt',
      ).readAsStringSync();
      expect({
        for (final m in RegExp(
          r'appendQueryParameter\("(\w+)", row\.optString\("(\w+)"\)\)',
        ).allMatches(kotlin))
          if (m.group(1) == m.group(2)) m.group(1),
      }, whole.queryParameters.keys.toSet());
    });
  });

  group('Done on a widget not redrawn since yesterday (VR7)', () {
    var clock = t0;
    setUp(() => clock = t0);

    /// The link of the only row, as the widget would make it.
    Uri linkShown(TendController c) {
      final row = (todayWidgetData(c)['rows']! as List).single as Map;
      return doneLink(
        row['item'] as String,
        slot: row['slot'] as String?,
        line: row['line'] as String?,
        on: d(row['on'] as String),
      );
    }

    test('VR7 a day that is over writes nothing, and the list stays', () async {
      final c = await make(clock: () => clock);
      final item = (await c.addItem(
        name: 'Gym',
        schedule: Schedule(
          Every(1, EveryUnit.day, d('2026-11-17')),
          variations: Variations.list(const [
            VariationLine('push', 'Push'),
            VariationLine('pull', 'Pull'),
          ], start: ListStart(d('2026-11-17'), 'push')),
        ),
      ))!;
      final yesterdays = linkShown(c);
      clock = t0.add(const Duration(days: 1));
      final next = nextLineOf(c.reads.viewFor(item));

      expect(await recordWidgetDone(c, yesterdays), isFalse);
      expect(c.data.entries, isEmpty);
      expect(nextLineOf(c.reads.viewFor(item)), next);

      // Redrawn, it works again, and only once.
      final todays = linkShown(c);
      expect(await recordWidgetDone(c, todays), isTrue);
      expect(await recordWidgetDone(c, todays), isFalse);
      expect(c.data.entries.single.occurredOn, d('2026-11-18'));
    });

    test('VR7 what is still open from before is done as usual', () async {
      final c = await make(clock: () => clock);
      await c.addItem(
        name: 'Swim',
        schedule: const Schedule(PeriodQuota(QuotaPeriod.week)),
      );
      final yesterdays = linkShown(c);
      clock = t0.add(const Duration(days: 1)); // the same week
      expect(await recordWidgetDone(c, yesterdays), isTrue);
      expect(c.data.entries.single.occurredOn, d('2026-11-18'));
    });

    test('a row drawn by an older version still records', () async {
      final c = await make(clock: () => clock);
      final item = (await c.addItem(name: 'Read', schedule: _daily()))!;
      expect(await recordWidgetDone(c, doneLink(item.id)), isTrue);
      expect(await recordWidgetDone(c, doneLink('gone')), isFalse);
    });
  });
}
