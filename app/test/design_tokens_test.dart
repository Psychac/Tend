// QS18: the screens take colours, type, spacing, radii and timing from
// ui/kit/tokens.dart, never from raw values (kit.dart: "never from raw
// values"). theme.dart builds ThemeData from the tokens, so it may use them
// raw too. This test reads the source and names every line that slips.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Files allowed raw values: the tokens and the theme built from them.
const _tokenFiles = {
  'lib/ui/kit/tokens.dart',
  'lib/ui/kit/theme.dart',
  'lib/palette.dart',
};

List<(String, String)> _lines(String dir) => [
  for (final f in Directory(dir).listSync(recursive: true))
    if (f is File && f.path.endsWith('.dart'))
      if (!_tokenFiles.contains(f.path.replaceAll(r'\', '/')))
        for (final (i, line) in f.readAsLinesSync().indexed)
          ('${f.path.replaceAll(r'\', '/')}:${i + 1}', line),
];

/// The places where [pattern] matches, as "file:line  code".
List<String> _hits(String dir, RegExp pattern) => [
  for (final (at, line) in _lines(dir))
    if (pattern.hasMatch(line) && !line.trimLeft().startsWith('//'))
      '$at  ${line.trim()}',
];

/// Spacing and radius calls whose arguments include a raw number other
/// than 0, read across lines.
List<String> _rawSpacing(String dir) {
  final call = RegExp(
    r'(EdgeInsets\.\w+|BorderRadius\.circular|Radius\.circular)\(|'
    r'SizedBox\((?:height|width): (\d+(?:\.\d+)?)\)',
  );
  final number = RegExp(r'(?<![\w.])(\d+(?:\.\d+)?)(?![\w.(])');
  final hits = <String>[];
  for (final f in Directory(dir).listSync(recursive: true)) {
    if (f is! File || !f.path.endsWith('.dart')) continue;
    final path = f.path.replaceAll(r'\', '/');
    if (_tokenFiles.contains(path)) continue;
    final s = f.readAsStringSync();
    for (final m in call.allMatches(s)) {
      String args;
      if (m.group(2) != null) {
        args = m.group(2)!;
      } else {
        var depth = 1;
        var j = m.end;
        while (depth > 0 && j < s.length) {
          if (s[j] == '(') depth++;
          if (s[j] == ')') depth--;
          j++;
        }
        args = s.substring(m.end, j - 1);
      }
      // A raw number on its own as an argument (not inside an expression
      // such as `height / 2`).
      final bare = args
          .split(',')
          .map((a) => a.contains(':') ? a.split(':').last.trim() : a.trim())
          .where((a) => number.hasMatch(a) && number.stringMatch(a) == a)
          .where((a) => double.parse(a) != 0);
      if (bare.isNotEmpty) {
        final line = '\n'.allMatches(s.substring(0, m.start)).length + 1;
        hits.add('$path:$line  ${m.group(0)} ${bare.join(', ')}');
      }
    }
  }
  return hits;
}

void main() {
  test('QS18 no raw colours outside the tokens', () {
    expect(_hits('lib', RegExp(r'Color\(0x')), isEmpty);
  });

  test('QS18 no raw font sizes outside the tokens', () {
    expect(_hits('lib/ui', RegExp(r'fontSize:\s*\d')), isEmpty);
  });

  test('QS18 no raw durations in the screens', () {
    expect(
      _hits('lib/ui', RegExp(r'Duration\((milli)?seconds:\s*\d')),
      isEmpty,
    );
  });

  test('QS18 no raw spacing or radii in the screens', () {
    expect(_rawSpacing('lib/ui'), isEmpty);
  });

  test('QS107 no raw gaps in rows of chips and grids', () {
    expect(
      _hits(
        'lib/ui',
        RegExp(
          r'\b(runSpacing|spacing|mainAxisSpacing|crossAxisSpacing):\s*\d',
        ),
      ),
      isEmpty,
    );
  });

  test('QS18 day and month names come from the domain', () {
    expect(
      _hits(
        'lib',
        RegExp(r"'(Mon|Tue|Wed|Thu|Fri|Sat|Sun|Jan|Feb|Mar)\w*', '"),
      ),
      isEmpty,
    );
  });
}
