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
import 'icon_screen.dart';
import 'remind_panel.dart';
import 'rhythm_panel.dart';
import 'time_fields.dart';
import 'vary_panel.dart';

/// The answer to one question of the setup (rules 29 and 30): the same panel
/// under a phrase of the sentence and under a row of All settings. Every
/// change goes straight to [draft].
class SetupPanel extends StatelessWidget {
  const SetupPanel({super.key, required this.draft, required this.setup});
  final ItemDraft draft;
  final Setup setup;

  @override
  Widget build(BuildContext context) => switch (setup) {
    Setup.look => _LookPanel(draft: draft),
    Setup.what => _WhatPanel(draft: draft),
    Setup.often => RhythmPanel(draft: draft),
    Setup.limit => _LimitPanel(draft: draft),
    Setup.time => _TimePanel(draft: draft),
    Setup.start => _StartPanel(draft: draft),
    Setup.end => _EndPanel(draft: draft),
    Setup.remind => RemindPanel(draft: draft),
    Setup.much => _MuchPanel(draft: draft),
    Setup.vary => VaryPanel(draft: draft),
    Setup.miss => _MissPanel(draft: draft),
    Setup.who => _WhoPanel(draft: draft),
    Setup.note => _NotePanel(draft: draft),
  };
}

/// Chips to pick one of, in lines that wrap.
class ChoiceChips<T> extends StatelessWidget {
  const ChoiceChips({
    super.key,
    required this.keyPrefix,
    required this.choices,
    required this.selected,
    required this.onPick,
  });
  final String keyPrefix;

  /// The key's last part, the label, and what it stands for.
  final List<(String, String, T)> choices;

  /// The key of the one picked; null for none.
  final String? selected;
  final ValueChanged<T> onPick;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: Space.x8,
    runSpacing: Space.x8,
    children: [
      for (final (key, label, value) in choices)
        TendChip(
          key: ValueKey('$keyPrefix-$key'),
          label: label,
          selected: key == selected,
          onTap: () {
            HapticFeedback.selectionClick();
            FocusScope.of(context).unfocus();
            onPick(value);
          },
        ),
    ],
  );
}

/// Days to pick from, and "Pick a date" for any other.
class DayChips extends StatelessWidget {
  const DayChips({
    super.key,
    required this.keyPrefix,
    required this.choices,
    required this.picked,
    required this.onPick,
    required this.ask,
  });
  final String keyPrefix;
  final List<(String, String, LocalDate?)> choices;
  final LocalDate? picked;
  final ValueChanged<LocalDate?> onPick;

  /// Opens the calendar.
  final Future<LocalDate?> Function() ask;

  @override
  Widget build(BuildContext context) {
    final today = TendScope.of(context).today;
    final known = choices.where((c) => c.$3 == picked).firstOrNull;
    return Wrap(
      spacing: Space.x8,
      runSpacing: Space.x8,
      children: [
        for (final c in choices)
          TendChip(
            key: ValueKey('$keyPrefix-${c.$1}'),
            label: c.$2,
            selected: c == known,
            onTap: () {
              HapticFeedback.selectionClick();
              onPick(c.$3);
            },
          ),
        TendChip(
          key: ValueKey('$keyPrefix-pick'),
          label: known == null && picked != null
              ? dayWord(picked!, today)
              : 'Pick a date',
          selected: known == null,
          onTap: () async {
            FocusScope.of(context).unfocus();
            final day = await ask();
            if (day != null) onPick(day);
          },
        ),
      ],
    );
  }
}

/// A box of words to type in, outlined on a white panel.
class PanelField extends StatefulWidget {
  const PanelField({
    super.key,
    required this.fieldKey,
    required this.text,
    required this.onChanged,
    this.label,
    this.hint,
    this.lines = 1,
    this.maxLength,
    this.autofocus = false,
  });
  final String fieldKey;
  final String text;
  final ValueChanged<String> onChanged;
  final String? label;
  final String? hint;
  final int lines;
  final int? maxLength;
  final bool autofocus;

  @override
  State<PanelField> createState() => _PanelFieldState();
}

class _PanelFieldState extends State<PanelField> {
  late final _text = TextEditingController(text: widget.text);

  @override
  void didUpdateWidget(PanelField old) {
    super.didUpdateWidget(old);
    // Changed from elsewhere, not by typing here.
    if (widget.text != old.text && widget.text != _text.text) {
      _text.text = widget.text;
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return TextField(
      key: ValueKey(widget.fieldKey),
      controller: _text,
      style: context.type.body,
      autofocus: widget.autofocus,
      minLines: widget.lines,
      maxLines: widget.lines == 1 ? 1 : null,
      maxLength: widget.maxLength,
      textCapitalization: widget.lines > 1
          ? TextCapitalization.sentences
          : TextCapitalization.none,
      decoration: InputDecoration(
        labelText: widget.label,
        hintText: widget.hint,
        counterText: '',
        enabledBorder: fieldOutline(colors.circle),
        focusedBorder: fieldOutline(colors.ink),
      ),
      onChanged: widget.onChanged,
    );
  }
}

/// A line over a group of answers in a panel.
class PanelLabel extends StatelessWidget {
  const PanelLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: Space.x16, bottom: Space.x8),
    child: Text(text, style: context.type.subhead),
  );
}

/// The colour and icon on show: the chosen ones, or what a new item gets.
String shownColour(BuildContext context, ItemDraft d) =>
    d.colour ??
    d.preset?.colour ??
    leastUsedColour(
      TendScope.of(context).reads.activeItems.map((i) => i.colour),
    );
String shownIcon(ItemDraft d) =>
    d.icon ?? d.preset?.icon ?? iconForName(d.name);

class _LookPanel extends StatefulWidget {
  const _LookPanel({required this.draft});
  final ItemDraft draft;

  @override
  State<_LookPanel> createState() => _LookPanelState();
}

class _LookPanelState extends State<_LookPanel> {
  ItemDraft get d => widget.draft;

  /// The icon shown before the common ones when it is not one of them: the
  /// item's own, or the last one picked from all. It stays while others are
  /// tried, so it can be picked again.
  late String _own = drawnIcon(shownIcon(d));

  void _set(void Function(ItemDraft d) change) {
    HapticFeedback.selectionClick();
    d.edit(change);
  }

  Future<void> _all(String icon, ItemLook look) async {
    FocusScope.of(context).unfocus();
    final picked = await Navigator.of(context).push(
      MaterialPageRoute<String>(
        builder: (_) => IconScreen(selected: icon, look: look),
      ),
    );
    if (picked == null || !mounted) return;
    _own = picked;
    d.edit((d) => d.icon = picked);
  }

  @override
  Widget build(BuildContext context) {
    final colour = shownColour(context, d);
    final icon = drawnIcon(shownIcon(d));
    final look = context.itemLook(colour);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: Space.x8,
          runSpacing: Space.x8,
          children: [
            for (final key in ItemPalette.keys)
              _ColourDot(
                key: ValueKey('colour-$key'),
                colourKey: key,
                selected: key == colour,
                onTap: () => _set((d) => d.colour = key),
              ),
          ],
        ),
        const SizedBox(height: Space.x16),
        Wrap(
          spacing: Space.x8,
          runSpacing: Space.x8,
          children: [
            for (final key in [
              if (!commonIcons.contains(_own)) _own,
              ...commonIcons,
            ])
              IconChoice(
                key: ValueKey('icon-$key'),
                icon: iconByKey(key),
                look: look,
                size: Dim.iconSquareLarge,
                resting: context.colors.paper,
                selected: key == icon,
                onTap: () => _set((d) => d.icon = key),
              ),
          ],
        ),
        const SizedBox(height: Space.x12),
        Align(
          alignment: Alignment.centerLeft,
          child: TendChip(
            key: const ValueKey('all-icons'),
            label: 'All icons',
            onTap: () => _all(icon, look),
          ),
        ),
      ],
    );
  }
}

class _ColourDot extends StatelessWidget {
  const _ColourDot({
    super.key,
    required this.colourKey,
    required this.selected,
    required this.onTap,
  });
  final String colourKey;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Pressable(
      selected: selected,
      inMutuallyExclusiveGroup: true,
      onTap: onTap,
      pressedScale: 0.9,
      semanticLabel: colourName(colourKey),
      // A 28 px dot in a 36 px box; Pressable makes the tap target at least
      // 44 px (Space.hit).
      child: SizedBox(
        width: 36,
        height: 36,
        child: Center(
          child: AnimatedContainer(
            duration: Fade.state,
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: context.itemLook(colourKey).fill,
              border: Border.all(
                color: selected ? colors.ink : colors.card,
                width: 3,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WhatPanel extends StatelessWidget {
  const _WhatPanel({required this.draft});
  final ItemDraft draft;

  @override
  Widget build(BuildContext context) => ChoiceChips<HabitKind>(
    keyPrefix: 'kind',
    choices: [for (final k in HabitKind.values) (k.name, kindWord(k), k)],
    selected: draft.kind.name,
    onPick: (k) => draft.edit((d) => d.pickKind(k)),
  );
}

class _TimePanel extends StatefulWidget {
  const _TimePanel({required this.draft});
  final ItemDraft draft;

  @override
  State<_TimePanel> createState() => _TimePanelState();
}

class _TimePanelState extends State<_TimePanel> {
  ItemDraft get d => widget.draft;

  static const _cues = [
    'after breakfast',
    'after lunch',
    'after dinner',
    'before bed',
  ];

  /// Whether "After…" is open for the person's own words.
  late bool _own = d.cue != null && !_cues.contains(d.cue);

  void _cue(String? cue) {
    HapticFeedback.selectionClick();
    setState(() => _own = false);
    d.edit((d) => d.comeAfter(d.cue == cue ? null : cue));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final own = _own && (d.cue == null || !_cues.contains(d.cue));
    return TimeFields(
      slots: d.cue == null ? d.shownSlots : const [],
      many: allowsManySlots(d.when.rule),
      anytime: d.cue == null && !own,
      onChanged: (slots) {
        _own = false;
        d.edit((d) {
          d.cue = null;
          d.slots = slots;
        });
      },
      between: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Or right after something you already do', style: t.subhead),
          const SizedBox(height: Space.x8),
          Wrap(
            spacing: Space.x8,
            runSpacing: Space.x8,
            children: [
              for (final cue in _cues)
                TendChip(
                  key: ValueKey('cue-$cue'),
                  label: capitalise(cue),
                  selected: d.cue == cue,
                  onTap: () => _cue(cue),
                ),
              TendChip(
                key: const ValueKey('cue-own'),
                label: 'After…',
                selected: own,
                onTap: () {
                  HapticFeedback.selectionClick();
                  final open = !own;
                  if (d.cue != null) d.edit((d) => d.comeAfter(null));
                  setState(() => _own = open);
                },
              ),
            ],
          ),
          if (own) ...[
            const SizedBox(height: Space.x8),
            PanelField(
              fieldKey: 'cue-words',
              text: d.cue?.replaceFirst(RegExp('^after '), '') ?? '',
              hint: 'the gym, school drop-off',
              label: 'After',
              autofocus: d.cue == null,
              maxLength: maxCueLength - 6,
              onChanged: (words) => d.edit(
                (d) => d.comeAfter(
                  words.trim().isEmpty ? null : 'after ${words.trim()}',
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _StartPanel extends StatelessWidget {
  const _StartPanel({required this.draft});
  final ItemDraft draft;

  /// How far back a first or last day goes: ten years.
  static const _within = 3653;

  @override
  Widget build(BuildContext context) {
    final d = draft;
    final today = d.today;
    final grid = TendScope.of(context).settings.weekGrid;
    Future<LocalDate?> ask(LocalDate? from, {required bool past}) =>
        pickDueDate(
          context,
          today: today,
          initial: from ?? today,
          first: past ? today.addDays(-_within) : null,
          last: past ? today : null,
          helpText: setupQuestion(d, Setup.start),
        );
    if (d.kind == HabitKind.stop) {
      final from = d.startedOn ?? today;
      return DayChips(
        keyPrefix: 'start',
        picked: from,
        choices: [
          ('today', 'Today', today),
          ('yesterday', 'Yesterday', today.addDays(-1)),
        ],
        onPick: (day) => d.edit((d) => d.startedOn = day == today ? null : day),
        ask: () => ask(from, past: true),
      );
    }
    if (d.fromLastDone) {
      return DayChips(
        keyPrefix: 'start',
        picked: d.lastDone,
        choices: [
          ('unsure', 'Not sure', null),
          ('today', 'Today', today),
          ('yesterday', 'Yesterday', today.addDays(-1)),
          ('week', 'A week ago', today.addDays(-7)),
        ],
        onPick: (day) => d.edit((d) => d.lastDone = day),
        ask: () => ask(d.lastDone, past: true),
      );
    }
    final from = d.countsFrom;
    // The next first day of a week: a fresh start.
    final week = grid.weekOf(today).$2.addDays(1);
    return DayChips(
      keyPrefix: 'start',
      picked: from,
      choices: [
        ('today', 'Today', today),
        ('tomorrow', 'Tomorrow', today.addDays(1)),
        if (today.daysUntil(week) > 1)
          ('week', 'On ${weekdayName(week.isoWeekday)}', week),
      ],
      onPick: (day) => d.edit((d) => d.startOn(day)),
      ask: () => ask(from.isBefore(today) ? null : from, past: false),
    );
  }
}

class _EndPanel extends StatelessWidget {
  const _EndPanel({required this.draft});
  final ItemDraft draft;

  @override
  Widget build(BuildContext context) {
    final d = draft;
    final from = d.startsOn ?? d.today;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DayChips(
          keyPrefix: 'end',
          picked: d.endOn,
          choices: [
            ('never', 'Never', null),
            // For a week: seven days, the first one counted.
            ('week', 'After a week', from.addDays(6)),
            ('month', 'After a month', from.addMonths(1).addDays(-1)),
          ],
          onPick: (day) => d.edit((d) => d.endOn = day),
          ask: () => pickDueDate(
            context,
            today: d.today,
            initial: d.endOn == null || d.endOn!.isBefore(d.today)
                ? null
                : d.endOn,
            helpText: 'The last day',
          ),
        ),
        const SizedBox(height: Space.x12),
        Text(
          d.endOn == null
              ? 'It keeps coming round until you archive it.'
              : 'Nothing is due after this day. Its history stays.',
          style: context.type.subhead,
        ),
      ],
    );
  }
}

const _units = {
  HowCounted.count: 'glasses, pages, reps',
  HowCounted.amount: 'litres, km, ₹',
};

class _MuchPanel extends StatelessWidget {
  const _MuchPanel({required this.draft});
  final ItemDraft draft;

  @override
  Widget build(BuildContext context) {
    final d = draft;
    final t = context.type;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ChoiceChips<HowCounted>(
          keyPrefix: 'measure',
          choices: const [
            ('check', 'Just tick it', HowCounted.check),
            ('count', 'Count', HowCounted.count),
            ('amount', 'Amount', HowCounted.amount),
            ('time', 'Time', HowCounted.time),
          ],
          selected: d.howCounted.name,
          onPick: (how) => d.edit((d) => d.countBy(how)),
        ),
        if (d.hasAmounts) ...[
          const SizedBox(height: Space.x16),
          if (d.lineAmounts.isNotEmpty)
            Text(
              'Each one has its own amount, under “Day to day”.',
              key: const ValueKey('amounts-in-list'),
              style: t.subhead,
            )
          else
            NumberBox(
              keyPrefix: 'target',
              label: 'How much',
              value: d.target,
              min: d.howCounted == HowCounted.amount ? 0.01 : 1,
              max: 999999,
              decimal: d.howCounted == HowCounted.amount,
              after: d.howCounted == HowCounted.time ? 'min' : d.unitText,
              onChanged: (n) => d.edit((d) => d.target = n),
            ),
        ],
        if (_units[d.howCounted] case final hint?) ...[
          const SizedBox(height: Space.x16),
          PanelField(
            fieldKey: 'unit-field',
            text: d.unit,
            label: 'What you count',
            hint: hint,
            onChanged: (text) => d.edit((d) => d.unit = text),
          ),
        ],
      ],
    );
  }
}

class _LimitPanel extends StatelessWidget {
  const _LimitPanel({required this.draft});
  final ItemDraft draft;

  @override
  Widget build(BuildContext context) {
    final d = draft;
    final time = d.howCounted == HowCounted.time;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NumberBox(
          keyPrefix: 'limit',
          label: 'At most',
          value: d.limitKnown ? d.target : null,
          min: d.canBeNone
              ? 0
              : d.howCounted == HowCounted.amount
              ? 0.01
              : 1,
          max: 999999,
          decimal: d.howCounted == HowCounted.amount,
          before: 'At most',
          after: time ? 'min' : d.unitText,
          onChanged: (n) => d.edit((d) => d.allow(n)),
        ),
        const SizedBox(height: Space.x16),
        ChoiceChips<QuotaPeriod?>(
          keyPrefix: 'per',
          choices: const [
            ('day', 'A day', null),
            ('week', 'A week', QuotaPeriod.week),
            ('month', 'A month', QuotaPeriod.month),
          ],
          selected: d.limitPer?.name ?? 'day',
          onPick: (per) {
            // A day keeps the weekdays it had.
            if (d.limitPer != per) d.edit((d) => d.limitPer = per);
          },
        ),
        const PanelLabel('Measured by'),
        ChoiceChips<HowCounted>(
          keyPrefix: 'limit-by',
          choices: const [
            ('count', 'Count', HowCounted.count),
            ('amount', 'Amount', HowCounted.amount),
            ('time', 'Minutes', HowCounted.time),
          ],
          selected: d.howCounted.name,
          onPick: (how) => d.edit((d) => d.countBy(how)),
        ),
        if (!time) ...[
          const SizedBox(height: Space.x16),
          PanelField(
            fieldKey: 'limit-unit',
            text: d.unit,
            label: 'What you count',
            hint: d.howCounted == HowCounted.amount
                ? 'litres, ₹'
                : 'cups, slices',
            onChanged: (text) => d.edit((d) => d.unit = text),
          ),
        ],
      ],
    );
  }
}

class _MissPanel extends StatelessWidget {
  const _MissPanel({required this.draft});
  final ItemDraft draft;

  @override
  Widget build(BuildContext context) {
    final d = draft;
    final t = context.type;
    void set(void Function(ItemDraft d) change) {
      HapticFeedback.selectionClick();
      d.edit(change);
    }

    final soon = TendScope.of(context).settings.dueSoonDays;
    final early = d.warnBefore ?? soon;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (d.missApplies) ...[
          RadioCard(
            key: const ValueKey('miss-overdue'),
            label: 'It waits until you do it',
            subtitle: 'For jobs that still need doing. No streak',
            selected: d.miss == OnMiss.overdue,
            onTap: () => set((d) => d.miss = OnMiss.overdue),
          ),
          const SizedBox(height: Space.x8),
          RadioCard(
            key: const ValueKey('miss-fail'),
            label: 'It counts as missed',
            subtitle: 'For habits. The next one starts fresh, with a streak',
            selected: d.miss == OnMiss.fail,
            onTap: () => set((d) => d.miss = OnMiss.fail),
          ),
        ] else
          Text('It waits until you do it.', style: t.body),
        const PanelLabel('Extra days before it counts as late'),
        NumberBox(
          keyPrefix: 'grace',
          label: 'Extra days',
          value: d.shownGrace,
          min: 0,
          max: 99,
          after: d.shownGrace == 1 ? 'day' : 'days',
          onChanged: (n) => d.edit((d) => d.grace = n.round()),
        ),
        if (d.warnApplies) ...[
          const PanelLabel('Show it early, before it is due'),
          NumberBox(
            keyPrefix: 'warn',
            label: 'Days early',
            value: early,
            min: 0,
            max: 99,
            after: early == 1 ? 'day' : 'days',
            onChanged: (n) => d.edit((d) => d.warnBefore = n.round()),
          ),
        ],
        if (d.waits) ...[
          const PanelLabel('If it falls due while you have paused it'),
          ChoiceChips<PauseLateness>(
            keyPrefix: 'paused',
            choices: const [
              ('waits', 'It waits for me', PauseLateness.waits),
              (
                'deadline',
                'It keeps its deadline',
                PauseLateness.keepsDeadline,
              ),
            ],
            selected: d.pauseLateness == PauseLateness.waits
                ? 'waits'
                : 'deadline',
            onPick: (p) => d.edit((d) => d.pauseLateness = p),
          ),
        ],
      ],
    );
  }
}

class _WhoPanel extends StatelessWidget {
  const _WhoPanel({required this.draft});
  final ItemDraft draft;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ChoiceChips<bool>(
        keyPrefix: 'who',
        choices: const [
          ('me', 'Just me', false),
          ('someone', 'With someone', true),
        ],
        selected: draft.withSomeone ? 'someone' : 'me',
        onPick: (on) => draft.edit((d) => d.withSomeone = on),
      ),
      if (draft.withSomeone) ...[
        const SizedBox(height: Space.x12),
        Text(
          'After you add it, you choose how you share it and send the invite.',
          style: context.type.subhead,
        ),
      ],
    ],
  );
}

class _NotePanel extends StatelessWidget {
  const _NotePanel({required this.draft});
  final ItemDraft draft;

  @override
  Widget build(BuildContext context) => PanelField(
    fieldKey: 'note-field',
    text: draft.notes,
    hint: 'The filter’s size, an account number',
    lines: 3,
    maxLength: maxNoteLength,
    onChanged: (text) => draft.edit((d) => d.notes = text),
  );
}
