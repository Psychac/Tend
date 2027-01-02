import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../../state/item_draft.dart';
import '../../words/words.dart';
import '../kit/kit.dart';
import '../kit/tokens.dart';
import '../scope.dart';
import 'setup_panels.dart';
import 'time_fields.dart';

/// "Remind you when?" (UX spec 3.5 and 4): how long before, at what time for
/// something any time, and whether it asks again. A limit or something to
/// stop has only a time (RM7).
class RemindPanel extends StatefulWidget {
  const RemindPanel({super.key, required this.draft});
  final ItemDraft draft;

  @override
  State<RemindPanel> createState() => _RemindPanelState();
}

enum _Unit {
  min(1),
  hours(60),
  days(1440);

  const _Unit(this.minutes);
  final int minutes;
}

class _RemindPanelState extends State<RemindPanel> {
  ItemDraft get d => widget.draft;

  /// Whether "Other…" and "Keep asking" are open, whatever their numbers.
  late bool _other = d.shownReminder.minutesBefore != null;
  late bool _keep = switch (d.shownReminder.repeat) {
    null || _hourLater => false,
    _ => true,
  };
  late _Unit _unit = switch (d.shownReminder.minutesBefore) {
    final n? when n % 1440 == 0 => _Unit.days,
    final n? when n % 60 == 0 => _Unit.hours,
    _ => _Unit.min,
  };

  static const _hourLater = ReminderRepeat(everyMinutes: 60, times: 1);

  ReminderChoice get r => d.shownReminder;

  void _choose(ReminderChoice choice) => d.edit((d) => d.reminder = choice);

  void _lead(String key) {
    setState(() => _other = key == 'other');
    final on = r.copyWith(on: true);
    switch (key) {
      case 'none':
        _choose(ReminderChoice.off);
      case 'other':
        _choose(on.copyWith(minutesBefore: () => r.minutesBefore ?? 30));
      case 'dayBefore':
        // At the default time: one of its own would be on the day.
        _choose(ReminderChoice(lead: ReminderLead.dayBefore, repeat: r.repeat));
      default:
        _choose(on.copyWith(lead: ReminderLead.values.byName(key)));
    }
  }

  void _repeat(String key) {
    setState(() => _keep = key == 'keep');
    _choose(
      r.copyWith(
        repeat: () => switch (key) {
          'once' => null,
          'hour' => _hourLater,
          _ => const ReminderRepeat(everyMinutes: 30, times: 3),
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final t = context.type;
    final anytime = d.shownSlots.isEmpty;
    final watched = d.isAvoided;
    final defaultTime = c.settings.defaultReminderTime;
    final repeat = r.repeat;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ChoiceChips<String>(
          keyPrefix: 'lead',
          choices: [
            ('none', 'None', 'none'),
            (
              'atTheTime',
              watched
                  ? 'Once a day'
                  : anytime
                  ? 'On the day'
                  : 'When it’s time',
              'atTheTime',
            ),
            // With no time of day there is nothing to be a while before.
            if (!watched && !anytime) ...[
              ('quarterBefore', '15 min before', 'quarterBefore'),
              ('hourBefore', '1 hour before', 'hourBefore'),
            ],
            if (!watched) ('dayBefore', 'The day before', 'dayBefore'),
            if (!watched && !anytime) ('other', 'Other…', 'other'),
          ],
          selected: !r.on
              ? 'none'
              : _other || r.minutesBefore != null
              ? 'other'
              : anytime && r.lead != ReminderLead.dayBefore
              ? 'atTheTime'
              : r.lead.name,
          onPick: _lead,
        ),
        if (r.on) ...[
          if (r.minutesBefore case final n? when !anytime) ...[
            const SizedBox(height: Space.x16),
            NumberBox(
              keyPrefix: 'before',
              label: 'How long before',
              value: n / _unit.minutes,
              after: '${_unit.name} before',
              onChanged: (v) => _choose(
                r.copyWith(minutesBefore: () => v.round() * _unit.minutes),
              ),
            ),
            const SizedBox(height: Space.x12),
            ChoiceChips<_Unit>(
              keyPrefix: 'before',
              choices: [for (final u in _Unit.values) (u.name, u.name, u)],
              selected: _unit.name,
              onPick: (u) {
                final count = (n / _unit.minutes).round();
                setState(() => _unit = u);
                _choose(r.copyWith(minutesBefore: () => count * u.minutes));
              },
            ),
          ],
          if (watched || (anytime && r.lead != ReminderLead.dayBefore)) ...[
            const PanelLabel('At what time?'),
            ClockFields(
              keyPrefix: 'remind-at',
              times: [r.time ?? defaultTime],
              removable: false,
              onChanged: (times) {
                if (times.isNotEmpty) _choose(r.copyWith(time: times.first));
              },
            ),
          ],
          if (!watched) ...[
            const PanelLabel('If I don’t do it'),
            ChoiceChips<String>(
              keyPrefix: 'repeat',
              choices: const [
                ('once', 'Just once', 'once'),
                ('hour', 'Again in 1 hour', 'hour'),
                ('keep', 'Keep asking', 'keep'),
              ],
              selected: repeat == null
                  ? 'once'
                  : _keep || repeat != _hourLater
                  ? 'keep'
                  : 'hour',
              onPick: _repeat,
            ),
            if (repeat != null && (_keep || repeat != _hourLater)) ...[
              const SizedBox(height: Space.x16),
              NumberBox(
                keyPrefix: 'again',
                label: 'Minutes between',
                value: repeat.everyMinutes,
                before: 'Every',
                after: 'min',
                min: 5,
                step: 5,
                onChanged: (v) => _choose(
                  r.copyWith(
                    repeat: () => ReminderRepeat(
                      everyMinutes: v.round(),
                      times: repeat.times,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: Space.x8),
              NumberBox(
                keyPrefix: 'again-times',
                label: 'How many more times',
                value: repeat.times,
                max: 20,
                after: repeat.times == 1 ? 'more time' : 'more times',
                onChanged: (v) => _choose(
                  r.copyWith(
                    repeat: () => ReminderRepeat(
                      everyMinutes: repeat.everyMinutes,
                      times: v.round(),
                    ),
                  ),
                ),
              ),
            ],
          ],
          if (!c.settings.reminders) ...[
            const SizedBox(height: Space.x12),
            Text(
              'Reminders are off in Settings, so none will come until they '
              'are on again.',
              style: t.subhead,
            ),
          ],
          if (_preview(c.settings) case final line?)
            ReminderPreview(
              name: d.name,
              line: line,
              // As the notification will word it: reminders made here take
              // the snooze setting (QS93).
              snooze: watched
                  ? null
                  : snoozeLabel(snoozeMinutesFor(null, c.settings)),
            ),
          if (watched) ...[
            const SizedBox(height: Space.x12),
            Text(
              'The name shows on your lock screen, where others may see it. '
              'You can give it another name.',
              key: const ValueKey('lock-screen-note'),
              style: t.subhead,
            ),
          ],
        ],
      ],
    );
  }

  /// The line the notification would have under the name.
  String? _preview(UserSettings settings) {
    if (d.kind == HabitKind.stop) {
      final days = d.startedOn?.daysUntil(d.today) ?? 0;
      return watchedLine(StatusSinceSlip(days > 0 ? days : 1));
    }
    if (d.kind == HabitKind.limit) {
      return watchedLine(
        StatusLimit(
          d.target == 0 ? 1 : d.target,
          period: d.limitPer,
          unit: d.tracks.first.measurement.unit,
        ),
      );
    }
    if (!d.hasSchedule) return null;
    final slots = d.shownSlots;
    return r.lead == ReminderLead.dayBefore
        ? reminderLine(d.schedule)
        : reminderLine(
            d.schedule,
            clock: slots.isEmpty
                ? r.time ?? settings.defaultReminderTime
                : slotClock(slots.first, settings),
          );
  }
}

/// "It will look like this": a reminder as the phone will show it, with its
/// Done and [snooze] buttons, or none when it only says how something stands
/// (RM7).
class ReminderPreview extends StatelessWidget {
  const ReminderPreview({
    super.key,
    required this.name,
    required this.line,
    this.snooze,
  });

  /// The item's name; a placeholder shows if it is not typed yet.
  final String name;
  final String line;
  final String? snooze;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final colors = context.colors;
    final button = t.callout.copyWith(color: colors.accentText);
    return Padding(
      padding: const EdgeInsets.only(top: Space.group),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('It will look like this', style: t.subhead),
          const SizedBox(height: Space.x8),
          Container(
            key: const ValueKey('reminder-preview'),
            padding: const EdgeInsets.all(Space.x16),
            decoration: BoxDecoration(
              color: colors.card,
              borderRadius: Corner.radius(Corner.lg),
              border: Border.all(color: colors.hairline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      margin: const EdgeInsets.only(
                        top: Space.x4,
                        right: Space.x12,
                      ),
                      decoration: BoxDecoration(
                        color: colors.accent,
                        shape: BoxShape.circle,
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name.trim().isEmpty
                                ? 'Your new thing'
                                : name.trim(),
                            style: t.headline,
                          ),
                          Text(line, style: t.subhead),
                        ],
                      ),
                    ),
                  ],
                ),
                if (snooze case final snooze?) ...[
                  const SizedBox(height: Space.x12),
                  Padding(
                    padding: const EdgeInsets.only(left: Space.x24),
                    child: Wrap(
                      spacing: Space.x24,
                      children: [
                        Text('Done', style: button),
                        Text(
                          snooze,
                          key: const ValueKey('preview-snooze'),
                          style: button,
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
