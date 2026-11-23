/// User-level settings (domain spec 4.5 and 4.6). They affect the future only
/// (T2); settings that change how a period is judged live in the item version
/// (`Policy`).
class UserSettings {
  UserSettings({
    this.homeTimezone,
    this.dayStartHour = 0,
    this.weekStart = DateTime.monday,
    this.futureTolerance = const Duration(minutes: 5),
    this.oneOffLeadDays = 7,
  }) {
    if (dayStartHour < 0 || dayStartHour > 23) {
      throw ArgumentError.value(
        dayStartHour,
        'dayStartHour',
        'must be 0 to 23',
      );
    }
    if (weekStart < DateTime.monday || weekStart > DateTime.sunday) {
      throw ArgumentError.value(weekStart, 'weekStart', 'must be 1 to 7');
    }
    if (futureTolerance.isNegative) {
      throw ArgumentError.value(futureTolerance, 'futureTolerance');
    }
    if (oneOffLeadDays < 0) {
      throw ArgumentError.value(oneOffLeadDays, 'oneOffLeadDays');
    }
  }

  /// Default zone for new items; null means the device's zone (4.5).
  final String? homeTimezone;

  /// The tracking day rolls over at this local hour (T1). Default 0.
  final int dayStartHour;

  /// First day of a week period, ISO numbering (Monday 1 to Sunday 7).
  final int weekStart;

  /// How far ahead of the device clock an entry may be (E7). Default 5 minutes.
  final Duration futureTolerance;

  /// A one-off shows this many days before it is due (DV1). Default 7.
  final int oneOffLeadDays;

  /// Keys as stored in the `settings` table (the names in spec 4.6).
  static const keys = [
    'homeTimezone',
    'dayStartHour',
    'weekStart',
    'futureToleranceMinutes',
    'oneOffLeadDays',
  ];

  /// Builds settings from stored key and value pairs. Missing keys take their
  /// defaults; unknown keys are ignored, so a newer app's settings still load.
  factory UserSettings.fromKeyValues(Map<String, Object?> values) {
    final tolerance = values['futureToleranceMinutes'];
    return UserSettings(
      homeTimezone: values['homeTimezone'] as String?,
      dayStartHour: values['dayStartHour'] as int? ?? 0,
      weekStart: values['weekStart'] as int? ?? DateTime.monday,
      futureTolerance: tolerance is int
          ? Duration(minutes: tolerance)
          : const Duration(minutes: 5),
      oneOffLeadDays: values['oneOffLeadDays'] as int? ?? 7,
    );
  }

  /// Every setting as a key and a JSON-able value. A null [homeTimezone] is
  /// left out, since "device zone" is the absence of a choice.
  Map<String, Object?> toKeyValues() => {
    if (homeTimezone != null) 'homeTimezone': homeTimezone,
    'dayStartHour': dayStartHour,
    'weekStart': weekStart,
    'futureToleranceMinutes': futureTolerance.inMinutes,
    'oneOffLeadDays': oneOffLeadDays,
  };

  UserSettings copyWith({
    String? homeTimezone,
    int? dayStartHour,
    int? weekStart,
    Duration? futureTolerance,
    int? oneOffLeadDays,
  }) => UserSettings(
    homeTimezone: homeTimezone ?? this.homeTimezone,
    dayStartHour: dayStartHour ?? this.dayStartHour,
    weekStart: weekStart ?? this.weekStart,
    futureTolerance: futureTolerance ?? this.futureTolerance,
    oneOffLeadDays: oneOffLeadDays ?? this.oneOffLeadDays,
  );
}
