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
    if (r is PeriodQuota && times != null) {
      return quotaSentence(r.period, times!);
    }
    return scheduleSentence(Schedule(r));
  }

  bool get isQuota => rule is PeriodQuota;
}

/// The six kinds of "How often" (UX spec 3.5).
enum _Kind { every, days, times, month, year, once }

const _kindLabels = {
  _Kind.every: 'Every few',
  _Kind.days: 'On days',
  _Kind.times: 'Times per',
  _Kind.month: 'Monthly',
  _Kind.year: 'Yearly',
  _Kind.once: 'Once',
};

/// The tappable part of the sentence whose picker is open.
enum _Part {
  n,
  unit,
  from,
  days,
  times,
  per,
  mdays,
  nth,
  nthDay,
  yDay,
  yMonth,
  once,
}

const _weekdayShort = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _monthShort = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];
const _nthWords = ['first', 'second', 'third', 'fourth', 'fifth'];

/// Days in [month], counting February as 29 so 29 February can be picked
/// (it falls on the 28th in other years, S1).
int _daysIn(int month) => DateTime.utc(2024, month + 1, 0).day;

/// Which of [d]'s weekday in its month it is: 1 to 4, or the last (-1).
int _nthOf(LocalDate d) {
  final n = (d.day - 1) ~/ 7 + 1;
  return n > 4 ? -1 : n;
}

String _ordinal(int d) {
  if (d == MonthDays.lastDay) return 'last day';
  final teen = d % 100 >= 11 && d % 100 <= 13;
  final suffix = teen
      ? 'th'
      : switch (d % 10) {
          1 => 'st',
          2 => 'nd',
          3 => 'rd',
          _ => 'th',
        };
  return '$d$suffix';
}

/// The "How often?" screen (AddCustom.dc.html). Opened from "Custom…".
Future<When?> showCustomSchedule(
  BuildContext context, {
  required When initial,
  required LocalDate today,
}) => Navigator.of(context).push<When>(
  MaterialPageRoute(
    builder: (_) => _HowOften(initial: initial, today: today),
  ),
);

class _HowOften extends StatefulWidget {
  const _HowOften({required this.initial, required this.today});
  final When initial;
  final LocalDate today;

  @override
  State<_HowOften> createState() => _HowOftenState();
}

class _HowOftenState extends State<_HowOften> {
  _Kind _kind = _Kind.every;
  _Part? _open = _Part.n;
  int _every = 1;
  EveryUnit _unit = EveryUnit.week;
  bool _fromLastDone = false;
  Set<int> _days = {DateTime.monday};
  int _times = 3;
  QuotaPeriod _period = QuotaPeriod.week;

  /// Each month: on chosen dates (with "last day"), or on the first to
  /// fourth or last of a weekday.
  bool _byWeekday = false;
  late Set<int> _monthDays = {widget.today.day};
  late int _nth = _nthOf(widget.today);
  late int _nthDay = widget.today.isoWeekday;

  /// Each year: one month and day.
  late int _yearMonth = widget.today.month;
  late int _yearDay = widget.today.day;

  /// Once: the date it is due by, if any.
  LocalDate? _dueOn;

  /// The item's own yearly dates, kept whole when the first one is unchanged,
  /// so an item saved with several dates does not lose the others (F17).
  YearDates? get _keptYear {
    final r = widget.initial.rule;
    return r is YearDates &&
            r.dates.isNotEmpty &&
            r.dates.first.month == _yearMonth &&
            r.dates.first.day == _yearDay
        ? r
        : null;
  }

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
      case final Every r:
        _kind = _Kind.every;
        _every = r.n;
        _unit = r.unit;
      case final AfterCompletion r:
        _kind = _Kind.every;
        _every = r.n;
        _unit = r.unit;
        _fromLastDone = true;
      case final Weekdays r:
        _kind = _Kind.days;
        _days = {...r.days};
      case final PeriodQuota r:
        _kind = _Kind.times;
        _times = w.times ?? 3;
        _period = r.period;
      case final MonthDays r when r.days.isNotEmpty:
        _kind = _Kind.month;
        _monthDays = {...r.days};
      case final NthWeekday r:
        _kind = _Kind.month;
        _byWeekday = true;
        _nth = r.n;
        _nthDay = r.weekday;
      case final YearDates r when r.dates.isNotEmpty:
        _kind = _Kind.year;
        _yearMonth = r.dates.first.month;
        _yearDay = r.dates.first.day;
      case final OneTime r:
        _kind = _Kind.once;
        _dueOn = r.dueOn;
      default:
        // Kinds the editor does not offer keep their own sentence; the
        // person can start from "Every few".
        _kind = _Kind.every;
    }
    _open = _firstPart(_kind);
  }

  _Part _firstPart(_Kind k) => switch (k) {
    _Kind.every => _Part.n,
    _Kind.days => _Part.days,
    _Kind.times => _Part.times,
    _Kind.month => _byWeekday ? _Part.nth : _Part.mdays,
    _Kind.year => _Part.yMonth,
    _Kind.once => _Part.once,
  };

  When get _when => switch (_kind) {
    _Kind.every =>
      _fromLastDone
          ? When(AfterCompletion(_every, _unit))
          : When(_keptEvery ?? Every(_every, _unit, widget.today)),
    _Kind.days => When(
      Weekdays(_days.isEmpty ? {widget.today.isoWeekday} : {..._days}),
    ),
    _Kind.month => When(
      _byWeekday ? NthWeekday(_nth, _nthDay) : MonthDays({..._monthDays}),
    ),
    _Kind.year => When(
      _keptYear ?? YearDates([YearDate(_yearMonth, _yearDay)]),
    ),
    _Kind.times => When(PeriodQuota(_period), times: _times),
    _Kind.once => When(OneTime(_dueOn)),
  };

  void _set(VoidCallback change) {
    HapticFeedback.selectionClick();
    setState(change);
  }

  void _toggle(_Part p) => _set(() => _open = _open == p ? null : p);

  /// Adds or removes a day of the month, never leaving none chosen.
  void _toggleMonthDay(int d) {
    if (!_monthDays.contains(d)) {
      _monthDays.add(d);
    } else if (_monthDays.length > 1) {
      _monthDays.remove(d);
    }
  }

  String _unitWord(EveryUnit u, int n) => '${u.name}${n == 1 ? '' : 's'}';

  String _dateWord(LocalDate d) =>
      '${_weekdayShort[d.isoWeekday - 1]} ${d.day} ${_monthShort[d.month - 1]}';

  /// The sentence for the kind on show, as words and tappable parts.
  List<Widget> _parts() {
    Widget word(String text) => _Text(text);
    Widget part(_Part p, String text, {VoidCallback? onTap}) => _Slot(
      key: ValueKey('part-${p.name}'),
      text: text,
      open: _open == p,
      onTap: onTap ?? () => _toggle(p),
    );
    switch (_kind) {
      case _Kind.every:
        return [
          word('Every'),
          part(_Part.n, '$_every'),
          part(_Part.unit, _unitWord(_unit, _every)),
          word('counting from'),
          part(
            _Part.from,
            _fromLastDone ? 'when I last did it' : 'fixed dates',
          ),
        ];
      case _Kind.days:
        final sorted = _days.toList()..sort();
        final names = sorted.length == 5 && sorted.every((d) => d <= 5)
            ? 'weekdays'
            : sorted.isEmpty
            ? 'pick days'
            : sorted.map((d) => _weekdayShort[d - 1]).join(', ');
        return [word('Every'), part(_Part.days, names)];
      case _Kind.times:
        return [
          part(_Part.times, '$_times'),
          word(_times == 1 ? 'time a' : 'times a'),
          part(_Part.per, _period.name),
        ];
      case _Kind.month:
        if (!_byWeekday) {
          final days = _monthDays.toList()
            ..sort((a, b) => (a == -1 ? 99 : a).compareTo(b == -1 ? 99 : b));
          return [
            word('Each month on the'),
            part(_Part.mdays, days.map(_ordinal).join(', ')),
            word('·'),
            _Slot(
              key: const ValueKey('month-mode'),
              text: 'or a weekday',
              open: false,
              onTap: () => _set(() {
                _byWeekday = true;
                _open = _Part.nth;
              }),
            ),
          ];
        }
        return [
          word('Each month on the'),
          part(_Part.nth, _nth == -1 ? 'last' : _nthWords[_nth - 1]),
          part(_Part.nthDay, _weekdayShort[_nthDay - 1]),
          word('·'),
          _Slot(
            key: const ValueKey('month-mode'),
            text: 'or dates',
            open: false,
            onTap: () => _set(() {
              _byWeekday = false;
              _open = _Part.mdays;
            }),
          ),
        ];
      case _Kind.year:
        return [
          word('Every year on'),
          part(_Part.yDay, '$_yearDay'),
          part(_Part.yMonth, _monthShort[_yearMonth - 1]),
        ];
      case _Kind.once:
        return [
          word('Just once, by'),
          part(_Part.once, _dueOn == null ? 'no date' : _dateWord(_dueOn!)),
        ];
    }
  }

  /// The picker for the open part: (its title, the control).
  (String, Widget)? _editor() {
    final today = widget.today;
    switch (_open) {
      case null:
        return null;
      case _Part.n:
        return (
          'How many ${_unitWord(_unit, 2)} between?',
          _Stepper(
            value: _every,
            min: 1,
            max: 99,
            onChanged: (v) => _set(() => _every = v),
          ),
        );
      case _Part.unit:
        return (
          'Days, weeks, months or years',
          _Choices<EveryUnit>(
            values: EveryUnit.values,
            label: (u) => _unitWord(u, 2),
            isOn: (u) => u == _unit,
            onPick: (u) => _set(() => _unit = u),
          ),
        );
      case _Part.from:
        return (
          'When does the next one count from?',
          _Choices<bool>(
            values: const [false, true],
            label: (f) => f ? 'when I last did it' : 'fixed dates',
            isOn: (f) => f == _fromLastDone,
            onPick: (f) => _set(() => _fromLastDone = f),
          ),
        );
      case _Part.days:
        return (
          'Tap the days',
          _Choices<int>(
            values: const [1, 2, 3, 4, 5, 6, 7],
            label: (d) => _weekdayShort[d - 1],
            isOn: _days.contains,
            onPick: (d) =>
                _set(() => _days.contains(d) ? _days.remove(d) : _days.add(d)),
          ),
        );
      case _Part.times:
        return (
          'How many times?',
          _Stepper(
            value: _times,
            min: 1,
            max: 31,
            onChanged: (v) => _set(() => _times = v),
          ),
        );
      case _Part.per:
        return (
          'In each',
          _Choices<QuotaPeriod>(
            values: QuotaPeriod.values,
            label: (p) => p.name,
            isOn: (p) => p == _period,
            onPick: (p) => _set(() => _period = p),
          ),
        );
      case _Part.mdays:
        return (
          'Tap dates. A date a short month lacks falls on its last day.',
          _MonthGrid(
            isOn: _monthDays.contains,
            onPick: (d) => _set(() => _toggleMonthDay(d)),
          ),
        );
      case _Part.nth:
        return (
          'Which one?',
          _Choices<int>(
            values: [1, 2, 3, 4, if (_nth == 5) 5, -1],
            label: (n) => n == -1 ? 'last' : _nthWords[n - 1],
            isOn: (n) => n == _nth,
            onPick: (n) => _set(() => _nth = n),
          ),
        );
      case _Part.nthDay:
        return (
          'Which day?',
          _Choices<int>(
            values: const [1, 2, 3, 4, 5, 6, 7],
            label: (d) => _weekdayShort[d - 1],
            isOn: (d) => d == _nthDay,
            onPick: (d) => _set(() => _nthDay = d),
          ),
        );
      case _Part.yMonth:
        return (
          'Month',
          _Choices<int>(
            values: const [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12],
            label: (m) => _monthShort[m - 1],
            isOn: (m) => m == _yearMonth,
            onPick: (m) => _set(() {
              _yearMonth = m;
              if (_yearDay > _daysIn(m)) _yearDay = _daysIn(m);
            }),
          ),
        );
      case _Part.yDay:
        return (
          'Day of the month',
          _Stepper(
            key: const ValueKey('year-day'),
            value: _yearDay,
            min: 1,
            max: _daysIn(_yearMonth),
            onChanged: (v) => _set(() => _yearDay = v),
          ),
        );
      case _Part.once:
        final soon = [today, today.addDays(1), today.addDays(7)];
        return (
          'By when? (optional)',
          Wrap(
            spacing: Space.x8,
            runSpacing: Space.x8,
            children: [
              _Pill(
                key: const ValueKey('once-none'),
                label: 'No date',
                on: _dueOn == null,
                onTap: () => _set(() => _dueOn = null),
              ),
              for (final (i, d) in soon.indexed)
                _Pill(
                  key: ValueKey('once-$i'),
                  label: i == 0
                      ? 'Today'
                      : i == 1
                      ? 'Tomorrow'
                      : _dateWord(d),
                  on: _dueOn == d,
                  onTap: () => _set(() => _dueOn = d),
                ),
              if (_dueOn != null && !soon.contains(_dueOn))
                _Pill(label: _dateWord(_dueOn!), on: true, onTap: () {}),
              TendChip(
                key: const ValueKey('once-pick'),
                label: 'Pick a date…',
                dashed: true,
                onTap: () async {
                  final start = _dueOn ?? today.addDays(7);
                  final picked = await showDatePicker(
                    context: context,
                    helpText: 'Due by',
                    initialDate: DateTime(start.year, start.month, start.day),
                    firstDate: DateTime(today.year, today.month, today.day),
                    lastDate: DateTime(today.year + 5, today.month, today.day),
                  );
                  if (picked == null || !mounted) return;
                  setState(
                    () => _dueOn = LocalDate(
                      picked.year,
                      picked.month,
                      picked.day,
                    ),
                  );
                },
              ),
            ],
          ),
        );
    }
  }

  String? _hint() => switch (_kind) {
    _Kind.every =>
      _fromLastDone
          ? 'Moves with you: done late, the next one moves later. Good for '
                'haircuts, filters, plants.'
          : 'Stays on its dates even if you are late. Good for bins, rent, '
                'pills.',
    _Kind.times =>
      'Any days you like. It counts toward the ${_period.name} and starts '
          'again each ${_period.name}.',
    _Kind.month when !_byWeekday && _monthDays.any((d) => d > 28) =>
      'In shorter months, it falls on the last day.',
    _Kind.year when _yearMonth == 2 && _yearDay == 29 =>
      'In other years, on 28 February.',
    _Kind.once =>
      'It shows on Today a few days before. It waits until done and never '
          'counts as missed.',
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final colors = context.colors;
    final when = _when;
    final editor = _editor();
    final hint = _hint();

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back',
          onPressed: () => Navigator.of(context).pop(),
          icon: const LineIcon.ui(UiIcon.back, size: 24, strokeWidth: 2.2),
        ),
        centerTitle: true,
        title: Text('How often?', style: t.headline),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          Space.margin,
          Space.x8,
          Space.margin,
          Space.x24,
        ),
        children: [
          _KindTabs(
            selected: _kind,
            onPick: (k) => _set(() {
              _kind = k;
              _open = _firstPart(k);
            }),
          ),
          const SizedBox(height: Space.x20),
          Container(
            padding: const EdgeInsets.all(Space.x20),
            decoration: BoxDecoration(
              color: colors.card,
              borderRadius: Corner.radius(Corner.lg),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  liveRegion: true,
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 6,
                    runSpacing: 4,
                    children: _parts(),
                  ),
                ),
                if (editor != null) ...[
                  const SizedBox(height: Space.x16),
                  Container(height: 1, color: colors.rowLine),
                  const SizedBox(height: Space.x16),
                  Text(editor.$1, style: t.subhead),
                  const SizedBox(height: Space.x12),
                  editor.$2,
                ],
                if (hint != null) ...[
                  const SizedBox(height: Space.x16),
                  Text(hint, style: t.subhead.copyWith(height: 1.5)),
                ],
              ],
            ),
          ),
          const SizedBox(height: Space.x20),
          ComingUp(
            when: when,
            schedule: Schedule(when.rule),
            count: 5,
            boxColor: colors.card,
            bigHeading: true,
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            Space.margin,
            14,
            Space.margin,
            Space.x12,
          ),
          child: TendButton(
            key: const ValueKey('use-schedule'),
            label: 'Use this',
            tone: TendButtonTone.ink,
            onPressed: () => Navigator.pop(context, when),
          ),
        ),
      ),
    );
  }
}

/// "Coming up": the next dates as small cards, live as choices change.
class ComingUp extends StatelessWidget {
  const ComingUp({
    super.key,
    required this.when,
    required this.schedule,
    this.tracks,
    this.count = 4,
    this.boxColor,
    this.bigHeading = false,
  });
  final When when;
  final Schedule schedule;
  final List<Track>? tracks;
  final int count;

  /// The date cards' colour; the paper colour when null (on a white card).
  final Color? boxColor;

  /// A 15/800 "Coming up" heading off the card, rather than a small label.
  final bool bigHeading;

  static const _dow = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final t = context.type;
    final colors = context.colors;
    final dates = when.isQuota
        ? const <LocalDate>[]
        : c.previewDates(schedule, tracks: tracks, count: count);
    final String? note = switch (when.rule) {
      AsNeeded() => 'Never due. Log it whenever it happens.',
      OneTime(dueOn: null) => 'No set day. It stays until you do it.',
      PeriodQuota() => '${when.sentence}, any days you like.',
      _ => dates.isEmpty ? 'Nothing coming up.' : null,
    };
    return Semantics(
      label:
          note ??
          'Coming up: ${dates.map((d) => formatDate(d, c.today)).join(', ')}',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (bigHeading)
            Padding(
              padding: const EdgeInsets.only(left: Space.x4),
              child: Text('Coming up', style: t.headline),
            )
          else
            Text('COMING UP', style: t.label.copyWith(letterSpacing: 0.5)),
          const SizedBox(height: Space.x8),
          if (note != null)
            Padding(
              padding: EdgeInsets.only(left: bigHeading ? Space.x4 : 0),
              child: Text(note, style: t.subhead),
            )
          else
            Row(
              children: [
                for (var i = 0; i < count; i++) ...[
                  if (i > 0) const SizedBox(width: Space.x8),
                  Expanded(
                    child: i < dates.length
                        ? Container(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            decoration: BoxDecoration(
                              color: boxColor ?? colors.paper,
                              borderRadius: Corner.radius(Corner.sm),
                            ),
                            child: Column(
                              children: [
                                Text(_dow[dates[i].weekday0], style: t.caption),
                                Text(
                                  '${dates[i].day}',
                                  style: t.title3.copyWith(fontSize: 18),
                                ),
                              ],
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }
}

/// The six kinds as a 3 by 2 grid of tabs.
class _KindTabs extends StatelessWidget {
  const _KindTabs({required this.selected, required this.onPick});
  final _Kind selected;
  final void Function(_Kind) onPick;

  @override
  Widget build(BuildContext context) {
    const kinds = _Kind.values;
    return Column(
      children: [
        for (var row = 0; row < 2; row++) ...[
          if (row > 0) const SizedBox(height: Space.x8),
          Row(
            children: [
              for (var i = row * 3; i < row * 3 + 3; i++) ...[
                if (i > row * 3) const SizedBox(width: Space.x8),
                Expanded(
                  child: _Pill(
                    key: ValueKey('kind-${kinds[i].name}'),
                    label: _kindLabels[kinds[i]]!,
                    on: kinds[i] == selected,
                    onTap: () => onPick(kinds[i]),
                    radius: Corner.md,
                    tab: true,
                  ),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }
}

/// A 44 px choice: ink when on, paper when off.
class _Pill extends StatelessWidget {
  const _Pill({
    super.key,
    required this.label,
    required this.on,
    required this.onTap,
    this.radius = Corner.pill,
    this.tab = false,
  });
  final String label;
  final bool on;
  final VoidCallback onTap;
  final double radius;
  final bool tab;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      selected: on,
      inMutuallyExclusiveGroup: tab,
      child: Pressable(
        onTap: onTap,
        pressedScale: 0.96,
        semanticLabel: label,
        child: AnimatedContainer(
          duration: Fade.state,
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: on ? colors.ink : colors.paper,
            borderRadius: Corner.radius(radius),
          ),
          alignment: Alignment.center,
          child: ExcludeSemantics(
            child: Text(
              label,
              style: context.type.chip.copyWith(
                color: on ? colors.card : colors.ink,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ),
    );
  }
}

class _Choices<T> extends StatelessWidget {
  const _Choices({
    required this.values,
    required this.label,
    required this.isOn,
    required this.onPick,
  });
  final List<T> values;
  final String Function(T) label;
  final bool Function(T) isOn;
  final void Function(T) onPick;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: Space.x8,
    runSpacing: Space.x8,
    children: [
      for (final v in values)
        _Pill(label: label(v), on: isOn(v), onTap: () => onPick(v)),
    ],
  );
}

/// 1 to 31 in seven columns, then "Last day" across four.
class _MonthGrid extends StatelessWidget {
  const _MonthGrid({required this.isOn, required this.onPick});
  final bool Function(int) isOn;
  final void Function(int) onPick;

  @override
  Widget build(BuildContext context) {
    Widget cell(int d, String label) {
      final colors = context.colors;
      final on = isOn(d);
      return Semantics(
        selected: on,
        child: Pressable(
          key: ValueKey(
            d == MonthDays.lastDay ? 'month-day-last' : 'month-day-$d',
          ),
          onTap: () => onPick(d),
          pressedScale: 0.94,
          semanticLabel: d == MonthDays.lastDay ? 'Last day' : _ordinal(d),
          child: AnimatedContainer(
            duration: Fade.state,
            height: 40,
            decoration: BoxDecoration(
              color: on ? colors.ink : colors.paper,
              borderRadius: Corner.radius(Corner.sm),
            ),
            alignment: Alignment.center,
            child: ExcludeSemantics(
              child: Text(
                label,
                style: context.type.footnote
                    .weight(FontWeight.w700)
                    .copyWith(color: on ? colors.card : colors.ink),
              ),
            ),
          ),
        ),
      );
    }

    final rows = <Widget>[];
    for (var start = 1; start <= 35; start += 7) {
      final cells = <Widget>[];
      var used = 0;
      for (var d = start; d < start + 7 && d <= 31; d++) {
        if (cells.isNotEmpty) cells.add(const SizedBox(width: 6));
        cells.add(Expanded(child: cell(d, '$d')));
        used++;
      }
      if (start + 7 > 31) {
        // The last row: the remaining days, then "Last day" over four cells.
        cells
          ..add(const SizedBox(width: 6))
          ..add(Expanded(flex: 4, child: cell(MonthDays.lastDay, 'Last day')));
        used += 4;
      }
      if (used < 7) {
        cells.add(Spacer(flex: 7 - used));
      }
      if (rows.isNotEmpty) rows.add(const SizedBox(height: 6));
      rows.add(Row(children: cells));
      if (start + 7 > 31) break;
    }
    return Column(children: rows);
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });
  final int value;
  final int min;
  final int max;
  final void Function(int) onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    Widget button(String text, String label, VoidCallback? onTap) => Opacity(
      opacity: onTap == null ? 0.4 : 1,
      child: Pressable(
        onTap: onTap,
        pressedScale: 0.92,
        semanticLabel: label,
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: colors.paper,
            borderRadius: Corner.radius(Corner.md),
          ),
          alignment: Alignment.center,
          child: ExcludeSemantics(
            child: Text(text, style: context.type.title2),
          ),
        ),
      ),
    );
    return Row(
      children: [
        button('−', 'Fewer', value > min ? () => onChanged(value - 1) : null),
        SizedBox(
          width: 64,
          child: Text(
            '$value',
            textAlign: TextAlign.center,
            style: context.type.largeTitle,
          ),
        ),
        button('+', 'More', value < max ? () => onChanged(value + 1) : null),
      ],
    );
  }
}

class _Text extends StatelessWidget {
  const _Text(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: context.type.title2
        .copyWith(fontSize: 24, height: 1.6)
        .weight(FontWeight.w700),
  );
}

/// A tappable part of the sentence.
class _Slot extends StatelessWidget {
  const _Slot({
    super.key,
    required this.text,
    required this.open,
    required this.onTap,
  });
  final String text;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Pressable(
      onTap: onTap,
      pressedScale: 0.97,
      semanticLabel: '$text, ${open ? 'open' : 'tap to change'}',
      child: ExcludeSemantics(
        child: AnimatedContainer(
          duration: Fade.state,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: open ? const Color(0xFFFFE3D9) : colors.accentTint,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            text,
            style: context.type.title2
                .copyWith(
                  fontSize: 24,
                  height: 1.6,
                  color: colors.accentText,
                  decoration: TextDecoration.underline,
                  decorationStyle: TextDecorationStyle.dotted,
                  decorationColor: colors.accentText,
                )
                .weight(FontWeight.w700),
          ),
        ),
      ),
    );
  }
}
