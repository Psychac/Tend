import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../../social/app_social.dart';
import '../../state/controller.dart';
import '../../state/item_draft.dart';
import '../../words/words.dart';
import '../feedback.dart';
import '../kit/dates.dart';
import '../kit/kit.dart';
import '../kit/primitives.dart';
import '../kit/tokens.dart';
import '../scope.dart';
import 'custom_schedule_sheet.dart';
import 'more_options_screen.dart';
import 'people/shared_words.dart';
import 'varies_screen.dart';
import 'watch_reminder_screen.dart';
import 'when_in_day_screen.dart';

/// Opens the editor for [item], from Today's sheet or the item's menu.
Future<void> openEditor(BuildContext context, Item item) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AddItemScreen(existing: item),
        fullscreenDialog: true,
      ),
    );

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
enum _Open { none, when, time, amount }

class _AddItemScreenState extends State<AddItemScreen> {
  /// Everything chosen so far, and the rules that make it an item.
  late final ItemDraft _draft;
  late final _name = TextEditingController(
    text: widget.initialName ?? _draft.name,
  );
  final _unit = TextEditingController();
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
            reminder: c.reads.reminderChoiceFor(e),
            view: c.reads.viewFor(e),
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
    _unit.dispose();
    super.dispose();
  }

  /// Do it, limit it or stop it. A limit opens on its number, the one thing
  /// it needs.
  void _pickKind(HabitKind kind) {
    HapticFeedback.selectionClick();
    _draft.edit((d) => d.pickKind(kind));
    _show(kind == HabitKind.limit ? _Open.amount : _Open.none);
  }

  /// Opens the picker [open] in the card, or closes it if it is open.
  void _toggle(_Open open) => _show(_open == open ? _Open.none : open);

  void _show(_Open open) {
    if (open == _Open.amount) _unit.text = _draft.unit;
    setState(() => _open = open);
  }

  /// "Counting from": today, or the day it was stopped.
  Future<void> _pickStart(LocalDate today) async {
    FocusScope.of(context).unfocus();
    final picked = await pickDueDate(
      context,
      today: today,
      initial: _draft.startedOn ?? today,
      first: today.addDays(-_startsWithin),
      last: today,
      helpText: 'Counting from',
    );
    if (picked == null || !mounted) return;
    _draft.edit((d) => d.startedOn = picked == today ? null : picked);
  }

  /// How far back "Counting from" goes: ten years.
  static const _startsWithin = 3653;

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

  /// A limit's reminder, or something to stop's (RM7): only its time.
  Future<void> _openWatchReminder() async {
    FocusScope.of(context).unfocus();
    final today = TendScope.read(context).today;
    final choice = await Navigator.of(context).push<ReminderChoice>(
      MaterialPageRoute(
        builder: (_) => WatchReminderScreen(
          name: _draft.name,
          reminder: _draft.shownReminder,
          example: _draft.kind == HabitKind.stop
              ? StatusSinceSlip(switch ((widget.existing?.firstStart ??
                        _draft.startedOn)
                    ?.daysUntil(today)) {
                  final n? when n > 0 => n,
                  _ => 1,
                })
              : StatusLimit(
                  _draft.target == 0 ? 1 : _draft.target,
                  period: _draft.limitPer,
                  unit: _draft.tracks.first.measurement.unit,
                ),
        ),
      ),
    );
    if (choice == null || !mounted) return;
    _draft.edit((d) => d.reminder = choice);
  }

  Future<void> _save(TendController c) async {
    final d = _draft;
    final name = d.name.trim();
    if (name.isEmpty) return;
    final e = widget.existing;
    final bool saved;
    if (e == null) {
      saved =
          await c.addItem(
            name: name,
            schedule: d.schedule,
            tracks: d.tracks,
            policy: d.policy,
            presetId: d.preset?.id,
            colour: d.colour,
            icon: d.icon,
            reminder: d.reminder,
            extra: d.extra,
            startedOn: d.kind == HabitKind.stop ? d.startedOn : null,
          ) !=
          null;
    } else {
      saved = await c.updateItem(
        e,
        name: name,
        schedule: d.schedule,
        tracks: d.tracks,
        policy: d.policy,
        colour: d.colour,
        icon: d.icon,
        reminder: d.reminder,
        extra: d.extra,
      );
    }
    if (!mounted) return;
    // Close only on success (QS27): a refused definition stays to be fixed.
    if (saved) {
      Navigator.of(context).pop();
      return;
    }
    showMessage(context, 'Couldn’t save that. Check the schedule and goal.');
  }

  /// On a Shared item, that an edit reaches the others (SY4), but not their
  /// reminders.
  String? _sharedNote(BuildContext context) {
    final e = widget.existing;
    if (e == null) return null;
    final shared = SocialScope.maybeOf(context)?.shared(e);
    if (shared == null || shared.waiting) return null;
    return 'What you change here changes for ${sharedWith(shared)} too, '
        'except the reminder: that is yours.';
  }

  /// The colour and icon on show: the chosen ones, or what a new item gets.
  String _shownColour(TendController c) =>
      _draft.colour ??
      leastUsedColour(c.reads.activeItems.map((i) => i.colour));
  String _shownIcon() => _draft.icon ?? iconForName(_name.text);

  String _timeWord() => timeWord(_draft.shownSlots, h24: context.clock24);

  String _reminderWord() {
    final defaultTime = TendScope.of(context).settings.defaultReminderTime;
    return _draft.isAvoided
        ? watchReminderWord(
            _draft.shownReminder,
            defaultTime: defaultTime,
            h24: context.clock24,
          )
        : reminderWord(
            _draft.shownReminder,
            _draft.shownSlots,
            defaultTime: defaultTime,
            h24: context.clock24,
            varies: _draft.schedule.variesTimes,
          );
  }

  /// The summary rows under "More options".
  String _howMuch() =>
      (_draft.hasAmounts
          ? varyingAmount(_draft.when.rule, _draft.tracks.first)
          : null) ??
      switch (_draft.howCounted) {
        HowCounted.check => 'Just done or not',
        HowCounted.time => '${formatAmount(_draft.target)} min',
        HowCounted.count || HowCounted.amount =>
          '${formatAmount(_draft.target)} ${_draft.unitText}',
      };

  Future<void> _openMore() async {
    FocusScope.of(context).unfocus();
    final openTime = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => MoreOptionsScreen(
          draft: _draft,
          colour: _shownColour,
          icon: _shownIcon,
          reminderWord: _reminderWord,
        ),
      ),
    );
    if (openTime == true && mounted) await _openWhenInDay();
  }

  /// How one time differs from the next, on its own screen.
  Future<void> _openVaries() {
    FocusScope.of(context).unfocus();
    return Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => VariesScreen(draft: _draft)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final t = context.type;
    final colors = context.colors;
    final name = _draft.name.trim();
    final kind = _draft.kind;
    final hasName = name.isNotEmpty;
    final picks = _draft.quickPicks;
    final when = _draft.when;
    final hasSchedule = _draft.hasSchedule;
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
          if (_sharedNote(context) case final note?) ...[
            Padding(
              padding: const EdgeInsets.only(left: Space.x4, bottom: Space.x16),
              child: Text(
                note,
                key: const ValueKey('edit-shared-note'),
                style: t.subhead,
              ),
            ),
          ],
          Padding(
            padding: const EdgeInsets.only(left: Space.x4),
            child: Text(
              'What do you want to keep up with?',
              style: t.subhead.weight(FontWeight.w700),
            ),
          ),
          const SizedBox(height: Space.x8),
          TendField(
            key: const ValueKey('name-field'),
            controller: _name,
            hint: 'Water the plants, gym, call Mum…',
            autofocus: !_editing && widget.initialName == null,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.done,
            style: t.entry,
            outlineWhenFilled: true,
            onChanged: (text) {
              _draft.edit((d) => d.typeName(text));
              if (_unit.text != _draft.unit) _unit.text = _draft.unit;
            },
          ),
          if (showPresets) ...[
            const SizedBox(height: Space.x16),
            Padding(
              padding: const EdgeInsets.only(left: Space.x4),
              child: Text(
                hasName ? 'Did you mean' : 'Popular, or type your own',
                style: t.subhead.weight(FontWeight.w700),
              ),
            ),
            const SizedBox(height: Space.x8),
            _PresetGrid(
              presets: presetMatches,
              today: c.today,
              onPick: _pickPreset,
            ),
          ],
          if (hasName) ...[
            const SizedBox(height: Space.x16),
            TendCard(
              padding: const EdgeInsets.all(Space.x20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_draft.canPickKind) ...[
                    _KindChips(selected: kind, onPick: _pickKind),
                    const SizedBox(height: Space.x16),
                  ],
                  _sentence(c, name),
                  AnimatedSize(
                    duration: reduceMotion(context)
                        ? Duration.zero
                        : Fade.standard,
                    alignment: Alignment.topCenter,
                    child: switch (_shownOpen) {
                      _Open.when when kind == HabitKind.limit => _perPicks(),
                      _Open.when when kind == HabitKind.build => _whenPicks(
                        context,
                        c,
                        picks,
                        hasSchedule ? when : null,
                      ),
                      _Open.amount when kind == HabitKind.limit => _limitPicks(
                        context,
                      ),
                      _Open.time when kind == HabitKind.build => _timePicks(
                        context,
                      ),
                      // Typing can change the kind under an open picker.
                      _ => const SizedBox(width: double.infinity),
                    },
                  ),
                  if (when.rule case OneTime(:final dueOn))
                    _dueRow(context, c, dueOn),
                  if (hasSchedule) ...[
                    const SizedBox(height: Space.x16),
                    Container(height: 1, color: colors.rowLine),
                    const SizedBox(height: Space.x16),
                  ],
                  if (!hasSchedule)
                    const SizedBox.shrink()
                  else if (_draft.isAvoided)
                    Text(
                      _howItWorks(kind),
                      key: const ValueKey('how-it-works'),
                      style: t.subhead,
                    )
                  else
                    ComingUp(
                      key: const ValueKey('preview'),
                      when: when,
                      schedule: _draft.schedule,
                      tracks: _draft.tracks,
                    ),
                ],
              ),
            ),
          ],
          // The rest follows from how often, so it waits for that.
          if (hasName && hasSchedule) ...[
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
                              : switch (kind) {
                                  HabitKind.build =>
                                    'Reminder, amount, if you miss one…',
                                  HabitKind.limit =>
                                    'Reminder, colour, if it changes…',
                                  HabitKind.stop => 'Reminder, colour, icon',
                                },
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
                      onTap: _draft.isAvoided
                          ? _openWatchReminder
                          : _openWhenInDay,
                      last: kind == HabitKind.stop,
                    ),
                    if (!when.isQuota && !_draft.isAvoided)
                      _SummaryRow(
                        key: const ValueKey('more-row-amount'),
                        label: 'How much',
                        value: _howMuch(),
                        onTap: _openMore,
                      ),
                    if (_draft.canVary)
                      _SummaryRow(
                        key: const ValueKey('more-row-varies'),
                        label: 'Does it change?',
                        value: _draft.hasList
                            ? 'It alternates'
                            : _draft.daysOn.any(_draft.differs)
                            ? 'By weekday'
                            : 'Same every time',
                        onTap: _openVaries,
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
            Space.x16,
            Space.margin,
            Space.x12,
          ),
          child: TendButton(
            key: const ValueKey('save'),
            label: !hasName
                ? (_editing ? 'Save' : 'Add')
                : !hasSchedule
                ? 'Choose how often'
                : _editing
                ? 'Save “$name”'
                : 'Add “$name”',
            onPressed: hasName && hasSchedule ? () => _save(c) : null,
          ),
        ),
      ),
    );
  }

  bool _moreOpen = false;

  /// The open word. How often stays open until it is chosen.
  _Open get _shownOpen => _draft.hasSchedule ? _open : _Open.when;

  /// The item in one sentence, its choices as words to tap.
  Widget _sentence(TendController c, String name) {
    SentenceWord word(String key, String text, _Open open, String hint) =>
        SentenceWord(
          key: ValueKey(key),
          text: text,
          open: _shownOpen == open,
          onTap: () => _toggle(open),
          hint: hint,
        );
    final style = context.type.sentence;
    final rule = _draft.when.rule;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: Space.x8,
      runSpacing: Space.x4,
      children: [
        Text(name, style: style),
        ...switch (_draft.kind) {
          HabitKind.build => [
            word(
              'when-word',
              _draft.hasSchedule
                  ? lowerFirst(_draft.when.sentence)
                  : 'how often?',
              _Open.when,
              'How often',
            ),
            if (_draft.hasSchedule)
              word('time-word', _timeWord(), _Open.time, 'Time of day'),
          ],
          HabitKind.limit => [
            word(
              'limit-word',
              lowerFirst(limitWord(rule, _draft.tracks.first)),
              _Open.amount,
              'How much',
            ),
            word('per-word', limitPerWord(rule), _Open.when, 'For how long'),
          ],
          // An edit shows the first day; it is chosen once.
          HabitKind.stop when !_draft.canPickKind => [
            Text(
              countingFrom(widget.existing!.firstStart, c.today),
              style: style,
            ),
          ],
          HabitKind.stop => [
            SentenceWord(
              key: const ValueKey('start-word'),
              text: countingFrom(_draft.startedOn ?? c.today, c.today),
              open: false,
              onTap: () => _pickStart(c.today),
              hint: 'First day',
            ),
          ],
        },
      ],
    );
  }

  /// What to expect, in place of coming dates: these are never due.
  String _howItWorks(HabitKind kind) => [
    kind == HabitKind.limit
        ? 'Tap it each time you have some. It shows what is left, and is '
              'never on the list of things to do.'
        : 'Nothing to tap each day. The days count by themselves, and you '
              'only log a slip.',
    if (!_draft.canPickKind)
      kind == HabitKind.limit
          ? 'A limit stays a limit. For something else, add a new one.'
          : 'This stays something to stop. For something else, add a new one.',
  ].join('\n\n');

  /// How much a limit allows, and of what.
  Widget _limitPicks(BuildContext context) {
    final t = context.type;
    final paper = context.colors.paper;
    final d = _draft;
    final time = d.howCounted == HowCounted.time;
    final least = d.canBeNone ? 0 : d.targetStep;
    return Padding(
      padding: const EdgeInsets.only(top: Space.x16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The stepper goes under the word with large text.
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                d.ownTargets.isEmpty ? 'At most' : 'Other days, at most',
                style: t.chip,
              ),
              CountStepper(
                size: StepSize.small,
                keyPrefix: 'limit',
                fill: paper,
                value: time
                    ? '${formatAmount(d.target)} min'
                    : formatAmount(d.target),
                lessLabel: 'Less',
                moreLabel: 'More',
                onMinus: d.target - d.targetStep >= least
                    ? () => _draft.edit((d) => d.target -= d.targetStep)
                    : null,
                onPlus: () => _draft.edit((d) => d.target += d.targetStep),
              ),
            ],
          ),
          const SizedBox(height: Space.x8),
          Wrap(
            spacing: Space.x8,
            runSpacing: Space.x8,
            children: [
              for (final (how, label) in const [
                (HowCounted.count, 'Count'),
                (HowCounted.amount, 'Amount'),
                (HowCounted.time, 'Minutes'),
              ])
                TendChip(
                  key: ValueKey('limit-by-${how.name}'),
                  label: label,
                  selected: d.howCounted == how,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    _draft.edit((d) => d.countBy(how));
                    _unit.text = _draft.unit;
                  },
                ),
            ],
          ),
          if (!time) ...[
            const SizedBox(height: Space.x12),
            TextField(
              key: const ValueKey('limit-unit'),
              controller: _unit,
              style: t.body,
              decoration: InputDecoration(
                labelText: 'What you count',
                hintText: d.howCounted == HowCounted.amount
                    ? 'litres, ₹'
                    : 'cups, slices',
                fillColor: paper,
              ),
              onChanged: (text) => _draft.edit((d) => d.unit = text),
            ),
          ],
        ],
      ),
    );
  }

  /// Whether a limit is for a day, a week or a month.
  Widget _perPicks() => Padding(
    padding: const EdgeInsets.only(top: Space.x16),
    child: Wrap(
      spacing: Space.x8,
      runSpacing: Space.x8,
      children: [
        for (final (per, key, label) in const [
          (null, 'day', 'A day'),
          (QuotaPeriod.week, 'week', 'A week'),
          (QuotaPeriod.month, 'month', 'A month'),
        ])
          TendChip(
            key: ValueKey('per-$key'),
            label: label,
            selected: _draft.limitPer == per,
            onTap: () {
              HapticFeedback.selectionClick();
              _open = _Open.none;
              // A day keeps the weekdays it had.
              if (_draft.limitPer != per) {
                _draft.edit((d) => d.limitPer = per);
              } else {
                setState(() {});
              }
            },
          ),
      ],
    ),
  );

  Widget _whenPicks(
    BuildContext context,
    TendController c,
    List<When> picks,
    When? when,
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
                  selected: w.sentence == when?.sentence,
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
                selected: when?.rule is OneTime,
                onTap: () {
                  HapticFeedback.selectionClick();
                  _open = _Open.none;
                  _draft.edit((d) {
                    if (when?.rule is! OneTime) d.when = const When(OneTime());
                  });
                },
              ),
              TendChip(
                key: const ValueKey('custom-schedule'),
                label: 'Custom…',
                dashed: true,
                // A schedule that is not one of the picks came from here.
                selected:
                    when != null &&
                    when.rule is! OneTime &&
                    !picks.any((w) => w.sentence == when.sentence),
                onTap: () async {
                  final picked = await showCustomSchedule(
                    context,
                    initial: _draft.when,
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
              if (parsed == null) return;
              // Still typing: the field stays.
              _open = _Open.when;
              _draft.edit((d) => d.when = parsed);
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
                  label: slotLabel(part, h24: context.clock24),
                  selected: slots.contains(part),
                  onTap: () => _toggleSlot(part),
                ),
              for (final time in slots.where(isTimeSlot))
                TendChip(
                  key: ValueKey('slot-$time'),
                  label: slotLabel(time, h24: context.clock24),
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
              dueOn == null ? 'No due date' : 'Due ${dueByWord(dueOn)}',
              style: t.body,
            ),
          ),
          TextButton(
            key: const ValueKey('pick-due'),
            onPressed: () async {
              final picked = await pickDueDate(
                context,
                today: c.today,
                initial: dueOn,
              );
              if (picked == null || !mounted) return;
              _draft.edit((d) => d.when = When(OneTime(picked)));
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

/// The name field: white, 56 tall, an ink border once there is text.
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
    return TileGrid(
      gap: Space.x8,
      children: [for (final p in presets) _tile(context, p)],
    );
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
              const SizedBox(width: Space.x8),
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

/// "Do it", "Limit it" or "Stop it" (AV4).
class _KindChips extends StatelessWidget {
  const _KindChips({required this.selected, required this.onPick});
  final HabitKind selected;
  final void Function(HabitKind) onPick;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'What is it?',
    container: true,
    explicitChildNodes: true,
    child: Wrap(
      key: const ValueKey('kind-row'),
      spacing: Space.x8,
      runSpacing: Space.x8,
      children: [
        for (final (kind, label) in const [
          (HabitKind.build, 'Do it'),
          (HabitKind.limit, 'Limit it'),
          (HabitKind.stop, 'Stop it'),
        ])
          TendChip(
            key: ValueKey('kind-${kind.name}'),
            label: label,
            selected: kind == selected,
            onTap: () => onPick(kind),
          ),
      ],
    ),
  );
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
    return CardRow(
      onTap: onTap,
      last: last,
      minHeight: 52,
      semanticLabel: value == null ? label : '$label: $value',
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
    );
  }
}
