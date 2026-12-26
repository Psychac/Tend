// QS53: choices screens used to fix in code now follow the person's
// settings and the design tokens.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tend_domain/tend_domain.dart';

import 'support/fixtures.dart';

void main() {
  test('QS53 pause quick dates start weeks on the week start', () {
    // Tuesday 17 Nov 2026.
    expect(pauseBackOnDates(d('2026-11-17'), WeekGrid.monday), [
      d('2026-11-23'),
      d('2026-11-30'),
      d('2026-12-07'),
    ]);
    expect(pauseBackOnDates(d('2026-11-17'), WeekGrid.fixed(DateTime.sunday)), [
      d('2026-11-22'),
      d('2026-11-29'),
      d('2026-12-06'),
    ]);
    // Changed to Sunday mid-week: this week runs on to Sat 28 Nov (T2).
    final changed = WeekGrid.monday.change(DateTime.sunday, d('2026-11-17'));
    expect(pauseBackOnDates(d('2026-11-17'), changed), [
      d('2026-11-29'),
      d('2026-12-06'),
    ]);
  });

  test('QS87 screens leave date and clock maths to the domain', () {
    const maths = [
      'year * 12 +',
      'DateTime.utc(2024, month + 1, 0)',
      '(d.day - 1) ~/ 7',
      "padLeft(2, '0')}:",
      'substring(0, 2)) * 60',
      'weekday0 - ',
      'List<LocalDate> pauseBackOnDates',
    ];
    final slips = <String>[
      for (final f in Directory('lib/ui').listSync(recursive: true))
        if (f is File && f.path.endsWith('.dart'))
          for (final m in maths)
            if (f.readAsStringSync().contains(m)) '${f.path}: $m',
    ];
    expect(slips, isEmpty);
  });

  test('QS53 status colours come from tokens, not the item palette', () {
    final slips = <String>[];
    final status = RegExp(r"ItemPalette\.of\('(amber|green|blue)'\)");
    for (final f in Directory('lib/ui').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      for (final m in status.allMatches(f.readAsStringSync())) {
        slips.add('${f.path}: ${m.group(0)}');
      }
    }
    expect(slips, isEmpty);
  });
}
