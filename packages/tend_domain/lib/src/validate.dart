import 'entry.dart';
import 'item.dart';
import 'local_date.dart';
import 'measure.dart';
import 'period.dart' show sharesEvenly;
import 'policy.dart';
import 'schedule.dart';
import 'settings.dart';
import 'slots.dart';
import 'track.dart';

/// A reason a write is refused, with the rule it comes from.
class ValidationIssue {
  const ValidationIssue(this.rule, this.message);
  final String rule;
  final String message;

  @override
  String toString() => '[$rule] $message';

  @override
  bool operator ==(Object other) =>
      other is ValidationIssue &&
      other.rule == rule &&
      other.message == message;

  @override
  int get hashCode => Object.hash(rule, message);
}

/// Checks an entry before it is written (5.2). Repositories reject writes
/// that return issues (TX17). An empty list means the write is valid.
///
/// [today] is the tracking date of "now" in the item's zone and [now] the
/// device clock (E7, TX37). [log] holds the item's existing entries, for the
/// checks that need them (void targets, duplicates). [archived] stops new
/// entries (L1).
List<ValidationIssue> validateEntry(
  Entry entry, {
  required ItemVersion version,
  required EntryLog log,
  required DateTime now,
  required LocalDate today,
  required UserSettings settings,
  bool archived = false,
}) {
  final issues = <ValidationIssue>[];
  void add(String rule, String message) =>
      issues.add(ValidationIssue(rule, message));

  if (archived) add('L1', 'Archived items accept no new entries');

  if (log.all.any((e) => e.idempotencyKey == entry.idempotencyKey)) {
    add('E8', 'An entry with this idempotency key already exists');
  }

  // E4: amounts are zero or more, and required by the ops that use them.
  final needsAmount =
      entry.op == EntryOp.add ||
      entry.op == EntryOp.set ||
      entry.op == EntryOp.reading;
  final amount = entry.amount;
  if (needsAmount && amount == null) {
    add('E4', '${entry.op.wire} needs an amount');
  }
  if (amount != null && (amount.isNaN || amount.isNegative)) {
    add('E4', 'Amount must be zero or more');
  }

  // CH3: a maintenance record's duration and cost are zero or more.
  final secs = entry.durationSeconds;
  if (secs != null && secs < 0) add('CH3', 'Duration must be zero or more');
  final cost = entry.cost;
  if (cost != null && (cost.isNaN || cost.isNegative)) {
    add('CH3', 'Cost must be zero or more');
  }

  // E7: no entries in the future, within the clock-error tolerance. A snooze
  // is the exception: its time is when the reminder comes back (RM3).
  final limit = now.add(settings.futureTolerance);
  final at = entry.occurredAt;
  if (at != null && at.isAfter(limit) && entry.op != EntryOp.snooze) {
    add('E7', 'The time is in the future');
  }
  if (entry.occurredOn.isAfter(today) && !(at != null && !at.isAfter(limit))) {
    add('E7', 'The date is in the future');
  }
  if (entry.recordedAt.isAfter(limit)) {
    add('TX37', 'recordedAt is ahead of the device clock');
  }

  // E5: a void names an existing entry, and cannot target a void.
  if (entry.op == EntryOp.void_) {
    final target = entry.voids;
    if (target == null) {
      add('E5', 'A void must name the entry it retracts');
    } else if (!log.contains(target)) {
      add('E5', 'The entry to void does not exist');
    } else if (log.isVoid(target)) {
      add('E5', 'A void cannot itself be voided');
    } else if (!log.effective.any((e) => e.id == target)) {
      // A second undo of the same entry (a double tap) retracts nothing.
      add('E5', 'The entry is already undone');
    } else if (log.all.firstWhere((e) => e.id == target).userId !=
        entry.userId) {
      // SY3: a person can only retract their own entries.
      add('SY3', 'Only the person who logged an entry can undo it');
    }
  } else if (entry.voids != null) {
    add('E5', 'Only a void entry can name an entry to retract');
  }

  // Track rules (5.3, RT1, MV6).
  Track? track;
  final trackId = entry.trackId;
  if (trackId != null) {
    for (final t in version.tracks) {
      if (t.id == trackId) track = t;
    }
    if (track == null) add('5.3', 'Unknown track "$trackId"');
  } else if (version.tracks.isNotEmpty) {
    track = version.tracks.first;
  }
  if (track != null &&
      amount != null &&
      track.measurement.type == MeasureType.rating &&
      (entry.op == EntryOp.set || entry.op == EntryOp.add)) {
    final min = track.measurement.scaleMin ?? 1;
    final max = track.measurement.scaleMax ?? 5;
    if (entry.op != EntryOp.set) {
      add('RT1', 'A rating is recorded with set');
    } else if (amount < min || amount > max || amount != amount.round()) {
      add('RT1', 'A rating must be a whole number from $min to $max');
    }
  }
  // E4: one entry carries at most a sane amount for its measurement type
  // (settings, X8). Ratings are bounded by their scale (RT1) instead.
  if (track != null &&
      amount != null &&
      (entry.op == EntryOp.add || entry.op == EntryOp.set)) {
    final max = maxAmountFor(track, settings);
    if (max != null && amount > max) {
      add('E4', 'That is more than one entry can hold (at most $max)');
    }
  }

  if (entry.level == EntryLevel.minimum) {
    final ok =
        track != null &&
        track.minimumTarget != null &&
        track.target?.comparator == Comparator.atLeast &&
        track.measurement.type != MeasureType.boolean &&
        track.measurement.type != MeasureType.rating;
    if (!ok) add('MV6', 'Only at-least tracks with a minimum can use it');
  }

  return issues;
}

/// Checks an item version before it is saved (spec 6, 4.6). Used by the UI
/// and the importer. An empty list means the version is valid.
List<ValidationIssue> validateVersion(ItemVersion version) {
  final issues = <ValidationIssue>[];
  void add(String rule, String message) =>
      issues.add(ValidationIssue(rule, message));

  final s = version.schedule;
  switch (s.rule) {
    case final Every r:
      if (r.n < 1) add('6.1', 'Every needs a step of at least 1');
    case final Weekdays r:
      if (r.days.isEmpty) add('6.1', 'Pick at least one weekday');
      if (r.days.any((d) => d < 1 || d > 7)) {
        add('6.1', 'Weekdays are 1 (Monday) to 7 (Sunday)');
      }
    case final MonthDays r:
      if (r.days.isEmpty) add('6.1', 'Pick at least one day of the month');
      if (r.days.any((d) => d != MonthDays.lastDay && (d < 1 || d > 31))) {
        add('6.1', 'Days of the month are 1 to 31, or last');
      }
    case final NthWeekday r:
      if (r.weekday < 1 || r.weekday > 7) {
        add('6.1', 'Weekdays are 1 (Monday) to 7 (Sunday)');
      }
      if (r.n != -1 && (r.n < 1 || r.n > 5)) {
        add('6.1', 'Pick the 1st to 5th, or the last');
      }
    case final YearDates r:
      if (r.dates.isEmpty) add('6.1', 'Pick at least one date');
      for (final yd in r.dates) {
        final ok =
            yd.month >= 1 &&
            yd.month <= 12 &&
            yd.day >= 1 &&
            yd.day <= DateTime.utc(2024, yd.month + 1, 0).day;
        if (!ok) add('6.1', 'Not a real month and day: ${yd.toJson()}');
      }
    case final SpecificDates r:
      if (r.dates.isEmpty) add('6.1', 'Pick at least one date');
    case final AfterCompletion r:
      if (r.n < 1) add('6.1', 'After completion needs a step of at least 1');
    case PeriodQuota():
    case OneTime():
    case AsNeeded():
    case Usage():
    case Triggered():
    case AnyOf():
      break;
  }

  if (version.extra?.containsKey(ItemVersion.warnBeforeKey) ?? false) {
    final warn = version.extra![ItemVersion.warnBeforeKey];
    if (warn is! int || warn < 0) {
      add('CH2', 'Due soon needs a whole number of days, 0 or more');
    }
  }

  if ((version.extra?.containsKey(ItemVersion.turnsKey) ?? false) &&
      version.turns == null) {
    add('SO3a', 'Turns need who goes first and when they start');
  }

  if (s.startOn != null && s.endOn != null && s.endOn!.isBefore(s.startOn!)) {
    add('6.1', 'The end date is before the start date');
  }

  if (s.cue case final cue?) {
    if (cue.trim().isEmpty || cue.length > maxCueLength) {
      add('CU1', 'What it comes after needs 1 to $maxCueLength letters');
    }
  }

  if (s.variations case final varies?) {
    if (varies.isList) {
      _checkList(version, varies, add);
    } else if (!allowsWeekdayTargets(s.rule)) {
      add('VR3', 'Only a daily or day-picked schedule can differ by weekday');
    }
    for (final MapEntry(key: day, value: name) in varies.names.entries) {
      if (day < 1 || day > 7) add('VR3', 'There is no weekday $day');
      if (name.trim().isEmpty) add('VR3', 'A name cannot be empty');
    }
  }

  void checkSlots(List<String> slots) {
    for (final slot in slots) {
      if (!isValidSlot(slot)) {
        add('6.4', 'Not a time of day: $slot');
      }
    }
    if (slots.toSet().length != slots.length) {
      add('6.4', 'A time of day is listed twice');
    }
    // Several times a day only where a day can hold them (QS36).
    if (slots.length > 1 && !allowsManySlots(s.rule)) {
      add('6.4', 'Only a daily or day-picked schedule can have several times');
    }
  }

  checkSlots(s.slots);
  // VR9: a day's or a line's own times follow the same checks.
  final varies = s.variations;
  for (final MapEntry(key: day, value: slots)
      in (varies?.times ?? const <int, List<String>>{}).entries) {
    if (day < 1 || day > 7) add('VR3', 'There is no weekday $day');
    checkSlots(slots);
  }
  for (final l in varies?.lines ?? const <VariationLine>[]) {
    checkSlots(l.slots ?? const []);
  }
  if (s.rule is PeriodQuota && s.variesTimes) {
    add('VR9', '"N times a week" has no days to give a time of their own');
  }

  if (version.tracks.isEmpty) add('5.3', 'A version needs at least one track');
  final ids = version.tracks.map((t) => t.id).toList();
  if (ids.toSet().length != ids.length) add('5.3', 'Track ids must be unique');

  for (final t in version.tracks) {
    final target = t.target;
    if (target != null && target.value < 0) {
      add('5.4', 'A target cannot be negative');
    }
    if (target != null) {
      final lines = {
        for (final l in s.variations?.lines ?? const <VariationLine>[]) l.id,
      };
      if (lines.isNotEmpty && target.dayOverrides.isNotEmpty) {
        add('VR4', 'It can differ by weekday or alternate, not both');
      }
      for (final MapEntry(key: line, :value) in target.lineValues.entries) {
        if (!lines.contains(line)) {
          add('G3c', 'An amount is for a line that is not in the list');
        }
        if (value < 0 ||
            value == 0 && target.comparator == Comparator.atLeast) {
          add('G3c', 'A line needs an amount above 0');
        }
      }
      for (final MapEntry(key: day, :value) in target.dayOverrides.entries) {
        if (day < 1 || day > 7) add('G3a', 'There is no weekday $day');
        if (value < 0) {
          add('G3a', 'A weekday target cannot be negative');
        } else if (value == 0 && target.comparator == Comparator.atLeast) {
          add(
            'G3a',
            'A day off is left out of the schedule, not a target of 0',
          );
        }
      }
    }
    final m = t.minimumTarget;
    if (m != null) {
      if (target == null || target.comparator != Comparator.atLeast) {
        add('MV6', 'Only at-least tracks can have a minimum');
      } else if (m.value >= target.value) {
        add('MV1', 'The minimum must be smaller than the full target');
      }
    }
    // S9: per-slot evaluation needs a target that splits evenly.
    if (version.policy.slotEvaluation == SlotEvaluation.perSlot &&
        target != null &&
        !sharesEvenly(s, target)) {
      add('S9', 'The target must divide evenly between the time slots');
    }
  }

  // 7.1, AV2: a limit is "at most N", judged on its first required track
  // with a target (7.3); building something is "at least". A counter needs no
  // target, and any it has is ignored ("just show me the numbers").
  final judged = [
    for (final t in version.tracks)
      if (t.required && t.target != null) t,
  ];
  switch (version.policy.behaviour) {
    case Behaviour.avoidLimit:
      if (judged.isEmpty ||
          judged.first.target!.comparator != Comparator.atMost) {
        add('AV2', 'A limit needs an "at most" amount');
      }
    case Behaviour.build:
      if (judged.any((t) => t.target!.comparator == Comparator.atMost)) {
        add('AV2', 'An "at most" amount needs the limit behaviour');
      }
    case Behaviour.avoidCounter:
      break;
  }

  final grace = version.policy.graceDays;
  if (grace != null && grace < 0) add('P1', 'Grace cannot be negative');
  if (version.policy.missTolerance < 0) {
    add('K4', 'Miss tolerance cannot be negative');
  }
  // The policy's numbers (QS38): an import or a sync could bring any.
  final t = version.policy.severityThresholds;
  var rising = true;
  for (var i = 1; i < t.length; i++) {
    if (t[i] < t[i - 1]) rising = false;
  }
  if (t.length != 4 || t.first < 1 || !rising) {
    add('S4a', 'Severity needs four thresholds, from 1 up, never falling');
  }
  if (version.policy.habitMaxPeriodDays < 1) {
    add('U3', 'The longest habit period must be at least a day');
  }
  final weight = version.policy.minimumWeight;
  if (weight.isNaN || weight < 0 || weight > 1) {
    add('MV3', 'The minimum weight must be between 0 and 1');
  }
  final halfLife = version.policy.strengthHalfLife;
  if (halfLife != null && halfLife < 1) {
    add('H2', 'The strength half-life must be at least one period');
  }
  return issues;
}

/// VR4: what a list needs to be saved.
void _checkList(
  ItemVersion version,
  Variations list,
  void Function(String rule, String message) add,
) {
  final rule = version.schedule.rule;
  if (!allowsList(rule)) {
    add('VR4', 'Only something that comes round again can alternate');
  }
  final n = list.lines.length;
  if (n < minListLines || n > maxListLines) {
    add('VR4', 'A list has $minListLines to $maxListLines lines');
  }
  final ids = {for (final l in list.lines) l.id};
  if (ids.length != n) add('VR4', 'Two lines cannot share an id');
  if (!ids.contains(list.start?.lineId)) {
    add('VR4', 'Next up is not in the list');
  }
  if (list.onMissed == OnMissedLine.carryOn && !allowsCarryOn(rule)) {
    add('VR6', 'This schedule has no dates for the list to follow');
  }
  final target = mainTrack(version)?.target;
  for (final l in list.lines) {
    final named = l.name?.trim().isNotEmpty ?? false;
    if (!named && !(target?.lineValues.containsKey(l.id) ?? false)) {
      add('VR4', 'A line needs a name or an amount');
    }
  }
  // On a quota the target is how many times, which no line can change.
  if (rule is PeriodQuota && (target?.lineValues.isNotEmpty ?? false)) {
    add('G3c', '"N times a week" counts times, not an amount for each line');
  }
}

/// How many lines a list can have (VR4).
const minListLines = 2;
const maxListLines = 12;

/// The most one entry may carry for [track], in the person's settings (E4,
/// X8), or null when its measurement has no such limit.
num? maxAmountFor(Track track, UserSettings settings) =>
    switch (track.measurement.type) {
      MeasureType.count => settings.maxCountAmount,
      MeasureType.quantity => settings.maxQuantityAmount,
      MeasureType.duration => settings.maxDurationSeconds,
      MeasureType.boolean || MeasureType.rating => null,
    };
