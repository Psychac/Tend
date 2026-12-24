import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend/ui/kit/theme.dart';
import 'package:tend/ui/screens/reminder_prompt.dart';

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

      await tester.tap(find.byKey(const ValueKey('allow-reminders')));
      await tester.pumpAndSettle();
      expect(answers, [true]);
    });

    testWidgets('Not now goes no further', (tester) async {
      final answers = await _open(tester);
      await tester.tap(find.byKey(const ValueKey('not-now')));
      await tester.pumpAndSettle();
      expect(answers, [false]);
    });
  });
}
