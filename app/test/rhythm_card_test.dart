// The offer of how often a chore really comes round (domain spec DV4d, UX
// spec 3.4).
import 'package:flutter_test/flutter_test.dart';
import 'package:tend/ui/screens/item_detail_screen.dart';
import 'package:tend_domain/tend_domain.dart';

import 'growing_test.dart' show openPage;
import 'limits_test.dart' show Stage, key;
import 'support/fixtures.dart';

void main() {
  /// Plants asked for every 3 days, done every 5 up to today.
  Future<(Stage, Item)> plants(WidgetTester tester) async {
    final s = Stage();
    await s.start(tester, ago: 20);
    final item = (await s.c.addItem(
      name: 'Water plants',
      schedule: const Schedule(AfterCompletion(3, EveryUnit.day)),
    ))!;
    await s.today(tester);
    for (final ago in [20, 15, 10, 5, 0]) {
      await s.c.markDoneOn(s.c.reads.viewFor(item), s.c.today.addDays(-ago));
    }
    await tester.pumpAndSettle();
    await openPage(tester, ItemDetailScreen(itemId: item.id));
    return (s, item);
  }

  ScheduleRule rule(Stage s, Item item) =>
      currentVersion(s.c.reads.itemById(item.id)!, s.c.today).schedule.rule;

  testWidgets('DV4d taking it changes how often, with Undo', (tester) async {
    final (s, item) = await plants(tester);
    expect(find.text('It’s been about every 5 days lately'), findsOneWidget);
    await tapKey(tester, 'rhythm-yes');
    expect(key('rhythm-card'), findsNothing);
    expect(rule(s, item), const AfterCompletion(5, EveryUnit.day));
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(rule(s, item), const AfterCompletion(3, EveryUnit.day));
  });

  testWidgets('DV4d keeping it puts the offer away', (tester) async {
    final (s, item) = await plants(tester);
    await tapKey(tester, 'rhythm-keep');
    expect(key('rhythm-card'), findsNothing);
    expect(rule(s, item), const AfterCompletion(3, EveryUnit.day));
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(key('rhythm-card'), findsOneWidget);
  });
}
