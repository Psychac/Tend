// Reference vectors (tech TX61): JSON scenarios in /reference-vectors, each
// `definitions + entries + settings + today -> expected results`. This
// test runs every vector through the domain and checks every result; a
// server-side check, if one is written, runs the same files.
import 'dart:convert';

import 'package:test/test.dart';

import 'vectors/runner.dart';
import 'vectors/scenarios.dart';
import 'vectors/vector_files.dart';

void main() {
  final files = vectorFiles();

  test('TX61 the reference vectors exist', () {
    expect(files.length, greaterThanOrEqualTo(20));
  });

  group('TX61 reference vectors', () {
    for (final f in files) {
      final vector = jsonDecode(f.readAsStringSync()) as Map<String, Object?>;
      test('${vector['id']}: ${vector['title']}', () {
        // Through JSON, so the comparison is what another reader would see.
        final got = jsonDecode(jsonEncode(outcome(vector)));
        expect(got, vector['expect']);
      });
    }
  });

  test('TX61 the vector files match scenarios.dart '
      '(dart run test/vectors/make.dart to update)', () {
    final want = {
      for (final s in scenarios()) '${s.id}.json': encodeVector(s.toVector()),
    };
    final have = {
      for (final f in files)
        f.uri.pathSegments.last: f.readAsStringSync().replaceAll('\r\n', '\n'),
    };
    expect(have.keys.toSet(), want.keys.toSet());
    for (final name in want.keys) {
      expect(have[name], want[name], reason: name);
    }
  });
}
