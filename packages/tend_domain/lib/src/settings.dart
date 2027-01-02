import 'dart:convert';

import 'core.dart';
import 'item.dart';
import 'local_date.dart';
import 'slots.dart';
import 'week_grid.dart';

/// One user setting as stored (4.6): its key in the `settings` table, its
/// default, and the check a value must pass. The table of these, [fields],
/// drives the keys, the defaults, the checks, reading and writing, and
/// equality, so adding a setting is a field here, a getter, and a parameter
/// of the constructor and of [UserSettings.copyWith] (QS55).
class SettingField {
  const SettingField(this.key, this.defaultValue, {this.check});

  /// The key in the `settings` table (the names in spec 4.6).
  final String key;

  /// The stored value when none is set. Null only for [UserSettings.homeTimezone].
  final Object? defaultValue;

  /// Why a stored value is refused, or null when it is fine.
  final String? Function(Object? value)? check;
}

String? _hour(Object? v) =>
    v is int && v >= 0 && v <= 23 ? null : 'must be 0 to 23';
String? _atLeast(Object? v, int min) =>
    v is int && v >= min ? null : 'must be $min or more';
String? _clock(Object? v) =>
    v is String && isTimeSlot(v) ? null : 'must be a time, "HH:mm"';
String? _positive(Object? v) =>
    v is num && !v.isNaN && v > 0 ? null : 'must be above 0';
String? _days(Object? v) {
  const why = 'must be a date for each item';
  if (v is! Map) return why;
  try {
    for (final d in v.values) {
      LocalDate.parse(d as String);
    }
    return null;
  } catch (_) {
    return why;
  }
}

String? _bool(Object? v) => v is bool ? null : 'must be true or false';

/// User-level settings (domain spec 4.5 and 4.6). They affect the future only
/// (T2); settings that change how a period is judged live in the item version
/// (`Policy`). Held as their stored values, described by [fields].
class UserSettings {
  UserSettings({
    String? homeTimezone,
    int dayStartHour = defaultDayStartHour,
    int weekStart = defaultWeekStart,
    Duration futureTolerance = defaultFutureTolerance,
    int oneOffLeadDays = defaultOneOffLeadDays,
    String defaultReminderTime = defaultReminderTimeOfDay,
    bool reminders = true,
    List<WeekStartChange> weekStartChanges = const [],
    num maxCountAmount = defaultMaxCountAmount,
    num maxQuantityAmount = defaultMaxQuantityAmount,
    num maxDurationSeconds = defaultMaxDurationSeconds,
    String morningTime = defaultMorningTime,
    String afternoonTime = defaultAfternoonTime,
    String eveningTime = defaultEveningTime,
    int afternoonStartHour = defaultAfternoonStartHour,
    int eveningStartHour = defaultEveningStartHour,
    int dueSoonDays = defaultDueSoonDays,
    int snoozeMinutes = defaultSnoozeMinutes,
    int undoSeconds = defaultUndoSeconds,
    bool clock24 = false,
    int suggestRaiseAfter = defaultSuggestRaiseAfter,
    int suggestRaiseAfterWeekly = defaultSuggestRaiseAfterWeekly,
    int suggestRaiseBy = defaultSuggestRaiseBy,
    Map<String, LocalDate> raiseNotNow = const {},
    int suggestShrinkAfter = defaultSuggestShrinkAfter,
    Map<String, LocalDate> shrinkNotNow = const {},
    Map<String, LocalDate> rhythmNotNow = const {},
  }) : this._checked({
         'homeTimezone': homeTimezone,
         'dayStartHour': dayStartHour,
         'weekStart': weekStart,
         'futureToleranceMinutes': futureTolerance.inMinutes,
         'oneOffLeadDays': oneOffLeadDays,
         'defaultReminderTime': defaultReminderTime,
         'reminders': reminders,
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
         'suggestRaiseAfter': suggestRaiseAfter,
         'suggestRaiseAfterWeekly': suggestRaiseAfterWeekly,
         'suggestRaiseBy': suggestRaiseBy,
         'raiseNotNow': _isoDays(raiseNotNow),
         'suggestShrinkAfter': suggestShrinkAfter,
         'shrinkNotNow': _isoDays(shrinkNotNow),
         'rhythmNotNow': _isoDays(rhythmNotNow),
       });

  /// Settings from stored [values], every key in [fields] present. Throws
  /// [ArgumentError] for a value a field's check refuses.
  UserSettings._checked(Map<String, Object?> values, [this.others = const {}])
    : _values = values {
    for (final f in fields) {
      final why = f.check?.call(values[f.key]);
      if (why != null) throw ArgumentError.value(values[f.key], f.key, why);
    }
    if (eveningStartHour <= afternoonStartHour) {
      throw ArgumentError(
        'afternoonStartHour and eveningStartHour must be 1 to 23, in order',
      );
    }
  }

  final Map<String, Object?> _values;

  /// What is known of other people's settings, by person: the week start of
  /// whoever made an item shared with this one (SC1a). Never stored as this
  /// person's own.
  final Map<String, UserSettings> others;

  /// Where weeks fall for [item] (SC1a): as whoever made it has them, so
  /// everyone on a Shared item agrees on what is done.
  WeekGrid weeksOf(Item item) => (others[item.createdBy] ?? this).weekGrid;

  // The defaults (4.6), written once: the constructor and [fields] use them.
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
  static const defaultSuggestRaiseAfter = 21;
  static const defaultSuggestRaiseAfterWeekly = 6;
  static const defaultSuggestRaiseBy = 10;
  static const defaultSuggestShrinkAfter = 3;

  /// How many of the latest [suggestShrinkAfter] looks at (DV4b).
  static const shrinkWithin = 5;

  /// Every setting, in the order of spec 4.6.
  static final fields = <SettingField>[
    SettingField(
      'homeTimezone',
      null,
      check: (v) => v == null || v is String ? null : 'must be a zone name',
    ),
    const SettingField('dayStartHour', defaultDayStartHour, check: _hour),
    SettingField(
      'weekStart',
      defaultWeekStart,
      check: (v) => v is int && v >= 1 && v <= 7 ? null : 'must be 1 to 7',
    ),
    SettingField(
      'futureToleranceMinutes',
      defaultFutureTolerance.inMinutes,
      check: (v) => _atLeast(v, 0),
    ),
    SettingField(
      'oneOffLeadDays',
      defaultOneOffLeadDays,
      check: (v) => _atLeast(v, 0),
    ),
    const SettingField(
      'defaultReminderTime',
      defaultReminderTimeOfDay,
      check: _clock,
    ),
    const SettingField('reminders', true, check: _bool),
    SettingField(
      'weekStartChanges',
      const <Object?>[],
      check: (v) => v is List ? null : 'must be a list',
    ),
    const SettingField(
      'maxCountAmount',
      defaultMaxCountAmount,
      check: _positive,
    ),
    const SettingField(
      'maxQuantityAmount',
      defaultMaxQuantityAmount,
      check: _positive,
    ),
    const SettingField(
      'maxDurationSeconds',
      defaultMaxDurationSeconds,
      check: _positive,
    ),
    const SettingField('morningTime', defaultMorningTime, check: _clock),
    const SettingField('afternoonTime', defaultAfternoonTime, check: _clock),
    const SettingField('eveningTime', defaultEveningTime, check: _clock),
    SettingField(
      'afternoonStartHour',
      defaultAfternoonStartHour,
      check: (v) => v is int && v >= 1 && v <= 23 ? null : 'must be 1 to 23',
    ),
    SettingField(
      'eveningStartHour',
      defaultEveningStartHour,
      check: (v) => v is int && v >= 1 && v <= 23 ? null : 'must be 1 to 23',
    ),
    SettingField(
      'dueSoonDays',
      defaultDueSoonDays,
      check: (v) => _atLeast(v, 0),
    ),
    SettingField(
      'snoozeMinutes',
      defaultSnoozeMinutes,
      check: (v) => _atLeast(v, 1),
    ),
    SettingField(
      'undoSeconds',
      defaultUndoSeconds,
      check: (v) => _atLeast(v, 1),
    ),
    const SettingField('clock24', false, check: _bool),
    SettingField(
      'suggestRaiseAfter',
      defaultSuggestRaiseAfter,
      check: (v) => _atLeast(v, 0),
    ),
    SettingField(
      'suggestRaiseAfterWeekly',
      defaultSuggestRaiseAfterWeekly,
      check: (v) => _atLeast(v, 1),
    ),
    SettingField(
      'suggestRaiseBy',
      defaultSuggestRaiseBy,
      check: (v) => _atLeast(v, 1),
    ),
    const SettingField('raiseNotNow', <String, Object?>{}, check: _days),
    SettingField(
      'suggestShrinkAfter',
      defaultSuggestShrinkAfter,
      check: (v) => _atLeast(v, 0),
    ),
    const SettingField('shrinkNotNow', <String, Object?>{}, check: _days),
    const SettingField('rhythmNotNow', <String, Object?>{}, check: _days),
  ];

  /// Keys as stored in the `settings` table (the names in spec 4.6).
  static final keys = [for (final f in fields) f.key];

  T _get<T>(String key) => _values[key] as T;

  /// Default zone for new items; null means the device's zone (4.5).
  String? get homeTimezone => _get('homeTimezone');

  /// The tracking day rolls over at this local hour (T1). Default 0.
  int get dayStartHour => _get('dayStartHour');

  /// First day of a week period, ISO numbering (Monday 1 to Sunday 7).
  int get weekStart => _get('weekStart');

  /// How far ahead of the device clock an entry may be (E7). Default 5 minutes.
  Duration get futureTolerance =>
      Duration(minutes: _get<int>('futureToleranceMinutes'));

  /// A one-off shows this many days before it is due (DV1). Default 7.
  int get oneOffLeadDays => _get('oneOffLeadDays');

  /// Local "HH:mm" used when a reminder needs a time and the item has no slot
  /// (10.1). Default 09:00.
  String get defaultReminderTime => _get('defaultReminderTime');

  /// Reminders on this account (UX spec 3.8). Off, nothing is scheduled;
  /// the reminders themselves are kept, so turning it on brings them back.
  bool get reminders => _get('reminders');

  /// Every past or pending change of [weekStart], oldest first (T2). Empty
  /// when the week start was never changed.
  late final List<WeekStartChange> weekStartChanges = List.unmodifiable([
    for (final c in _get<List<Object?>>('weekStartChanges'))
      WeekStartChange.fromJson((c! as Map).cast<String, Object?>()),
  ]);

  /// The largest amount one entry may carry, by measurement type (E4): a
  /// typo such as 80000 glasses is refused, not counted. Defaults 10,000
  /// for counts, 1,000,000 for quantities, and 24 hours for a duration.
  num get maxCountAmount => _get('maxCountAmount');
  num get maxQuantityAmount => _get('maxQuantityAmount');
  num get maxDurationSeconds => _get('maxDurationSeconds');

  /// The local "HH:mm" each day part stands for (6.4): when its reminder
  /// comes, and where it sorts among specific times. Defaults 08:00, 13:00
  /// and 19:00.
  String get morningTime => _get('morningTime');
  String get afternoonTime => _get('afternoonTime');
  String get eveningTime => _get('eveningTime');

  /// Where a specific time falls on Today (DV1): morning before
  /// [afternoonStartHour], afternoon before [eveningStartHour], evening
  /// after. Defaults 12 and 17. A day part always shows in its own group.
  int get afternoonStartHour => _get('afternoonStartHour');
  int get eveningStartHour => _get('eveningStartHour');

  /// A chore counts as due soon this many days before its due date (CH2),
  /// unless the item sets its own. Default 7.
  int get dueSoonDays => _get('dueSoonDays');

  /// How long a reminder's snooze holds it (RM3). Default 60 minutes.
  int get snoozeMinutes => _get('snoozeMinutes');

  /// How long Undo stays on screen after a change. Default 5 seconds.
  int get undoSeconds => _get('undoSeconds');

  /// Whether times show on the 24-hour clock ("20:30") rather than the
  /// 12-hour one ("8:30 pm"). Default false.
  bool get clock24 => _get('clock24');

  /// How many in a row before a little more is offered (DV4b); 0 for never.
  /// Default 21.
  int get suggestRaiseAfter => _get('suggestRaiseAfter');

  /// The same for what comes round once a week or less often, where
  /// [suggestRaiseAfter] would be most of a year (DV4b). Default 6.
  int get suggestRaiseAfterWeekly => _get('suggestRaiseAfterWeekly');

  /// How much more is offered, in percent (DV4a). Default 10.
  int get suggestRaiseBy => _get('suggestRaiseBy');

  /// The day "Not now" was said to a raise, by item: the count starts again
  /// after it (DV4a). The person's own, so on a shared item one does not
  /// answer for the other. [neverAsk] for "Don't ask again".
  late final Map<String, LocalDate> raiseNotNow = _daysOf('raiseNotNow');

  /// How many of the last [shrinkWithin] fell short before an easier target
  /// is offered (DV4b); 0 for never. Default 3.
  int get suggestShrinkAfter => _get('suggestShrinkAfter');

  /// [raiseNotNow] for the offer of an easier target (DV4c).
  late final Map<String, LocalDate> shrinkNotNow = _daysOf('shrinkNotNow');

  /// [raiseNotNow] for the offer of how often it really comes round (DV4d).
  late final Map<String, LocalDate> rhythmNotNow = _daysOf('rhythmNotNow');

  Map<String, LocalDate> _daysOf(String key) => Map.unmodifiable({
    for (final e in _get<Map<Object?, Object?>>(key).entries)
      e.key! as String: LocalDate.parse(e.value! as String),
  });

  /// A day in [raiseNotNow] and its like that never comes.
  static final neverAsk = LocalDate(9999, 12, 31);

  static Map<String, Object?> _isoDays(Map<String, LocalDate> days) => {
    for (final e in days.entries) e.key: e.value.toIso(),
  };

  /// Where weeks fall over time: past weeks keep the start they had (T2).
  /// Built once per settings value.
  /// [weekStart] is the newest choice; the grid starts from the one before
  /// the first change (QS76).
  late final WeekGrid weekGrid = WeekGrid(
    weekStartChanges.isEmpty
        ? weekStart
        : weekStartChanges
              .reduce((a, b) => a.from.isBefore(b.from) ? a : b)
              .before,
    weekStartChanges,
  );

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
  /// start; closed weeks never move (T2). The one way to change the week
  /// start, so it and its history never disagree (QS76).
  UserSettings withWeekStart(int next, LocalDate today) {
    final grid = weekGrid.change(next, today);
    return UserSettings._checked({
      ..._values,
      'weekStart': next,
      'weekStartChanges': [for (final c in grid.changes) c.toJson()],
    }, others);
  }

  /// Builds settings from stored key and value pairs. Missing keys take their
  /// defaults; unknown keys are ignored, so a newer app's settings still load.
  factory UserSettings.fromKeyValues(
    Map<String, Object?> values, [
    Map<String, UserSettings> others = const {},
  ]) => UserSettings._checked({
    for (final f in fields) f.key: values[f.key] ?? f.defaultValue,
  }, others);

  /// Every setting as a key and a JSON-able value. A null [homeTimezone] and
  /// an empty [weekStartChanges] or [raiseNotNow] and its like are left
  /// out: each is the absence of a choice.
  Map<String, Object?> toKeyValues() => {
    for (final f in fields)
      if (!_unset(_values[f.key])) f.key: _values[f.key],
  };

  static bool _unset(Object? v) =>
      v == null || (v is List && v.isEmpty) || (v is Map && v.isEmpty);

  /// These settings with some changed. The week start changes only through
  /// [withWeekStart]. [homeTimezone] takes a function, so
  /// `homeTimezone: () => null` goes back to the phone's zone.
  UserSettings copyWith({
    String? Function()? homeTimezone,
    int? dayStartHour,
    Duration? futureTolerance,
    int? oneOffLeadDays,
    String? defaultReminderTime,
    bool? reminders,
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
    int? suggestRaiseAfter,
    int? suggestRaiseAfterWeekly,
    int? suggestRaiseBy,
    Map<String, LocalDate>? raiseNotNow,
    int? suggestShrinkAfter,
    Map<String, LocalDate>? shrinkNotNow,
    Map<String, LocalDate>? rhythmNotNow,
  }) => UserSettings._checked({
    ..._values,
    if (homeTimezone != null) 'homeTimezone': homeTimezone(),
    'dayStartHour': ?dayStartHour,
    if (futureTolerance != null)
      'futureToleranceMinutes': futureTolerance.inMinutes,
    'oneOffLeadDays': ?oneOffLeadDays,
    'defaultReminderTime': ?defaultReminderTime,
    'reminders': ?reminders,
    'maxCountAmount': ?maxCountAmount,
    'maxQuantityAmount': ?maxQuantityAmount,
    'maxDurationSeconds': ?maxDurationSeconds,
    'morningTime': ?morningTime,
    'afternoonTime': ?afternoonTime,
    'eveningTime': ?eveningTime,
    'afternoonStartHour': ?afternoonStartHour,
    'eveningStartHour': ?eveningStartHour,
    'dueSoonDays': ?dueSoonDays,
    'snoozeMinutes': ?snoozeMinutes,
    'undoSeconds': ?undoSeconds,
    'clock24': ?clock24,
    'suggestRaiseAfter': ?suggestRaiseAfter,
    'suggestRaiseAfterWeekly': ?suggestRaiseAfterWeekly,
    'suggestRaiseBy': ?suggestRaiseBy,
    if (raiseNotNow != null) 'raiseNotNow': _isoDays(raiseNotNow),
    'suggestShrinkAfter': ?suggestShrinkAfter,
    if (shrinkNotNow != null) 'shrinkNotNow': _isoDays(shrinkNotNow),
    if (rhythmNotNow != null) 'rhythmNotNow': _isoDays(rhythmNotNow),
  }, others);

  String get _identity => jsonEncode([
    toKeyValues(),
    {for (final e in others.entries) e.key: e.value.toKeyValues()},
  ]);

  @override
  bool operator ==(Object other) =>
      other is UserSettings && _identity == other._identity;

  @override
  int get hashCode => _identity.hashCode;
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

  /// What a member of a Shared item is told of its creator's settings (SC1a).
  static const sharedKeys = {'weekStart', 'weekStartChanges'};

  /// Settings built from the rows of [userId]. Of anyone else's only
  /// [sharedKeys] count, as [UserSettings.others].
  static UserSettings toSettings(String userId, Iterable<SettingRow> rows) {
    final own = <String, Object?>{};
    final others = <String, Map<String, Object?>>{};
    for (final r in rows) {
      if (r.userId == userId) {
        own[r.key] = r.value;
      } else if (sharedKeys.contains(r.key)) {
        (others[r.userId] ??= {})[r.key] = r.value;
      }
    }
    return UserSettings.fromKeyValues(own, {
      for (final MapEntry(:key, :value) in others.entries)
        key: UserSettings.fromKeyValues(value),
    });
  }
}
