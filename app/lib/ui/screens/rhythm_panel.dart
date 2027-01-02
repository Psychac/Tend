import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../../state/item_draft.dart';
import '../../words/adding.dart';
import '../../words/words.dart';
import '../kit/dates.dart';
import '../kit/kit.dart';
import '../kit/primitives.dart';
import '../kit/tokens.dart';
import '../scope.dart';
import 'setup_panels.dart';

const _labels = {
  Rhythm.daily: 'Every day',
  Rhythm.weekdays: 'Days of the week',
  Rhythm.few: 'Every few days',
  Rhythm.once: 'Just once',
  Rhythm.quota: 'A few times a week',
  Rhythm.monthly: 'Monthly',
  Rhythm.yearly: 'Yearly',
  Rhythm.none: 'No schedule',
};

/// "How often?" (UX spec 3.5): four common answers, the rest one tap away,
/// and under the one picked whatever it still needs, to type or to tap.
class RhythmPanel extends StatefulWidget {
  const RhythmPanel({super.key, required this.draft});
  final ItemDraft draft;

  @override
  State<RhythmPanel> createState() => _RhythmPanelState();
}

class _RhythmPanelState extends State<RhythmPanel> {
  ItemDraft get d => widget.draft;
  bool _more = false;

  static const _common = [
    Rhythm.daily,
    Rhythm.weekdays,
    Rhythm.few,
    Rhythm.once,
  ];

  void _set(void Function(ItemDraft d) change) {
    HapticFeedback.selectionClick();
    FocusScope.of(context).unfocus();
    d.edit(change);
  }

  @override
  Widget build(BuildContext context) {
    final picked = d.rhythm;
    final all = _more || (d.hasSchedule && picked == null);
    final kinds = [
      if (all) ...Rhythm.values else ..._common,
      if (!all && picked != null && !_common.contains(picked)) picked,
    ];
    final needs = _needs(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: Space.x8,
          runSpacing: Space.x8,
          children: [
            for (final r in kinds)
              TendChip(
                key: ValueKey('rhythm-${r.name}'),
                label: _labels[r]!,
                selected: r == picked,
                onTap: () => _set((d) => d.rhythm = r),
              ),
            if (!all)
              TendChip(
                key: const ValueKey('rhythm-more'),
                label: 'More…',
                onTap: () => setState(() => _more = true),
              ),
          ],
        ),
        if (needs != null) ...[const SizedBox(height: Space.x16), needs],
      ],
    );
  }

  /// What the kind picked still asks for.
  Widget? _needs(BuildContext context) {
    if (!d.hasSchedule) return null;
    return switch (d.when.rule) {
      Every(n: 1, unit: EveryUnit.day) => null,
      Every(:final n, :final unit) => _every(n, unit, fromLast: false),
      AfterCompletion(:final n, :final unit) => _every(n, unit, fromLast: true),
      Weekdays(:final days) => WeekdayRow(
        keyPrefix: 'weekday',
        picked: days,
        onTap: (day) => _set((d) => d.flipWeekday(day)),
      ),
      MonthDays() || NthWeekday() => _monthly(context),
      YearDates(:final dates) => _yearly(context, dates.first),
      PeriodQuota(:final period) => _quota(period, d.when.times ?? 1),
      OneTime(:final dueOn) => _once(context, dueOn),
      AsNeeded() => Text(
        'It is never due. Log it whenever it happens.',
        style: context.type.subhead,
      ),
      _ => Text(rhythmPhrase(d), style: context.type.subhead),
    };
  }

  Widget _every(int n, EveryUnit unit, {required bool fromLast}) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      NumberBox(
        keyPrefix: 'every',
        label: 'How many ${everyUnitWord(unit, 2)}',
        value: n,
        before: 'Every',
        onChanged: (v) =>
            d.edit((d) => d.every(v.round(), unit, fromLast: fromLast)),
      ),
      const SizedBox(height: Space.x12),
      ChoiceChips<EveryUnit>(
        keyPrefix: 'unit',
        choices: [
          for (final u in EveryUnit.values) (u.name, everyUnitWord(u, n), u),
        ],
        selected: unit.name,
        onPick: (u) => d.edit((d) => d.every(n, u, fromLast: fromLast)),
      ),
      const SizedBox(height: Space.x16),
      RadioCard(
        key: const ValueKey('from-last'),
        label: 'From the last time I did it',
        subtitle: 'Moves with you. Haircuts, filters, plants',
        selected: fromLast,
        onTap: () => _set((d) => d.every(n, unit, fromLast: true)),
      ),
      const SizedBox(height: Space.x8),
      RadioCard(
        key: const ValueKey('from-fixed'),
        label: 'On fixed dates',
        subtitle: 'Stays put if you’re late. Bins, rent, pills',
        selected: !fromLast,
        onTap: () => _set((d) => d.every(n, unit, fromLast: false)),
      ),
    ],
  );

  Widget _quota(QuotaPeriod period, int times) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      NumberBox(
        keyPrefix: 'times',
        label: 'How many times',
        value: times,
        max: 99,
        after: times == 1 ? 'time' : 'times',
        onChanged: (n) =>
            d.edit((d) => d.when = When(PeriodQuota(period), times: n.round())),
      ),
      const SizedBox(height: Space.x12),
      ChoiceChips<QuotaPeriod>(
        keyPrefix: 'per',
        choices: const [
          ('week', 'A week', QuotaPeriod.week),
          ('month', 'A month', QuotaPeriod.month),
        ],
        selected: period.name,
        onPick: (p) =>
            d.edit((d) => d.when = When(PeriodQuota(p), times: times)),
      ),
      const SizedBox(height: Space.x12),
      Text('Any days you like.', style: context.type.subhead),
    ],
  );

  Widget _monthly(BuildContext context) {
    final rule = d.when.rule;
    final nth = rule is NthWeekday ? rule : null;
    final days = rule is MonthDays ? rule.days : const <int>{};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ChoiceChips<ScheduleRule>(
          keyPrefix: 'month-by',
          choices: [
            ('date', 'On dates', const MonthDays({})),
            ('weekday', 'On a weekday', NthWeekday(1, d.today.isoWeekday)),
          ],
          selected: nth == null ? 'date' : 'weekday',
          onPick: (to) {
            if (to is NthWeekday != (nth != null)) {
              d.edit((d) => d.when = When(to));
            }
          },
        ),
        const SizedBox(height: Space.x12),
        if (nth != null) ...[
          ChoiceChips<int>(
            keyPrefix: 'nth',
            choices: [
              for (final n in nthChoices) ('$n', capitalise(nthWord(n)), n),
            ],
            selected: '${nth.n}',
            onPick: (n) =>
                d.edit((d) => d.when = When(NthWeekday(n, nth.weekday))),
          ),
          const SizedBox(height: Space.x12),
          WeekdayRow(
            keyPrefix: 'nth-day',
            picked: {nth.weekday},
            onTap: (day) => _set((d) => d.when = When(NthWeekday(nth.n, day))),
          ),
        ] else ...[
          Sevens(
            children: [
              for (var day = 1; day <= 31; day++)
                DayDot(
                  key: ValueKey('month-day-$day'),
                  label: '$day',
                  said: 'The ${ordinal(day)}',
                  on: days.contains(day),
                  onTap: () => _set((d) => d.flipMonthDay(day)),
                ),
            ],
          ),
          const SizedBox(height: Space.x8),
          Align(
            alignment: Alignment.centerLeft,
            child: TendChip(
              key: const ValueKey('month-day-last'),
              label: 'Last day of the month',
              selected: days.contains(MonthDays.lastDay),
              onTap: () => _set((d) => d.flipMonthDay(MonthDays.lastDay)),
            ),
          ),
          if (days.any((day) => day > 28)) ...[
            const SizedBox(height: Space.x8),
            Text(
              'In a shorter month, it comes on the last day.',
              key: const ValueKey('late-days'),
              style: context.type.subhead,
            ),
          ],
        ],
      ],
    );
  }

  Widget _yearly(BuildContext context, YearDate date) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ChoiceChips<int>(
        keyPrefix: 'month',
        choices: [for (var m = 1; m <= 12; m++) ('$m', monthShort(m), m)],
        selected: '${date.month}',
        onPick: (m) => d.edit((d) => d.yearlyOn(m, date.day)),
      ),
      const SizedBox(height: Space.x16),
      NumberBox(
        keyPrefix: 'year-day',
        label: 'Day of ${monthName(date.month)}',
        value: date.day,
        max: ItemDraft.daysInMonth(date.month),
        after: monthName(date.month),
        onChanged: (n) => d.edit((d) => d.yearlyOn(date.month, n.round())),
      ),
      if (date.month == 2 && date.day == 29) ...[
        const SizedBox(height: Space.x8),
        Text('In other years, on 28 February.', style: context.type.subhead),
      ],
    ],
  );

  Widget _once(BuildContext context, LocalDate? dueOn) {
    final today = d.today;
    final sunday = today.addDays(DateTime.sunday - today.isoWeekday);
    final choices = <(String, String, LocalDate?)>[
      ('none', 'No date', null),
      ('today', 'Today', today),
      ('tomorrow', 'Tomorrow', today.addDays(1)),
      if (today.daysUntil(sunday) > 1) ('sunday', 'Sunday', sunday),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('By when?', style: context.type.subhead),
        const SizedBox(height: Space.x8),
        DayChips(
          keyPrefix: 'once',
          choices: choices,
          picked: dueOn,
          onPick: (day) => d.edit((d) => d.when = When(OneTime(day))),
          ask: () => pickDueDate(
            context,
            today: today,
            initial: dueOn == null || dueOn.isBefore(today) ? null : dueOn,
          ),
        ),
      ],
    );
  }
}

/// Seven to a row, as weeks are.
class Sevens extends StatelessWidget {
  const Sevens({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (var row = 0; row < children.length; row += 7)
        Row(
          children: [
            for (var i = row; i < row + 7; i++)
              Expanded(
                child: i < children.length
                    ? children[i]
                    : const SizedBox.shrink(),
              ),
          ],
        ),
    ],
  );
}

/// The days of the week as letters, from the person's first day.
class WeekdayRow extends StatelessWidget {
  const WeekdayRow({
    super.key,
    required this.keyPrefix,
    required this.picked,
    required this.onTap,
  });
  final String keyPrefix;
  final Set<int> picked;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final first = c.settings.weekGrid.weekStartOn(c.today);
    return Sevens(
      children: [
        for (var i = 0; i < 7; i++)
          if ((first - 1 + i) % 7 + 1 case final day)
            DayDot(
              key: ValueKey('$keyPrefix-$day'),
              label: weekdayLetter(day),
              said: weekdayName(day),
              on: picked.contains(day),
              onTap: () => onTap(day),
            ),
      ],
    );
  }
}

/// One day to pick, in a circle: ink when it is on.
class DayDot extends StatelessWidget {
  const DayDot({
    super.key,
    required this.label,
    required this.said,
    required this.on,
    required this.onTap,
  });
  final String label;

  /// For screen readers.
  final String said;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Pressable(
      selected: on,
      semanticLabel: said,
      onTap: onTap,
      child: ExcludeSemantics(
        child: Center(
          child: AnimatedContainer(
            duration: Fade.state,
            width: Dim.chip,
            height: Dim.chip,
            margin: const EdgeInsets.symmetric(vertical: Space.x2),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: on ? colors.ink : colors.field,
            ),
            child: FittedBox(
              child: Padding(
                padding: const EdgeInsets.all(Space.x4),
                child: Text(
                  label,
                  style: context.type.chip.copyWith(
                    color: on ? colors.paper : colors.ink,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
