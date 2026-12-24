import 'package:flutter_test/flutter_test.dart';
import 'package:tend/data/store.dart';
import 'package:tend/platform/today_widget.dart';
import 'package:tend/state/controller.dart';
import 'package:tend/ui/kit/tokens.dart';
import 'package:tend_domain/tend_domain.dart';

Future<TendController> _make() async {
  final c = TendController(
    store: MemoryStore(),
    timezone: 'UTC',
    clock: () => DateTime.utc(2026, 11, 17, 9),
  );
  await c.load();
  return c;
}

Schedule _daily({List<String> slots = const []}) =>
    Schedule(Every(1, EveryUnit.day, LocalDate(2026, 11, 17)), slots: slots);

void main() {
  group('Today widget (stack spike item 6)', () {
    test('nothing yet invites adding something', () async {
      final c = await _make();
      final d = todayWidgetData(c);
      expect(d['rows'], isEmpty);
      expect(d['count'], '');
      expect(d['empty'], startsWith('Nothing here yet'));
      expect(d['date'], 'Tuesday 17 November');
    });

    test('a tile carries Today\'s look: icon, colour, status', () async {
      final c = await _make();
      await c.addItem(
        name: 'Walk',
        schedule: _daily(slots: const ['evening']),
        colour: 'blue',
        icon: 'walk',
      );
      final row = (todayWidgetData(c)['rows']! as List).single as Map;
      expect(row['name'], 'Walk');
      expect(row['icon'], 'walk');
      expect(row['colour'], ItemPalette.of('blue').toARGB32());
      expect(row['tint'], ItemPalette.tintOf('blue').toARGB32());
      expect(row['done'], isFalse);
      expect(row['meta'], isNotEmpty);
    });

    test('done stays, filled, after the due ones; the count moves', () async {
      final c = await _make();
      final a = (await c.addItem(name: 'Plants', schedule: _daily()))!;
      await c.addItem(name: 'Read', schedule: _daily());
      expect(todayWidgetData(c)['count'], '0 of 2 done');

      await c.markDone(c.viewFor(a));
      final d = todayWidgetData(c);
      expect(d['count'], '1 of 2 done');
      final rows = [for (final r in d['rows']! as List) r as Map];
      expect(rows.map((r) => r['name']), ['Read', 'Plants']);
      expect(rows.last['done'], isTrue);
      expect(rows.last['meta'], 'Done');
    });

    test('at most five tiles, and how many more', () async {
      final c = await _make();
      for (var i = 0; i < 7; i++) {
        await c.addItem(name: 'Thing $i', schedule: _daily());
      }
      final d = todayWidgetData(c);
      expect(d['rows'], hasLength(todayWidgetRows));
      expect(d['more'], '2 more in Tend');
    });

    test('an unknown icon draws as the fallback', () async {
      final c = await _make();
      await c.addItem(name: 'Odd', schedule: _daily(), icon: 'nope');
      final row = (todayWidgetData(c)['rows']! as List).single as Map;
      expect(row['icon'], drawnIcon('nope'));
    });

    test('the Done link names the item and slot', () {
      final link = doneLink('abc', 'evening');
      expect(link.toString(), 'tend://done?item=abc&slot=evening');
      expect(doneLink('abc', null).queryParameters, {'item': 'abc'});
    });
  });
}
