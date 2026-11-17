import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../state/controller.dart';
import 'custom_schedule_sheet.dart';
import 'scope.dart';
import 'tokens.dart';
import 'widgets.dart';

/// Add (or edit) an item: What? When? Save. Everything else is under
/// "More options".
class AddItemScreen extends StatefulWidget {
  const AddItemScreen({super.key, this.existing});
  final Item? existing;

  @override
  State<AddItemScreen> createState() => _AddItemScreenState();
}

class _AddItemScreenState extends State<AddItemScreen> {
  final _name = TextEditingController();
  final _target = TextEditingController(text: '8');
  final _unit = TextEditingController(text: 'times');
  final _grace = TextEditingController();
  Preset? _preset;
  Schedule? _schedule;
  bool _count = false;
  List<String> _slots = const [];

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      _name.text = e.name;
      _schedule = e.schedule;
      _slots = e.slots;
      _grace.text = e.graceDays.toString();
      final m = e.measure;
      if (m is CountMeasure) {
        _count = true;
        _target.text = '${m.target}'.replaceAll(RegExp(r'\.0$'), '');
        _unit.text = m.unit;
      }
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _target.dispose();
    _unit.dispose();
    _grace.dispose();
    super.dispose();
  }

  /// Exactly three suggestions: the preset's own first, then common ones.
  List<Schedule> _quickPicks(TendController c) {
    final today = c.today;
    final candidates = <Schedule>[
      ?_preset?.schedule(today),
      const WeekdaysSchedule({0, 1, 2, 3, 4, 5, 6}),
      IntervalSchedule(
        every: 1,
        unit: IntervalUnit.week,
        countFrom: CountFrom.fixed,
        start: today,
      ),
      const PerPeriodSchedule(times: 3, period: Period.week),
      IntervalSchedule(
        every: 1,
        unit: IntervalUnit.month,
        countFrom: CountFrom.fixed,
        start: today,
      ),
    ];
    final seen = <String>{};
    return [
      for (final s in candidates)
        if (seen.add(scheduleSentence(s))) s,
    ].take(3).toList();
  }

  Measure get _measure {
    final target = num.tryParse(_target.text);
    if (_count && target != null && target > 0) {
      return CountMeasure(
        target: target,
        unit: _unit.text.trim().isEmpty ? 'times' : _unit.text.trim(),
      );
    }
    return const CheckMeasure();
  }

  /// The chosen times of day, cut to one when the schedule cannot repeat in a
  /// day (only daily and weekday schedules can).
  List<String> _slotsFor(Schedule s) =>
      allowsManySlots(s) ? _slots : _slots.take(1).toList();

  void _toggleSlot(Schedule s, String slot) {
    HapticFeedback.selectionClick();
    setState(() {
      final current = _slotsFor(s);
      if (current.contains(slot)) {
        _slots = [
          for (final x in current)
            if (x != slot) x,
        ];
      } else if (allowsManySlots(s)) {
        _slots = normalizeSlots([...current, slot]);
      } else {
        _slots = [slot];
      }
    });
  }

  Future<void> _addSpecificTime(Schedule s) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 9, minute: 0),
    );
    if (picked == null) return;
    final hh = picked.hour.toString().padLeft(2, '0');
    final mm = picked.minute.toString().padLeft(2, '0');
    final slot = '$hh:$mm';
    if (!_slotsFor(s).contains(slot)) _toggleSlot(s, slot);
  }

  Widget _timeOfDay(BuildContext context, Schedule schedule) {
    final t = context.type;
    final slots = _slotsFor(schedule);
    final many = allowsManySlots(schedule);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Time of day', style: t.footnote),
        const SizedBox(height: Space.x4),
        Wrap(
          spacing: Space.x8,
          runSpacing: Space.x4,
          children: [
            TendChip(
              key: const ValueKey('slot-anytime'),
              label: 'Anytime',
              selected: slots.isEmpty,
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _slots = const []);
              },
            ),
            for (final part in dayParts)
              TendChip(
                key: ValueKey('slot-$part'),
                label: slotLabel(part),
                selected: slots.contains(part),
                onTap: () => _toggleSlot(schedule, part),
              ),
            for (final time in slots.where(isTimeSlot))
              TendChip(
                key: ValueKey('slot-$time'),
                label: slotLabel(time),
                selected: true,
                icon: Icons.schedule,
                onTap: () => _toggleSlot(schedule, time),
              ),
            TendChip(
              key: const ValueKey('slot-specific'),
              icon: Icons.add,
              label: 'Specific time',
              onTap: () => _addSpecificTime(schedule),
            ),
          ],
        ),
        const SizedBox(height: Space.x4),
        Text(
          many
              ? 'Pick more than one to be reminded several times a day.'
              : 'Several times a day works for daily and weekday items.',
          style: t.subhead,
        ),
      ],
    );
  }

  Item _draft(TendController c, Schedule s) => Item(
    id: 'draft',
    name: _name.text,
    schedule: s,
    measure: _measure,
    slots: _slotsFor(s),
    timezone: c.timezone,
    createdBy: c.userId,
    createdAt: c.now,
  );

  Future<void> _save(TendController c, Schedule schedule) async {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    final grace = int.tryParse(_grace.text);
    final e = widget.existing;
    if (e == null) {
      await c.addItem(
        c.newItem(
          name: name,
          schedule: schedule,
          measure: _measure,
          slots: _slotsFor(schedule),
          graceDays: grace,
          presetId: _preset?.id,
        ),
      );
    } else {
      await c.updateItem(
        Item(
          id: e.id,
          name: name,
          schedule: schedule,
          measure: _measure,
          slots: normalizeSlots(_slotsFor(schedule)),
          graceDays: grace,
          timezone: e.timezone,
          mode: e.mode,
          createdBy: e.createdBy,
          createdAt: e.createdAt,
          archivedAt: e.archivedAt,
          presetId: e.presetId,
        ),
      );
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final t = context.type;
    final colors = context.colors;
    final hasName = _name.text.trim().isNotEmpty;
    final picks = _quickPicks(c);
    final schedule = _schedule ?? picks.first;
    final showPresets = widget.existing == null && _preset == null;
    final presetMatches = filterPresets(_name.text).take(8).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.existing == null ? 'Add' : 'Edit',
          style: t.headline,
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          Space.margin,
          Space.x8,
          Space.margin,
          Space.x24,
        ),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          Text('What', style: t.footnote),
          const SizedBox(height: Space.x8),
          TextField(
            key: const ValueKey('name-field'),
            controller: _name,
            autofocus: widget.existing == null,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.done,
            style: t.title3,
            decoration: const InputDecoration(
              hintText: 'What do you want to keep up with?',
            ),
            onChanged: (_) => setState(() {}),
          ),
          if (showPresets) ...[
            const SizedBox(height: Space.x16),
            Text('Suggestions', style: t.footnote),
            const SizedBox(height: Space.x4),
            Wrap(
              spacing: Space.x8,
              runSpacing: Space.x4,
              children: [
                for (final p in presetMatches)
                  TendChip(
                    key: ValueKey('add-preset-${p.id}'),
                    label: p.name,
                    onTap: () => setState(() {
                      _preset = p;
                      _name.text = p.name;
                      _schedule = p.schedule(c.today);
                      final m = p.measure;
                      _count = m is CountMeasure;
                      if (m is CountMeasure) {
                        _target.text = '${m.target}'.replaceAll(
                          RegExp(r'\.0$'),
                          '',
                        );
                        _unit.text = m.unit;
                      }
                    }),
                  ),
              ],
            ),
          ],
          if (hasName) ...[
            const SizedBox(height: Space.x32),
            Text('When', style: t.footnote),
            const SizedBox(height: Space.x4),
            Wrap(
              spacing: Space.x8,
              runSpacing: Space.x4,
              children: [
                for (final s in picks)
                  TendChip(
                    label: scheduleSentence(s),
                    selected: scheduleSentence(s) == scheduleSentence(schedule),
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _schedule = s);
                    },
                  ),
                TendChip(
                  key: const ValueKey('custom-schedule'),
                  icon: Icons.tune,
                  label: 'Custom',
                  onTap: () async {
                    final picked = await showCustomSchedule(
                      context,
                      initial: schedule,
                      today: c.today,
                    );
                    if (picked != null) setState(() => _schedule = picked);
                  },
                ),
              ],
            ),
            const SizedBox(height: Space.x16),
            _Preview(item: _draft(c, schedule), schedule: schedule),
            const SizedBox(height: Space.x24),
            _timeOfDay(context, schedule),
            const SizedBox(height: Space.x16),
            ExpansionTile(
              key: const ValueKey('more-options'),
              tilePadding: EdgeInsets.zero,
              childrenPadding: EdgeInsets.zero,
              shape: const Border(),
              collapsedShape: const Border(),
              iconColor: colors.inkSecondary,
              collapsedIconColor: colors.inkSecondary,
              title: Text(
                'More options',
                style: t.callout.copyWith(color: colors.inkSecondary),
              ),
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: Space.x8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Count a number each time', style: t.body),
                            Text('Like 8 glasses of water', style: t.subhead),
                          ],
                        ),
                      ),
                      Switch(
                        value: _count,
                        onChanged: (v) => setState(() => _count = v),
                      ),
                    ],
                  ),
                ),
                if (_count) ...[
                  const SizedBox(height: Space.x8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _target,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          decoration: const InputDecoration(
                            labelText: 'Target',
                          ),
                        ),
                      ),
                      const SizedBox(width: Space.x16),
                      Expanded(
                        child: TextField(
                          controller: _unit,
                          decoration: const InputDecoration(labelText: 'Unit'),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: Space.x16),
                TextField(
                  controller: _grace,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: InputDecoration(
                    labelText: 'Extra days before it counts as missed',
                    hintText: '${defaultGraceDays(schedule)}',
                  ),
                ),
                const SizedBox(height: Space.x8),
              ],
            ),
          ],
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(Space.x16),
          child: TendButton(
            key: const ValueKey('save'),
            label: 'Save',
            onPressed: hasName ? () => _save(c, schedule) : null,
          ),
        ),
      ),
    );
  }
}

/// The live "next dates" preview under the schedule picker.
class _Preview extends StatelessWidget {
  const _Preview({required this.item, required this.schedule});
  final Item item;
  final Schedule schedule;

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final dates = nextDates(item, facts: const [], today: c.today, count: 4);
    final t = context.type;
    final sentence = scheduleSentence(schedule);
    final next = dates.isEmpty
        ? ''
        : '  ·  ${dates.map((d) => formatDate(d, c.today)).join(', ')}';
    return AnimatedSwitcher(
      duration: Fade.standard,
      child: Text(
        '$sentence$next',
        key: const ValueKey('preview'),
        style: t.subhead,
      ),
    );
  }
}
