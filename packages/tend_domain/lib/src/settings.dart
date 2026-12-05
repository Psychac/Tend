import 'dart:convert';

import 'core.dart';
import 'local_date.dart';
import 'week_grid.dart';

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
    this.defaultReminderTime = '09:00',
    this.reminders = true,
    this.weekStartChanges = const [],
    this.maxCountAmount = 10000,
    this.maxQuantityAmount = 1000000,
    this.maxDurationSeconds = 86400,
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
    if (!RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(defaultReminderTime)) {
      throw ArgumentError.value(defaultReminderTime, 'defaultReminderTime');
    }
    if (oneOffLeadDays < 0) {
      throw ArgumentError.value(oneOffLeadDays, 'oneOffLeadDays');
    }
    for (final (name, value) in [
      ('maxCountAmount', maxCountAmount),
      ('maxQuantityAmount', maxQuantityAmount),
      ('maxDurationSeconds', maxDurationSeconds),
    ]) {
      if (value.isNaN || value <= 0) {
        throw ArgumentError.value(value, name, 'must be above 0');
      }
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

  /// Local "HH:mm" used when a reminder needs a time and the item has no slot
  /// (10.1). Default 09:00.
  final String defaultReminderTime;

  /// Reminders on this account (UX spec 3.8). Off, nothing is scheduled;
  /// the reminders themselves are kept, so turning it on brings them back.
  final bool reminders;

  /// Every past or pending change of [weekStart], oldest first (T2). Empty
  /// when the week start was never changed.
  final List<WeekStartChange> weekStartChanges;

  /// The largest amount one entry may carry, by measurement type (E4): a
  /// typo such as 80000 glasses is refused, not counted. Defaults 10,000
  /// for counts, 1,000,000 for quantities, and 24 hours for a duration.
  final num maxCountAmount;
  final num maxQuantityAmount;
  final num maxDurationSeconds;

  /// Where weeks fall over time: past weeks keep the start they had (T2).
  WeekGrid get weekGrid => WeekGrid(weekStart, weekStartChanges);

  /// These settings with the week start changed to [next] on [today]. The
  /// current week keeps its start and runs on to the first week on the new
  /// start; closed weeks never move (T2).
  UserSettings withWeekStart(int next, LocalDate today) {
    final grid = weekGrid.change(next, today);
    return copyWith(weekStart: next, weekStartChanges: grid.changes);
  }

  /// Keys as stored in the `settings` table (the names in spec 4.6).
  static const keys = [
    'homeTimezone',
    'dayStartHour',
    'weekStart',
    'futureToleranceMinutes',
    'oneOffLeadDays',
    'defaultReminderTime',
    'reminders',
    'weekStartChanges',
    'maxCountAmount',
    'maxQuantityAmount',
    'maxDurationSeconds',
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
      defaultReminderTime: values['defaultReminderTime'] as String? ?? '09:00',
      reminders: values['reminders'] as bool? ?? true,
      weekStartChanges: [
        for (final c in (values['weekStartChanges'] as List?) ?? const [])
          WeekStartChange.fromJson((c as Map).cast<String, Object?>()),
      ],
      maxCountAmount: values['maxCountAmount'] as num? ?? 10000,
      maxQuantityAmount: values['maxQuantityAmount'] as num? ?? 1000000,
      maxDurationSeconds: values['maxDurationSeconds'] as num? ?? 86400,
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
    'defaultReminderTime': defaultReminderTime,
    'reminders': reminders,
    if (weekStartChanges.isNotEmpty)
      'weekStartChanges': [for (final c in weekStartChanges) c.toJson()],
    'maxCountAmount': maxCountAmount,
    'maxQuantityAmount': maxQuantityAmount,
    'maxDurationSeconds': maxDurationSeconds,
  };

  UserSettings copyWith({
    String? homeTimezone,
    int? dayStartHour,
    int? weekStart,
    Duration? futureTolerance,
    int? oneOffLeadDays,
    String? defaultReminderTime,
    bool? reminders,
    List<WeekStartChange>? weekStartChanges,
    num? maxCountAmount,
    num? maxQuantityAmount,
    num? maxDurationSeconds,
  }) => UserSettings(
    homeTimezone: homeTimezone ?? this.homeTimezone,
    dayStartHour: dayStartHour ?? this.dayStartHour,
    weekStart: weekStart ?? this.weekStart,
    futureTolerance: futureTolerance ?? this.futureTolerance,
    oneOffLeadDays: oneOffLeadDays ?? this.oneOffLeadDays,
    defaultReminderTime: defaultReminderTime ?? this.defaultReminderTime,
    reminders: reminders ?? this.reminders,
    weekStartChanges: weekStartChanges ?? this.weekStartChanges,
    maxCountAmount: maxCountAmount ?? this.maxCountAmount,
    maxQuantityAmount: maxQuantityAmount ?? this.maxQuantityAmount,
    maxDurationSeconds: maxDurationSeconds ?? this.maxDurationSeconds,
  );
}

/// One stored setting: a user, a key and a JSON value (4.6). The row id is
/// "userId:key" because every table has a single text id.
class SettingRow {
  const SettingRow({
    required this.userId,
    required this.key,
    required this.value,
    required this.updatedAt,
  });

  final String userId;
  final String key;

  /// A JSON-able value (string, number, bool).
  final Object? value;
  final DateTime updatedAt;

  String get id => '$userId:$key';

  Map<String, Object?> toRow() => {
    'id': id,
    'user_id': userId,
    'key': key,
    'value': jsonEncode(value),
    'updated_at': formatInstant(updatedAt),
  };

  factory SettingRow.fromRow(Map<String, Object?> row) => SettingRow(
    userId: field<String>(row, 'user_id'),
    key: field<String>(row, 'key'),
    value: jsonDecode(field<String>(row, 'value')),
    updatedAt: parseInstant(field<String>(row, 'updated_at')),
  );

  /// The rows for every setting of [settings].
  static List<SettingRow> of(
    String userId,
    UserSettings settings,
    DateTime updatedAt,
  ) => [
    for (final e in settings.toKeyValues().entries)
      SettingRow(
        userId: userId,
        key: e.key,
        value: e.value,
        updatedAt: updatedAt,
      ),
  ];

  /// Settings built from the rows of [userId]; others are ignored.
  static UserSettings toSettings(String userId, Iterable<SettingRow> rows) =>
      UserSettings.fromKeyValues({
        for (final r in rows)
          if (r.userId == userId) r.key: r.value,
      });
}
