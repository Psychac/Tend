import 'package:flutter_test/flutter_test.dart';
import 'package:tend/state/controller.dart';
import 'package:tend/state/store.dart';
import 'package:tend/state/today_widget.dart';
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

void main() {
  group('Today widget (stack spike item 6)', () {
    test('nothing yet says to add something', () async {
      final c = await _make();
      final d = todayWidgetData(c);
      expect(d['rows'], isEmpty);
      expect(d['empty'], 'Add something in Tend');
    });

    test('shows what is due, at most five, and how many more', () async {
      final c = await _make();
      for (var i = 0; i < 7; i++) {
        await c.addItem(
          name: 'Thing $i',
          schedule: Schedule(
            Every(1, EveryUnit.day, LocalDate(2026, 11, 17)),
            slots: const ['evening'],
          ),
        );
      }
      final d = todayWidgetData(c);
      final rows = d['rows']! as List;
      expect(rows, hasLength(todayWidgetRows));
      expect(d['more'], 2);
      final first = rows.first as Map;
      expect(first['name'], startsWith('Thing'));
      // One time of day: the row carries no slot, the line still says it.
      expect(first.containsKey('slot'), isFalse);
      expect(first['line'], 'Evening');
    });

    test('a done thing leaves the widget', () async {
      final c = await _make();
      final item = (await c.addItem(
        name: 'Water plants',
        schedule: Schedule(Every(1, EveryUnit.day, LocalDate(2026, 11, 17))),
      ))!;
      expect(todayWidgetData(c)['rows'], hasLength(1));
      await c.markDone(c.viewFor(item));
      expect(todayWidgetData(c)['rows'], isEmpty);
      expect(todayWidgetData(c)['empty'], 'All done for today');
    });

    test('the Done link names the item and slot', () {
      final link = doneLink('abc', 'evening');
      expect(link.toString(), 'tend://done?item=abc&slot=evening');
      expect(doneLink('abc', null).queryParameters, {'item': 'abc'});
    });
  });
}
