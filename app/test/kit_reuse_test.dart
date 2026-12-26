// QS43, QS86: pieces the kit already has are not written again outside it:
// the date picker, the seven-column day grid, the row with a line on it, the
// stepper, the two-per-row grid, the switch row and the message at the
// bottom. This test reads the source of lib/ui outside the kit.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('QS43 QS86 lib/ui uses the kit pieces instead of copies', () {
    const copies = {
      'showDatePicker(': 'pickDueDate',
      'crossAxisCount: 7': 'DayGrid',
      'bottom: BorderSide(color: colors.rowLine)': 'CardRow',
      'bottom: BorderSide(color: c.rowLine)': 'CardRow',
      'top: BorderSide(color: colors.rowLine)': 'CardRow',
      'top: BorderSide(color: c.rowLine)': 'CardRow',
      'StepButton(': 'CountStepper',
      'i += 2': 'TileGrid',
      'Switch(': 'SwitchRow',
      'SnackBar(content': 'showMessage or say',
      'const SnackBar(': 'showMessage or say',
      'TextField(\n      key: const ValueKey(\'name-field\')': 'TendField',
    };
    final pressedCardRow = RegExp(r'Pressable\([^;]*?child: CardRow\(');
    final slips = <String>[];
    for (final f in Directory('lib/ui').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final path = f.path.replaceAll(r'\', '/');
      if (path.contains('lib/ui/kit/')) continue;
      final src = f.readAsStringSync();
      for (final MapEntry(key: copy, value: use) in copies.entries) {
        // feedback.dart builds the one undo snackbar the others reuse.
        if (path.endsWith('lib/ui/feedback.dart') && copy.contains('Snack')) {
          continue;
        }
        if (src.contains(copy)) slips.add('$path: $copy (use $use)');
      }
      if (pressedCardRow.hasMatch(src)) {
        slips.add('$path: Pressable around CardRow (use CardRow(onTap:))');
      }
    }
    expect(slips, isEmpty);
  });

  test('QS86 the kit pieces each live once, in the kit', () {
    final kit = File('lib/ui/kit/kit.dart').readAsStringSync();
    for (final name in [
      'TendField',
      'ExplainedCard',
      'SwitchRow',
      'CountStepper',
      'TileGrid',
    ]) {
      expect(kit, contains('class $name '), reason: name);
    }
    final feedback = File('lib/ui/feedback.dart').readAsStringSync();
    expect(feedback, contains('void showMessage('));
    expect(
      File('lib/ui/screens/add_item_screen.dart').readAsStringSync(),
      isNot(contains('class _NameField')),
    );
    expect(
      File('lib/ui/screens/people/people_tab.dart').readAsStringSync(),
      isNot(contains('class _Header')),
    );
    expect(
      File('lib/ui/screens/today_screen.dart').readAsStringSync(),
      contains('return ItemTile('),
    );
  });
}
