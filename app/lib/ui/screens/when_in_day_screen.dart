import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../../words/words.dart';
import '../kit/kit.dart';
import '../kit/primitives.dart';
import '../kit/tokens.dart';
import '../scope.dart';

/// What the When in the day screen hands back: the times of day and the
/// reminder for them.
class WhenInDay {
  const WhenInDay(this.slots, this.reminder);
  final List<String> slots;
  final ReminderChoice reminder;
}

/// When in the day, and the reminder (UX spec 3.5, AddTime.dc.html). Parts
/// of the day can be chosen together when [many] (daily and weekday
/// schedules); specific times replace them, each moved in 15-minute steps.
/// Returns null if the person backs out.
class WhenInDayScreen extends StatefulWidget {
  const WhenInDayScreen({
    super.key,
    required this.slots,
    required this.reminder,
    required this.rule,
    required this.many,
    this.name = '',
  });

  final List<String> slots;
  final ReminderChoice reminder;

  /// The schedule, for the preview line.
  final ScheduleRule rule;
  final bool many;

  /// The item's name, for the preview; a placeholder if not typed yet.
  final String name;

  @override
  State<WhenInDayScreen> createState() => _WhenInDayScreenState();
}

const _partSubs = {
  'morning': 'Before 12',
  'afternoon': '12 to 5',
  'evening': 'After 5',
};

const _leadLabels = {
  ReminderLead.atTheTime: 'At the time',
  ReminderLead.quarterBefore: '15 min before',
  ReminderLead.hourBefore: '1 hour before',
  ReminderLead.dayBefore: 'The day before',
};

const _again1h = ReminderRepeat(everyMinutes: 60, times: 1);
const _every30x3 = ReminderRepeat(everyMinutes: 30, times: 3);
const _repeats = <(String, ReminderRepeat?)>[
  ('Just once', null),
  ('Again in 1 hour', _again1h),
  ('Every 30 min, 3 times', _every30x3),
];

class _WhenInDayScreenState extends State<WhenInDayScreen> {
  /// Where day parts fall among specific times.
  UserSettings get _settings => TendScope.read(context).settings;

  late List<String> _slots = normalizeSlots(widget.slots, _settings);
  late ReminderChoice _reminder = widget.reminder;

  /// Whether the person has touched the switch; until then it follows the
  /// times (on with a time, off for anytime), as a new item's would.
  late bool _touched = widget.reminder.on || widget.slots.isNotEmpty;

  List<String> get _times => _slots.where(isTimeSlot).toList();
  bool get _anytime => _slots.isEmpty;

  void _set(VoidCallback change) {
    HapticFeedback.selectionClick();
    setState(() {
      change();
      if (!_touched) _reminder = _reminder.copyWith(on: !_anytime);
    });
  }

  void _pickPart(String? part) => _set(() {
    if (part == null) {
      _slots = const [];
      return;
    }
    // Specific times replace parts of the day, and the other way round.
    final parts = _slots.where(isDayPart).toList();
    if (parts.contains(part)) {
      parts.remove(part);
    } else if (widget.many) {
      parts.add(part);
    } else {
      parts
        ..clear()
        ..add(part);
    }
    _slots = normalizeSlots(parts, _settings);
  });

  /// Asks for a time on the clock, starting at [from].
  Future<String?> _pickTime(String from, {String help = 'Remind me at'}) async {
    final picked = await showTimePicker(
      context: context,
      helpText: help,
      initialTime: TimeOfDay(
        hour: _minutes(from) ~/ 60,
        minute: _minutes(from) % 60,
      ),
    );
    if (picked == null) return null;
    return _clock(picked.hour * 60 + picked.minute);
  }

  /// Picks a new time on the clock and adds it (or, when only one time is
  /// allowed, makes it the time).
  Future<void> _addTime() async {
    final times = _times;
    final picked = await _pickTime(times.isEmpty ? '08:00' : '20:30');
    if (picked == null || !mounted) return;
    _set(() {
      _slots = normalizeSlots(
        widget.many ? [...times, picked] : [picked],
        _settings,
      );
    });
  }

  /// Picks a different time on the clock for [time].
  Future<void> _changeTime(String time) async {
    final picked = await _pickTime(time);
    if (picked == null || !mounted) return;
    _set(() {
      _slots = normalizeSlots([
        for (final t in _times)
          if (t != time) t,
        picked,
      ], _settings);
    });
  }

  void _moveTime(String time, int minutes) => _set(() {
    final m = (_minutes(time) + minutes) % (24 * 60);
    final moved = _clock(m < 0 ? m + 24 * 60 : m);
    _slots = normalizeSlots([
      for (final t in _times)
        if (t != time) t,
      moved,
    ], _settings);
  });

  void _removeTime(String time) => _set(() {
    _slots = [
      for (final t in _times)
        if (t != time) t,
    ];
  });

  static int _minutes(String clock) =>
      int.parse(clock.substring(0, 2)) * 60 + int.parse(clock.substring(3));

  static String _clock(int m) =>
      '${(m ~/ 60).toString().padLeft(2, '0')}:'
      '${(m % 60).toString().padLeft(2, '0')}';

  String _lower(String s) =>
      s.isEmpty ? s : s[0].toLowerCase() + s.substring(1);

  String get _names => _lower(slotsSentence(_slots, h24: context.clock24));

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final colors = context.colors;
    final c = TendScope.of(context);
    final defaultTime = c.settings.defaultReminderTime;
    final remindersOff = !c.settings.reminders;

    final schedule = Schedule(widget.rule, slots: _slots);
    final previewClock = _anytime
        ? defaultTime
        : slotClock(_slots.first, c.settings);
    final previewLine = _reminder.lead == ReminderLead.dayBefore
        ? reminderLine(schedule)
        : reminderLine(schedule, clock: previewClock);
    final remindSub = !_reminder.on
        ? 'Off. It still shows on Today.'
        : _anytime
        ? 'At ${slotLabel(defaultTime, h24: context.clock24)} (your default in Settings)'
        : 'For $_names';

    Widget section(String title, Widget body, {Widget? trailing}) => Padding(
      padding: const EdgeInsets.only(top: Space.group),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(title, style: t.headline),
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: Space.x12),
          body,
        ],
      ),
    );

    Widget partCard(String? part) {
      final on = part == null ? _anytime : _slots.contains(part);
      return Expanded(
        child: Semantics(
          button: true,
          selected: on,
          child: Pressable(
            key: ValueKey('part-${part ?? 'anytime'}'),
            onTap: () => _pickPart(part),
            child: AnimatedContainer(
              duration: Fade.state,
              padding: const EdgeInsets.all(Space.x16),
              decoration: BoxDecoration(
                color: colors.card,
                borderRadius: Corner.radius(Corner.lg),
                border: Border.all(
                  color: on ? colors.ink : colors.card,
                  width: 2,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    part == null
                        ? 'Anytime'
                        : slotLabel(part, h24: context.clock24),
                    style: t.callout,
                  ),
                  const SizedBox(height: Space.x2),
                  Text(
                    part == null ? 'No set time' : _partSubs[part]!,
                    style: t.subhead,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    Widget roundButton(
      String key,
      String label,
      VoidCallback onTap,
    ) => Pressable(
      key: ValueKey(key),
      semanticLabel: label,
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: colors.field, shape: BoxShape.circle),
        child: ExcludeSemantics(
          child: Text(key.startsWith('earlier') ? '−' : '+', style: t.title3),
        ),
      ),
    );

    Widget timeRow(String time) => Padding(
      padding: const EdgeInsets.only(bottom: Space.x8),
      child: TendCard(
        padding: const EdgeInsets.symmetric(
          horizontal: Space.x12,
          vertical: Space.x8,
        ),
        child: Row(
          children: [
            roundButton('earlier-$time', 'Earlier', () => _moveTime(time, -15)),
            Expanded(
              child: Semantics(
                button: true,
                hint: 'Change the time',
                child: Pressable(
                  key: ValueKey('time-$time'),
                  pressedScale: 1,
                  dim: 0.5,
                  onTap: () => _changeTime(time),
                  child: Center(
                    child: Text(
                      slotLabel(time, h24: context.clock24),
                      textAlign: TextAlign.center,
                      style: t.title3.copyWith(
                        decoration: TextDecoration.underline,
                        decorationStyle: TextDecorationStyle.dotted,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            roundButton('later-$time', 'Later', () => _moveTime(time, 15)),
            const SizedBox(width: Space.x4),
            IconButton(
              key: ValueKey('remove-$time'),
              tooltip: 'Remove this time',
              onPressed: () => _removeTime(time),
              icon: LineIcon.ui(
                UiIcon.close,
                size: 18,
                color: colors.inkSecondary,
                strokeWidth: 2.4,
              ),
            ),
          ],
        ),
      ),
    );

    Widget chips<T>(
      String keyPrefix,
      List<(String, T)> options,
      T selected,
      void Function(T) onPick,
    ) => Wrap(
      spacing: Space.x8,
      runSpacing: Space.x8,
      children: [
        for (final (i, (label, value)) in options.indexed)
          TendChip(
            key: ValueKey('$keyPrefix-$i'),
            label: label,
            selected: value == selected,
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => onPick(value));
            },
          ),
      ],
    );

    final remindCard = TendCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(Space.x16),
            child: MergeSemantics(
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Remind me', style: t.headline),
                        const SizedBox(height: Space.x2),
                        Text(remindSub, style: t.subhead),
                      ],
                    ),
                  ),
                  const SizedBox(width: Space.x12),
                  Switch(
                    key: const ValueKey('remind-switch'),
                    value: _reminder.on,
                    onChanged: (v) {
                      HapticFeedback.selectionClick();
                      setState(() {
                        _touched = true;
                        _reminder = _reminder.copyWith(on: v);
                      });
                    },
                  ),
                ],
              ),
            ),
          ),
          if (_reminder.on) ...[
            Divider(height: 1, color: colors.hairline),
            Padding(
              padding: const EdgeInsets.all(Space.x16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('When', style: t.subhead),
                  const SizedBox(height: Space.x8),
                  chips<ReminderLead>(
                    'lead',
                    [for (final l in ReminderLead.values) (_leadLabels[l]!, l)],
                    _reminder.lead,
                    (l) => _reminder = _reminder.copyWith(lead: l),
                  ),
                  const SizedBox(height: Space.x16),
                  Text("If I don't do it", style: t.subhead),
                  const SizedBox(height: Space.x8),
                  chips<ReminderRepeat?>(
                    'repeat',
                    _repeats,
                    _reminder.repeat,
                    (r) => _reminder = _reminder.copyWith(repeat: () => r),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );

    final preview = Padding(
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
                            widget.name.trim().isEmpty
                                ? 'Your new thing'
                                : widget.name.trim(),
                            style: t.headline,
                          ),
                          Text(previewLine, style: t.subhead),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Space.x12),
                Row(
                  children: [
                    const SizedBox(width: Space.x24),
                    Text(
                      'Done',
                      style: t.callout.copyWith(color: colors.accentText),
                    ),
                    const SizedBox(width: Space.x24),
                    Text(
                      'In 1 hour',
                      style: t.callout.copyWith(color: colors.accentText),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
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
        title: Text('When in the day?', style: t.headline),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          Space.margin,
          Space.x8,
          Space.margin,
          Space.x40,
        ),
        children: [
          Text(
            widget.many
                ? 'Pick one, or more for things you do twice a day'
                : 'Pick one. Several a day works for daily and weekday '
                      'things.',
            style: t.subhead,
          ),
          const SizedBox(height: Space.x12),
          Row(
            children: [
              partCard(null),
              const SizedBox(width: Space.x8),
              partCard('morning'),
            ],
          ),
          const SizedBox(height: Space.x8),
          Row(
            children: [
              partCard('afternoon'),
              const SizedBox(width: Space.x8),
              partCard('evening'),
            ],
          ),
          section(
            'Specific times',
            _times.isEmpty
                ? Text(
                    'None. A specific time replaces the part of day.',
                    style: t.subhead,
                  )
                : Column(children: [for (final x in _times) timeRow(x)]),
            trailing: TextButton(
              key: const ValueKey('add-time'),
              onPressed: _addTime,
              child: const Text('+ Add a time'),
            ),
          ),
          const SizedBox(height: Space.group),
          remindCard,
          if (remindersOff && _reminder.on)
            Padding(
              padding: const EdgeInsets.only(top: Space.x8),
              child: Text(
                'Reminders are off in Settings, so none will come until '
                'they are on again.',
                style: t.subhead,
              ),
            ),
          if (_reminder.on) preview,
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            Space.margin,
            Space.x16,
            Space.margin,
            Space.x12,
          ),
          child: TendButton(
            key: const ValueKey('use-time'),
            label: _anytime ? 'Use anytime' : 'Use $_names',
            tone: TendButtonTone.ink,
            onPressed: () => Navigator.of(context).pop(
              WhenInDay(_slots, _reminder.on ? _reminder : ReminderChoice.off),
            ),
          ),
        ),
      ),
    );
  }
}
