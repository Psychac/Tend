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
import 'setup_panels.dart';

/// "Is it different some days?" (UX spec 3.5): the same every
/// time, by weekday, with the week to say which days differ and how, or
/// alternating between the lines of a list. Only what fits the schedule shows.
/// Amounts are typed into the day itself (rule 29); an emptied day is off.
/// Changes go straight to the draft.
class VaryPanel extends StatefulWidget {
  const VaryPanel({super.key, required this.draft});
  final ItemDraft draft;

  @override
  State<VaryPanel> createState() => _VaryPanelState();
}

class _VaryPanelState extends State<VaryPanel> {
  ItemDraft get d => widget.draft;

  /// The weekday (ISO) the panel changes; null for the other days.
  int? _picked;
  int? get _day => d.daysOn.contains(_picked) ? _picked : null;

  @override
  void initState() {
    super.initState();
    d.addListener(_changed);
  }

  @override
  void dispose() {
    d.removeListener(_changed);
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

  void _select(int? day, {bool keepFocus = false}) {
    if (!keepFocus) FocusScope.of(context).unfocus();
    setState(() => _picked = day);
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ChoiceChips<VariesBy?>(
          keyPrefix: 'varies',
          choices: [
            ('same', _limit ? 'Same every day' : 'Same every time', null),
            if (d.canVaryByDay) ('weekday', 'By weekday', VariesBy.weekday),
            if (d.canAlternate) ('list', 'It alternates', VariesBy.list),
          ],
          selected: d.varies?.name ?? 'same',
          onPick: _choose,
        ),
        if (d.varies == VariesBy.list) ...[
          const SizedBox(height: Space.x8),
          Text('One after the other, then round again.', style: t.subhead),
          const SizedBox(height: Space.x16),
          ListPanel(draft: d),
        ],
        if (d.variesByDay) ...[
          const SizedBox(height: Space.x16),
          if (d.hasAmounts) ...[
            Text(
              _limit
                  ? 'Type what each day allows. Leave one empty for no limit.'
                  : 'Type each day’s ${d.howCounted == HowCounted.time ? 'minutes' : d.unitText}. '
                        'Leave one empty for a day off.',
              style: t.subhead,
            ),
            const SizedBox(height: Space.x8),
          ],
          _week(context),
          if (!_limit) ...[const SizedBox(height: Space.x12), _panel(context)],
        ],
      ],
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
    final said = [
      weekdayName(day),
      if (!on)
        (_limit ? 'no limit' : 'off')
      else if (d.hasAmounts)
        _amount(d.targetOn(day)),
      ?d.ownNames[day],
      if (d.ownTimes[day] case final own?) timesWord(own, h24: context.clock24),
    ].join(', ');
    return _DayCell(
      key: ValueKey('day-$day'),
      day: day,
      on: on,
      differs: d.differs(day),
      selected: day == _day,
      said: said,
      onTap: () => _tapDay(day),
      field: d.hasAmounts
          ? _AmountField(
              fieldKey: 'amount-$day',
              said: said,
              decimal: d.howCounted == HowCounted.amount,
              hint: _limit ? 'any' : 'off',
              value: on ? d.targetOn(day) : null,
              onFocus: () {
                if (d.daysOn.contains(day)) _select(day, keepFocus: true);
              },
              onChanged: (n) => _type(day, n),
            )
          : null,
    );
  }

  /// What was typed for [day]: an amount, or nothing for a day off. The last
  /// day left stays on.
  void _type(int day, num? n) => d.edit((d) {
    if (n == null) {
      if (d.canTakeOff(day)) d.takeDayOff(day, keep: true);
      return;
    }
    if (n == 0 && !_limit) return;
    if (!d.daysOn.contains(day)) d.putDayBack(day, keep: true);
    d.setTargetOn(day, n);
  });

  Widget _panel(BuildContext context) {
    final t = context.type;
    final day = _day;
    final differing = [
      for (final day in d.daysOn.toList()..sort())
        if (d.differs(day)) day,
    ];
    return TendCard(
      padding: const EdgeInsets.all(Space.x16),
      color: context.colors.field,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            liveRegion: true,
            child: Text(
              day == null ? 'A day’s own name or time' : weekdayName(day),
              key: const ValueKey('varies-heading'),
              style: t.headline,
            ),
          ),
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
              d.hasAmounts
                  ? 'Tap a day to give it its own name or time.'
                  : 'Tap a day to give it a name or its own time, or to take '
                        'it off.',
              style: t.subhead,
            ),
          ] else ...[
            ...[
              PanelField(
                key: ValueKey('name-of-$day'),
                fieldKey: 'day-name',
                text: d.ownNames[day] ?? '',
                label: 'Name',
                hint: 'Long run',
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
                    child: Text('Take ${weekdayName(day)} off'),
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
    required this.on,
    required this.differs,
    required this.selected,
    required this.said,
    required this.onTap,
    this.field,
  });
  final int day;

  /// Where its amount is typed; null shows a tick, or "off".
  final Widget? field;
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
    final field = this.field;
    final name = Text(
      weekdayShort(day),
      style: t.label.copyWith(color: colors.inkSecondary),
    );
    return Column(
      children: [
        if (field != null) ...[
          ExcludeSemantics(child: FittedBox(child: name)),
          const SizedBox(height: Space.x4),
        ],
        if (field != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.x2),
            child: field,
          )
        else
          Pressable(
            selected: selected,
            semanticLabel: said,
            pressedScale: 0.95,
            onTap: onTap,
            child: ExcludeSemantics(
              child: AnimatedContainer(
                duration: Fade.state,
                margin: const EdgeInsets.symmetric(horizontal: Space.x2),
                padding: const EdgeInsets.symmetric(vertical: Space.x8),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: on ? colors.card : colors.field,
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
                      name,
                      const SizedBox(height: Space.x4),
                      if (on)
                        LineIcon.ui(
                          UiIcon.tick,
                          size: 20,
                          color: ink,
                          strokeWidth: differs ? 3 : 2,
                        )
                      else
                        Text('off', style: t.chip.copyWith(color: ink)),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// A day's amount, typed in place. Empty is a day off.
class _AmountField extends StatefulWidget {
  const _AmountField({
    required this.fieldKey,
    required this.value,
    required this.hint,
    required this.said,
    required this.decimal,
    required this.onFocus,
    required this.onChanged,
  });
  final String fieldKey;
  final num? value;
  final String hint;

  /// The day and what it asks for, for screen readers.
  final String said;
  final bool decimal;
  final VoidCallback onFocus;

  /// Called with each number, and with null once it is empty.
  final ValueChanged<num?> onChanged;

  @override
  State<_AmountField> createState() => _AmountFieldState();
}

class _AmountFieldState extends State<_AmountField> {
  late final _text = TextEditingController(text: _shown);
  final _focus = FocusNode();

  String get _shown => widget.value == null ? '' : formatAmount(widget.value!);
  num? get _typed => num.tryParse(_text.text.replaceAll(',', '.'));

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (_focus.hasFocus) {
        _text.selection = TextSelection(
          baseOffset: 0,
          extentOffset: _text.text.length,
        );
        widget.onFocus();
      } else {
        _text.text = _shown;
      }
    });
  }

  @override
  void didUpdateWidget(_AmountField old) {
    super.didUpdateWidget(old);
    if (!_focus.hasFocus && _typed != widget.value) _text.text = _shown;
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final colors = context.colors;
    return Semantics(
      label: widget.said,
      child: TextField(
        key: ValueKey(widget.fieldKey),
        controller: _text,
        focusNode: _focus,
        textAlign: TextAlign.center,
        style: t.chip,
        keyboardType: TextInputType.numberWithOptions(decimal: widget.decimal),
        textInputAction: TextInputAction.done,
        inputFormatters: [
          FilteringTextInputFormatter.allow(
            RegExp(widget.decimal ? r'[\d.,]' : r'\d'),
          ),
          LengthLimitingTextInputFormatter(6),
        ],
        decoration: InputDecoration(
          hintText: widget.hint,
          hintStyle: t.chip.copyWith(color: colors.inkSecondary),
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: Space.x2,
            vertical: Space.x12,
          ),
          enabledBorder: fieldOutline(colors.circle),
          focusedBorder: fieldOutline(colors.ink),
        ),
        onChanged: (text) {
          if (text.isEmpty) return widget.onChanged(null);
          if (_typed case final n?) widget.onChanged(n);
        },
      ),
    );
  }
}
