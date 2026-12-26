// QS47: local state is read and written only through local_state.dart, and
// the store offers no raw setter that could set the account without moving
// the data to it (TX49). This test reads the library's source.

import 'dart:io';

import 'package:test/test.dart';

void main() {
  test('QS47 local state goes through its helpers', () {
    final slips = <String>[];
    for (final f in Directory('lib/src').listSync()) {
      if (f is! File || f.path.endsWith('local_state.dart')) continue;
      final src = f.readAsStringSync();
      if (RegExp(r'SELECT value FROM local_state').hasMatch(src)) {
        slips.add('${f.path}: reads local_state with raw SQL');
      }
      if (src.contains('setLocalState(')) {
        slips.add('${f.path}: a raw local-state setter');
      }
    }
    expect(slips, isEmpty);
  });

  test('QS90 the library exports no raw local-state writer', () {
    final lib = File('lib/tend_data.dart').readAsStringSync();
    final line = RegExp(r"export 'src/local_state\.dart'([^;]*);")
        .firstMatch(lib);
    expect(line, isNotNull);
    final shown = line![1]!;
    expect(shown, contains('show'));
    for (final writer in [
      'writeLocalState',
      'deleteLocalState',
      'appendPurgeRecord',
    ]) {
      expect(shown, isNot(contains(writer)), reason: writer);
    }
  });
}
