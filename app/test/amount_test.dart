import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend/ui/kit/theme.dart';
import 'package:tend/ui/screens/amount_sheet.dart';
import 'package:tend/words/words.dart';

void main() {
  group('amount entry (N2)', () {
    test('a plain number is fine', () {
      expect(amountProblem('3', wholeOnly: true), isNull);
      expect(amountProblem(' 1.5 ', wholeOnly: false), isNull);
      expect(amountProblem('1,5', wholeOnly: false), isNull); // a decimal comma
    });

    test('text that is not a number says so', () {
      expect(amountProblem('three', wholeOnly: false), 'Type a number, like 2');
      expect(amountProblem('', wholeOnly: false), 'Type a number, like 2');
      expect(amountProblem('NaN', wholeOnly: false), 'Type a number, like 2');
    });

    test('zero and below are refused', () {
      expect(
        amountProblem('0', wholeOnly: false),
        'It needs to be more than 0',
      );
      expect(
        amountProblem('-2', wholeOnly: false),
        'It needs to be more than 0',
      );
    });

    test('times take whole numbers only', () {
      expect(amountProblem('2.5', wholeOnly: true), 'Whole numbers only');
      expect(amountProblem('2.5', wholeOnly: false), isNull);
    });

    test('QS69 more than the limit from settings is refused', () {
      expect(
        amountProblem('10001', wholeOnly: true, max: 10000),
        'That’s more than 10000',
      );
      expect(amountProblem('10000', wholeOnly: true, max: 10000), isNull);
      expect(amountProblem('1e300', wholeOnly: false), isNull); // no limit
    });
  });

  testWidgets('QS69 the amount sheet says the settings limit', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: tendTheme(),
        home: const Scaffold(
          body: AmountSheet(unit: 'times', wholeOnly: true, max: 10000),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), '10001');
    await tester.tap(find.text('Add'));
    await tester.pump();
    expect(find.text('That’s more than 10000'), findsOneWidget);
  });
}
