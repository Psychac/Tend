import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../../state/item_draft.dart';
import '../../words/words.dart';
import '../kit/kit.dart';
import '../kit/primitives.dart';
import '../kit/tokens.dart';
import '../scope.dart';
import 'list_panel.dart';
import 'own_time.dart';

/// "Does it change?" (docs/tend-variations.md, section 2): the same every
/// time, by weekday, with the week to say which days differ and how, or
/// alternating between the lines of a list. Only what fits the schedule shows.
/// Changes go straight to the add screen's draft.
class VariesScreen extends StatefulWidget {
  const VariesScreen({super.key, required this.draft});
  final ItemDraft draft;

  @override
  State<VariesScreen> createState() => _VariesScreenState();
}

class _VariesScreenState extends State<VariesScreen> {
  ItemDraft get d => widget.draft;
  final _name = TextEditingController();

  /// The weekday (ISO) the panel changes; null for the other days.
  int? _day;

  @override
  void initState() {
    super.initState();
    d.addListener(_changed);
  }

  @override
  void dispose() {
    d.removeListener(_changed);
    _name.dispose();
    super.dispose();
  }

  void _changed() => setState(() {});

  void _set(void Function(ItemDraft d) change) {
    HapticFeedback.selectionClick();
    d.edit(change);
  }

  void _choose(VariesBy? by) {
    _select(null);
    _set((d) => d.varies = by);
  }

  void _select(int? day) {
    FocusScope.of(context).unfocus();
    setState(() => _day = day);
    _name.text = day == null ? '' : d.ownNames[day] ?? '';
  }

  /// A day that is off comes back and is selected; any other is selected, or
  /// let go when it already is.
  void _tapDay(int day) {
    if (!d.daysOn.contains(day)) {
      _set((d) => d.putDayBack(day));
      _select(day);
      return;
    }
    HapticFeedback.selectionClick();
    _select(_day == day ? null : day);
  }

  String _amount(num value) => _limit && value == 0
      ? 'none'
      : amountWord(value, d.tracks.first.measurement);

  /// A limit has an amount for each day and nothing else, and a day can
  /// allow none.
  bool get _limit => d.kind == HabitKind.limit;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back',
          onPressed: () => Navigator.of(context).pop(),
          icon: const LineIcon.ui(UiIcon.back, size: 24, strokeWidth: 2.2),
        ),
        centerTitle: true,
        title: Text('Does it change?', style: t.headline),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          Space.margin,
          Space.x8,
          Space.margin,
          Space.x24,
        ),
        children: [
          RadioCard(
            key: const ValueKey('varies-same'),
            label: 'Same every time',
            selected: d.varies == null,
            onTap: () => _choose(null),
          ),
          if (d.canVaryByDay) ...[
            const SizedBox(height: Space.x8),
            RadioCard(
              key: const ValueKey('varies-weekday'),
              label: 'By weekday',
              subtitle: 'Some days are different',
              selected: d.variesByDay,
              onTap: () => _choose(VariesBy.weekday),
            ),
          ],
          if (d.canAlternate) ...[
            const SizedBox(height: Space.x8),
            RadioCard(
              key: const ValueKey('varies-list'),
              label: 'It alternates',
              subtitle: 'One after the other, then round again',
              selected: d.varies == VariesBy.list,
              onTap: () => _choose(VariesBy.list),
            ),
          ],
          if (d.varies == VariesBy.list) ...[
            const SizedBox(height: Space.x20),
            ListPanel(draft: d),
          ],
          if (d.variesByDay) ...[
            const SizedBox(height: Space.x20),
            _week(context),
            const SizedBox(height: Space.x12),
            _panel(context),
          ],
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
            key: const ValueKey('varies-done'),
            label: 'Done',
            tone: TendButtonTone.ink,
            // A list that is not filled in would not be saved.
            onPressed: d.varies == VariesBy.list && !d.listReady
                ? null
                : () => Navigator.of(context).pop(),
          ),
        ),
      ),
    );
  }

  /// The seven days in one row, or in two where they would be too narrow to
  /// tap or read (a small phone, large text).
  Widget _week(BuildContext context) {
    final c = TendScope.of(context);
    final first = c.settings.weekGrid.weekStartOn(c.today);
    final days = [for (var i = 0; i < 7; i++) (first - 1 + i) % 7 + 1];
    final text = MediaQuery.textScalerOf(context)
        .scale(context.type.chip.fontSize!);
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth / 7 >= math.max(Space.hit, text * 2.6);
        final perRow = wide ? 7 : 4;
        return Column(
          children: [
            for (var row = 0; row < days.length; row += perRow) ...[
              if (row > 0) const SizedBox(height: Space.x4),
              Row(
                children: [
                  for (var i = row; i < row + perRow; i++)
                    Expanded(
                      child: i < days.length
                          ? _cell(days[i])
                          : const SizedBox.shrink(),
                    ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _cell(int day) {
    final on = d.daysOn.contains(day);
    final name = d.ownNames[day];
    return _DayCell(
      key: ValueKey('day-$day'),
      day: day,
      value: !on
          ? (_limit ? 'any' : 'off')
          : _limit && d.targetOn(day) == 0
          ? 'none'
          : d.hasAmounts
          ? formatAmount(d.targetOn(day))
          : null,
      on: on,
      differs: d.differs(day),
      selected: day == _day,
      said: [
        weekdayName(day),
        if (!on)
          (_limit ? 'no limit' : 'off')
        else if (d.hasAmounts)
          _amount(d.targetOn(day)),
        ?name,
        if (d.ownTimes[day] case final own?)
          timesWord(own, h24: context.clock24),
      ].join(', '),
      onTap: () => _tapDay(day),
    );
  }

  Widget _panel(BuildContext context) {
    final t = context.type;
    final day = _day;
    final differing = [
      for (final day in d.daysOn.toList()..sort())
        if (d.differs(day)) day,
    ];
    final value = day == null ? d.target : d.targetOn(day);
    final step = d.targetStep;
    final least = _limit && (day != null || d.canBeNone) ? 0 : step;
    void change(num to) =>
        _set((d) => day == null ? d.target = to : d.setTargetOn(day, to));
    return TendCard(
      padding: const EdgeInsets.all(Space.x16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            liveRegion: true,
            child: Text(
              day == null ? 'Other days' : weekdayName(day),
              key: const ValueKey('varies-heading'),
              style: t.headline,
            ),
          ),
          if (d.hasAmounts) ...[
            const SizedBox(height: Space.x8),
            // The stepper goes under the word where they do not fit side by
            // side (large text).
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  _limit
                      ? 'At most'
                      : d.howCounted == HowCounted.time
                      ? 'Amount'
                      : 'Amount (${d.unitText})',
                  style: t.chip,
                ),
                CountStepper(
                  size: StepSize.small,
                  keyPrefix: 'day-target',
                  fill: context.colors.paper,
                  value: d.howCounted == HowCounted.time
                      ? _amount(value)
                      : formatAmount(value),
                  lessLabel: 'Less',
                  moreLabel: 'More',
                  onMinus: value - step >= least
                      ? () => change(value - step)
                      : null,
                  onPlus: () => change(value + step),
                ),
              ],
            ),
          ],
          SizedBox(height: day == null ? Space.x8 : Space.x16),
          if (day == null) ...[
            for (final day in differing)
              Padding(
                padding: const EdgeInsets.only(bottom: Space.x4),
                child: Text(
                  '${weekdayShort(day)}: ${[if (d.ownTargets[day] case final own?) _amount(own), ?d.ownNames[day], if (d.ownTimes[day] case final own?) timesWord(own, h24: context.clock24)].join(', ')}',
                  key: ValueKey('differs-$day'),
                  style: t.body,
                ),
              ),
            Text(
              _limit
                  ? 'Tap a day to change what it allows.'
                  : d.hasAmounts
                  ? 'Tap a day to give it its own amount, name or time, or to '
                        'take it off.'
                  : 'Tap a day to give it a name or its own time, or to take '
                        'it off.',
              style: t.subhead,
            ),
          ] else ...[
            if (!_limit) ...[
              TextField(
                key: const ValueKey('day-name'),
                controller: _name,
                style: t.body,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.done,
                decoration: InputDecoration(
                  labelText: 'Name',
                  hintText: 'Add a name',
                  fillColor: context.colors.paper,
                ),
                onChanged: (text) => d.edit((d) => d.setNameOn(day, text)),
              ),
              const SizedBox(height: Space.x8),
              OwnTime(
                keyPrefix: 'day',
                draft: d,
                title: weekdayName(day),
                slots: d.ownTimes[day],
                usual: 'Same time as other days',
                onChanged: (slots) => _set((d) => d.setTimesOn(day, slots)),
              ),
              const SizedBox(height: Space.x8),
            ],
            Wrap(
              spacing: Space.x8,
              children: [
                TextButton(
                  key: const ValueKey('day-same'),
                  onPressed: d.differs(day)
                      ? () {
                          _set((d) => d.sameAsOtherDays(day));
                          _name.clear();
                        }
                      : null,
                  child: const Text('Same as other days'),
                ),
                if (d.canTakeOff(day))
                  TextButton(
                    key: const ValueKey('day-off'),
                    onPressed: () {
                      _set((d) => d.takeDayOff(day));
                      _select(null);
                    },
                    child: Text(
                      _limit
                          ? 'No limit on ${weekdayName(day)}'
                          : 'Take ${weekdayName(day)} off',
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// One day of the week: its name over its number, a tick, or "off".
class _DayCell extends StatelessWidget {
  const _DayCell({
    super.key,
    required this.day,
    required this.value,
    required this.on,
    required this.differs,
    required this.selected,
    required this.said,
    required this.onTap,
  });
  final int day;

  /// The number, or "off"; null shows a tick.
  final String? value;
  final bool on;
  final bool differs;
  final bool selected;

  /// The cell in words, for screen readers.
  final String said;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final colors = context.colors;
    // What is special is dark; the usual and "off" stay quiet.
    final ink = differs ? colors.ink : colors.inkSecondary;
    final value = this.value;
    return Pressable(
      selected: selected,
      semanticLabel: said,
      pressedScale: 0.95,
      onTap: onTap,
      child: ExcludeSemantics(
        child: AnimatedContainer(
          duration: Fade.state,
          margin: const EdgeInsets.symmetric(horizontal: Space.x2),
          padding: const EdgeInsets.symmetric(
            horizontal: Space.x2,
            vertical: Space.x8,
          ),
          decoration: BoxDecoration(
            color: on ? colors.card : colors.paper,
            borderRadius: Corner.radius(Corner.sm),
            border: Border.all(
              color: selected ? colors.ink : colors.track,
              width: 2,
            ),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              children: [
                Text(
                  weekdayShort(day),
                  style: t.label.copyWith(color: colors.inkSecondary),
                ),
                const SizedBox(height: Space.x4),
                if (value == null)
                  LineIcon.ui(
                    UiIcon.tick,
                    size: 20,
                    color: ink,
                    strokeWidth: differs ? 3 : 2,
                  )
                else
                  Text(
                    value,
                    style: t.chip
                        .weight(differs ? FontWeight.w800 : FontWeight.w600)
                        .copyWith(color: ink),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
