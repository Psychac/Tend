import 'dart:convert';
import 'dart:io';

import 'runner.dart';

/// The vector files, sorted by name.
List<File> vectorFiles() {
  final dir = Directory(vectorsDir);
  if (!dir.existsSync()) return const [];
  return [
    for (final f in dir.listSync())
      if (f is File && f.path.endsWith('.json')) f,
  ]..sort((a, b) => a.path.compareTo(b.path));
}

/// A vector as written: two-space indent and a final newline.
String encodeVector(Map<String, Object?> v) =>
    '${const JsonEncoder.withIndent('  ').convert(v)}\n';
