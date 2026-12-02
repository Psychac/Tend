// Writes the reference vectors (tech TX61) from scenarios.dart into
// /reference-vectors, one JSON file per scenario, and removes files for
// scenarios that no longer exist. Run from packages/tend_domain:
//
//   dart run test/vectors/make.dart
//
// Review the diff: a changed `expect` block is a change in behaviour.
import 'dart:io';

import 'runner.dart';
import 'scenarios.dart';
import 'vector_files.dart';

void main() {
  final dir = Directory(vectorsDir)..createSync(recursive: true);
  final keep = <String>{};
  for (final s in scenarios()) {
    final name = '${s.id}.json';
    keep.add(name);
    File('${dir.path}/$name').writeAsStringSync(encodeVector(s.toVector()));
  }
  for (final f in vectorFiles()) {
    if (!keep.contains(f.uri.pathSegments.last)) f.deleteSync();
  }
  stdout.writeln('Wrote ${keep.length} vectors to ${dir.path}');
}
