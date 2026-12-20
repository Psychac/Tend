// Rule-ID coverage check (tech spec TX57, domain spec Q1).
//
// Every rule defined in the domain spec (`**[ID]**`) must appear in the
// name of at least one test or test group, or be listed with a reason in
// tool/rule_tests_exempt.txt (a later stage, a statement with nothing to
// test, or an open item in the fix list). An exemption for a rule that now
// has a test also fails, so the list only shrinks.
//
// Run from the repository root: dart tool/check_rule_tests.dart
import 'dart:io';

const specPath = 'docs/tend-domain-spec.md';
const exemptPath = 'tool/rule_tests_exempt.txt';
const testRoots = [
  'packages/tend_domain/test',
  'packages/tend_data/test',
  'app/test',
  'supabase/tests',
];

final _ruleDef = RegExp(r'\*\*\[([A-Z]+\d+[a-z]?)\]');
// The first argument of test(), testWidgets() or group(), in Dart or in the
// server's JavaScript tests: a single- or double-quoted string, which may
// start on the next line.
const _single = r"'((?:[^'\\]|\\.)*)'";
const _double = r'"((?:[^"\\]|\\.)*)"';
final _testName = RegExp(
  r'\b(?:test|testWidgets|group)\(\s*r?(?:' + _single + '|' + _double + ')',
);

void main() {
  final rules = <String>[];
  for (final m in _ruleDef.allMatches(File(specPath).readAsStringSync())) {
    if (!rules.contains(m.group(1))) rules.add(m.group(1)!);
  }

  final names = <String>[];
  for (final root in testRoots) {
    final dir = Directory(root);
    if (!dir.existsSync()) continue;
    for (final f in dir.listSync(recursive: true)) {
      if (f is! File || f.path.contains('node_modules')) continue;
      if (!f.path.endsWith('.dart') && !f.path.endsWith('.test.mjs')) continue;
      for (final m in _testName.allMatches(f.readAsStringSync())) {
        names.add(m.group(1) ?? m.group(2)!);
      }
    }
  }

  final exempt = <String, String>{};
  for (final raw in File(exemptPath).readAsLinesSync()) {
    final line = raw.trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    final space = line.indexOf(RegExp(r'\s'));
    final id = space < 0 ? line : line.substring(0, space);
    exempt[id] = space < 0 ? '' : line.substring(space).trim();
  }

  bool tested(String id) {
    final word = RegExp('(^|[^A-Za-z0-9])${RegExp.escape(id)}(?![A-Za-z0-9])');
    return names.any(word.hasMatch);
  }

  final missing = [
    for (final id in rules)
      if (!tested(id) && !exempt.containsKey(id)) id,
  ];
  final stale = [
    for (final id in exempt.keys)
      if (tested(id)) id,
  ];
  final unknown = [
    for (final id in exempt.keys)
      if (!rules.contains(id)) id,
  ];
  final noReason = [
    for (final e in exempt.entries)
      if (e.value.isEmpty) e.key,
  ];

  final tests = rules.where(tested).length;
  stdout.writeln(
    'Rule IDs: ${rules.length} in the domain spec, $tests named in tests, '
    '${exempt.length} exempt.',
  );
  var ok = true;
  void fail(String what, List<String> ids) {
    if (ids.isEmpty) return;
    ok = false;
    stderr.writeln('$what: ${ids.join(' ')}');
  }

  fail(
    'No test names these rules (add a test, or exempt with a reason)',
    missing,
  );
  fail('Exempt but now tested (remove from $exemptPath)', stale);
  fail('Exempt but not a rule in $specPath', unknown);
  fail('Exempt with no reason', noReason);
  if (!ok) exit(1);
}
