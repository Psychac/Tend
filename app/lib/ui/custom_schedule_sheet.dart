import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import 'tokens.dart';
import 'widgets.dart';

enum _Mode { repeat, days, times, log }

/// The advanced schedule editor. Opened from "Custom".
Future<Schedule?> showCustomSchedule(
  BuildContext context, {
  required Schedule initial,
  required LocalDate today,
}) => showModalBottomSheet<Schedule>(
  context: context,
  isScrollControlled: true,
  builder: (_) => _Sheet(initial: initial, today: today),
);

class _Sheet extends StatefulWidget {
  const _Sheet({required this.initial, required this.today});
  final Schedule initial;
  final LocalDate today;

  @override
  State<_Sheet> createState() => _SheetState();
}

class _SheetState extends State<_Sheet> {
  _Mode _mode = _Mode.repeat;
  int _every = 1;
  IntervalUnit _unit = IntervalUnit.week;
  CountFrom _from = CountFrom.fixed;
  Set<int> _days = {1};
  int _times = 3;
  Period _period = Period.week;

  @override
  void initState() {
    super.initState();
    switch (widget.initial) {
      case IntervalSchedule s:
        _mode = _Mode.repeat;
        _every = s.every;
        _unit = s.unit;
        _from = s.countFrom;
      case WeekdaysSchedule s:
        _mode = _Mode.days;
        _days = {...s.days};
      case PerPeriodSchedule s:
        _mode = _Mode.times;
        _times = s.times;
        _period = s.period;
      case NoSchedule():
        _mode = _Mode.log;
    }
  }

  Schedule get _schedule => switch (_mode) {
    _Mode.repeat => IntervalSchedule(
      every: _every,
      unit: _unit,
      countFrom: _from,
      start: widget.today,
    ),
    _Mode.days => WeekdaysSchedule(_days.isEmpty ? {widget.today.weekday0} : _days),
    _Mode.times => PerPeriodSchedule(times: _times, period: _period),
    _Mode.log => const NoSchedule(),
  };

  Widget _stepper(int value, void Function(int) set, {int min = 1, int max = 99}) {
    final c = context.colors;
    Widget button(IconData icon, String label, bool enabled, VoidCallback onTap) => Opacity(
      opacity: enabled ? 1 : 0.4,
      child: DecoratedBox(
        decoration: ShapeDecoration(color: c.surface, shape: Corner.shape(Corner.sm)),
        child: TendIconButton(icon: icon, label: label, color: c.ink, onTap: enabled ? onTap : null),
      ),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        button(Icons.remove, 'Less', value > min, () {
          HapticFeedback.selectionClick();
          setState(() => set(value - 1));
        }),
        SizedBox(
          width: 56,
          child: Text('$value', textAlign: TextAlign.center, style: context.type.numeral),
        ),
        button(Icons.add, 'More', value < max, () {
          HapticFeedback.selectionClick();
          setState(() => set(value + 1));
        }),
      ],
    );
  }

  Widget _chips<T>({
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
          label: label(v),
          selected: v == selected,
          onTap: () {
            HapticFeedback.selectionClick();
            setState(() => onSelect(v));
          },
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final schedule = _schedule;
    final draft = Item(
      id: 'draft',
      name: '',
      schedule: schedule,
      timezone: 'UTC',
      createdBy: '',
      createdAt: DateTime.utc(widget.today.year, widget.today.month, widget.today.day, 12),
    );
    final dates = nextDates(draft, facts: const [], today: widget.today, count: 5);

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          Space.margin,
          0,
          Space.margin,
          Space.x16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _chips<_Mode>(
                values: _Mode.values,
                selected: _mode,
                label: (m) => switch (m) {
                  _Mode.repeat => 'Every…',
                  _Mode.days => 'On days',
                  _Mode.times => 'Times',
                  _Mode.log => 'Just log',
                },
                onSelect: (m) => _mode = m,
              ),
              const SizedBox(height: Space.x24),
              if (_mode == _Mode.repeat) ...[
                Row(
                  children: [
                    Text('Every', style: t.body),
                    const SizedBox(width: Space.x12),
                    _stepper(_every, (v) => _every = v),
                  ],
                ),
                const SizedBox(height: Space.x16),
                _chips<IntervalUnit>(
                  values: IntervalUnit.values,
                  selected: _unit,
                  label: (u) => '${u.name}${_every == 1 ? '' : 's'}',
                  onSelect: (u) => _unit = u,
                ),
                const SizedBox(height: Space.x16),
                _chips<CountFrom>(
                  values: CountFrom.values,
                  selected: _from,
                  label: (f) => f == CountFrom.fixed ? 'On fixed dates' : 'From when I last did it',
                  onSelect: (f) => _from = f,
                ),
              ],
              if (_mode == _Mode.days)
                Wrap(
                  spacing: Space.x8,
                  runSpacing: Space.x4,
                  children: [
                    for (final d in const [1, 2, 3, 4, 5, 6, 0])
                      TendChip(
                        label: const ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'][d],
                        selected: _days.contains(d),
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() => _days.contains(d) ? _days.remove(d) : _days.add(d));
                        },
                      ),
                  ],
                ),
              if (_mode == _Mode.times) ...[
                Row(
                  children: [
                    _stepper(_times, (v) => _times = v, max: 31),
                    const SizedBox(width: Space.x12),
                    Text('times a', style: t.body),
                  ],
                ),
                const SizedBox(height: Space.x16),
                _chips<Period>(
                  values: Period.values,
                  selected: _period,
                  label: (p) => p.name,
                  onSelect: (p) => _period = p,
                ),
              ],
              if (_mode == _Mode.log)
                Text('Log it whenever it happens. It is never due and never missed.', style: t.subhead),
              const SizedBox(height: Space.x24),
              Text(scheduleSentence(schedule), style: t.title3),
              if (dates.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: Space.x4),
                  child: Text(
                    'Next: ${dates.map((d) => formatDate(d, widget.today)).join(', ')}',
                    style: t.subhead,
                  ),
                ),
              const SizedBox(height: Space.x24),
              TendButton(
                key: const ValueKey('use-schedule'),
                label: 'Use this',
                onPressed: () => Navigator.pop(context, schedule),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
