import 'dart:convert';

/// Time source. The domain never reads the system clock (TX5); the app and
/// tests pass one in.
abstract interface class Clock {
  /// The current instant.
  DateTime now();
}

/// A clock that always returns the same instant. For tests and "as of"
/// evaluation (E10).
class FixedClock implements Clock {
  const FixedClock(this.instant);
  final DateTime instant;

  @override
  DateTime now() => instant;
}

/// Resolves an IANA zone name to its UTC offset at an instant. Supplied by the
/// app, which owns the time zone database (TX35); the domain stays free of it.
abstract interface class ZoneResolver {
  Duration offsetAt(String zone, DateTime instant);
}

/// Makes a new unique id. The domain draws no randomness itself (TX5); the app
/// passes a UUID v4 generator (TX15).
typedef IdGenerator = String Function();

/// An instant as text: ISO-8601 UTC with millisecond precision and a `Z`
/// suffix, so text order equals time order (TX14).
String formatInstant(DateTime instant) => DateTime.fromMillisecondsSinceEpoch(
  instant.millisecondsSinceEpoch,
  isUtc: true,
).toIso8601String();

/// Parses text written by [formatInstant]. Rejects anything without a `Z`.
DateTime parseInstant(String text) {
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d{1,3})?Z$')
      .hasMatch(text)) {
    throw FormatException('Not a UTC instant: $text');
  }
  return DateTime.parse(text);
}

/// Value equality through the JSON form. The types that mix this in define
/// `toJson`, so two values are equal when they serialise the same.
mixin JsonEquality {
  Object? toJson();

  @override
  bool operator ==(Object other) =>
      other.runtimeType == runtimeType &&
      jsonEncode(toJson()) == jsonEncode((other as JsonEquality).toJson());

  @override
  int get hashCode => jsonEncode(toJson()).hashCode;

  @override
  String toString() => '$runtimeType(${jsonEncode(toJson())})';
}

/// Finds the enum value named [name], or throws a [FormatException] naming
/// [what]. Used by every decoder so bad stored data fails loudly in one place.
T enumByName<T extends Enum>(List<T> values, Object? name, String what) {
  for (final v in values) {
    if (v.name == name) return v;
  }
  throw FormatException('Unknown $what: $name');
}

/// Reads a required key of a decoded JSON map.
T field<T>(Map<String, Object?> json, String key) {
  final v = json[key];
  if (v is T) return v;
  throw FormatException('Expected $T for "$key", got $v');
}

/// Decodes a JSON text column into a map.
Map<String, Object?> decodeJsonMap(String text, String what) {
  final v = jsonDecode(text);
  if (v is Map<String, Object?>) return v;
  throw FormatException('Expected a JSON object for $what');
}

/// Decodes a JSON text column into a list.
List<Object?> decodeJsonList(String text, String what) {
  final v = jsonDecode(text);
  if (v is List<Object?>) return v;
  throw FormatException('Expected a JSON array for $what');
}
