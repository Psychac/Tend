// QS43: pieces the kit already has are not written again in a screen: the
// due-date picker, the seven-column day grid and the row with a line under
// it. This test reads the screens' source.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('QS43 screens use the kit date pieces and CardRow', () {
    const copies = {
      'showDatePicker(': 'pickDueDate',
      'crossAxisCount: 7': 'DayGrid',
      'bottom: BorderSide(color: colors.rowLine)': 'CardRow',
      'bottom: BorderSide(color: c.rowLine)': 'CardRow',
    };
    final slips = <String>[];
    for (final f in Directory('lib/ui/screens').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final src = f.readAsStringSync();
      for (final MapEntry(key: copy, value: use) in copies.entries) {
        if (src.contains(copy)) slips.add('${f.path}: $copy (use $use)');
      }
    }
    expect(slips, isEmpty);
  });
}
