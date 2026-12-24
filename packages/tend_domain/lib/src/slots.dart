import 'schedule.dart';

/// A slot is when in the day something is due: a day part ("morning",
/// "afternoon", "evening") or a local time ("HH:mm"). No slots means anytime
/// (6.4).
const dayParts = ['morning', 'afternoon', 'evening'];

final _timeSlot = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');

bool isDayPart(String slot) => dayParts.contains(slot);
bool isTimeSlot(String slot) => _timeSlot.hasMatch(slot);
bool isValidSlot(String slot) => isDayPart(slot) || isTimeSlot(slot);

/// "HH:mm" used to order slots and place them in a Today group. A day part
/// stands for a representative time, also its default reminder time.
String slotClock(String slot) => switch (slot) {
  'morning' => '08:00',
  'afternoon' => '13:00',
  'evening' => '19:00',
  _ => slot,
};

/// Slots in day order, duplicates and invalid values removed.
List<String> normalizeSlots(Iterable<String> slots) {
  final unique = {
    for (final s in slots)
      if (isValidSlot(s)) s,
  }.toList();
  unique.sort((a, b) {
    final c = slotClock(a).compareTo(slotClock(b));
    // A day part sorts before a specific time at the same clock time.
    return c != 0 ? c : (isDayPart(b) ? 1 : 0) - (isDayPart(a) ? 1 : 0);
  });
  return unique;
}

/// Whether a schedule can be due more than once on the same day: only those
/// with one-day periods (6.4).
bool allowsManySlots(ScheduleRule rule) => switch (rule) {
  Every r => r.unit == EveryUnit.day && r.n == 1,
  Weekdays() ||
  MonthDays() ||
  NthWeekday() ||
  YearDates() ||
  SpecificDates() => true,
  PeriodQuota() ||
  AfterCompletion() ||
  OneTime() ||
  AsNeeded() ||
  Usage() ||
  Triggered() ||
  AnyOf() => false,
};

/// The Today group a slot belongs to (DV1): morning before 12:00, afternoon
/// 12:00 to 16:59, evening from 17:00. No slot means anytime.
enum TodayGroup { overdue, morning, afternoon, evening, anytime }

TodayGroup groupOfSlot(String? slot) {
  if (slot == null) return TodayGroup.anytime;
  final hour = int.tryParse(slotClock(slot).split(':').first);
  if (hour == null) return TodayGroup.anytime;
  if (hour < 12) return TodayGroup.morning;
  if (hour < 17) return TodayGroup.afternoon;
  return TodayGroup.evening;
}

/// "Morning", "Afternoon", "Evening" or a 12-hour time such as "8:30 pm".
String slotLabel(String slot) {
  if (isDayPart(slot)) return slot[0].toUpperCase() + slot.substring(1);
  if (!isTimeSlot(slot)) return slot;
  final h = int.parse(slot.substring(0, 2));
  final m = slot.substring(3);
  final h12 = h % 12 == 0 ? 12 : h % 12;
  return '$h12:$m ${h < 12 ? 'am' : 'pm'}';
}

/// "Morning and evening", "8:00 am, 1:00 pm and 8:30 pm".
String slotsSentence(List<String> slots) {
  final labels = [for (final s in slots) isDayPart(s) ? s : slotLabel(s)];
  if (labels.isEmpty) return '';
  final text = labels.length == 1
      ? labels.first
      : '${labels.sublist(0, labels.length - 1).join(', ')} and ${labels.last}';
  return text[0].toUpperCase() + text.substring(1);
}
