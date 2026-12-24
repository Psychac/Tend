import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tend/platform/build_info.dart';

void main() {
  test('QS39 the version shown is the one in pubspec.yaml', () {
    final line = File('pubspec.yaml')
        .readAsLinesSync()
        .firstWhere((l) => l.startsWith('version:'));
    final version = line.split(':').last.trim().split('+').first;
    expect(appVersion, version);
  });
}
