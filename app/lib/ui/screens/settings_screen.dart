import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../../platform/look.dart';
import '../../words/words.dart';
import '../kit/kit.dart';
import '../kit/primitives.dart';
import '../kit/tokens.dart';
import '../scope.dart';
import 'reminder_checklist.dart';

// Settings (UX spec 3.8, You.dc.html): the user-level settings from domain
// spec 4.6 that the spec shows. What people change is a row on You, answered
// in a sheet; the rest is under More settings. They change the future only:
// days already recorded are never re-sorted (T2).

/// Chips for [values], plus the stored value if it is not one of them (set
/// before the list changed), so the current choice always shows.
class SettingChips<T extends Comparable<dynamic>> extends StatelessWidget {
  const SettingChips({
    super.key,
    required this.keyPrefix,
    required this.values,
    required this.selected,
    required this.label,
    required this.onSelect,
    this.sort = false,
    this.onCard = true,
  });

  final String keyPrefix;
  final List<T> values;
  final T selected;
  final String Function(T) label;
  final void Function(T) onSelect;
  final bool sort;

  /// Off in a sheet, which is the colour of the page.
  final bool onCard;

  @override
  Widget build(BuildContext context) {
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
            onCard: onCard,
            onTap: () {
              HapticFeedback.selectionClick();
              onSelect(v);
            },
          ),
      ],
    );
  }
}

String lookWord(Look l) => switch (l) {
  Look.phone => 'Same as phone',
  Look.light => 'Light',
  Look.dark => 'Dark',
};

/// A setting with one answer, asked in a sheet that closes on the answer.
Future<void> _ask(
  BuildContext context, {
  required String question,
  required String explain,
  required Widget Function(VoidCallback close) answers,
}) => showTendSheet<void>(
  context,
  builder: (sheet) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SheetHeader(title: question, subtitle: explain),
      const SizedBox(height: Space.x16),
      answers(() => Navigator.of(sheet).pop()),
      const SizedBox(height: Space.x8),
    ],
  ),
);

Future<void> askLook(BuildContext context, LookSetting look) => _ask(
  context,
  question: 'How should Tend look?',
  explain: 'Only on this phone.',
  answers: (close) => SettingChips<String>(
    keyPrefix: 'look',
    onCard: false,
    values: [for (final l in Look.values) l.name],
    selected: look.value.name,
    label: (l) => lookWord(Look.values.byName(l)),
    onSelect: (l) {
      look.choose(Look.values.byName(l));
      close();
    },
  ),
);

Future<void> askWeekStart(BuildContext context) {
  final c = TendScope.read(context);
  return _ask(
    context,
    question: 'When does your week start?',
    explain:
        'For “3 times a week” and the calendars. Past weeks stay as they are.',
    answers: (close) => SettingChips<num>(
      keyPrefix: 'week',
      onCard: false,
      values: const [DateTime.monday, DateTime.sunday, DateTime.saturday],
      selected: c.settings.weekStart,
      label: (d) => weekdayName(d.toInt()),
      onSelect: (d) {
        c.saveSettings(c.settings.withWeekStart(d.toInt(), c.today));
        close();
      },
    ),
  );
}

Future<void> askDayEnd(BuildContext context) {
  final c = TendScope.read(context);
  return _ask(
    context,
    question: 'When does your day end?',
    explain: 'Up late? Things done before this still count for the day before.',
    answers: (close) => SettingChips<num>(
      keyPrefix: 'daystart',
      onCard: false,
      values: const [0, 2, 4],
      selected: c.settings.dayStartHour,
      sort: true,
      label: (h) => hourLabel(h.toInt(), h24: c.settings.clock24),
      onSelect: (h) {
        c.saveSettings(c.settings.copyWith(dayStartHour: h.toInt()));
        close();
      },
    ),
  );
}

const _pagePadding = EdgeInsets.fromLTRB(
  Space.margin,
  Space.x8,
  Space.margin,
  Space.x40,
);

Widget _card(String title, String explain, Widget body) => Padding(
  padding: const EdgeInsets.only(bottom: Space.x16),
  child: ExplainedCard(title: title, explain: explain, children: [body]),
);

/// Every reminder at once: on or off, and the times they use when a thing
/// has none of its own.
class RemindersScreen extends StatelessWidget {
  const RemindersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final s = c.settings;
    return Scaffold(
      appBar: const PageBar(title: 'Reminders'),
      body: ListView(
        padding: _pagePadding,
        children: [
          TendCard(
            child: SwitchRow(
              switchKey: const ValueKey('reminders-switch'),
              title: 'Remind me',
              subtitle: s.reminders
                  ? 'Each thing sets its own on its page.'
                  : 'Off for everything. Today still shows what is due.',
              value: s.reminders,
              onChanged: (v) => c.saveSettings(s.copyWith(reminders: v)),
            ),
          ),
          if (s.reminders) ...[
            const SizedBox(height: Space.x16),
            _card(
              'With no set time',
              'When to remind you of something you can do any time.',
              SettingChips<String>(
                keyPrefix: 'remind',
                values: const ['08:00', '09:00', '12:00', '18:00'],
                selected: s.defaultReminderTime,
                sort: true,
                label: (v) => slotLabel(v, h24: s.clock24),
                onSelect: (v) =>
                    c.saveSettings(s.copyWith(defaultReminderTime: v)),
              ),
            ),
            _card(
              'Put off for',
              'How long a reminder you put off stays away.',
              SettingChips<num>(
                keyPrefix: 'snooze',
                values: const [15, 30, 60, 120],
                selected: s.snoozeMinutes,
                sort: true,
                label: (m) => snoozeLabel(m.toInt()).replaceFirst('In ', ''),
                onSelect: (m) =>
                    c.saveSettings(s.copyWith(snoozeMinutes: m.toInt())),
              ),
            ),
            // Phone settings that hold reminders back (tech spec 8).
            if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
              TendButton(
                key: const ValueKey('reminder-checklist'),
                line: UiIcon.tick,
                label: 'Make sure they arrive',
                tone: TendButtonTone.quiet,
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const ReminderChecklistScreen(),
                    ),
                  );
                },
              ),
          ],
        ],
      ),
    );
  }
}

/// The settings most people never need.
class MoreSettingsScreen extends StatelessWidget {
  const MoreSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final t = context.type;
    final s = c.settings;
    return Scaffold(
      appBar: const PageBar(title: 'More settings'),
      body: ListView(
        padding: _pagePadding,
        children: [
          Text(
            'Most people never need these. Changes apply from now on; '
            'past days keep how they were judged.',
            style: t.subhead,
          ),
          const SizedBox(height: Space.x16),
          _card(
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
                  SettingChips<String>(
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
            padding: const EdgeInsets.only(bottom: Space.x16),
            child: TendCard(
              child: SwitchRow(
                switchKey: const ValueKey('clock24-switch'),
                title: '24-hour clock',
                subtitle:
                    'Times show as ${slotLabel('20:30', h24: s.clock24)}.',
                value: s.clock24,
                onChanged: (v) => c.saveSettings(s.copyWith(clock24: v)),
              ),
            ),
          ),
          _card(
            'One-off things show up',
            'How early a “just once” thing appears on Today before its '
                'date.',
            SettingChips<num>(
              keyPrefix: 'lead',
              values: const [0, 3, 7],
              selected: s.oneOffLeadDays,
              sort: true,
              label: (d) => daysBeforeWord(d.toInt()),
              onSelect: (d) =>
                  c.saveSettings(s.copyWith(oneOffLeadDays: d.toInt())),
            ),
          ),
          _card(
            'Chores show as due soon',
            'How early a chore like “every 3 months” is flagged before its '
                'date.',
            SettingChips<num>(
              keyPrefix: 'duesoon',
              values: const [3, 7, 14],
              selected: s.dueSoonDays,
              sort: true,
              label: (d) => daysBeforeWord(d.toInt()),
              onSelect: (d) =>
                  c.saveSettings(s.copyWith(dueSoonDays: d.toInt())),
            ),
          ),
          _card(
            'Offer to go up',
            'After this many in a row, the page of something with an amount '
                'can offer a little more. For something weekly it’s '
                '${s.suggestRaiseAfterWeekly} in a row. Nothing changes '
                'unless you say so.',
            SettingChips<num>(
              keyPrefix: 'raise',
              values: const [0, 14, 21, 30],
              selected: s.suggestRaiseAfter,
              sort: true,
              label: (n) => n == 0 ? 'Never' : '$n in a row',
              onSelect: (n) =>
                  c.saveSettings(s.copyWith(suggestRaiseAfter: n.toInt())),
            ),
          ),
          _card(
            'Offer to make it easier',
            'When an amount often falls short, its page can offer what '
                'usually gets done instead. Nothing changes unless you say '
                'so.',
            SettingChips<num>(
              keyPrefix: 'easier',
              values: const [0, UserSettings.defaultSuggestShrinkAfter],
              selected: s.suggestShrinkAfter,
              sort: true,
              label: (n) =>
                  n == 0 ? 'Never' : 'After $n of ${UserSettings.shrinkWithin}',
              onSelect: (n) =>
                  c.saveSettings(s.copyWith(suggestShrinkAfter: n.toInt())),
            ),
          ),
          _card(
            'Undo stays for',
            'How long a message with Undo stays. A tick on Today can always '
                'be taken back.',
            SettingChips<num>(
              keyPrefix: 'undo',
              values: const [5, 10, 20],
              selected: s.undoSeconds,
              sort: true,
              label: (n) => '$n seconds',
              onSelect: (n) =>
                  c.saveSettings(s.copyWith(undoSeconds: n.toInt())),
            ),
          ),
        ],
      ),
    );
  }
}
