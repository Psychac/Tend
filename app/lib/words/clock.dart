import 'package:tend_domain/tend_domain.dart';

import 'text.dart';

// Times of day in words. [h24] picks the 24-hour clock ("20:30") over the
// 12-hour one ("8:30 pm"), as the person's settings say.

/// "Morning", "Afternoon", "Evening", or a time: "8:30 pm" or "20:30".
String slotLabel(String slot, {bool h24 = false}) {
  if (isDayPart(slot)) return capitalise(slot);
  if (!isTimeSlot(slot)) return slot;
  if (h24) return slot;
  final h = int.parse(slot.substring(0, 2));
  final m = slot.substring(3);
  final h12 = h % 12 == 0 ? 12 : h % 12;
  return '$h12:$m ${h < 12 ? 'am' : 'pm'}';
}

/// An hour on its own: "Midnight", "Noon", "5 am" or "05:00" (QS39).
String hourLabel(int hour, {bool h24 = false}) {
  if (hour == 0) return 'Midnight';
  if (h24) return '${hour.toString().padLeft(2, '0')}:00';
  if (hour == 12) return 'Noon';
  return '${hour % 12} ${hour < 12 ? 'am' : 'pm'}';
}

/// The hours a part of the day covers, from [settings] (QS39): "Before
/// noon", "Noon to 5 pm", "After 5 pm" ("12:00 to 17:00" on a 24-hour
/// clock).
String dayPartHours(String part, UserSettings settings, {bool h24 = false}) {
  final noon = hourLabel(settings.afternoonStartHour, h24: h24);
  final evening = hourLabel(settings.eveningStartHour, h24: h24);
  return switch (part) {
    'morning' => 'Before ${lowerFirst(noon)}',
    'afternoon' => '$noon to $evening',
    _ => 'After $evening',
  };
}

/// "Morning and evening", "8:00 am, 1:00 pm and 8:30 pm".
String slotsSentence(List<String> slots, {bool h24 = false}) {
  final labels = [
    for (final s in slots) isDayPart(s) ? s : slotLabel(s, h24: h24),
  ];
  if (labels.isEmpty) return '';
  final text = labels.length == 1
      ? labels.first
      : '${labels.sublist(0, labels.length - 1).join(', ')} and ${labels.last}';
  return capitalise(text);
}

/// Times of day in the middle of a line: "10:00 am", "morning and evening",
/// "anytime".
String timesWord(List<String> slots, {bool h24 = false}) =>
    slots.isEmpty ? 'anytime' : lowerFirst(slotsSentence(slots, h24: h24));

/// The words on a reminder's snooze button for [minutes]: "In 1 hour",
/// "In 30 min" (UX spec 4).
String snoozeLabel(int minutes) => switch (minutes) {
  60 => 'In 1 hour',
  final m when m % 60 == 0 => 'In ${m ~/ 60} hours',
  final m => 'In $m min',
};

/// The time-of-day words in the add sentence: "anytime", "in the
/// evening", "at 8:00 am".
String timeWord(List<String> slots, {bool h24 = false}) {
  if (slots.isEmpty) return 'anytime';
  final s = lowerFirst(slotsSentence(slots, h24: h24));
  return slots.every(isDayPart) ? 'in the $s' : 'at $s';
}

/// "45 min before", "2 hours before", "3 days before".
String beforeWord(int minutes) {
  final (n, unit) = minutes % 1440 == 0
      ? (minutes ~/ 1440, 'day')
      : minutes % 60 == 0
      ? (minutes ~/ 60, 'hour')
      : (minutes, 'min');
  return '$n $unit${n == 1 || unit == 'min' ? '' : 's'} before';
}

/// What the add screen's Reminder row says: off, or when it comes ("In
/// the evening", "15 min before, at 8:00 am", "At 9:00 am" for anytime).
/// [varies] when some days or lines have times of their own (VR9).
String reminderWord(
  ReminderChoice r,
  List<String> slots, {
  required String defaultTime,
  bool h24 = false,
  bool varies = false,
}) {
  final anytime = slots.isEmpty;
  if (!r.on) return anytime ? 'None, pick a time' : 'Off';
  final usual = anytime
      ? 'at ${slotLabel(r.time ?? defaultTime, h24: h24)}'
      : timeWord(slots, h24: h24);
  final time = varies ? '$usual, or its own time' : usual;
  if (r.minutesBefore case final n?) return '${beforeWord(n)}, $time';
  return switch (r.lead) {
    ReminderLead.atTheTime => capitalise(time),
    ReminderLead.quarterBefore => '15 min before, $time',
    ReminderLead.hourBefore => '1 hour before, $time',
    ReminderLead.dayBefore => 'The day before',
  };
}
