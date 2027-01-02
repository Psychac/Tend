import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend/state/controller.dart';
import 'package:tend_domain/tend_domain.dart';

import 'support/fixtures.dart';

final _daily = Every(1, EveryUnit.day, LocalDate(2026, 11, 17));

Future<void> _tap(WidgetTester tester, String key) async {
  final f = find.byKey(ValueKey(key));
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

/// Starts a new daily item named [name] and opens When in the day from
/// "Specific times…".
Future<void> _openFor(WidgetTester tester, String name) async {
  await _tap(tester, 'type-your-own');
  await tester.enterText(find.byKey(const ValueKey('name-field')), name);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Every day').last);
  await tester.pumpAndSettle();
  await _tap(tester, 'time-word');
  await _tap(tester, 'slot-specific');
  expect(find.text('When in the day?'), findsOneWidget);
}

List<Reminder> _remindersOf(TendController c, String name) {
  final item = c.reads.activeItems.firstWhere((i) => i.name == name);
  return [
    for (final r in c.data.reminders)
      if (r.itemId == item.id) r,
  ];
}

void main() {
  group('When in the day (UX spec 3.5, AddTime.dc.html)', () {
    testWidgets('QS93 the preview snooze says the snooze setting', (
      tester,
    ) async {
      final c = await pumpApp(tester);
      await c.saveSettings(c.settings.copyWith(snoozeMinutes: 30));
      await tester.pumpAndSettle();
      await _openFor(tester, 'Teeth');
      await _tap(tester, 'part-evening');
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('preview-snooze'))).data,
        'In 30 min',
      );
    });

    testWidgets('anytime has no reminder until one is asked for', (
      tester,
    ) async {
      await pumpApp(tester);
      await _openFor(tester, 'Stretch');
      expect(find.text('Off. It still shows on Today.'), findsOneWidget);
      expect(find.byKey(const ValueKey('reminder-preview')), findsNothing);
      expect(find.text('Use anytime'), findsOneWidget);
    });

    testWidgets('parts of the day go together; a time replaces them', (
      tester,
    ) async {
      await pumpApp(tester);
      await _openFor(tester, 'Teeth');
      await _tap(tester, 'part-morning');
      await _tap(tester, 'part-evening');
      expect(find.text('Use morning and evening'), findsOneWidget);
      // Picking a part turned the reminder on, for those parts.
      expect(find.text('For morning and evening'), findsOneWidget);

      await _tap(tester, 'add-time');
      expect(find.text('Remind me at'), findsOneWidget); // the clock
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('time-08:00')), findsOneWidget);
      expect(find.text('Use 8:00 am'), findsOneWidget);
      await _tap(tester, 'later-08:00');
      await _tap(tester, 'later-08:15');
      expect(find.byKey(const ValueKey('time-08:30')), findsOneWidget);
      await _tap(tester, 'earlier-08:30');
      expect(find.byKey(const ValueKey('time-08:15')), findsOneWidget);

      // Tapping the time opens the clock to pick another; cancel keeps it.
      await _tap(tester, 'time-08:15');
      expect(find.text('Remind me at'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('time-08:15')), findsOneWidget);

      await _tap(tester, 'remove-08:15');
      expect(find.text('Use anytime'), findsOneWidget);
    });

    testWidgets('the choice is saved as the item\'s reminders', (tester) async {
      final c = await pumpApp(tester);
      await _openFor(tester, 'Pills');
      await _tap(tester, 'add-time');
      expect(find.text('Remind me at'), findsOneWidget); // the clock
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await _tap(tester, 'lead-1'); // 15 min before
      await _tap(tester, 'repeat-1'); // again in 1 hour
      expect(find.text('Every day · 8:00 am'), findsOneWidget);
      await _tap(tester, 'use-time');
      await _tap(tester, 'save');

      final rs = _remindersOf(c, 'Pills');
      expect(rs.single.rule, const AtSlot('08:00', offsetMinutes: -15));
      expect(
        rs.single.repeat,
        const ReminderRepeat(everyMinutes: 60, times: 1),
      );
    });

    testWidgets('off saves no reminder, even with a time', (tester) async {
      final c = await pumpApp(tester);
      await _openFor(tester, 'Read');
      await _tap(tester, 'part-evening');
      await _tap(tester, 'remind-switch');
      expect(find.text('Off. It still shows on Today.'), findsOneWidget);
      // Turned off by hand, it stays off when the times change.
      await _tap(tester, 'part-morning');
      expect(find.text('Off. It still shows on Today.'), findsOneWidget);
      await _tap(tester, 'use-time');
      await _tap(tester, 'save');
      expect(_remindersOf(c, 'Read'), isEmpty);
    });

    testWidgets('anytime can be reminded at the default time', (tester) async {
      final c = await pumpApp(tester);
      await _openFor(tester, 'Call home');
      await _tap(tester, 'remind-switch');
      expect(
        find.text('At 9:00 am (your default in Settings)'),
        findsOneWidget,
      );
      await _tap(tester, 'lead-3'); // the day before
      expect(find.textContaining('Tomorrow, '), findsOneWidget);
      await _tap(tester, 'use-time');
      await _tap(tester, 'save');
      expect(_remindersOf(c, 'Call home').single.rule, isA<DayBefore>());
    });

    testWidgets('editing shows the reminder it has, and keeps it', (
      tester,
    ) async {
      final c = await pumpApp(tester);
      final item = (await c.addItem(
        name: 'Walk',
        schedule: Schedule(_daily, slots: const ['evening']),
        reminder: const ReminderChoice(lead: ReminderLead.hourBefore),
      ))!;
      expect(
        c.reads.reminderChoiceFor(item),
        const ReminderChoice(lead: ReminderLead.hourBefore),
      );
      // A rename alone leaves the reminder as it was.
      await c.updateItem(
        item,
        name: 'Evening walk',
        schedule: Schedule(_daily, slots: const ['evening']),
      );
      expect(
        c.reads.reminderChoiceFor(item),
        const ReminderChoice(lead: ReminderLead.hourBefore),
      );
      // Off by choice survives an edit that changes the time.
      await c.updateItem(
        item,
        name: 'Evening walk',
        schedule: Schedule(_daily, slots: const ['evening']),
        reminder: ReminderChoice.off,
      );
      await c.updateItem(
        item,
        name: 'Evening walk',
        schedule: Schedule(_daily, slots: const ['morning']),
      );
      expect(c.reads.reminderChoiceFor(item).on, isFalse);
    });
  });
}
