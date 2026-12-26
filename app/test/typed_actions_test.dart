// QS108: actions and steps are enums, not strings or numbers; the editor and
// the item page open from one place each; the device settings are read
// without depending, like the files.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _read(String path) => File(path).readAsStringSync();

void main() {
  test('QS108 the actions sheet and the item menu switch on enums', () {
    for (final path in [
      'lib/ui/screens/today_screen.dart',
      'lib/ui/screens/item_detail_screen.dart',
    ]) {
      final src = _read(path);
      expect(src, isNot(contains("case '")), reason: path);
      expect(src, isNot(contains('<String>(')), reason: path);
    }
  });

  test('QS108 the editor and the item page are pushed in one place', () {
    final pushes = <String, int>{
      'AddItemScreen(existing:': 0,
      'ItemDetailScreen(itemId:': 0,
    };
    for (final f in Directory('lib/ui').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final src = f.readAsStringSync();
      for (final k in pushes.keys) {
        pushes[k] = pushes[k]! + k.allMatches(src).length;
      }
    }
    expect(pushes, {
      'AddItemScreen(existing:': 1,
      'ItemDetailScreen(itemId:': 1,
    });
  });

  test('QS108 add someone counts its steps with an enum', () {
    final src = _read('lib/ui/screens/people/add_someone_screen.dart');
    expect(src, contains('enum _Step'));
    expect(src, isNot(contains('int _step')));
    expect(RegExp(r'_step [<>=]=? \d').hasMatch(src), isFalse);
  });

  test('QS108 the add screen has one "has a name" flag', () {
    expect(
      _read('lib/ui/screens/add_item_screen.dart'),
      isNot(contains('final typed =')),
    );
  });

  test('QS108 deviceOf reads the scope like filesOf', () {
    final src = _read('lib/ui/scope.dart');
    expect(src, contains('_find(context).device'));
  });
}
