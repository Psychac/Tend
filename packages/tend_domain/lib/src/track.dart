import 'core.dart';

/// What a track measures (5.3).
enum MeasureType { boolean, count, duration, quantity, rating }

/// How a target is compared (5.4). `atMost` is a limit.
enum Comparator { atLeast, atMost }

/// How progress is combined over a period (5.4). `latest` and `average` are
/// for ratings.
enum Aggregation { sum, distinctDays, latest, average }

/// How the UI records an entry (5.6). A preference only; it never changes how
/// results are evaluated (I1).
enum InputMethod { increment, manual, completeAll, timer }

/// What is measured and in which unit (5.3).
class Measurement with JsonEquality {
  const Measurement(
    this.type, {
    this.unit,
    this.step,
    this.scaleMin,
    this.scaleMax,
    this.scaleLabels,
  });

  final MeasureType type;

  /// Custom unit for quantities ("glasses", "km"); duration is seconds.
  final String? unit;

  /// Increment used by the `increment` input method.
  final num? step;

  /// Rating scale (RT1). Default 1 to 5 when a rating track leaves them null.
  final int? scaleMin;
  final int? scaleMax;
  final List<String>? scaleLabels;

  factory Measurement.fromJson(Map<String, Object?> json) => Measurement(
    enumByName(MeasureType.values, json['type'], 'measurement type'),
    unit: json['unit'] as String?,
    step: json['step'] as num?,
    scaleMin: json['scaleMin'] as int?,
    scaleMax: json['scaleMax'] as int?,
    scaleLabels: (json['scaleLabels'] as List<Object?>?)
        ?.map((e) => e as String)
        .toList(),
  );

  @override
  Map<String, Object?> toJson() => {
    'type': type.name,
    if (unit != null) 'unit': unit,
    if (step != null) 'step': step,
    if (scaleMin != null) 'scaleMin': scaleMin,
    if (scaleMax != null) 'scaleMax': scaleMax,
    if (scaleLabels != null) 'scaleLabels': scaleLabels,
  };
}

/// What counts as success for a track (5.4). Always belongs to the period
/// the schedule produces (G4).
class Target with JsonEquality {
  const Target(
    this.comparator,
    this.value, {
    this.aggregation = Aggregation.sum,
    this.dayOverrides = const {},
    this.lineValues = const {},
  });

  final Comparator comparator;
  final num value;
  final Aggregation aggregation;

  /// A different value on some weekdays, ISO numbering (G3).
  final Map<int, num> dayOverrides;

  /// The value for each line of a list that alternates, by line id (G3c).
  final Map<String, num> lineValues;

  /// Whether it can ask for a different amount from one time to the next.
  bool get varies => dayOverrides.isNotEmpty || lineValues.isNotEmpty;

  /// Every value it can have: the usual one, and each weekday's or line's
  /// own (G3a, G3c).
  Iterable<num> get values => [
    value,
    ...dayOverrides.values,
    ...lineValues.values,
  ];

  /// This target asking for [value] instead.
  Target asking(num value) => Target(
    comparator,
    value,
    aggregation: aggregation,
    dayOverrides: dayOverrides,
    lineValues: lineValues,
  );

  factory Target.fromJson(Map<String, Object?> json) {
    final overrides = json['dayOverrides'] as Map<String, Object?>? ?? const {};
    return Target(
      enumByName(Comparator.values, json['comparator'], 'comparator'),
      field<num>(json, 'value'),
      aggregation: enumByName(
        Aggregation.values,
        json['aggregation'] ?? 'sum',
        'aggregation',
      ),
      dayOverrides: {
        for (final e in overrides.entries) int.parse(e.key): e.value as num,
      },
      lineValues: {
        for (final e
            in (json['lineValues'] as Map<String, Object?>? ?? const {})
                .entries)
          e.key: e.value as num,
      },
    );
  }

  @override
  Map<String, Object?> toJson() => {
    'comparator': comparator.name,
    'value': value,
    'aggregation': aggregation.name,
    if (dayOverrides.isNotEmpty)
      'dayOverrides': {
        // In day order, so the same targets always read the same.
        for (final day in dayOverrides.keys.toList()..sort())
          '$day': dayOverrides[day],
      },
    if (lineValues.isNotEmpty)
      'lineValues': {
        for (final id in lineValues.keys.toList()..sort()) id: lineValues[id],
      },
  };
}

/// One measurement and target pair of an item version (5.3, M2). The first
/// release shows one track; the model allows several.
class Track with JsonEquality {
  const Track({
    required this.id,
    this.label,
    this.required = true,
    required this.measurement,
    this.target,
    this.minimumTarget,
    this.minimumLabel,
    this.inputMethod = InputMethod.manual,
  });

  final String id;
  final String? label;

  /// All required tracks must be met for a period to be met (M3).
  final bool required;
  final Measurement measurement;

  /// Absent for counters and unrated tracks.
  final Target? target;

  /// Smaller target that still counts (5.5). Carried now, used from v2 (MV5).
  final Target? minimumTarget;
  final String? minimumLabel;
  final InputMethod inputMethod;

  /// The common "did it or not" track: a boolean with a target of 1 (M1).
  factory Track.check({String id = 'main', String? label}) => Track(
    id: id,
    label: label,
    measurement: const Measurement(MeasureType.boolean),
    target: const Target(Comparator.atLeast, 1),
    inputMethod: InputMethod.completeAll,
  );

  factory Track.fromJson(Map<String, Object?> json) => Track(
    id: field<String>(json, 'id'),
    label: json['label'] as String?,
    required: json['required'] as bool? ?? true,
    measurement: Measurement.fromJson(
      field<Map<String, Object?>>(json, 'measurement'),
    ),
    target: _target(json['target']),
    minimumTarget: _target(json['minimumTarget']),
    minimumLabel: json['minimumLabel'] as String?,
    inputMethod: enumByName(
      InputMethod.values,
      json['inputMethod'] ?? 'manual',
      'input method',
    ),
  );

  static Target? _target(Object? v) =>
      v == null ? null : Target.fromJson(v as Map<String, Object?>);

  @override
  Map<String, Object?> toJson() => {
    'id': id,
    if (label != null) 'label': label,
    'required': required,
    'measurement': measurement.toJson(),
    if (target != null) 'target': target!.toJson(),
    if (minimumTarget != null) 'minimumTarget': minimumTarget!.toJson(),
    if (minimumLabel != null) 'minimumLabel': minimumLabel,
    'inputMethod': inputMethod.name,
  };
}

/// Whether [a] and [b] measure the same thing in the same unit, so an amount
/// recorded on one means the same on the other (V4).
bool sameMeasure(Track a, Track b) =>
    a.measurement.type == b.measurement.type &&
    a.measurement.unit == b.measurement.unit;

/// [next] lined up with [current] for an edit (V4). Each track is matched to
/// the current track with its id or, if no current track has that id, the
/// one in the same position. A match that measures the same thing in the
/// same unit takes the current track's id, so its entries keep counting
/// ("8 glasses" to "10 glasses"). One whose type or unit changed gets a new
/// id from [newId], so earlier amounts are never re-read in another unit
/// ("8 glasses" to "2 litres" starts a new track).
List<Track> alignTracks(
  List<Track> current,
  List<Track> next,
  String Function() newId,
) {
  final used = <String>{};
  final out = <Track>[];
  for (var i = 0; i < next.length; i++) {
    final t = next[i];
    Track? match = current.where((c) => c.id == t.id).firstOrNull;
    if (match == null && i < current.length) {
      final c = current[i];
      if (!next.any((n) => n.id == c.id)) match = c;
    }
    String id;
    if (match != null && !used.contains(match.id)) {
      id = sameMeasure(match, t) ? match.id : newId();
    } else {
      id = used.contains(t.id) || current.any((c) => c.id == t.id)
          ? newId()
          : t.id;
    }
    used.add(id);
    out.add(id == t.id ? t : Track.fromJson({...t.toJson(), 'id': id}));
  }
  return out;
}
