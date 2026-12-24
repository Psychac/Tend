import 'package:tend_domain/tend_domain.dart';

import 'database.dart';

/// What the OS was last told to schedule (TX40). The plan is diffed against
/// this, never against the OS itself.

/// The recorded notifications, soonest first.
Future<List<ScheduledNotification>> readScheduledNotifications(
  SqlRunner r,
) async => [
  for (final row in await r.getAll(
    'SELECT * FROM scheduled_notifications ORDER BY scheduled_for',
  ))
    ScheduledNotification.fromRow(row),
];

/// Records in [tx] that [remove] were cancelled and [add] were scheduled (a
/// changed one replaces the old row).
Future<void> recordScheduledNotifications(
  SqlRunner tx, {
  required Iterable<ScheduledNotification> add,
  required Iterable<ScheduledNotification> remove,
}) async {
  for (final s in [...remove, ...add]) {
    await tx.execute('DELETE FROM scheduled_notifications WHERE id = ?', [
      s.key,
    ]);
  }
  for (final s in add) {
    final row = s.toRow();
    await tx.execute(
      'INSERT INTO scheduled_notifications (id, notification_key, '
      'notification_id, reminder_id, item_id, occurrence_key, scheduled_for, '
      'content) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
      [
        row['id'],
        row['notification_key'],
        row['notification_id'],
        row['reminder_id'],
        row['item_id'],
        row['occurrence_key'],
        row['scheduled_for'],
        row['content'],
      ],
    );
  }
}
