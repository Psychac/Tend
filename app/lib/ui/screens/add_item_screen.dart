import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../../state/controller.dart';
import '../../state/item_draft.dart';
import '../../state/when.dart';
import '../kit/kit.dart';
import '../kit/primitives.dart';
import '../kit/tokens.dart';
import '../scope.dart';
import 'custom_schedule_sheet.dart';
import 'typed_schedule.dart';
import 'when_in_day_screen.dart';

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

/// Which highlighted word of the sentence is open.
enum _Open { none, when, time }

class _AddItemScreenState extends State<AddItemScreen> {
  /// Everything chosen so far, and the rules that make it an item.
  late final ItemDraft _draft;
  late final _name = TextEditingController(text: _draft.name);
  _Open _open = _Open.none;
  bool _loaded = false;

  bool get _editing => widget.existing != null;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    _loaded = true;
    final c = TendScope.read(context);
    final e = widget.existing;
    _draft = e == null
        ? ItemDraft(
            today: c.today,
            settings: c.settings,
            name: widget.initialName ?? '',
          )
        : ItemDraft.of(
            e,
            today: c.today,
            settings: c.settings,
            reminder: c.reminderChoiceFor(e),
          );
    _draft.addListener(_changed);
  }

  void _changed() => setState(() {});

  void _pickPreset(Preset p) {
    _draft.edit((d) => d.pickPreset(p));
    _name.text = _draft.name;
    _open = _Open.none;
    FocusScope.of(context).unfocus();
  }

  @override
  void dispose() {
    _draft
      ..removeListener(_changed)
      ..dispose();
    _name.dispose();
    super.dispose();
  }

  void _toggleSlot(String slot) {
    HapticFeedback.selectionClick();
    _draft.edit((d) => d.toggleSlot(slot));
  }

  /// When in the day and the reminder (UX spec 3.5), on their own screen.
  Future<void> _openWhenInDay() async {
    FocusScope.of(context).unfocus();
    final rule = _draft.when.rule;
    final result = await Navigator.of(context).push<WhenInDay>(
      MaterialPageRoute(
        builder: (_) => WhenInDayScreen(
          slots: _draft.shownSlots,
          reminder: _draft.shownReminder,
          rule: rule,
          many: allowsManySlots(rule),
          name: _draft.name,
        ),
      ),
    );
    if (result == null || !mounted) return;
    _draft.edit((d) {
      d.slots = result.slots;
      d.reminder = result.reminder;
    });
  }

  Future<void> _save(TendController c) async {
    final d = _draft;
    final name = d.name.trim();
    if (name.isEmpty) return;
    final e = widget.existing;
    if (e == null) {
      await c.addItem(
        name: name,
        schedule: d.schedule,
        tracks: d.tracks,
        policy: d.policy,
        presetId: d.preset?.id,
        colour: d.colour,
        icon: d.icon,
        reminder: d.reminder,
      );
    } else {
      await c.updateItem(
        e,
        name: name,
        schedule: d.schedule,
        tracks: d.tracks,
        policy: d.policy,
        colour: d.colour,
        icon: d.icon,
        reminder: d.reminder,
      );
    }
    if (mounted) Navigator.of(context).pop();
  }

  /// The colour and icon on show: the chosen ones, or what a new item gets.
  String _shownColour(TendController c) =>
      _draft.colour ?? leastUsedColour(c.activeItems.map((i) => i.colour));
  String _shownIcon() => _draft.icon ?? fallbackIcon;

  /// The time-of-day word in the sentence: "anytime", "in the evening",
  /// "at 8:00 am".
  String _timeWord() {
    final slots = _draft.shownSlots;
    if (slots.isEmpty) return 'anytime';
    final s = slotsSentence(slots);
    final lower = s[0].toLowerCase() + s.substring(1);
    return slots.every(isDayPart) ? 'in the $lower' : 'at $lower';
  }

  /// What the Reminder row says: off, or when it comes ("In the evening",
  /// "15 min before, at 8:00 am", "At 9:00 am" for anytime).
  String _reminderWord() {
    final r = _draft.shownReminder;
    final anytime = _draft.shownSlots.isEmpty;
    if (!r.on) return anytime ? 'None, pick a time' : 'Off';
    final time = anytime
        ? 'at ${slotLabel(TendScope.read(context).settings.defaultReminderTime)}'
        : _timeWord();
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
  String _howMuch() => switch (_draft.howCounted) {
    HowCounted.check => 'Just done or not',
    HowCounted.time => '${_num(_draft.target)} min',
    HowCounted.count ||
    HowCounted.amount => '${_num(_draft.target)} ${_draft.unitText}',
  };

  Future<void> _openMore() async {
    FocusScope.of(context).unfocus();
    final openTime = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => _MoreOptions(
          draft: _draft,
          colour: _shownColour,
          icon: _shownIcon,
          reminderWord: _reminderWord,
        ),
      ),
    );
    if (openTime == true && mounted) await _openWhenInDay();
  }

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final t = context.type;
    final colors = context.colors;
    final name = _name.text.trim();
    final hasName = name.isNotEmpty;
    final picks = _draft.quickPicks;
    final when = _draft.when;
    final typed = _name.text.trim().isNotEmpty;
    final presetMatches = filterPresets(_name.text).take(6).toList();
    final showPresets =
        !_editing && _draft.preset == null && presetMatches.isNotEmpty;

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
            onChanged: () => _draft.edit((d) => d.name = _name.text),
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
              onPick: _pickPreset,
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
                    timeWord: _timeWord(),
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
                      _Open.time => _timePicks(context),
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
                    schedule: _draft.schedule,
                    tracks: _draft.tracks,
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
                      value: _reminderWord(),
                      onTap: _openWhenInDay,
                    ),
                    if (!when.isQuota)
                      _SummaryRow(
                        key: const ValueKey('more-row-amount'),
                        label: 'How much',
                        value: _howMuch(),
                        onTap: _openMore,
                      ),
                    if (_draft.missApplies)
                      _SummaryRow(
                        key: const ValueKey('more-row-miss'),
                        label: 'If you miss one',
                        value: _draft.miss == OnMiss.fail
                            ? 'It counts as missed'
                            : 'It waits until you do it',
                        onTap: _openMore,
                      ),
                    if (_draft.waits)
                      _SummaryRow(
                        key: const ValueKey('more-row-paused'),
                        label: 'While paused',
                        value:
                            _draft.pauseLateness == PauseLateness.keepsDeadline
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
            onPressed: hasName ? () => _save(c) : null,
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
                    _open = _Open.none;
                    _draft.edit((d) => d.when = w);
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
                  _open = _Open.none;
                  _draft.edit((d) {
                    if (when.rule is! OneTime) d.when = const When(OneTime());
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
                    _open = _Open.none;
                    _draft.edit((d) => d.when = picked);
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
              if (parsed != null) _draft.edit((d) => d.when = parsed);
            },
          ),
        ],
      ),
    );
  }

  Widget _timePicks(BuildContext context) {
    final t = context.type;
    final slots = _draft.shownSlots;
    final many = allowsManySlots(_draft.when.rule);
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
                  _draft.edit((d) => d.slots = const []);
                },
              ),
              for (final part in dayParts)
                TendChip(
                  key: ValueKey('slot-$part'),
                  label: slotLabel(part),
                  selected: slots.contains(part),
                  onTap: () => _toggleSlot(part),
                ),
              for (final time in slots.where(isTimeSlot))
                TendChip(
                  key: ValueKey('slot-$time'),
                  label: slotLabel(time),
                  selected: true,
                  onTap: () => _toggleSlot(time),
                ),
              TendChip(
                key: const ValueKey('slot-specific'),
                label: 'Specific times…',
                dashed: true,
                onTap: _openWhenInDay,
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
              _draft.edit(
                (d) => d.when = When(
                  OneTime(LocalDate(picked.year, picked.month, picked.day)),
                ),
              );
            },
            child: Text(dueOn == null ? 'Add a date' : 'Change'),
          ),
          if (dueOn != null)
            TextButton(
              key: const ValueKey('clear-due'),
              onPressed: () =>
                  _draft.edit((d) => d.when = const When(OneTime())),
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
  const _MoreOptions({
    required this.draft,
    required this.colour,
    required this.icon,
    required this.reminderWord,
  });

  /// The add screen's draft: changes here show there at once.
  final ItemDraft draft;

  /// The colour and icon on show, and what the Reminder row says, as the add
  /// screen words them.
  final String Function(TendController) colour;
  final String Function() icon;
  final String Function() reminderWord;

  @override
  State<_MoreOptions> createState() => _MoreOptionsState();
}

class _MoreOptionsState extends State<_MoreOptions> {
  ItemDraft get d => widget.draft;
  late final _unit = TextEditingController(text: d.unit);

  @override
  void initState() {
    super.initState();
    d.addListener(_changed);
  }

  @override
  void dispose() {
    d.removeListener(_changed);
    _unit.dispose();
    super.dispose();
  }

  void _changed() => setState(() {});

  void _set(void Function(ItemDraft d) change) {
    HapticFeedback.selectionClick();
    d.edit(change);
  }

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final t = context.type;
    final colors = context.colors;
    final when = d.when;
    final colour = widget.colour(c);
    final icon = widget.icon();
    final hue = ItemPalette.of(colour);
    final defaultGrace = d.defaultGrace;
    final grace = d.shownGrace;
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

    final counted = d.howCounted != HowCounted.check;
    final targetStep = d.targetStep;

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
                              onTap: () => _set((d) => d.colour = key),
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
                              onTap: () => _set((d) => d.icon = key),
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
                selected: d.howCounted,
                onPick: (m) {
                  _set((d) => d.countBy(m));
                  _unit.text = d.unit;
                },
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
                          d.howCounted == HowCounted.time
                              ? 'At least'
                              : 'Target each time',
                          style: t.chip,
                        ),
                      ),
                      _SmallStep(
                        key: const ValueKey('target-less'),
                        text: '−',
                        label: 'Less',
                        onTap: d.target > targetStep
                            ? () => _set((d) => d.target -= targetStep)
                            : null,
                      ),
                      SizedBox(
                        width: 64,
                        child: Text(
                          d.howCounted == HowCounted.time
                              ? '${_num(d.target)} min'
                              : _num(d.target),
                          key: const ValueKey('target-value'),
                          textAlign: TextAlign.center,
                          style: t.title3,
                        ),
                      ),
                      _SmallStep(
                        key: const ValueKey('target-more'),
                        text: '+',
                        label: 'More',
                        onTap: () => _set((d) => d.target += targetStep),
                      ),
                    ],
                  ),
                ),
                if (d.howCounted != HowCounted.time) ...[
                  const SizedBox(height: Space.x8),
                  TextField(
                    key: const ValueKey('unit-field'),
                    controller: _unit,
                    style: t.body,
                    decoration: InputDecoration(
                      labelText: 'What you count',
                      hintText: d.howCounted == HowCounted.amount
                          ? 'litres, km, ₹'
                          : 'glasses, pages, reps',
                      fillColor: colors.paper,
                    ),
                    onChanged: (text) => d.edit((d) => d.unit = text),
                  ),
                ],
              ],
            ]),
          ],
          if (d.missApplies) ...[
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
                  selected: d.miss == OnMiss.overdue,
                  onTap: () => _set((d) => d.miss = OnMiss.overdue),
                ),
                RadioCard(
                  key: const ValueKey('miss-fail'),
                  label: 'It counts as missed',
                  subtitle: 'Keeps a streak; the next one starts fresh',
                  selected: d.miss == OnMiss.fail,
                  onTap: () => _set((d) => d.miss = OnMiss.fail),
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
                    onTap: () => _set((d) => d.grace = n),
                  ),
              ]),
            ]),
          ],
          if (d.waits) ...[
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
                    selected: d.pauseLateness == value,
                    onTap: () => _set((d) => d.pauseLateness = value),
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
                          Text(widget.reminderWord(), style: t.subhead),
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
  final HowCounted selected;
  final void Function(HowCounted) onPick;

  static const _labels = {
    HowCounted.check: ('Just done', 'Done or not'),
    HowCounted.count: ('Count', 'Glasses, pages, reps'),
    HowCounted.amount: ('Amount', 'Litres, km, ₹'),
    HowCounted.time: ('Time spent', 'Minutes'),
  };

  @override
  Widget build(BuildContext context) {
    const values = HowCounted.values;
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

  Widget _card(BuildContext context, HowCounted m) {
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
