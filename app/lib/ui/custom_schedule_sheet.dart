import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

enum _Mode { repeat, days, times, log }

/// The advanced schedule editor. Opened from "Custom".
Future<Schedule?> showCustomSchedule(
  BuildContext context, {
  required Schedule initial,
  required LocalDate today,
}) => showModalBottomSheet<Schedule>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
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

  Widget _stepper(int value, void Function(int) set, {int min = 1, int max = 99}) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      IconButton.outlined(
        tooltip: 'Less',
        icon: const Icon(Icons.remove),
        onPressed: value > min ? () => setState(() => set(value - 1)) : null,
      ),
      SizedBox(
        width: 44,
        child: Text('$value', textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
      ),
      IconButton.outlined(
        tooltip: 'More',
        icon: const Icon(Icons.add),
        onPressed: value < max ? () => setState(() => set(value + 1)) : null,
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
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
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              SegmentedButton<_Mode>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: _Mode.repeat, label: Text('Every…')),
                  ButtonSegment(value: _Mode.days, label: Text('On days')),
                  ButtonSegment(value: _Mode.times, label: Text('Times')),
                  ButtonSegment(value: _Mode.log, label: Text('Just log')),
                ],
                selected: {_mode},
                onSelectionChanged: (s) => setState(() => _mode = s.first),
              ),
              const SizedBox(height: 20),
              if (_mode == _Mode.repeat) ...[
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  children: [
                    const Text('Every'),
                    _stepper(_every, (v) => _every = v),
                    DropdownButton<IntervalUnit>(
                      value: _unit,
                      onChanged: (u) => setState(() => _unit = u!),
                      items: [
                        for (final u in IntervalUnit.values)
                          DropdownMenuItem(
                            value: u,
                            child: Text('${u.name}${_every == 1 ? '' : 's'}'),
                          ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                SegmentedButton<CountFrom>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: CountFrom.fixed, label: Text('On fixed dates')),
                    ButtonSegment(
                      value: CountFrom.lastDone,
                      label: Text('From when I last did it'),
                    ),
                  ],
                  selected: {_from},
                  onSelectionChanged: (s) => setState(() => _from = s.first),
                ),
              ],
              if (_mode == _Mode.days)
                Wrap(
                  spacing: 8,
                  children: [
                    for (final d in const [1, 2, 3, 4, 5, 6, 0])
                      FilterChip(
                        label: Text(const ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'][d]),
                        selected: _days.contains(d),
                        onSelected: (on) => setState(() {
                          on ? _days.add(d) : _days.remove(d);
                        }),
                      ),
                  ],
                ),
              if (_mode == _Mode.times)
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  children: [
                    _stepper(_times, (v) => _times = v, max: 31),
                    const Text('times a'),
                    SegmentedButton<Period>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: Period.week, label: Text('week')),
                        ButtonSegment(value: Period.month, label: Text('month')),
                      ],
                      selected: {_period},
                      onSelectionChanged: (s) => setState(() => _period = s.first),
                    ),
                  ],
                ),
              if (_mode == _Mode.log)
                const Text('Log it whenever it happens. It is never due and never missed.'),
              const SizedBox(height: 20),
              Text(scheduleSentence(schedule), style: text.titleMedium),
              if (dates.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'Next: ${dates.map((d) => formatDate(d, widget.today)).join(', ')}',
                    style: text.bodyMedium,
                  ),
                ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  key: const ValueKey('use-schedule'),
                  onPressed: () => Navigator.pop(context, schedule),
                  child: const Text('Use this'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
