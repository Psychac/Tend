// A reminder through edits that do not touch it (UX spec 3.5).

import 'package:flutter_test/flutter_test.dart';
import 'package:tend_domain/tend_domain.dart';

import 'support/fixtures.dart';

final _daily = Every(1, EveryUnit.day, LocalDate(2026, 11, 17));

void main() {
  group('The reminder it has', () {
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
