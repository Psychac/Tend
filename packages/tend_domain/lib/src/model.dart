import 'local_date.dart';
import 'slots.dart';

enum IntervalUnit { day, week, month, year }

enum CountFrom { fixed, lastDone }

enum Period { week, month }

sealed class Schedule {
  const Schedule();
}

/// Every [every] [unit]s, counted from fixed dates or from the last done.
class IntervalSchedule extends Schedule {
  const IntervalSchedule({
    required this.every,
    required this.unit,
    required this.countFrom,
    required this.start,
  });

  final int every;
  final IntervalUnit unit;
  final CountFrom countFrom;
  final LocalDate start;
}

/// Specific weekdays, 0 = Sunday ... 6 = Saturday.
class WeekdaysSchedule extends Schedule {
  const WeekdaysSchedule(this.days);
  final Set<int> days;
}

/// "N times a [period], any days".
class PerPeriodSchedule extends Schedule {
  const PerPeriodSchedule({required this.times, required this.period});
  final int times;
  final Period period;
}

/// Log when it happens; never due, never missed.
class NoSchedule extends Schedule {
  const NoSchedule();
}

sealed class Measure {
  const Measure();
}

class CheckMeasure extends Measure {
  const CheckMeasure();
}

/// At least [target] [unit]s per window.
class CountMeasure extends Measure {
  const CountMeasure({required this.target, required this.unit});
  final num target;
  final String unit;
}

enum ItemMode { solo, together, shared }

class Item {
  const Item({
    required this.id,
    required this.name,
    required this.schedule,
    this.measure = const CheckMeasure(),
    this.slots = const [],
    int? graceDays,
    required this.timezone,
    this.mode = ItemMode.solo,
    required this.createdBy,
    required this.createdAt,
    this.archivedAt,
    this.presetId,
  }) : _graceDays = graceDays; // ignore: prefer_initializing_formals

  final String id;
  final String name;
  final Schedule schedule;
  final Measure measure;

  /// When in the day it is due: day parts or "HH:mm" times, in day order.
  /// Empty means anytime. Callers pass them through `normalizeSlots`. Also decides the Today group and the reminder time.
  final List<String> slots;
  final int? _graceDays;

  /// IANA zone of the creator's device at creation.
  final String timezone;
  final ItemMode mode;
  final String createdBy;
  final DateTime createdAt;
  final DateTime? archivedAt;
  final String? presetId;

  /// The slots that split a day into separate windows. Schedules that cannot
  /// be due twice in a day use only their first slot, as a Today group.
  List<String> get activeSlots =>
      allowsManySlots(schedule) ? slots : slots.take(1).toList();

  /// True when each day has more than one window (e.g. morning and evening).
  bool get isMultiSlot => activeSlots.length > 1;

  /// Explicit grace if set, otherwise the default for the schedule.
  int get graceDays => _graceDays ?? defaultGraceDays(schedule);
}

/// 0 for daily, 1 for weekly or longer, 3 for monthly or longer.
int defaultGraceDays(Schedule s) {
  switch (s) {
    case IntervalSchedule():
      final days = switch (s.unit) {
        IntervalUnit.day => s.every,
        IntervalUnit.week => s.every * 7,
        IntervalUnit.month => s.every * 30,
        IntervalUnit.year => s.every * 365,
      };
      if (days >= 28) return 3;
      if (days >= 7) return 1;
      return 0;
    case WeekdaysSchedule():
      return 0;
    case PerPeriodSchedule():
      return s.period == Period.month ? 3 : 1;
    case NoSchedule():
      return 0;
  }
}

enum FactKind { done, skipped, undo }

/// One row of history. Never edited or deleted; corrections are new facts.
class Fact {
  const Fact({
    required this.id,
    required this.itemId,
    required this.windowKey,
    this.slot,
    required this.userId,
    required this.kind,
    this.amount,
    required this.at,
    required this.tz,
    this.undoes,
  });

  final String id;
  final String itemId;
  final LocalDate windowKey;

  /// Which slot of the day this is about; null for items with one window a day.
  final String? slot;
  final String userId;
  final FactKind kind;
  final num? amount;
  final DateTime at;
  final String tz;
  final String? undoes;
}

/// A pause covers [from] to [to] inclusive. A null [to] is open-ended.
class Pause {
  const Pause({
    required this.id,
    required this.itemId,
    required this.from,
    this.to,
  });
  final String id;
  final String itemId;
  final LocalDate from;
  final LocalDate? to;
}
