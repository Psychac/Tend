import 'dart:convert';

import 'core.dart';

/// When a reminder fires (10.1). Times are local wall-clock "HH:mm" in the
/// item's zone (TX38).
sealed class ReminderRule with JsonEquality {
  const ReminderRule();

  @override
  Map<String, Object?> toJson();

  factory ReminderRule.fromJson(Map<String, Object?> json) {
    final kind = field<String>(json, 'kind');
    switch (kind) {
      case 'atTime':
        return AtTime(field<String>(json, 'time'));
      case 'atSlot':
        return AtSlot(
          field<String>(json, 'slot'),
          offsetMinutes: json['offsetMinutes'] as int? ?? 0,
        );
      case 'relativeToDue':
        return RelativeToDue(field<int>(json, 'offsetMinutes'));
      case 'dayBefore':
        return DayBefore(json['time'] as String?);
      case 'onTrigger':
        return const OnTrigger();
      case 'whenUntilDue':
        return WhenUntilDue(field<num>(json, 'lessThan'));
      default:
        throw FormatException('Unknown reminder rule: $kind');
    }
  }
}

/// At a fixed time of day.
class AtTime extends ReminderRule {
  const AtTime(this.time);
  final String time;

  @override
  Map<String, Object?> toJson() => {'kind': 'atTime', 'time': time};
}

/// At the item's slot (a day part or a time), or [offsetMinutes] before
/// (negative) or after it.
class AtSlot extends ReminderRule {
  const AtSlot(this.slot, {this.offsetMinutes = 0});
  final String slot;
  final int offsetMinutes;

  @override
  Map<String, Object?> toJson() => {
    'kind': 'atSlot',
    'slot': slot,
    if (offsetMinutes != 0) 'offsetMinutes': offsetMinutes,
  };
}

/// So many minutes before (negative) or after (positive) it is due.
class RelativeToDue extends ReminderRule {
  const RelativeToDue(this.offsetMinutes);
  final int offsetMinutes;

  @override
  Map<String, Object?> toJson() => {
    'kind': 'relativeToDue',
    'offsetMinutes': offsetMinutes,
  };
}

/// The day before it is due, at [time]; with no time, at the item's first
/// time of day or the default reminder time, looked up when planning so a
/// change to either moves it (QS92).
class DayBefore extends ReminderRule {
  const DayBefore([this.time]);
  final String? time;

  @override
  Map<String, Object?> toJson() => {
    'kind': 'dayBefore',
    if (time != null) 'time': time,
  };
}

/// When a `trigger` entry opens an occurrence (v2).
class OnTrigger extends ReminderRule {
  const OnTrigger();

  @override
  Map<String, Object?> toJson() => {'kind': 'onTrigger'};
}

/// When a usage meter is less than [lessThan] from due (v2).
class WhenUntilDue extends ReminderRule {
  const WhenUntilDue(this.lessThan);
  final num lessThan;

  @override
  Map<String, Object?> toJson() => {
    'kind': 'whenUntilDue',
    'lessThan': lessThan,
  };
}

/// Re-fire every [everyMinutes], at most [times] more times.
class ReminderRepeat with JsonEquality {
  const ReminderRepeat({required this.everyMinutes, required this.times});
  final int everyMinutes;
  final int times;

  factory ReminderRepeat.fromJson(Map<String, Object?> json) => ReminderRepeat(
    everyMinutes: field<int>(json, 'everyMinutes'),
    times: field<int>(json, 'times'),
  );

  @override
  Map<String, Object?> toJson() => {
    'everyMinutes': everyMinutes,
    'times': times,
  };
}

/// How long the Snooze action hides a reminder (RM3).
class ReminderSnooze with JsonEquality {
  const ReminderSnooze({required this.minutes});
  final int minutes;

  factory ReminderSnooze.fromJson(Map<String, Object?> json) =>
      ReminderSnooze(minutes: field<int>(json, 'minutes'));

  @override
  Map<String, Object?> toJson() => {'minutes': minutes};
}

/// A reminder rule for an item (10.1). Presentational and last-write-wins; it
/// never changes a result. An ignored or dismissed notification has no effect
/// on results (RM4).
class Reminder {
  const Reminder({
    required this.id,
    required this.itemId,
    required this.rule,
    this.repeat,
    this.onlyIfUnmet = true,
    this.snooze,
    required this.updatedAt,
  });

  final String id;
  final String itemId;
  final ReminderRule rule;
  final ReminderRepeat? repeat;

  /// Suppressed when the period is already completed or skipped (RM2).
  final bool onlyIfUnmet;
  final ReminderSnooze? snooze;
  final DateTime updatedAt;

  /// The row for the `reminders` table. `only_if_unmet` is integer 0 or 1.
  Map<String, Object?> toRow() => {
    'id': id,
    'item_id': itemId,
    'rule': jsonEncode(rule.toJson()),
    'repeat': repeat == null ? null : jsonEncode(repeat!.toJson()),
    'only_if_unmet': onlyIfUnmet ? 1 : 0,
    'snooze': snooze == null ? null : jsonEncode(snooze!.toJson()),
    'updated_at': formatInstant(updatedAt),
  };

  factory Reminder.fromRow(Map<String, Object?> row) {
    final repeat = row['repeat'] as String?;
    final snooze = row['snooze'] as String?;
    return Reminder(
      id: field<String>(row, 'id'),
      itemId: field<String>(row, 'item_id'),
      rule: ReminderRule.fromJson(
        decodeJsonMap(field<String>(row, 'rule'), 'reminder rule'),
      ),
      repeat: repeat == null
          ? null
          : ReminderRepeat.fromJson(decodeJsonMap(repeat, 'repeat')),
      onlyIfUnmet: (row['only_if_unmet'] as int? ?? 1) != 0,
      snooze: snooze == null
          ? null
          : ReminderSnooze.fromJson(decodeJsonMap(snooze, 'snooze')),
      updatedAt: parseInstant(field<String>(row, 'updated_at')),
    );
  }
}
