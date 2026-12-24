import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../state/controller.dart';
import 'counting.dart';
import 'custom_schedule_sheet.dart';
import 'kit.dart';
import 'scope.dart';
import 'tokens.dart';
import 'typed_schedule.dart';
import 'when_in_day_screen.dart';
import 'widgets.dart';

/// Add (or edit) an item (UX spec 3.5, AddFlow.dc.html): a name, then one
/// sentence read back with its schedule and time of day as tappable words.
/// Everything else is under "More options" (AddMore.dc.html).
class AddItemScreen extends StatefulWidget {
  const AddItemScreen({super.key, this.existing, this.initialName});
  final Item? existing;

  /// A name to start with, from "Add it" on an empty search.
  final String? initialName;

  @override
  State<AddItemScreen> createState() => _AddItemScreenState();
}

/// How the item is counted (UX spec 3.5, More options).
enum _Measure { check, count, amount, time }

/// Which highlighted word of the sentence is open.
enum _Open { none, when, time }

class _AddItemScreenState extends State<AddItemScreen> {
  late final _name = TextEditingController(text: widget.initialName ?? '');
  final _unit = TextEditingController(text: 'times');
  Preset? _preset;
  PresetDefinition? _presetDef;
  When? _when;
  _Open _open = _Open.none;
  _Measure _measure = _Measure.check;
  num _target = 8;
  List<String> _slots = const [];

  /// Extra days before it counts as late; null means the schedule's default.
  int? _grace;

  /// Colour and icon (AP1); null means the default a new item gets (AP2).
  String? _colour;
  String? _icon;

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

  bool get _editing => widget.existing != null;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    _loaded = true;
    final e = widget.existing;
    if (e != null) {
      final c = TendScope.read(context);
      final v = currentVersion(e, c.today);
      _name.text = e.name;
      _colour = e.colour;
      _icon = e.icon;
      _slots = v.schedule.slots;
      _loadedReminder = c.reminderChoiceFor(e);
      _loadedHadSlots = v.schedule.slots.isNotEmpty;
      _basePolicy = v.policy;
      _grace = v.policy.graceDays;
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
    _measure = _Measure.check;
    if (rule is PeriodQuota && target != null) {
      _when = When(rule, times: target.round());
      return;
    }
    _when = When(rule);
    if (track == null || target == null) return;
    final measure = switch (track.measurement.type) {
      MeasureType.count => _Measure.count,
      MeasureType.quantity => _Measure.amount,
      MeasureType.duration => _Measure.time,
      _ => null,
    };
    // A per-slot count (one tap per time of day) is "just done" on screen.
    if (measure == null ||
        (measure == _Measure.count && track.measurement.unit == null)) {
      return;
    }
    _measure = measure;
    _target = target;
    _unit.text = track.measurement.unit ?? 'times';
  }

  void _pickPreset(Preset p, LocalDate today) {
    final def = p.definition(today);
    _preset = p;
    _presetDef = def;
    _basePolicy = def.policy;
    _grace = def.policy.graceDays;
    _name.text = p.name;
    _colour = p.colour;
    _icon = p.icon;
    _slots = def.schedule.slots;
    _reminder = null;
    _loadDefinition(def.schedule.rule, def.tracks);
    _miss = def.policy.onMiss;
    _missFor = _miss == null ? null : _when!.sentence;
    _open = _Open.none;
    FocusScope.of(context).unfocus();
  }

  @override
  void dispose() {
    _name.dispose();
    _unit.dispose();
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

  /// The reminder the person chose on When in the day; null until they do,
  /// so a new item gets the usual one for its times.
  ReminderChoice? _reminder;

  /// The item's reminder when editing, and whether it had times then.
  ReminderChoice? _loadedReminder;
  var _loadedHadSlots = false;

  /// The reminder this screen would save, as the Reminder row shows it.
  ReminderChoice _shownReminder(ScheduleRule rule) {
    final chosen = _reminder;
    if (chosen != null) return chosen;
    final loaded = _loadedReminder;
    // An edit keeps its reminder; one that had no times and none to keep
    // gets the usual one once it has times (as the controller does).
    if (loaded != null && (loaded.on || _loadedHadSlots)) return loaded;
    return ReminderChoice.defaultFor(Schedule(rule, slots: _slotsFor(rule)));
  }

  /// When in the day and the reminder (UX spec 3.5), on their own screen.
  Future<void> _openWhenInDay(ScheduleRule rule) async {
    FocusScope.of(context).unfocus();
    final result = await Navigator.of(context).push<WhenInDay>(
      MaterialPageRoute(
        builder: (_) => WhenInDayScreen(
          slots: _slotsFor(rule),
          reminder: _shownReminder(rule),
          rule: rule,
          many: allowsManySlots(rule),
          name: _name.text,
        ),
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      _slots = result.slots;
      _reminder = result.reminder;
    });
  }

  /// The schedule this screen describes: the picked rule and times of day.
  Schedule _schedule(When w) => Schedule(w.rule, slots: _slotsFor(w.rule));

  String get _unitText =>
      _unit.text.trim().isEmpty ? 'times' : _unit.text.trim();

  /// What is measured. "N times a week" counts to N; a counted item counts
  /// to its target; an item due several times a day that is only checked
  /// counts to the number of slots, one tap per slot.
  List<Track> _tracks(When w) {
    final slots = _slotsFor(w.rule);
    if (w.isQuota && w.times != null) {
      final base = _baseQuotaTrack;
      if (base != null && base.target?.value == w.times) return [base];
      return [quotaTrack(w.times!)];
    }
    final target = Target(Comparator.atLeast, _target);
    switch (_measure) {
      case _Measure.count:
        return [
          Track(
            id: 'main',
            measurement: Measurement(
              MeasureType.count,
              unit: _unitText,
              step: 1,
            ),
            target: target,
            inputMethod: InputMethod.increment,
          ),
        ];
      case _Measure.amount:
        return [amountTrack(_target, _unitText)];
      case _Measure.time:
        return [
          Track(
            id: 'main',
            measurement: const Measurement(
              MeasureType.duration,
              unit: 'min',
              step: 5,
            ),
            target: target,
            inputMethod: InputMethod.increment,
          ),
        ];
      case _Measure.check:
        if (slots.length > 1) return [perSlotTrack(slots.length)];
        return [Track.check()];
    }
  }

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
      effectiveFrom: TendScope.read(context).today,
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

  /// The grace days a schedule gets when none are chosen.
  int _defaultGrace(When w) => defaultGraceDays(approxPeriodDays(w.rule));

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
    final grace = _grace;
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
        colour: _colour,
        icon: _icon,
        reminder: _reminder,
      );
    } else {
      await c.updateItem(
        e,
        name: name,
        schedule: _schedule(w),
        tracks: _tracks(w),
        policy: _policy(w),
        colour: _colour,
        icon: _icon,
        reminder: _reminder,
      );
    }
    if (mounted) Navigator.of(context).pop();
  }

  /// The colour and icon on show: the chosen ones, or what a new item gets.
  String _shownColour(TendController c) =>
      _colour ?? leastUsedColour(c.activeItems.map((i) => i.colour));
  String _shownIcon() => _icon ?? fallbackIcon;

  /// The time-of-day word in the sentence: "anytime", "in the evening",
  /// "at 8:00 am".
  String _timeWord(ScheduleRule rule) {
    final slots = _slotsFor(rule);
    if (slots.isEmpty) return 'anytime';
    final s = slotsSentence(slots);
    final lower = s[0].toLowerCase() + s.substring(1);
    return slots.every(isDayPart) ? 'in the $lower' : 'at $lower';
  }

  /// What the Reminder row says: off, or when it comes ("In the evening",
  /// "15 min before, at 8:00 am", "At 9:00 am" for anytime).
  String _reminderWord(ScheduleRule rule) {
    final r = _shownReminder(rule);
    final anytime = _slotsFor(rule).isEmpty;
    if (!r.on) return anytime ? 'None, pick a time' : 'Off';
    final time = anytime
        ? 'at ${slotLabel(TendScope.read(context).settings.defaultReminderTime)}'
        : _timeWord(rule);
    return switch (r.lead) {
      ReminderLead.atTheTime => _cap(time),
      ReminderLead.quarterBefore => '15 min before, $time',
      ReminderLead.hourBefore => '1 hour before, $time',
      ReminderLead.dayBefore => 'The day before',
    };
  }

  String _lowerFirst(String s) =>
      s.isEmpty ? s : s[0].toLowerCase() + s.substring(1);

  /// The summary rows under "More options".
  String _howMuch() => switch (_measure) {
    _Measure.check => 'Just done or not',
    _Measure.time => '${_num(_target)} min',
    _ => '${_num(_target)} $_unitText',
  };

  Future<void> _openMore() async {
    FocusScope.of(context).unfocus();
    final openTime = await Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute(builder: (_) => _MoreOptions(owner: this)));
    if (openTime == true && mounted) await _openWhenInDay(_when!.rule);
  }

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final t = context.type;
    final colors = context.colors;
    final name = _name.text.trim();
    final hasName = name.isNotEmpty;
    final picks = _quickPicks(c);
    final when = _when ?? picks.first;
    final typed = _name.text.trim().isNotEmpty;
    final presetMatches = filterPresets(_name.text).take(6).toList();
    final showPresets =
        !_editing && _preset == null && presetMatches.isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leadingWidth: 96,
        leading: Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.only(left: Space.x8),
            child: TextButton(
              key: const ValueKey('cancel'),
              onPressed: () => Navigator.of(context).maybePop(),
              child: Text(
                'Cancel',
                style: t.body
                    .weight(FontWeight.w700)
                    .copyWith(color: colors.inkSecondary),
              ),
            ),
          ),
        ),
        centerTitle: true,
        title: Text(_editing ? 'Edit' : 'Add something', style: t.headline),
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
          Padding(
            padding: const EdgeInsets.only(left: Space.x4),
            child: Text(
              'What do you want to keep up with?',
              style: t.subhead.weight(FontWeight.w700),
            ),
          ),
          const SizedBox(height: Space.x8),
          _NameField(
            controller: _name,
            autofocus: !_editing && widget.initialName == null,
            onChanged: () => setState(() {}),
          ),
          if (showPresets) ...[
            const SizedBox(height: 18),
            Padding(
              padding: const EdgeInsets.only(left: Space.x4),
              child: Text(
                typed ? 'Did you mean' : 'Popular, or type your own',
                style: t.subhead.weight(FontWeight.w700),
              ),
            ),
            const SizedBox(height: 10),
            _PresetGrid(
              presets: presetMatches,
              today: c.today,
              onPick: (p) => setState(() => _pickPreset(p, c.today)),
            ),
          ],
          if (hasName) ...[
            const SizedBox(height: 18),
            TendCard(
              padding: const EdgeInsets.all(Space.x20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Sentence(
                    name: name,
                    whenWord: _lowerFirst(when.sentence),
                    timeWord: _timeWord(when.rule),
                    open: _open,
                    onWhen: () => setState(
                      () =>
                          _open = _open == _Open.when ? _Open.none : _Open.when,
                    ),
                    onTime: () => setState(
                      () =>
                          _open = _open == _Open.time ? _Open.none : _Open.time,
                    ),
                  ),
                  AnimatedSize(
                    duration: reduceMotion(context)
                        ? Duration.zero
                        : Fade.standard,
                    alignment: Alignment.topCenter,
                    child: switch (_open) {
                      _Open.when => _whenPicks(context, c, picks, when),
                      _Open.time => _timePicks(context, when.rule),
                      _Open.none => const SizedBox(width: double.infinity),
                    },
                  ),
                  if (when.rule case OneTime(:final dueOn))
                    _dueRow(context, c, dueOn),
                  const SizedBox(height: Space.x16),
                  Container(height: 1, color: colors.rowLine),
                  const SizedBox(height: 14),
                  ComingUp(
                    key: const ValueKey('preview'),
                    when: when,
                    schedule: _schedule(when),
                    tracks: _tracks(when),
                  ),
                ],
              ),
            ),
            const SizedBox(height: Space.x8),
            Pressable(
              key: const ValueKey('more-options'),
              pressedScale: 1,
              dim: 0.5,
              onTap: () => setState(() => _moreOpen = !_moreOpen),
              semanticLabel: 'More options, ${_moreOpen ? 'shown' : 'folded'}',
              child: ExcludeSemantics(
                child: Container(
                  constraints: const BoxConstraints(minHeight: Space.hit),
                  padding: const EdgeInsets.symmetric(horizontal: Space.x4),
                  child: Row(
                    children: [
                      Expanded(child: Text('More options', style: t.chip)),
                      Flexible(
                        child: Text(
                          _moreOpen
                              ? 'Hide'
                              : 'Reminder, amount, if you miss one…',
                          style: t.chip
                              .weight(FontWeight.w600)
                              .copyWith(color: colors.inkSecondary),
                          textAlign: TextAlign.right,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (_moreOpen)
              TendCard(
                padding: const EdgeInsets.symmetric(horizontal: Space.x16),
                child: Column(
                  children: [
                    _SummaryRow(
                      key: const ValueKey('more-row-look'),
                      label: 'Colour and icon',
                      trailing: IconSquare(
                        iconKey: _shownIcon(),
                        colourKey: _shownColour(c),
                        size: 28,
                      ),
                      onTap: _openMore,
                    ),
                    _SummaryRow(
                      key: const ValueKey('more-row-reminder'),
                      label: 'Reminder',
                      value: _reminderWord(when.rule),
                      onTap: () => _openWhenInDay(when.rule),
                    ),
                    if (!when.isQuota)
                      _SummaryRow(
                        key: const ValueKey('more-row-amount'),
                        label: 'How much',
                        value: _howMuch(),
                        onTap: _openMore,
                      ),
                    if (_missApplies(when))
                      _SummaryRow(
                        key: const ValueKey('more-row-miss'),
                        label: 'If you miss one',
                        value: _missOf(when) == OnMiss.fail
                            ? 'It counts as missed'
                            : 'It waits until you do it',
                        onTap: _openMore,
                      ),
                    if (_waits(when))
                      _SummaryRow(
                        key: const ValueKey('more-row-paused'),
                        label: 'While paused',
                        value:
                            _basePolicy.pauseLateness ==
                                PauseLateness.keepsDeadline
                            ? 'Keeps its deadline'
                            : 'Waits for me',
                        onTap: _openMore,
                        last: true,
                      ),
                  ],
                ),
              ),
          ],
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
            key: const ValueKey('save'),
            label: !hasName
                ? (_editing ? 'Save' : 'Add')
                : _editing
                ? 'Save “$name”'
                : 'Add “$name”',
            onPressed: hasName ? () => _save(c, when) : null,
          ),
        ),
      ),
    );
  }

  bool _moreOpen = false;

  Widget _whenPicks(
    BuildContext context,
    TendController c,
    List<When> picks,
    When when,
  ) {
    final t = context.type;
    return Padding(
      padding: const EdgeInsets.only(top: Space.x16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: Space.x8,
            runSpacing: Space.x8,
            children: [
              for (final w in picks)
                TendChip(
                  label: w.sentence,
                  selected: w.sentence == when.sentence,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() {
                      _when = w;
                      _open = _Open.none;
                    });
                  },
                ),
              // UX 3.5: "Just once" is always offered, with an optional due
              // date in the card.
              TendChip(
                key: const ValueKey('just-once'),
                label: 'Just once',
                selected: when.rule is OneTime,
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() {
                    if (when.rule is! OneTime) _when = const When(OneTime());
                    _open = _Open.none;
                  });
                },
              ),
              TendChip(
                key: const ValueKey('custom-schedule'),
                label: 'Custom…',
                dashed: true,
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
                  if (picked != null) {
                    setState(() {
                      _when = picked;
                      _open = _Open.none;
                    });
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: Space.x12),
          TextField(
            key: const ValueKey('typed-schedule'),
            style: t.body,
            decoration: InputDecoration(
              hintText: 'Or type it: every 3 days, 3 times a week',
              fillColor: context.colors.paper,
              isDense: true,
            ),
            onChanged: (text) {
              final parsed = parseTypedSchedule(text, c.today);
              if (parsed != null) setState(() => _when = parsed);
            },
          ),
        ],
      ),
    );
  }

  Widget _timePicks(BuildContext context, ScheduleRule rule) {
    final t = context.type;
    final slots = _slotsFor(rule);
    final many = allowsManySlots(rule);
    return Padding(
      padding: const EdgeInsets.only(top: Space.x16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: Space.x8,
            runSpacing: Space.x8,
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
                  onTap: () => _toggleSlot(rule, time),
                ),
              TendChip(
                key: const ValueKey('slot-specific'),
                label: 'Specific times…',
                dashed: true,
                onTap: () => _openWhenInDay(rule),
              ),
            ],
          ),
          const SizedBox(height: Space.x8),
          Text(
            many
                ? 'Pick more than one to do it several times a day.'
                : 'Several times a day works for daily and weekday items.',
            style: t.subhead,
          ),
        ],
      ),
    );
  }

  Widget _dueRow(BuildContext context, TendController c, LocalDate? dueOn) {
    final t = context.type;
    return Padding(
      padding: const EdgeInsets.only(top: Space.x12),
      child: Row(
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
                initialDate: DateTime(start.year, start.month, start.day),
                firstDate: DateTime(today.year, today.month, today.day),
                lastDate: DateTime(today.year + 5, today.month, today.day),
              );
              if (picked == null || !mounted) return;
              setState(
                () => _when = When(
                  OneTime(LocalDate(picked.year, picked.month, picked.day)),
                ),
              );
            },
            child: Text(dueOn == null ? 'Add a date' : 'Change'),
          ),
          if (dueOn != null)
            TextButton(
              key: const ValueKey('clear-due'),
              onPressed: () => setState(() => _when = const When(OneTime())),
              child: const Text('No date'),
            ),
        ],
      ),
    );
  }
}

String _num(num v) => v == v.roundToDouble() ? '${v.round()}' : '$v';

/// The name field: white, 56 tall, an ink border once there is text.
class _NameField extends StatelessWidget {
  const _NameField({
    required this.controller,
    required this.autofocus,
    required this.onChanged,
  });
  final TextEditingController controller;
  final bool autofocus;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final t = context.type;
    final filled = controller.text.isNotEmpty;
    OutlineInputBorder border(Color c) => OutlineInputBorder(
      borderRadius: Corner.radius(Corner.md),
      borderSide: BorderSide(color: c, width: 2),
    );
    return TextField(
      key: const ValueKey('name-field'),
      controller: controller,
      autofocus: autofocus,
      textCapitalization: TextCapitalization.sentences,
      textInputAction: TextInputAction.done,
      style: t.title3.copyWith(fontSize: 18),
      decoration: InputDecoration(
        hintText: 'Water the plants, gym, call Mum…',
        filled: true,
        fillColor: colors.card,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: Space.x16,
          vertical: 16,
        ),
        enabledBorder: border(filled ? colors.ink : colors.card),
        focusedBorder: border(colors.ink),
      ),
      onChanged: (_) => onChanged(),
    );
  }
}

/// Preset tiles in two columns: icon square, name, and how often.
class _PresetGrid extends StatelessWidget {
  const _PresetGrid({
    required this.presets,
    required this.today,
    required this.onPick,
  });
  final List<Preset> presets;
  final LocalDate today;
  final void Function(Preset) onPick;

  String _hint(Preset p) {
    final def = p.definition(today);
    final rule = def.schedule.rule;
    final target = def.tracks.isEmpty ? null : def.tracks.first.target?.value;
    return When(
      rule,
      times: rule is PeriodQuota ? target?.round() : null,
    ).sentence;
  }

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < presets.length; i += 2) {
      if (i > 0) rows.add(const SizedBox(height: 10));
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _tile(context, presets[i])),
              const SizedBox(width: 10),
              Expanded(
                child: i + 1 < presets.length
                    ? _tile(context, presets[i + 1])
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      );
    }
    return Column(children: rows);
  }

  Widget _tile(BuildContext context, Preset p) {
    final t = context.type;
    final colors = context.colors;
    final hint = _hint(p);
    return Pressable(
      key: ValueKey('add-preset-${p.id}'),
      onTap: () {
        HapticFeedback.selectionClick();
        onPick(p);
      },
      semanticLabel: '${p.name}, $hint',
      child: ExcludeSemantics(
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.all(Space.x12),
          decoration: BoxDecoration(
            color: colors.card,
            borderRadius: Corner.radius(Corner.md),
          ),
          child: Row(
            children: [
              IconSquare(iconKey: p.icon, colourKey: p.colour, size: 32),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(p.name, style: t.chip),
                    Text(hint, style: t.label.weight(FontWeight.w600)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The sentence: the name, then the schedule and time of day as highlighted
/// words that open their pickers.
class _Sentence extends StatelessWidget {
  const _Sentence({
    required this.name,
    required this.whenWord,
    required this.timeWord,
    required this.open,
    required this.onWhen,
    required this.onTime,
  });
  final String name;
  final String whenWord;
  final String timeWord;
  final _Open open;
  final VoidCallback onWhen;
  final VoidCallback onTime;

  @override
  Widget build(BuildContext context) {
    final style = context.type.title2.copyWith(
      fontSize: 24,
      height: 1.5,
      letterSpacing: -0.24,
    );
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 6,
      runSpacing: 4,
      children: [
        Text(name, style: style.weight(FontWeight.w700)),
        _Word(
          key: const ValueKey('when-word'),
          text: whenWord,
          open: open == _Open.when,
          onTap: onWhen,
          hint: 'How often',
        ),
        _Word(
          key: const ValueKey('time-word'),
          text: timeWord,
          open: open == _Open.time,
          onTap: onTime,
          hint: 'Time of day',
        ),
      ],
    );
  }
}

class _Word extends StatelessWidget {
  const _Word({
    super.key,
    required this.text,
    required this.open,
    required this.onTap,
    required this.hint,
  });
  final String text;
  final bool open;
  final VoidCallback onTap;
  final String hint;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final style = context.type.title2
        .copyWith(fontSize: 24, height: 1.5, color: colors.accentText)
        .weight(FontWeight.w700);
    return Pressable(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      pressedScale: 0.97,
      semanticLabel: '$hint: $text, ${open ? 'open' : 'tap to change'}',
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
            style: style.copyWith(
              decoration: TextDecoration.underline,
              decorationStyle: TextDecorationStyle.dotted,
              decorationColor: colors.accentText,
            ),
          ),
        ),
      ),
    );
  }
}

/// A row under "More options" that sums up one choice.
class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    super.key,
    required this.label,
    required this.onTap,
    this.value,
    this.trailing,
    this.last = false,
  });
  final String label;
  final String? value;
  final Widget? trailing;
  final VoidCallback onTap;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final colors = context.colors;
    return Pressable(
      onTap: onTap,
      pressedScale: 1,
      dim: 0.5,
      semanticLabel: value == null ? label : '$label: $value',
      child: ExcludeSemantics(
        child: Container(
          constraints: const BoxConstraints(minHeight: 52),
          decoration: BoxDecoration(
            border: last
                ? null
                : Border(bottom: BorderSide(color: colors.rowLine)),
          ),
          child: Row(
            children: [
              Expanded(child: Text(label, style: t.chip)),
              if (value != null)
                Flexible(
                  child: Text(
                    value!,
                    style: t.chip
                        .weight(FontWeight.w600)
                        .copyWith(color: colors.inkSecondary),
                    textAlign: TextAlign.right,
                  ),
                ),
              ?trailing,
              const SizedBox(width: Space.x8),
              LineIcon.ui(
                UiIcon.chevron,
                size: 16,
                color: colors.inkSecondary,
                strokeWidth: 2.4,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// More options (AddMore.dc.html): colour and icon, how it is counted, what
/// a miss does, extra days and while paused. Changes go straight to the add
/// screen; Done returns to the sentence.
class _MoreOptions extends StatefulWidget {
  const _MoreOptions({required this.owner});
  final _AddItemScreenState owner;

  @override
  State<_MoreOptions> createState() => _MoreOptionsState();
}

class _MoreOptionsState extends State<_MoreOptions> {
  _AddItemScreenState get o => widget.owner;

  void _set(VoidCallback change) {
    HapticFeedback.selectionClick();
    // ignore: invalid_use_of_protected_member
    o.setState(change);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final t = context.type;
    final colors = context.colors;
    final when = o._when ?? o._quickPicks(c).first;
    final colour = o._shownColour(c);
    final icon = o._shownIcon();
    final hue = ItemPalette.of(colour);
    final defaultGrace = o._defaultGrace(when);
    final grace = o._grace ?? defaultGrace;
    final graceOptions = {0, 1, 3, defaultGrace}.toList()..sort();

    Widget card(List<Widget> children) => TendCard(
      color: colors.card,
      padding: const EdgeInsets.all(Space.x16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
    Widget heading(String title, [String? explain]) => Padding(
      padding: const EdgeInsets.only(bottom: Space.x12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(header: true, child: Text(title, style: t.headline)),
          if (explain != null) ...[
            const SizedBox(height: 2),
            Text(explain, style: t.subhead.copyWith(height: 1.45)),
          ],
        ],
      ),
    );
    Widget radios(List<Widget> cards) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < cards.length; i++) ...[
          if (i > 0) const SizedBox(height: Space.x8),
          cards[i],
        ],
      ],
    );

    final counted = o._measure != _Measure.check;
    final targetStep = o._measure == _Measure.time ? 5 : 1;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back',
          onPressed: () => Navigator.of(context).pop(),
          icon: const LineIcon.ui(UiIcon.back, size: 24, strokeWidth: 2.2),
        ),
        centerTitle: true,
        title: Text('More options', style: t.headline),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          Space.margin,
          Space.x8,
          Space.margin,
          Space.x24,
        ),
        children: [
          // Colour and icon (AP1), with a live preview.
          TendCard(
            padding: const EdgeInsets.all(Space.x16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                IconSquare(iconKey: icon, colourKey: colour, size: 52),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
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
                              onTap: () => _set(() => o._colour = key),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final key in ItemIcons.keys)
                            _IconChoice(
                              key: ValueKey('icon-$key'),
                              iconKey: key,
                              hue: hue,
                              selected: key == icon,
                              onTap: () => _set(() => o._icon = key),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (!when.isQuota) ...[
            const SizedBox(height: Space.x16),
            card([
              heading('How do you count it?'),
              _MeasureGrid(
                selected: o._measure,
                onPick: (m) => _set(() {
                  if (m == o._measure) return;
                  o._measure = m;
                  o._target = m == _Measure.time ? 20 : 8;
                  o._unit.text = switch (m) {
                    _Measure.amount => 'litres',
                    _ => 'times',
                  };
                }),
              ),
              if (counted) ...[
                const SizedBox(height: Space.x12),
                Container(
                  padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
                  decoration: BoxDecoration(
                    color: colors.paper,
                    borderRadius: Corner.radius(Corner.md),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          o._measure == _Measure.time
                              ? 'At least'
                              : 'Target each time',
                          style: t.chip,
                        ),
                      ),
                      _SmallStep(
                        key: const ValueKey('target-less'),
                        text: '−',
                        label: 'Less',
                        onTap: o._target > targetStep
                            ? () => _set(() => o._target -= targetStep)
                            : null,
                      ),
                      SizedBox(
                        width: 64,
                        child: Text(
                          o._measure == _Measure.time
                              ? '${_num(o._target)} min'
                              : _num(o._target),
                          key: const ValueKey('target-value'),
                          textAlign: TextAlign.center,
                          style: t.title3,
                        ),
                      ),
                      _SmallStep(
                        key: const ValueKey('target-more'),
                        text: '+',
                        label: 'More',
                        onTap: () => _set(() => o._target += targetStep),
                      ),
                    ],
                  ),
                ),
                if (o._measure != _Measure.time) ...[
                  const SizedBox(height: Space.x8),
                  TextField(
                    key: const ValueKey('unit-field'),
                    controller: o._unit,
                    style: t.body,
                    decoration: InputDecoration(
                      labelText: 'What you count',
                      hintText: o._measure == _Measure.amount
                          ? 'litres, km, ₹'
                          : 'glasses, pages, reps',
                      fillColor: colors.paper,
                    ),
                    // ignore: invalid_use_of_protected_member
                    onChanged: (_) => o.setState(() {}),
                  ),
                ],
              ],
            ]),
          ],
          if (o._missApplies(when)) ...[
            const SizedBox(height: Space.x16),
            card([
              heading(
                'If you miss one',
                'Most things that repeat every few days or less count as '
                    'missed. Chores wait.',
              ),
              radios([
                RadioCard(
                  key: const ValueKey('miss-overdue'),
                  label: 'It waits until you do it',
                  subtitle: 'Shows as overdue, no streak to lose',
                  selected: o._missOf(when) == OnMiss.overdue,
                  onTap: () => _set(() {
                    o._miss = OnMiss.overdue;
                    o._missFor = when.sentence;
                  }),
                ),
                RadioCard(
                  key: const ValueKey('miss-fail'),
                  label: 'It counts as missed',
                  subtitle: 'Keeps a streak; the next one starts fresh',
                  selected: o._missOf(when) == OnMiss.fail,
                  onTap: () => _set(() {
                    o._miss = OnMiss.fail;
                    o._missFor = when.sentence;
                  }),
                ),
              ]),
            ]),
          ],
          if (when.rule is! AsNeeded) ...[
            const SizedBox(height: Space.x16),
            card([
              heading(
                'Give me extra days',
                'A little slack before it counts as late.',
              ),
              radios([
                for (final n in graceOptions)
                  RadioCard(
                    key: ValueKey('grace-$n'),
                    label: n == 0
                        ? 'No extra days'
                        : '$n extra ${n == 1 ? 'day' : 'days'}',
                    subtitle: n == 0
                        ? 'Late from the day after it is due'
                        : 'Late from ${n + 1} days after',
                    selected: grace == n,
                    onTap: () => _set(() => o._grace = n),
                  ),
              ]),
            ]),
          ],
          if (o._waits(when)) ...[
            const SizedBox(height: Space.x16),
            card([
              heading(
                'While paused',
                'If it falls due while you have paused it.',
              ),
              radios([
                for (final (value, key, label, sub) in const [
                  (
                    PauseLateness.waits,
                    'paused-waits',
                    'Waits for me',
                    'Paused days do not count as late',
                  ),
                  (
                    PauseLateness.keepsDeadline,
                    'paused-deadline',
                    'Keeps its deadline',
                    'Lateness counts from the real due date',
                  ),
                ])
                  RadioCard(
                    key: ValueKey(key),
                    label: label,
                    subtitle: sub,
                    selected: o._basePolicy.pauseLateness == value,
                    onTap: () => _set(() {
                      o._basePolicy = Policy.fromJson({
                        ...o._basePolicy.toJson(),
                        'pauseLateness': value.name,
                      });
                    }),
                  ),
              ]),
            ]),
          ],
          const SizedBox(height: Space.x16),
          TendCard(
            padding: EdgeInsets.zero,
            child: Pressable(
              key: const ValueKey('more-time'),
              pressedScale: 1,
              dim: 0.5,
              onTap: () => Navigator.of(context).pop(true),
              child: Padding(
                padding: const EdgeInsets.all(Space.x16),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Reminder and time of day', style: t.headline),
                          const SizedBox(height: 2),
                          Text(o._reminderWord(when.rule), style: t.subhead),
                        ],
                      ),
                    ),
                    LineIcon.ui(
                      UiIcon.chevron,
                      size: 20,
                      color: colors.inkSecondary,
                      strokeWidth: 2.4,
                    ),
                  ],
                ),
              ),
            ),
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
            key: const ValueKey('more-done'),
            label: 'Done',
            tone: TendButtonTone.ink,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
      ),
    );
  }
}

String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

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
    return Semantics(
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: Pressable(
        onTap: onTap,
        pressedScale: 0.9,
        semanticLabel: _cap(colourKey),
        // A 28 px dot inside a 36 px hit area.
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
                color: ItemPalette.of(colourKey),
                border: Border.all(
                  color: selected ? colors.ink : colors.card,
                  width: 3,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _IconChoice extends StatelessWidget {
  const _IconChoice({
    super.key,
    required this.iconKey,
    required this.hue,
    required this.selected,
    required this.onTap,
  });
  final String iconKey;
  final Color hue;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: Pressable(
        onTap: onTap,
        pressedScale: 0.9,
        semanticLabel: _cap(iconKey),
        child: AnimatedContainer(
          duration: Fade.state,
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: selected ? hue : colors.paper,
            borderRadius: BorderRadius.circular(10),
          ),
          alignment: Alignment.center,
          child: LineIcon(
            iconKey,
            size: 18,
            color: selected ? colors.card : colors.inkSecondary,
          ),
        ),
      ),
    );
  }
}

class _MeasureGrid extends StatelessWidget {
  const _MeasureGrid({required this.selected, required this.onPick});
  final _Measure selected;
  final void Function(_Measure) onPick;

  static const _labels = {
    _Measure.check: ('Just done', 'Done or not'),
    _Measure.count: ('Count', 'Glasses, pages, reps'),
    _Measure.amount: ('Amount', 'Litres, km, ₹'),
    _Measure.time: ('Time spent', 'Minutes'),
  };

  @override
  Widget build(BuildContext context) {
    const values = _Measure.values;
    return Column(
      children: [
        for (var i = 0; i < values.length; i += 2) ...[
          if (i > 0) const SizedBox(height: Space.x8),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: _card(context, values[i])),
                const SizedBox(width: Space.x8),
                Expanded(child: _card(context, values[i + 1])),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _card(BuildContext context, _Measure m) {
    final t = context.type;
    final colors = context.colors;
    final (label, sub) = _labels[m]!;
    final on = m == selected;
    return Semantics(
      selected: on,
      inMutuallyExclusiveGroup: true,
      child: Pressable(
        key: ValueKey('measure-${m.name}'),
        onTap: () => onPick(m),
        pressedScale: 0.98,
        semanticLabel: '$label, $sub',
        child: AnimatedContainer(
          duration: Fade.state,
          constraints: const BoxConstraints(minHeight: 60),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: colors.card,
            borderRadius: Corner.radius(Corner.md),
            border: Border.all(color: on ? colors.ink : colors.track, width: 2),
          ),
          child: ExcludeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(label, style: t.chip.weight(FontWeight.w800)),
                Text(sub, style: t.subhead),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SmallStep extends StatelessWidget {
  const _SmallStep({
    super.key,
    required this.text,
    required this.label,
    this.onTap,
  });
  final String text;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Opacity(
      opacity: onTap == null ? 0.4 : 1,
      child: Pressable(
        onTap: onTap,
        pressedScale: 0.92,
        semanticLabel: label,
        child: Container(
          width: Space.hit,
          height: Space.hit,
          decoration: BoxDecoration(
            color: colors.card,
            borderRadius: Corner.radius(Corner.sm),
          ),
          alignment: Alignment.center,
          child: ExcludeSemantics(
            child: Text(text, style: context.type.title3),
          ),
        ),
      ),
    );
  }
}
