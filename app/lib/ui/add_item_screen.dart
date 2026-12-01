import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../state/controller.dart';
import 'counting.dart';
import 'custom_schedule_sheet.dart';
import 'scope.dart';
import 'tokens.dart';
import 'typed_schedule.dart';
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
  PresetDefinition? _presetDef;
  When? _when;
  bool _count = false;
  List<String> _slots = const [];

  /// The policy the item had when editing (or the preset's), so switches this
  /// screen does not show are kept.
  Policy _basePolicy = const Policy();

  /// The track of the item or preset this screen was filled from. Kept when
  /// the count is unchanged, so details the screen does not show (counting
  /// days, not taps, for the gym preset) survive an edit.
  Track? _baseQuotaTrack;

  /// "If you miss one" (U3, U6): what the person picked on this screen, or
  /// what the item had when it was opened. Null means the default for the
  /// schedule (D1: by how often it recurs).
  OnMiss? _miss;

  /// The schedule the loaded choice belongs to. If the person picks another
  /// schedule without touching the choice, the new schedule's default
  /// applies, since the old one was chosen for a different rhythm.
  String? _missFor;
  bool _loaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    _loaded = true;
    final e = widget.existing;
    if (e != null) {
      final c = TendScope.of(context);
      final v = currentVersion(e, c.today);
      _name.text = e.name;
      _slots = v.schedule.slots;
      _basePolicy = v.policy;
      _grace.text = v.policy.graceDays?.toString() ?? '';
      _loadDefinition(v.schedule.rule, v.tracks);
      _miss = v.policy.onMiss;
      _missFor = _when!.sentence;
    }
  }

  /// Fills the screen from an existing definition (an edit, or a preset).
  void _loadDefinition(ScheduleRule rule, List<Track> tracks) {
    final track = tracks.isEmpty ? null : tracks.first;
    final target = track?.target?.value;
    _baseQuotaTrack = rule is PeriodQuota ? track : null;
    if (rule is PeriodQuota && target != null) {
      _when = When(rule, times: target.round());
      return;
    }
    _when = When(rule);
    final isAmount =
        track != null &&
        target != null &&
        track.measurement.type == MeasureType.quantity;
    if (isAmount) {
      _count = true;
      _target.text = '$target'.replaceAll(RegExp(r'\.0$'), '');
      _unit.text = track.measurement.unit ?? 'times';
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
  List<When> _quickPicks(TendController c) {
    final today = c.today;
    final presetRule = _presetDef?.schedule.rule;
    final presetTarget = _presetDef?.tracks.first.target?.value;
    final candidates = <When>[
      if (presetRule != null)
        When(
          presetRule,
          times: presetRule is PeriodQuota ? presetTarget?.round() : null,
        ),
      When(Every(1, EveryUnit.day, today)), // S2: the daily form
      When(Every(1, EveryUnit.week, today)),
      const When(PeriodQuota(QuotaPeriod.week), times: 3),
      When(Every(1, EveryUnit.month, today)),
    ];
    final seen = <String>{};
    return [
      for (final w in candidates)
        if (seen.add(w.sentence)) w,
    ].take(3).toList();
  }

  /// The chosen times of day, cut to one when the schedule cannot repeat in a
  /// day (only daily and weekday schedules can).
  List<String> _slotsFor(ScheduleRule rule) =>
      allowsManySlots(rule) ? _slots : _slots.take(1).toList();

  void _toggleSlot(ScheduleRule rule, String slot) {
    HapticFeedback.selectionClick();
    setState(() {
      final current = _slotsFor(rule);
      if (current.contains(slot)) {
        _slots = [
          for (final x in current)
            if (x != slot) x,
        ];
      } else if (allowsManySlots(rule)) {
        _slots = normalizeSlots([...current, slot]);
      } else {
        _slots = [slot];
      }
    });
  }

  Future<void> _addSpecificTime(ScheduleRule rule) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 9, minute: 0),
    );
    if (picked == null) return;
    final hh = picked.hour.toString().padLeft(2, '0');
    final mm = picked.minute.toString().padLeft(2, '0');
    final slot = '$hh:$mm';
    if (!_slotsFor(rule).contains(slot)) _toggleSlot(rule, slot);
  }

  /// The schedule this screen describes: the picked rule and times of day.
  Schedule _schedule(When w) => Schedule(w.rule, slots: _slotsFor(w.rule));

  /// What is measured. "N times a week" counts to N; a counted number counts
  /// to its target; an item due several times a day that is only checked
  /// counts to the number of slots, one tap per slot.
  List<Track> _tracks(When w) {
    final slots = _slotsFor(w.rule);
    if (w.isQuota && w.times != null) {
      final base = _baseQuotaTrack;
      if (base != null && base.target?.value == w.times) return [base];
      return [quotaTrack(w.times!)];
    }
    final target = num.tryParse(_target.text);
    if (_count && target != null && target > 0) {
      final unit = _unit.text.trim().isEmpty ? 'times' : _unit.text.trim();
      return [amountTrack(target, unit)];
    }
    if (slots.length > 1) return [perSlotTrack(slots.length)];
    return [Track.check()];
  }

  /// The policy: the base one with this screen's grace days, and per-slot
  /// evaluation when each slot is its own tap and the target splits evenly
  /// (spec S9).
  /// Whether "If you miss one" applies: not for a one-off, a schedule counted
  /// from when it was last done (it always waits, CH1), or no schedule.
  bool _missApplies(When w) =>
      w.rule is! OneTime && w.rule is! AfterCompletion && w.rule is! AsNeeded;

  /// What a miss does when the person has not chosen: the default for this
  /// schedule (U2, D1).
  OnMiss _defaultMiss(When w) {
    final json = {..._basePolicy.toJson()}
      ..remove('onMiss')
      ..remove('trackStreak');
    final draft = ItemVersion(
      id: 'draft',
      itemId: 'draft',
      effectiveFrom: TendScope.of(context).today,
      tracks: _tracks(w),
      schedule: _schedule(w),
      policy: Policy.fromJson(json),
      createdAt: DateTime.utc(2000),
      createdBy: 'draft',
    );
    return profileFor(
      widget.existing?.structure ?? Structure.simple,
      draft,
    ).onMiss;
  }

  /// Whether the item waits until done, so "While paused" applies (L2b): a
  /// one-off or a chore always waits; a calendar schedule only when "If you
  /// miss one" is "It waits until you do it"; "Just log" never does.
  bool _waits(When w) =>
      w.rule is! AsNeeded && (!_missApplies(w) || _missOf(w) == OnMiss.overdue);

  /// The choice shown and saved for [w].
  OnMiss _missOf(When w) =>
      (_missFor == null || _missFor == w.sentence ? _miss : null) ??
      _defaultMiss(w);

  Policy _policy(When w) {
    final json = {..._basePolicy.toJson()};
    // U6: the behaviour is saved with the version. One choice on screen sets
    // both switches: missed with a streak, or waiting with none.
    if (_missApplies(w)) {
      final miss = _missOf(w);
      json['onMiss'] = miss.name;
      json['trackStreak'] = miss == OnMiss.fail;
    } else {
      json
        ..remove('onMiss')
        ..remove('trackStreak');
    }
    final grace = int.tryParse(_grace.text);
    if (grace == null) {
      json.remove('graceDays');
    } else {
      json['graceDays'] = grace;
    }
    final slots = _slotsFor(w.rule);
    final target = _tracks(w).first.target?.value;
    final perSlot =
        slots.length > 1 &&
        !w.isQuota &&
        target != null &&
        target % slots.length == 0;
    json['slotEvaluation'] = perSlot ? 'perSlot' : 'total';
    return Policy.fromJson(json);
  }

  Future<void> _save(TendController c, When w) async {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    final e = widget.existing;
    if (e == null) {
      await c.addItem(
        name: name,
        schedule: _schedule(w),
        tracks: _tracks(w),
        policy: _policy(w),
        presetId: _preset?.id,
      );
    } else {
      await c.updateItem(
        e,
        name: name,
        schedule: _schedule(w),
        tracks: _tracks(w),
        policy: _policy(w),
      );
    }
    if (mounted) Navigator.of(context).pop();
  }

  Widget _timeOfDay(BuildContext context, ScheduleRule rule) {
    final t = context.type;
    final slots = _slotsFor(rule);
    final many = allowsManySlots(rule);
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
                onTap: () => _toggleSlot(rule, part),
              ),
            for (final time in slots.where(isTimeSlot))
              TendChip(
                key: ValueKey('slot-$time'),
                label: slotLabel(time),
                selected: true,
                icon: Icons.schedule,
                onTap: () => _toggleSlot(rule, time),
              ),
            TendChip(
              key: const ValueKey('slot-specific'),
              icon: Icons.add,
              label: 'Specific time',
              onTap: () => _addSpecificTime(rule),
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

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final t = context.type;
    final colors = context.colors;
    final hasName = _name.text.trim().isNotEmpty;
    final picks = _quickPicks(c);
    final when = _when ?? picks.first;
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
                      final def = p.definition(c.today);
                      _preset = p;
                      _presetDef = def;
                      _basePolicy = def.policy;
                      _name.text = p.name;
                      _count = false;
                      _loadDefinition(def.schedule.rule, def.tracks);
                      _miss = def.policy.onMiss;
                      _missFor = _miss == null ? null : _when!.sentence;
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
                for (final w in picks)
                  TendChip(
                    label: w.sentence,
                    selected: w.sentence == when.sentence,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _when = w);
                    },
                  ),
                // UX 3.3: "Just once" is always offered, with an optional
                // due date below.
                TendChip(
                  key: const ValueKey('just-once'),
                  label: 'Just once',
                  selected: when.rule is OneTime,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    if (when.rule is! OneTime) {
                      setState(() => _when = const When(OneTime()));
                    }
                  },
                ),
                TendChip(
                  key: const ValueKey('custom-schedule'),
                  icon: Icons.tune,
                  label: 'Custom',
                  // A schedule that is not one of the picks came from here.
                  selected:
                      when.rule is! OneTime &&
                      !picks.any((w) => w.sentence == when.sentence),
                  onTap: () async {
                    final picked = await showCustomSchedule(
                      context,
                      initial: when,
                      today: c.today,
                    );
                    if (picked != null) setState(() => _when = picked);
                  },
                ),
              ],
            ),
            if (when.rule case OneTime(:final dueOn)) ...[
              const SizedBox(height: Space.x8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      dueOn == null ? 'No due date' : 'Due ${plainDate(dueOn)}',
                      style: t.body,
                    ),
                  ),
                  TextButton(
                    key: const ValueKey('pick-due'),
                    onPressed: () async {
                      final today = c.today;
                      final start = dueOn ?? today.addDays(7);
                      final picked = await showDatePicker(
                        context: context,
                        helpText: 'Due by',
                        initialDate: DateTime(
                          start.year,
                          start.month,
                          start.day,
                        ),
                        firstDate: DateTime(today.year, today.month, today.day),
                        lastDate: DateTime(
                          today.year + 5,
                          today.month,
                          today.day,
                        ),
                      );
                      if (picked == null || !mounted) return;
                      setState(
                        () => _when = When(
                          OneTime(
                            LocalDate(picked.year, picked.month, picked.day),
                          ),
                        ),
                      );
                    },
                    child: Text(dueOn == null ? 'Add a date' : 'Change'),
                  ),
                  if (dueOn != null)
                    TextButton(
                      key: const ValueKey('clear-due'),
                      onPressed: () =>
                          setState(() => _when = const When(OneTime())),
                      child: const Text('No date'),
                    ),
                ],
              ),
            ],
            const SizedBox(height: Space.x8),
            TextField(
              key: const ValueKey('typed-schedule'),
              decoration: const InputDecoration(
                hintText: 'Or type it: every 3 days, 3 times a week',
              ),
              onChanged: (text) {
                final parsed = parseTypedSchedule(text, c.today);
                if (parsed != null) setState(() => _when = parsed);
              },
            ),
            const SizedBox(height: Space.x16),
            _Preview(
              when: when,
              schedule: _schedule(when),
              tracks: _tracks(when),
            ),
            const SizedBox(height: Space.x24),
            _timeOfDay(context, when.rule),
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
                if (!when.isQuota)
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
                if (_count && !when.isQuota) ...[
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
                    hintText:
                        '${defaultGraceDays(approxPeriodDays(when.rule))}',
                  ),
                ),
                if (_missApplies(when)) ...[
                  const SizedBox(height: Space.x16),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text('If you miss one', style: t.body),
                  ),
                  const SizedBox(height: Space.x4),
                  Wrap(
                    spacing: Space.x8,
                    runSpacing: Space.x4,
                    children: [
                      TendChip(
                        key: const ValueKey('miss-fail'),
                        label: 'It counts as missed',
                        selected: _missOf(when) == OnMiss.fail,
                        onTap: () => setState(() {
                          _miss = OnMiss.fail;
                          _missFor = when.sentence;
                        }),
                      ),
                      TendChip(
                        key: const ValueKey('miss-overdue'),
                        label: 'It waits until you do it',
                        selected: _missOf(when) == OnMiss.overdue,
                        onTap: () => setState(() {
                          _miss = OnMiss.overdue;
                          _missFor = when.sentence;
                        }),
                      ),
                    ],
                  ),
                  const SizedBox(height: Space.x4),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _missOf(when) == OnMiss.fail
                          ? 'Keeps a streak. A missed one counts against it.'
                          : 'No streak. It stays on Today as overdue until done.',
                      style: t.subhead,
                    ),
                  ),
                ],
                if (_waits(when)) ...[
                  const SizedBox(height: Space.x16),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text('While paused', style: t.body),
                  ),
                  const SizedBox(height: Space.x4),
                  Wrap(
                    spacing: Space.x8,
                    runSpacing: Space.x4,
                    children: [
                      for (final (value, key, label) in const [
                        (PauseLateness.waits, 'paused-waits', 'Waits for me'),
                        (
                          PauseLateness.keepsDeadline,
                          'paused-deadline',
                          'Keeps its deadline',
                        ),
                      ])
                        TendChip(
                          key: ValueKey(key),
                          label: label,
                          selected: _basePolicy.pauseLateness == value,
                          onTap: () => setState(() {
                            _basePolicy = Policy.fromJson({
                              ..._basePolicy.toJson(),
                              'pauseLateness': value.name,
                            });
                          }),
                        ),
                    ],
                  ),
                  const SizedBox(height: Space.x4),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _basePolicy.pauseLateness == PauseLateness.waits
                          ? 'Days you are paused do not count as late.'
                          : 'Lateness counts from the real due date, pause or not.',
                      style: t.subhead,
                    ),
                  ),
                ],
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
            onPressed: hasName ? () => _save(c, when) : null,
          ),
        ),
      ),
    );
  }
}

/// The live "next dates" preview under the schedule picker.
class _Preview extends StatelessWidget {
  const _Preview({
    required this.when,
    required this.schedule,
    required this.tracks,
  });
  final When when;
  final Schedule schedule;
  final List<Track> tracks;

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final dates = when.isQuota
        ? const <LocalDate>[]
        : c.previewDates(schedule, tracks: tracks, count: 4);
    final t = context.type;
    final next = dates.isEmpty
        ? ''
        : '  ·  ${dates.map((d) => formatDate(d, c.today)).join(', ')}';
    return AnimatedSwitcher(
      duration: Fade.standard,
      child: Text(
        '${when.sentence}$next',
        key: const ValueKey('preview'),
        style: t.subhead,
      ),
    );
  }
}
