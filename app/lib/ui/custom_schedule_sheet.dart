import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import 'scope.dart';
import 'tokens.dart';
import 'widgets.dart';

/// What the person picks under "When": a rule, and for "N times a week" the N,
/// which lives in the item's target rather than its schedule (spec S2).
class When {
  const When(this.rule, {this.times});
  final ScheduleRule rule;
  final int? times;

  /// Plain words for the pick: "Every week on Tuesday", "3 times a week".
  String get sentence {
    final r = rule;
    if (r is PeriodQuota && times != null) return quotaSentence(r.period, times!);
    return scheduleSentence(Schedule(r));
  }

  bool get isQuota => rule is PeriodQuota;
}

enum _Mode { repeat, days, times, log }

/// The advanced schedule editor. Opened from "Custom".
Future<When?> showCustomSchedule(
  BuildContext context, {
  required When initial,
  required LocalDate today,
}) => showModalBottomSheet<When>(
  context: context,
  isScrollControlled: true,
  builder: (_) => _Sheet(initial: initial, today: today),
);

class _Sheet extends StatefulWidget {
  const _Sheet({required this.initial, required this.today});
  final When initial;
  final LocalDate today;

  @override
  State<_Sheet> createState() => _SheetState();
}

class _SheetState extends State<_Sheet> {
  _Mode _mode = _Mode.repeat;
  int _every = 1;
  EveryUnit _unit = EveryUnit.week;
  bool _fromLastDone = false;
  Set<int> _days = {DateTime.monday};
  int _times = 3;
  QuotaPeriod _period = QuotaPeriod.week;

  /// The item's own "every N" schedule, kept with its start date when N and
  /// the unit are unchanged, so opening Custom and pressing Use this does not
  /// move the dates or add a version (F17).
  Every? get _keptEvery {
    final r = widget.initial.rule;
    return r is Every && r.n == _every && r.unit == _unit ? r : null;
  }

  @override
  void initState() {
    super.initState();
    final w = widget.initial;
    switch (w.rule) {
      case Every r:
        _mode = _Mode.repeat;
        _every = r.n;
        _unit = r.unit;
      case AfterCompletion r:
        _mode = _Mode.repeat;
        _every = r.n;
        _unit = r.unit;
        _fromLastDone = true;
      case Weekdays r:
        _mode = _Mode.days;
        _days = {...r.days};
      case PeriodQuota r:
        _mode = _Mode.times;
        _times = w.times ?? 3;
        _period = r.period;
      case AsNeeded():
        _mode = _Mode.log;
      default:
        // Kinds the editor does not offer yet keep their own sentence; the
        // person can start from a repeat.
        _mode = _Mode.repeat;
    }
  }

  When get _when => switch (_mode) {
    _Mode.repeat =>
      _fromLastDone
          ? When(AfterCompletion(_every, _unit))
          : When(_keptEvery ?? Every(_every, _unit, widget.today)),
    _Mode.days => When(
      Weekdays(_days.isEmpty ? {widget.today.isoWeekday} : _days),
    ),
    _Mode.times => When(PeriodQuota(_period), times: _times),
    _Mode.log => const When(AsNeeded()),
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
    final c = TendScope.of(context);
    final when = _when;
    final dates = when.isQuota
        ? const <LocalDate>[]
        : c.previewDates(Schedule(when.rule), count: 5);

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
                _chips<EveryUnit>(
                  values: EveryUnit.values,
                  selected: _unit,
                  label: (u) => '${u.name}${_every == 1 ? '' : 's'}',
                  onSelect: (u) => _unit = u,
                ),
                const SizedBox(height: Space.x16),
                _chips<bool>(
                  values: const [false, true],
                  selected: _fromLastDone,
                  label: (f) => f ? 'From when I last did it' : 'On fixed dates',
                  onSelect: (f) => _fromLastDone = f,
                ),
              ],
              if (_mode == _Mode.days)
                Wrap(
                  spacing: Space.x8,
                  runSpacing: Space.x4,
                  children: [
                    for (final d in const [1, 2, 3, 4, 5, 6, 7])
                      TendChip(
                        label: const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][d - 1],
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
                _chips<QuotaPeriod>(
                  values: QuotaPeriod.values,
                  selected: _period,
                  label: (p) => p.name,
                  onSelect: (p) => _period = p,
                ),
              ],
              if (_mode == _Mode.log)
                Text('Log it whenever it happens. It is never due and never missed.', style: t.subhead),
              const SizedBox(height: Space.x24),
              Text(when.sentence, style: t.title3),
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
                onPressed: () => Navigator.pop(context, when),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
