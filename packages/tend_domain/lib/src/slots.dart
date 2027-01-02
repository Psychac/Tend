import 'schedule.dart';
import 'settings.dart';

/// A slot is when in the day something is due: a day part ("morning",
/// "afternoon", "evening") or a local time ("HH:mm"). No slots means anytime
/// (6.4).
const dayParts = ['morning', 'afternoon', 'evening'];

/// The longest cue (CU1).
const maxCueLength = 60;

final _timeSlot = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');

bool isDayPart(String slot) => dayParts.contains(slot);
bool isTimeSlot(String slot) => _timeSlot.hasMatch(slot);
bool isValidSlot(String slot) => isDayPart(slot) || isTimeSlot(slot);

/// Minutes after midnight of a clock time "HH:mm".
int minutesOfClock(String clock) =>
    int.parse(clock.substring(0, 2)) * 60 + int.parse(clock.substring(3));

/// The clock time "HH:mm" [minutes] after midnight (0 to 1439).
String clockOfMinutes(int minutes) =>
    '${(minutes ~/ 60).toString().padLeft(2, '0')}:'
    '${(minutes % 60).toString().padLeft(2, '0')}';

final _standard = UserSettings();

/// "HH:mm" used to order slots and to remind. A day part stands for the time
/// [settings] give it (morning 08:00, afternoon 13:00, evening 19:00 unless
/// changed).
String slotClock(String slot, [UserSettings? settings]) =>
    (settings ?? _standard).clockOf(slot);

/// Slots in day order, duplicates and invalid values removed.
List<String> normalizeSlots(Iterable<String> slots, [UserSettings? settings]) {
  final unique = {
    for (final s in slots)
      if (isValidSlot(s)) s,
  }.toList();
  unique.sort((a, b) {
    final c = slotClock(a, settings).compareTo(slotClock(b, settings));
    // A day part sorts before a specific time at the same clock time.
    return c != 0 ? c : (isDayPart(b) ? 1 : 0) - (isDayPart(a) ? 1 : 0);
  });
  return unique;
}

/// Whether a target can differ by weekday on [rule] (G3b): only on a daily or
/// picked-weekday schedule, where every period is one day of the week.
bool allowsWeekdayTargets(ScheduleRule rule) => weekdaysOf(rule).isNotEmpty;

/// Whether an item on [rule] can have a list that alternates (VR4): anything
/// that comes round again on its own.
bool allowsList(ScheduleRule rule) => switch (rule) {
  OneTime() || AsNeeded() || Usage() || Triggered() || AnyOf() => false,
  _ => true,
};

/// Whether a list on [rule] can follow the dates alone (VR6): not where
/// there are none to follow, as with "3 times a week" or "from when I last
/// did it".
bool allowsCarryOn(ScheduleRule rule) =>
    allowsList(rule) && rule is! PeriodQuota && rule is! AfterCompletion;

/// The weekdays (ISO, 1 to 7) a daily or picked-weekday schedule is due on;
/// empty for every other kind.
Set<int> weekdaysOf(ScheduleRule rule) => switch (rule) {
  Every(unit: EveryUnit.day, n: 1) => const {1, 2, 3, 4, 5, 6, 7},
  Weekdays(:final days) => days,
  _ => const {},
};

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

/// The Today groups (DV1). No slot means anytime. Limits and things to stop
/// are in [watched], whatever the time (AV7).
enum TodayGroup { overdue, morning, afternoon, evening, anytime, watched }

/// The Today group [slot] belongs to (DV1). A day part is its own group,
/// whatever time it stands for. A specific time is morning before the
/// afternoon start (12:00 unless changed), afternoon before the evening
/// start (17:00), evening after.
TodayGroup groupOfSlot(String? slot, [UserSettings? settings]) {
  switch (slot) {
    case null:
      return TodayGroup.anytime;
    case 'morning':
      return TodayGroup.morning;
    case 'afternoon':
      return TodayGroup.afternoon;
    case 'evening':
      return TodayGroup.evening;
  }
  final hour = int.tryParse(slot.split(':').first);
  if (hour == null) return TodayGroup.anytime;
  final s = settings ?? _standard;
  if (hour < s.afternoonStartHour) return TodayGroup.morning;
  if (hour < s.eveningStartHour) return TodayGroup.afternoon;
  return TodayGroup.evening;
}
