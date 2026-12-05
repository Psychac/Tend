// Run from app/: dart run tool/widget_icons.dart lib/ui/tokens.dart android/app/src/main/res/drawable
import 'dart:io';

/// Writes one Android vector drawable per item icon (and the tick) from the
/// paths in tokens.dart, so the home-screen widget draws the app's icons.
void main(List<String> args) {
  final src = File(args[0]).readAsStringSync();
  final out = Directory(args[1]);
  final start = src.indexOf('abstract final class ItemIcons');
  final block = src.substring(
    src.indexOf('static const paths = {', start),
    src.indexOf('};', start),
  );
  final entry = RegExp(r"'([a-z]+)':\s*((?:'[^']*'\s*)+),");
  final lit = RegExp(r"'([^']*)'");
  final icons = <String, String>{
    for (final m in entry.allMatches(block))
      m.group(1)!: lit.allMatches(m.group(2)!).map((l) => l.group(1)).join(),
  };
  final tick = RegExp(r"tick\('([^']*)'\)").firstMatch(src)!.group(1)!;
  icons['tick'] = tick;
  for (final e in icons.entries) {
    final width = e.key == 'tick' ? '3.2' : '2';
    File('${out.path}/widget_icon_${e.key}.xml').writeAsStringSync('''
<?xml version="1.0" encoding="utf-8"?>
<!-- Made from tokens.dart by tool/widget_icons.dart; do not edit by hand. -->
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp"
    android:height="24dp"
    android:viewportWidth="24"
    android:viewportHeight="24">
    <path
        android:pathData="${e.value}"
        android:strokeColor="#FFFFFFFF"
        android:strokeWidth="$width"
        android:strokeLineCap="round"
        android:strokeLineJoin="round"
        android:fillColor="#00000000" />
</vector>
''');
  }
  stdout.writeln(icons.keys.join(' '));
}
