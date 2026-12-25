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
    this.dayStartHour = defaultDayStartHour,
    this.weekStart = defaultWeekStart,
    this.futureTolerance = defaultFutureTolerance,
    this.oneOffLeadDays = defaultOneOffLeadDays,
    this.defaultReminderTime = defaultReminderTimeOfDay,
    this.reminders = true,
    this.weekStartChanges = const [],
    this.maxCountAmount = defaultMaxCountAmount,
    this.maxQuantityAmount = defaultMaxQuantityAmount,
    this.maxDurationSeconds = defaultMaxDurationSeconds,
    this.morningTime = defaultMorningTime,
    this.afternoonTime = defaultAfternoonTime,
    this.eveningTime = defaultEveningTime,
    this.afternoonStartHour = defaultAfternoonStartHour,
    this.eveningStartHour = defaultEveningStartHour,
    this.dueSoonDays = defaultDueSoonDays,
    this.snoozeMinutes = defaultSnoozeMinutes,
    this.undoSeconds = defaultUndoSeconds,
    this.clock24 = false,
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
    for (final (name, value) in [
      ('defaultReminderTime', defaultReminderTime),
      ('morningTime', morningTime),
      ('afternoonTime', afternoonTime),
      ('eveningTime', eveningTime),
    ]) {
      if (!_clock.hasMatch(value)) throw ArgumentError.value(value, name);
    }
    if (oneOffLeadDays < 0) {
      throw ArgumentError.value(oneOffLeadDays, 'oneOffLeadDays');
    }
    if (afternoonStartHour < 1 ||
        eveningStartHour <= afternoonStartHour ||
        eveningStartHour > 23) {
      throw ArgumentError(
        'afternoonStartHour and eveningStartHour must be 1 to 23, in order',
      );
    }
    for (final (name, value) in [
      ('dueSoonDays', dueSoonDays),
      ('snoozeMinutes', snoozeMinutes),
      ('undoSeconds', undoSeconds),
    ]) {
      if (value < (name == 'dueSoonDays' ? 0 : 1)) {
        throw ArgumentError.value(value, name);
      }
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

  static final _clock = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');

  // The defaults (4.6), written once: the constructor and the stored form
  // both use them.
  static const defaultDayStartHour = 0;
  static const defaultWeekStart = DateTime.monday;
  static const defaultFutureTolerance = Duration(minutes: 5);
  static const defaultOneOffLeadDays = 7;
  static const defaultReminderTimeOfDay = '09:00';
  static const defaultMaxCountAmount = 10000;
  static const defaultMaxQuantityAmount = 1000000;
  static const defaultMaxDurationSeconds = 86400;
  static const defaultMorningTime = '08:00';
  static const defaultAfternoonTime = '13:00';
  static const defaultEveningTime = '19:00';
  static const defaultAfternoonStartHour = 12;
  static const defaultEveningStartHour = 17;
  static const defaultDueSoonDays = 7;
  static const defaultSnoozeMinutes = 60;
  static const defaultUndoSeconds = 5;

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

  /// The local "HH:mm" each day part stands for (6.4): when its reminder
  /// comes, and where it sorts among specific times. Defaults 08:00, 13:00
  /// and 19:00.
  final String morningTime;
  final String afternoonTime;
  final String eveningTime;

  /// Where a specific time falls on Today (DV1): morning before
  /// [afternoonStartHour], afternoon before [eveningStartHour], evening
  /// after. Defaults 12 and 17. A day part always shows in its own group.
  final int afternoonStartHour;
  final int eveningStartHour;

  /// A chore counts as due soon this many days before its due date (CH2),
  /// unless the item sets its own. Default 7.
  final int dueSoonDays;

  /// How long a reminder's snooze holds it (RM3). Default 60 minutes.
  final int snoozeMinutes;

  /// How long Undo stays on screen after a change. Default 5 seconds.
  final int undoSeconds;

  /// Whether times show on the 24-hour clock ("20:30") rather than the
  /// 12-hour one ("8:30 pm"). Default false.
  final bool clock24;

  /// Where weeks fall over time: past weeks keep the start they had (T2).
  /// Built once per settings value.
  late final WeekGrid weekGrid = WeekGrid(weekStart, weekStartChanges);

  /// The "HH:mm" of [slot]: a day part's time from these settings, or the
  /// slot itself for a specific time.
  String clockOf(String slot) => switch (slot) {
    'morning' => morningTime,
    'afternoon' => afternoonTime,
    'evening' => eveningTime,
    _ => slot,
  };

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
    'morningTime',
    'afternoonTime',
    'eveningTime',
    'afternoonStartHour',
    'eveningStartHour',
    'dueSoonDays',
    'snoozeMinutes',
    'undoSeconds',
    'clock24',
  ];

  /// Builds settings from stored key and value pairs. Missing keys take their
  /// defaults; unknown keys are ignored, so a newer app's settings still load.
  factory UserSettings.fromKeyValues(Map<String, Object?> values) {
    final tolerance = values['futureToleranceMinutes'];
    return UserSettings(
      homeTimezone: values['homeTimezone'] as String?,
      dayStartHour: values['dayStartHour'] as int? ?? defaultDayStartHour,
      weekStart: values['weekStart'] as int? ?? defaultWeekStart,
      futureTolerance: tolerance is int
          ? Duration(minutes: tolerance)
          : defaultFutureTolerance,
      oneOffLeadDays: values['oneOffLeadDays'] as int? ?? defaultOneOffLeadDays,
      defaultReminderTime:
          values['defaultReminderTime'] as String? ?? defaultReminderTimeOfDay,
      reminders: values['reminders'] as bool? ?? true,
      weekStartChanges: [
        for (final c
            in (values['weekStartChanges'] as List<Object?>?) ?? const [])
          WeekStartChange.fromJson((c! as Map).cast<String, Object?>()),
      ],
      maxCountAmount: values['maxCountAmount'] as num? ?? defaultMaxCountAmount,
      maxQuantityAmount:
          values['maxQuantityAmount'] as num? ?? defaultMaxQuantityAmount,
      maxDurationSeconds:
          values['maxDurationSeconds'] as num? ?? defaultMaxDurationSeconds,
      morningTime: values['morningTime'] as String? ?? defaultMorningTime,
      afternoonTime: values['afternoonTime'] as String? ?? defaultAfternoonTime,
      eveningTime: values['eveningTime'] as String? ?? defaultEveningTime,
      afternoonStartHour:
          values['afternoonStartHour'] as int? ?? defaultAfternoonStartHour,
      eveningStartHour:
          values['eveningStartHour'] as int? ?? defaultEveningStartHour,
      dueSoonDays: values['dueSoonDays'] as int? ?? defaultDueSoonDays,
      snoozeMinutes: values['snoozeMinutes'] as int? ?? defaultSnoozeMinutes,
      undoSeconds: values['undoSeconds'] as int? ?? defaultUndoSeconds,
      clock24: values['clock24'] as bool? ?? false,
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
    'morningTime': morningTime,
    'afternoonTime': afternoonTime,
    'eveningTime': eveningTime,
    'afternoonStartHour': afternoonStartHour,
    'eveningStartHour': eveningStartHour,
    'dueSoonDays': dueSoonDays,
    'snoozeMinutes': snoozeMinutes,
    'undoSeconds': undoSeconds,
    'clock24': clock24,
  };

  /// These settings with some changed. [homeTimezone] takes a function, so
  /// `homeTimezone: () => null` goes back to the phone's zone.
  UserSettings copyWith({
    String? Function()? homeTimezone,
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
    String? morningTime,
    String? afternoonTime,
    String? eveningTime,
    int? afternoonStartHour,
    int? eveningStartHour,
    int? dueSoonDays,
    int? snoozeMinutes,
    int? undoSeconds,
    bool? clock24,
  }) => UserSettings(
    homeTimezone: homeTimezone == null ? this.homeTimezone : homeTimezone(),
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
    morningTime: morningTime ?? this.morningTime,
    afternoonTime: afternoonTime ?? this.afternoonTime,
    eveningTime: eveningTime ?? this.eveningTime,
    afternoonStartHour: afternoonStartHour ?? this.afternoonStartHour,
    eveningStartHour: eveningStartHour ?? this.eveningStartHour,
    dueSoonDays: dueSoonDays ?? this.dueSoonDays,
    snoozeMinutes: snoozeMinutes ?? this.snoozeMinutes,
    undoSeconds: undoSeconds ?? this.undoSeconds,
    clock24: clock24 ?? this.clock24,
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
