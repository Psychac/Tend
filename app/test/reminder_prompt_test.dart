import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend/ui/kit/theme.dart';
import 'package:tend/ui/screens/reminder_prompt.dart';

import 'support/fixtures.dart';

/// Opens the sheet from a button and records what it returned.
Future<List<bool>> _open(WidgetTester tester) async {
  final answers = <bool>[];
  await tester.pumpWidget(
    MaterialApp(
      theme: tendTheme(),
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async => answers.add(await explainReminders(context)),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return answers;
}

void main() {
  group('before Android asks to notify (UX spec 4)', () {
    testWidgets('says why in one sentence, and Allow goes on', (tester) async {
      final answers = await _open(tester);
      expect(find.text('Let Tend remind you?'), findsOneWidget);
      expect(find.textContaining('with a Done button'), findsOneWidget);

      await tapKey(tester, 'allow-reminders');
      expect(answers, [true]);
    });

    testWidgets('Not now goes no further', (tester) async {
      final answers = await _open(tester);
      await tapKey(tester, 'not-now');
      expect(answers, [false]);
    });
  });
}
