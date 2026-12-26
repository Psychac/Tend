import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../../words/words.dart';
import '../kit/kit.dart';
import '../kit/primitives.dart';
import '../kit/tokens.dart';
import '../scope.dart';
import 'people/account_card.dart';
import 'reminder_checklist.dart';

/// Settings (UX spec 3.8, SettingsScreen.dc.html): the user-level settings
/// from domain spec 4.6 that the spec shows. They change the future only:
/// days already recorded are never re-sorted (T2).
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final t = context.type;
    final s = c.settings;

    /// Chips for [values], plus the stored value if it is not one of them
    /// (set before the list changed), so the current choice always shows.
    Widget chips<T extends Comparable<dynamic>>({
      required String keyPrefix,
      required List<T> values,
      required T selected,
      required String Function(T) label,
      required void Function(T) onSelect,
      bool sort = false,
    }) {
      final shown = [...values, if (!values.contains(selected)) selected];
      if (sort) shown.sort();
      return Wrap(
        spacing: Space.x8,
        runSpacing: Space.x8,
        children: [
          for (final v in shown)
            TendChip(
              key: ValueKey('$keyPrefix-$v'),
              label: label(v),
              selected: v == selected,
              onCard: true,
              onTap: () {
                HapticFeedback.selectionClick();
                onSelect(v);
              },
            ),
        ],
      );
    }

    Widget card(String title, String explain, Widget body) => Padding(
      padding: const EdgeInsets.only(top: Space.x16),
      child: TendCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(header: true, child: Text(title, style: t.headline)),
            const SizedBox(height: Space.x2),
            Text(explain, style: t.subhead.copyWith(height: 1.45)),
            const SizedBox(height: Space.x12),
            body,
          ],
        ),
      ),
    );

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back',
          onPressed: () => Navigator.of(context).pop(),
          icon: const LineIcon.ui(UiIcon.back, size: 24, strokeWidth: 2.2),
        ),
        centerTitle: true,
        title: Text('Settings', style: t.headline),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          Space.margin,
          Space.x8,
          Space.margin,
          Space.x40,
        ),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.x4),
            child: Text(
              'Most people never need these. Changes apply from now on; '
              'past days keep how they were judged.',
              style: t.subhead.copyWith(height: 1.45),
            ),
          ),
          card(
            'Week starts on',
            'For “3 times a week” and the week grids.',
            chips<num>(
              keyPrefix: 'week',
              values: const [
                DateTime.monday,
                DateTime.sunday,
                DateTime.saturday,
              ],
              selected: s.weekStart,
              label: (d) => weekdayName(d.toInt()),
              onSelect: (d) =>
                  c.saveSettings(s.withWeekStart(d.toInt(), c.today)),
            ),
          ),
          card(
            'My day ends at',
            'Up late? Things done before this still count for the day '
                'before.',
            chips<num>(
              keyPrefix: 'daystart',
              values: const [0, 2, 4],
              selected: s.dayStartHour,
              sort: true,
              label: (h) => hourLabel(h.toInt(), h24: s.clock24),
              onSelect: (h) =>
                  c.saveSettings(s.copyWith(dayStartHour: h.toInt())),
            ),
          ),
          card(
            'One-off things show up',
            'How early a “just once” thing appears on Today before its '
                'date.',
            chips<num>(
              keyPrefix: 'lead',
              values: const [0, 3, 7],
              selected: s.oneOffLeadDays,
              sort: true,
              label: (d) => switch (d) {
                0 => 'On the day',
                1 => 'A day before',
                7 => 'A week before',
                _ => '$d days before',
              },
              onSelect: (d) =>
                  c.saveSettings(s.copyWith(oneOffLeadDays: d.toInt())),
            ),
          ),
          card(
            'Chores show as due soon',
            'How early a chore like “every 3 months” is flagged before its '
                'date.',
            chips<num>(
              keyPrefix: 'duesoon',
              values: const [3, 7, 14],
              selected: s.dueSoonDays,
              sort: true,
              label: (d) => switch (d) {
                0 => 'On the day',
                1 => 'A day before',
                7 => 'A week before',
                14 => 'Two weeks before',
                _ => '$d days before',
              },
              onSelect: (d) =>
                  c.saveSettings(s.copyWith(dueSoonDays: d.toInt())),
            ),
          ),
          card(
            'Times of day',
            'When “morning”, “afternoon” and “evening” things are reminded, '
                'and where they sit among set times.',
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (part, values, selected, save)
                    in <
                      (
                        String,
                        List<String>,
                        String,
                        UserSettings Function(String),
                      )
                    >[
                      (
                        'morning',
                        const ['06:00', '07:00', '08:00', '09:00'],
                        s.morningTime,
                        (v) => s.copyWith(morningTime: v),
                      ),
                      (
                        'afternoon',
                        const ['12:00', '13:00', '14:00', '15:00'],
                        s.afternoonTime,
                        (v) => s.copyWith(afternoonTime: v),
                      ),
                      (
                        'evening',
                        const ['18:00', '19:00', '20:00', '21:00'],
                        s.eveningTime,
                        (v) => s.copyWith(eveningTime: v),
                      ),
                    ]) ...[
                  Text(slotLabel(part, h24: context.clock24), style: t.subhead),
                  const SizedBox(height: Space.x8),
                  chips<String>(
                    keyPrefix: part,
                    values: values,
                    selected: selected,
                    sort: true,
                    label: (v) => slotLabel(v, h24: s.clock24),
                    onSelect: (v) => c.saveSettings(save(v)),
                  ),
                  if (part != 'evening') const SizedBox(height: Space.x12),
                ],
              ],
            ),
          ),
          // How times read everywhere: "8:30 pm" or "20:30" (QS12).
          Padding(
            padding: const EdgeInsets.only(top: Space.x16),
            child: TendCard(
              child: MergeSemantics(
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('24-hour clock', style: t.headline),
                          const SizedBox(height: Space.x2),
                          Text(
                            'Times show as ${slotLabel('20:30', h24: s.clock24)}.',
                            style: t.subhead,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: Space.x12),
                    Switch(
                      key: const ValueKey('clock24-switch'),
                      value: s.clock24,
                      onChanged: (v) {
                        HapticFeedback.selectionClick();
                        c.saveSettings(s.copyWith(clock24: v));
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
          // One switch for every reminder (UX spec 3.8); off, nothing is
          // scheduled, and Today still shows what is due.
          Padding(
            padding: const EdgeInsets.only(top: Space.x16),
            child: TendCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  MergeSemantics(
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Reminders', style: t.headline),
                              const SizedBox(height: Space.x2),
                              Text(
                                s.reminders
                                    ? 'On. Each thing sets its own in More '
                                          'options.'
                                    : 'Off for everything. Today still shows '
                                          'what is due.',
                                style: t.subhead.copyWith(height: 1.45),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: Space.x12),
                        Switch(
                          key: const ValueKey('reminders-switch'),
                          value: s.reminders,
                          onChanged: (v) {
                            HapticFeedback.selectionClick();
                            c.saveSettings(s.copyWith(reminders: v));
                          },
                        ),
                      ],
                    ),
                  ),
                  if (s.reminders) ...[
                    const SizedBox(height: Space.x16),
                    Text(
                      'For things with no set time, remind me at',
                      style: t.subhead.copyWith(height: 1.45),
                    ),
                    const SizedBox(height: Space.x12),
                    chips<String>(
                      keyPrefix: 'remind',
                      values: const ['08:00', '09:00', '12:00', '18:00'],
                      selected: s.defaultReminderTime,
                      sort: true,
                      label: (v) => slotLabel(v, h24: s.clock24),
                      onSelect: (v) =>
                          c.saveSettings(s.copyWith(defaultReminderTime: v)),
                    ),
                    const SizedBox(height: Space.x16),
                    Text(
                      'Snoozing a reminder brings it back',
                      style: t.subhead.copyWith(height: 1.45),
                    ),
                    const SizedBox(height: Space.x12),
                    chips<num>(
                      keyPrefix: 'snooze',
                      values: const [15, 30, 60, 120],
                      selected: s.snoozeMinutes,
                      sort: true,
                      label: (m) => snoozeLabel(m.toInt()).toLowerCase(),
                      onSelect: (m) =>
                          c.saveSettings(s.copyWith(snoozeMinutes: m.toInt())),
                    ),
                    // Phone settings that hold reminders back (tech spec 8).
                    if (!kIsWeb &&
                        defaultTargetPlatform == TargetPlatform.android) ...[
                      const SizedBox(height: Space.x12),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          key: const ValueKey('reminder-checklist'),
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const ReminderChecklistScreen(),
                            ),
                          ),
                          child: const Text('Make sure they arrive'),
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
          card(
            'Undo stays for',
            'How long you have to take back a tap.',
            chips<num>(
              keyPrefix: 'undo',
              values: const [5, 10, 20],
              selected: s.undoSeconds,
              sort: true,
              label: (n) => '$n seconds',
              onSelect: (n) =>
                  c.saveSettings(s.copyWith(undoSeconds: n.toInt())),
            ),
          ),
          // Signing in and sharing (v0.2).
          const AccountCard(),
        ],
      ),
    );
  }
}
