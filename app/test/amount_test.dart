import 'package:flutter_test/flutter_test.dart';
import 'package:tend/ui/feedback.dart';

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

    test('an absurd amount is refused', () {
      expect(
        amountProblem('1e300', wholeOnly: false),
        'That’s more than $maxAmount',
      );
      expect(amountProblem('$maxAmount', wholeOnly: true), isNull);
    });
  });
}
