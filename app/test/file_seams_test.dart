// QS88: each file holds one thing. More options has its own screen file,
// feedback.dart holds only the messages and the one-tap actions (the sheets
// and their words live with the other screens and words), and "Coming up"
// is drawn by one kit piece.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _read(String path) => File(path).readAsStringSync();

void main() {
  test('QS88 More options lives in its own file', () {
    expect(
      _read('lib/ui/screens/add_item_screen.dart'),
      isNot(contains('class _MoreOptions')),
    );
    expect(
      _read('lib/ui/screens/more_options_screen.dart'),
      contains('class MoreOptionsScreen '),
    );
  });

  test('QS88 feedback.dart holds no sheets and no words', () {
    final src = _read('lib/ui/feedback.dart');
    expect(RegExp(r'^class ', multiLine: true).hasMatch(src), isFalse);
    expect(src, isNot(contains('String notLoggableText')));
    expect(src, isNot(contains('String? amountProblem')));
  });

  test('QS88 Coming up is one kit piece', () {
    expect(_read('lib/ui/kit/dates.dart'), contains('class ComingUpDates '));
    expect(
      _read('lib/ui/screens/item_detail_screen.dart'),
      contains('ComingUpDates('),
    );
    expect(
      _read('lib/ui/screens/custom_schedule_sheet.dart'),
      contains('ComingUpDates('),
    );
  });
}
