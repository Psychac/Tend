import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tend/main.dart';
import 'package:tend/platform/look.dart';
import 'package:tend/ui/kit/tokens.dart';

import 'support/fixtures.dart';

Color _paper(WidgetTester tester) =>
    tester.element(find.byType(Scaffold).first).colors.paper;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('TX67 the look follows the phone unless one is chosen', (
    tester,
  ) async {
    phoneSize(tester);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final look = LookSetting();
    await tester.pumpWidget(TendApp(controller: await make(), look: look));
    await tester.pumpAndSettle();
    expect(_paper(tester), TendColors.light.paper);

    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pumpAndSettle();
    expect(_paper(tester), TendColors.dark.paper);

    await look.choose(Look.light);
    await tester.pumpAndSettle();
    expect(_paper(tester), TendColors.light.paper);
  });

  testWidgets('TX67 Settings changes the look, and the phone keeps it', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.text('You').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Settings'));
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tapKey(tester, 'look-dark');
    expect(_paper(tester), TendColors.dark.paper);
    expect((await LookSetting.load()).value, Look.dark);
  });

  test('TX67 a look this version does not know is the phone\'s', () async {
    SharedPreferences.setMockInitialValues({'look': 'sepia'});
    expect((await LookSetting.load()).value, Look.phone);
  });
}
