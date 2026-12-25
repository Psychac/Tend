// QS45: what a widget reads from the scope while building makes it rebuild
// when that changes.

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend/ui/scope.dart';

import 'support/fixtures.dart';

void main() {
  testWidgets('QS45 a widget that only words the clock rebuilds on a change', (
    tester,
  ) async {
    final c = await make();
    await tester.pumpWidget(
      TendScope(
        controller: c,
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Builder(
            builder: (context) => Text(context.clock24 ? '24h' : '12h'),
          ),
        ),
      ),
    );
    expect(find.text('12h'), findsOneWidget);
    await tester.runAsync(
      () => c.saveSettings(c.settings.copyWith(clock24: true)),
    );
    await tester.pump();
    expect(find.text('24h'), findsOneWidget);
  });
}
