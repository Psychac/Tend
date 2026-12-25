// QS42: the code the background isolates run (reminders, the home-screen
// widget, sync) and the app's state never import the screens, so those
// isolates never load UI code. This test reads the imports.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'QS42 platform, sync, social, state, data and words never import ui',
    () {
      final slips = <String>[];
      for (final dir in [
        'platform',
        'sync',
        'social',
        'state',
        'data',
        'words',
      ]) {
        for (final f in Directory('lib/$dir').listSync(recursive: true)) {
          if (f is! File || !f.path.endsWith('.dart')) continue;
          for (final line in f.readAsLinesSync()) {
            if (line.startsWith('import ') &&
                (line.contains('/ui/') || line.contains("'ui/"))) {
              slips.add('${f.path}: $line');
            }
          }
        }
      }
      expect(slips, isEmpty);
    },
  );
}
