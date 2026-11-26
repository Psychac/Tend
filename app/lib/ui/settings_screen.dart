import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import 'scope.dart';
import 'tokens.dart';
import 'widgets.dart';

/// The user-level settings from domain spec 4.6 that the app reads today.
/// They change the future only: days already recorded are never re-sorted
/// (T2).
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final t = context.type;
    final s = c.settings;

    Widget chips<T>({
      required String keyPrefix,
      required List<T> values,
      required T selected,
      required String Function(T) label,
      required void Function(T) onSelect,
    }) => Wrap(
      spacing: Space.x8,
      runSpacing: Space.x4,
      children: [
        for (final v in values)
          TendChip(
            key: ValueKey('$keyPrefix-$v'),
            label: label(v),
            selected: v == selected,
            onTap: () {
              HapticFeedback.selectionClick();
              onSelect(v);
            },
          ),
      ],
    );

    Widget section(String title, String help, Widget body) => Padding(
      padding: const EdgeInsets.fromLTRB(
        Space.margin,
        Space.x24,
        Space.margin,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: t.headline),
          const SizedBox(height: Space.x2),
          Text(help, style: t.subhead),
          const SizedBox(height: Space.x12),
          body,
        ],
      ),
    );

    return Scaffold(
      appBar: AppBar(title: Text('Settings', style: t.headline)),
      body: ListView(
        padding: const EdgeInsets.only(bottom: Space.x48),
        children: [
          section(
            'The week starts on',
            'Used for “times a week” items. This week runs on until the new start, '
                'so past weeks stay as they were.',
            chips<int>(
              keyPrefix: 'week',
              values: const [
                DateTime.monday,
                DateTime.saturday,
                DateTime.sunday,
              ],
              selected: s.weekStart,
              label: (d) => const {
                DateTime.monday: 'Monday',
                DateTime.saturday: 'Saturday',
                DateTime.sunday: 'Sunday',
              }[d]!,
              onSelect: (d) => c.saveSettings(s.copyWith(weekStart: d)),
            ),
          ),
          section(
            'The day starts at',
            'If you stay up late, a later start keeps the small hours '
                'on the day before.',
            chips<int>(
              keyPrefix: 'daystart',
              values: const [0, 3, 4, 5, 6],
              selected: s.dayStartHour,
              label: (h) => h == 0 ? 'Midnight' : '$h am',
              onSelect: (h) => c.saveSettings(s.copyWith(dayStartHour: h)),
            ),
          ),
          section(
            'One-off things show up',
            'How long before the due date a one-off appears on Today.',
            chips<int>(
              keyPrefix: 'lead',
              values: const [1, 3, 7, 14],
              selected: s.oneOffLeadDays,
              label: (d) => d == 1 ? '1 day before' : '$d days before',
              onSelect: (d) => c.saveSettings(s.copyWith(oneOffLeadDays: d)),
            ),
          ),
          section(
            'Default reminder time',
            'Used when a reminder needs a time and the item has none.',
            Align(
              alignment: Alignment.centerLeft,
              child: TendChip(
                key: const ValueKey('reminder-time'),
                icon: Icons.schedule,
                label: slotLabel(s.defaultReminderTime),
                onTap: () async {
                  final parts = s.defaultReminderTime.split(':');
                  final picked = await showTimePicker(
                    context: context,
                    initialTime: TimeOfDay(
                      hour: int.parse(parts[0]),
                      minute: int.parse(parts[1]),
                    ),
                  );
                  if (picked == null) return;
                  final hh = picked.hour.toString().padLeft(2, '0');
                  final mm = picked.minute.toString().padLeft(2, '0');
                  await c.saveSettings(
                    s.copyWith(defaultReminderTime: '$hh:$mm'),
                  );
                },
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Space.margin,
              Space.x32,
              Space.margin,
              0,
            ),
            child: Text(
              'Changes apply from now on. Days you have already recorded '
              'are never moved.',
              style: t.subhead,
            ),
          ),
        ],
      ),
    );
  }
}
