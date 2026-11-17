import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../state/controller.dart';
import 'custom_schedule_sheet.dart';
import 'scope.dart';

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
  String? _reminder;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      _name.text = e.name;
      _schedule = e.schedule;
      _reminder = e.reminderTime;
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
      return CountMeasure(target: target, unit: _unit.text.trim().isEmpty ? 'times' : _unit.text.trim());
    }
    return const CheckMeasure();
  }

  Item _draft(TendController c, Schedule s) => Item(
    id: 'draft',
    name: _name.text,
    schedule: s,
    measure: _measure,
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
          reminderTime: _reminder,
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
          reminderTime: _reminder,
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
    final text = Theme.of(context).textTheme;
    final hasName = _name.text.trim().isNotEmpty;
    final picks = _quickPicks(c);
    final schedule = _schedule ?? picks.first;
    final showPresets = widget.existing == null && _preset == null;
    final presetMatches = filterPresets(_name.text).take(8).toList();

    return Scaffold(
      appBar: AppBar(title: Text(widget.existing == null ? 'Add' : 'Edit')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          Text('What?', style: text.titleMedium),
          const SizedBox(height: 8),
          TextField(
            key: const ValueKey('name-field'),
            controller: _name,
            autofocus: widget.existing == null,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              hintText: 'What do you want to keep up with?',
              border: OutlineInputBorder(),
            ),
            onChanged: (_) => setState(() {}),
          ),
          if (showPresets) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final p in presetMatches)
                  ActionChip(
                    key: ValueKey('add-preset-${p.id}'),
                    label: Text(p.name),
                    onPressed: () => setState(() {
                      _preset = p;
                      _name.text = p.name;
                      _schedule = p.schedule(c.today);
                      final m = p.measure;
                      _count = m is CountMeasure;
                      if (m is CountMeasure) {
                        _target.text = '${m.target}'.replaceAll(RegExp(r'\.0$'), '');
                        _unit.text = m.unit;
                      }
                    }),
                  ),
              ],
            ),
          ],
          if (hasName) ...[
            const SizedBox(height: 28),
            Text('When?', style: text.titleMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final s in picks)
                  ChoiceChip(
                    label: Text(scheduleSentence(s)),
                    selected: scheduleSentence(s) == scheduleSentence(schedule),
                    onSelected: (_) => setState(() => _schedule = s),
                  ),
                ActionChip(
                  key: const ValueKey('custom-schedule'),
                  avatar: const Icon(Icons.tune, size: 18),
                  label: const Text('Custom'),
                  onPressed: () async {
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
            const SizedBox(height: 12),
            _Preview(item: _draft(c, schedule), schedule: schedule),
            const SizedBox(height: 12),
            ExpansionTile(
              key: const ValueKey('more-options'),
              tilePadding: EdgeInsets.zero,
              title: const Text('More options'),
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Reminder'),
                  subtitle: Text(_reminder ?? 'None'),
                  trailing: _reminder == null
                      ? null
                      : IconButton(
                          tooltip: 'Clear reminder',
                          icon: const Icon(Icons.close),
                          onPressed: () => setState(() => _reminder = null),
                        ),
                  onTap: () async {
                    final t = await showTimePicker(
                      context: context,
                      initialTime: const TimeOfDay(hour: 9, minute: 0),
                    );
                    if (t != null) {
                      setState(() {
                        _reminder =
                            '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
                      });
                    }
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Count a number each time'),
                  subtitle: const Text('Like 8 glasses of water'),
                  value: _count,
                  onChanged: (v) => setState(() => _count = v),
                ),
                if (_count)
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _target,
                          keyboardType: TextInputType.number,
                          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                          decoration: const InputDecoration(labelText: 'Target'),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: TextField(
                          controller: _unit,
                          decoration: const InputDecoration(labelText: 'Unit'),
                        ),
                      ),
                    ],
                  ),
                TextField(
                  controller: _grace,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: InputDecoration(
                    labelText: 'Extra days before it counts as missed',
                    hintText: '${defaultGraceDays(schedule)}',
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ),
          ],
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton(
            key: const ValueKey('save'),
            onPressed: hasName ? () => _save(c, schedule) : null,
            child: const Text('Save'),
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
    final style = Theme.of(context).textTheme.bodyMedium;
    final sentence = scheduleSentence(schedule);
    final next = dates.isEmpty
        ? ''
        : '  ·  ${dates.map((d) => formatDate(d, c.today)).join(', ')}';
    return Text('$sentence$next', key: const ValueKey('preview'), style: style);
  }
}
