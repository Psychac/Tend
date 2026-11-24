import '../local_date.dart';
import 'entry.dart';
import 'item.dart';
import 'measure.dart';
import 'settings.dart';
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

  // E7: no entries in the future, within the clock-error tolerance.
  final limit = now.add(settings.futureTolerance);
  final at = entry.occurredAt;
  if (at != null && at.isAfter(limit)) {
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
