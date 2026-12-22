import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The release build's permissions. Debug and profile builds get INTERNET
/// from Flutter's template, so only a release build on a phone shows a
/// missing one; this catches it here.
void main() {
  final manifest = File('android/app/src/main/AndroidManifest.xml')
      .readAsStringSync();

  bool declares(String permission) => manifest.contains(
    '<uses-permission android:name="android.permission.$permission"/>',
  );

  test('the release build may use the network (sign-in and sync)', () {
    expect(declares('INTERNET'), isTrue);
  });

  test('the release build keeps the reminder permissions', () {
    for (final p in [
      'POST_NOTIFICATIONS',
      'SCHEDULE_EXACT_ALARM',
      'USE_EXACT_ALARM',
      'RECEIVE_BOOT_COMPLETED',
    ]) {
      expect(declares(p), isTrue, reason: p);
    }
  });
}
