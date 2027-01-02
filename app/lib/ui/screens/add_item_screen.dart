import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../../social/app_social.dart';
import '../../state/controller.dart';
import '../../state/item_draft.dart';
import '../../words/adding.dart';
import '../feedback.dart';
import '../kit/kit.dart';
import '../kit/primitives.dart';
import '../kit/tokens.dart';
import '../scope.dart';
import 'item_detail_screen.dart';
import 'people/add_someone_screen.dart';
import 'people/shared_words.dart';
import 'setup_panels.dart';

/// Opens the editor for [item], from Today's sheet or the item's menu.
Future<void> openEditor(BuildContext context, Item item) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AddItemScreen(existing: item),
        fullscreenDialog: true,
      ),
    );

/// Add an item, or change one (UX spec 3.5). Adding is a name and one
/// sentence with the whole setup; tapping a phrase opens only that answer.
/// "All settings" has every one of them in a list, and is the page used to
/// change an item.
class AddItemScreen extends StatefulWidget {
  const AddItemScreen({super.key, this.existing, this.initialName});
  final Item? existing;

  /// A name to start with, from "Add it" on an empty search.
  final String? initialName;

  @override
  State<AddItemScreen> createState() => _AddItemScreenState();
}

/// What to tap on an empty page: one of each kind of thing the field takes.
const _ideas = [
  'Water plants',
  'Change bedsheets',
  'Gym 3 times a week',
  'Call the bank tomorrow',
  'Max 2 coffees a day',
];

class _AddItemScreenState extends State<AddItemScreen> {
  /// Everything chosen so far, and the rules that make it an item.
  late ItemDraft _draft;
  final _name = TextEditingController();

  /// The answer that is open, as tapped; [_shownOpen] is what shows.
  Setup? _open;

  /// Whether the question Tend cannot answer was closed by hand.
  bool _asked = false;

  /// Whether every setting is shown, not only the sentence.
  late bool _all = _editing;

  /// "Added. Water plants, first one today. What else?"
  String? _added;
  bool _loaded = false;
  late TendController _c;

  bool get _editing => widget.existing != null;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    _loaded = true;
    final c = _c = TendScope.read(context);
    final e = widget.existing;
    if (e != null) {
      _draft = ItemDraft.of(
        e,
        today: c.today,
        settings: c.settings,
        reminder: c.reads.reminderChoiceFor(e),
        view: c.reads.viewFor(e),
      );
    } else {
      final kept = widget.initialName == null ? c.unfinishedAdd : null;
      if (kept != null && kept.today == c.today) {
        _draft = kept;
      } else {
        _draft = _fresh(widget.initialName ?? kept?.typed ?? '');
      }
    }
    _name.text = _draft.typed;
    _draft.addListener(_changed);
  }

  ItemDraft _fresh(String text) =>
      ItemDraft(today: _c.today, settings: _c.settings, name: text);

  /// The panel last drawn. An answer picked in one keeps it open, for what
  /// that answer still needs; typing in the name does not.
  Setup? _drawn;
  bool _typing = false;

  void _changed() => setState(() {
    if (!_typing && _open == null) _open = _drawn;
  });

  /// Starts on a new draft, with [text] typed.
  void _startOver(String text) {
    _draft
      ..removeListener(_changed)
      ..dispose();
    _draft = _fresh(text)..addListener(_changed);
    _name.text = text;
    _open = null;
    _asked = false;
  }

  @override
  void dispose() {
    _draft.removeListener(_changed);
    if (!_editing) {
      // What was typed waits for next time (rule 31).
      _c.unfinishedAdd = _draft.typed.trim().isEmpty ? null : _draft;
    }
    _name.dispose();
    super.dispose();
  }

  // ---- What is open -----------------------------------------------------

  /// The question Tend will not guess the answer to: how often, or how many.
  Setup? get _mustAsk => _draft.name.trim().isEmpty
      ? null
      : !_draft.hasSchedule
      ? Setup.often
      : !_draft.limitKnown
      ? Setup.limit
      : null;

  Setup? get _shownOpen {
    if (_open case final open? when _applies(open)) return open;
    return _asked ? null : _mustAsk;
  }

  /// Whether [s] is a question for what is being built.
  bool _applies(Setup s) {
    final d = _draft;
    final due = d.hasSchedule && !d.isAvoided && !d.isLoggedOnly;
    return switch (s) {
      Setup.look || Setup.note || Setup.remind => true,
      Setup.what => d.canPickKind,
      Setup.often => !d.isAvoided,
      Setup.limit => d.kind == HabitKind.limit,
      Setup.time => due,
      Setup.start =>
        d.kind == HabitKind.stop
            ? d.canPickKind
            : d.canPickKind
            ? d.repeats
            : d.repeats && d.when.rule is Every,
      Setup.end => d.repeats,
      Setup.much => d.hasSchedule && !d.isAvoided && !d.when.isQuota,
      Setup.vary => d.hasSchedule && d.canVary,
      Setup.miss => due,
      Setup.who =>
        d.canPickKind && !d.isAvoided && SocialScope.maybeOf(context) != null,
    };
  }

  void _toggle(Setup s) {
    FocusScope.of(context).unfocus();
    HapticFeedback.selectionClick();
    final closing = _shownOpen == s;
    setState(() {
      _open = closing ? null : s;
      _asked = closing;
    });
  }

  // ---- Saving -----------------------------------------------------------

  LocalDate? _first(TendController c) => !_draft.hasSchedule
      ? null
      : _draft.firstDay(
          _draft.when.isQuota || !_draft.scheduleReady
              ? const []
              : c.reads
                    .previewDates(
                      _draft.scheduleToPreview,
                      tracks: _draft.tracks,
                      count: 1,
                    )
                    .map((d) => d.date),
        );

  bool _endsEarly(LocalDate? first) {
    final end = _draft.endOn;
    if (end == null || !_draft.repeats) return false;
    return end.isBefore(first ?? _draft.today);
  }

  /// The answer still missing; null when it can be saved.
  Setup? _missing(LocalDate? first) => !_draft.scheduleReady
      ? Setup.often
      : !_draft.limitKnown
      ? Setup.limit
      : _draft.varies == VariesBy.list && !_draft.listReady
      ? Setup.vary
      : _endsEarly(first)
      ? Setup.end
      : null;

  Future<void> _save(TendController c, LocalDate? first) async {
    if (_missing(first) case final missing?) {
      FocusScope.of(context).unfocus();
      setState(() => _open = missing);
      return;
    }
    final d = _draft;
    final name = d.name.trim();
    final e = widget.existing;
    if (e != null) {
      final saved = await c.updateItem(
        e,
        name: name,
        schedule: d.schedule,
        tracks: d.tracks,
        policy: d.policy,
        colour: d.colour,
        icon: d.icon,
        reminder: d.reminder,
        extra: d.extra,
        notes: d.notes,
      );
      if (!mounted) return;
      // Close only on success (QS27): a refused definition stays to be fixed.
      return saved ? Navigator.of(context).pop() : _refused();
    }
    final item = await c.addItem(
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
      lastDoneOn: d.fromLastDone ? d.lastDone : null,
      notes: d.notes,
    );
    if (!mounted) return;
    if (item == null) return _refused();
    final share = d.withSomeone;
    final line = addedLine(
      name,
      d.isAvoided || d.isLoggedOnly ? null : first,
      c.today,
    );
    setState(() {
      _startOver('');
      _all = false;
      _added = line;
    });
    if (share) {
      unawaited(
        Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => AddSomeoneScreen(item: item)),
        ),
      );
    }
  }

  void _refused() =>
      showMessage(context, 'Couldn’t save that. Check the schedule and goal.');

  // ---- The page ---------------------------------------------------------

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

  /// Something already there with this name.
  Item? _same(TendController c) {
    final name = _draft.name.trim().toLowerCase();
    if (_editing || name.isEmpty) return null;
    return c.reads.activeItems
        .where((i) => i.name.trim().toLowerCase() == name)
        .firstOrNull;
  }

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final d = _draft;
    final name = d.name.trim();
    final first = _first(c);
    final early = _endsEarly(first);
    final missing = name.isEmpty ? null : _missing(first);
    final backToFront = _all && !_editing;
    _drawn = _shownOpen;
    return PopScope(
      canPop: !backToFront,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) setState(() => _all = false);
      },
      child: Scaffold(
        appBar: PageBar(
          title: _editing
              ? 'Change'
              : _all
              ? 'All settings'
              : null,
          close: !backToFront,
          onBack: backToFront ? () => setState(() => _all = false) : null,
        ),
        body: ListView(
          padding: const EdgeInsets.only(top: Space.x8, bottom: Space.x24),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            _inset(_nameRow(context)),
            if (_shownOpen == Setup.look) _panel(Setup.look),
            if (_all) ..._settings(context) else ..._front(context, c, first),
          ],
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              Space.margin,
              Space.x8,
              Space.margin,
              Space.x12,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!_all && name.isNotEmpty)
                  TextButton.icon(
                    key: const ValueKey('all-settings'),
                    icon: const LineIcon.ui(UiIcon.sliders, size: 18),
                    label: const Text('All settings'),
                    onPressed: () {
                      FocusScope.of(context).unfocus();
                      setState(() {
                        _all = true;
                        _open = null;
                      });
                    },
                  ),
                if (!_all && name.isNotEmpty) const SizedBox(height: Space.x8),
                TendButton(
                  key: const ValueKey('save'),
                  label: saveLabel(d, editing: _editing, endsEarly: early),
                  tone: missing == null
                      ? TendButtonTone.primary
                      : TendButtonTone.secondary,
                  onPressed: name.isEmpty ? null : () => _save(c, first),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _inset(Widget child) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: Space.margin),
    child: child,
  );

  Widget _nameRow(BuildContext context) {
    final t = context.type;
    final colors = context.colors;
    final d = _draft;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Pressable(
          key: const ValueKey('look'),
          semanticLabel: 'Colour and icon',
          onTap: () => _toggle(Setup.look),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              IconSquare(
                iconKey: shownIcon(d),
                colourKey: shownColour(context, d),
                size: 54,
              ),
              Positioned(
                right: -Space.x4,
                bottom: -Space.x4,
                child: Container(
                  width: 22,
                  height: 22,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: colors.card,
                    shape: BoxShape.circle,
                  ),
                  child: LineIcon.ui(UiIcon.edit, size: 12, color: colors.ink),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: Space.x16),
        Expanded(
          child: TendField(
            key: const ValueKey('name-field'),
            controller: _name,
            hint: 'What’s on your mind?',
            underlined: true,
            autofocus: !_editing && _name.text.isEmpty,
            textCapitalization: TextCapitalization.sentences,
            // A long line gets smaller before it wraps.
            style: _name.text.length > 22 ? t.title2 : t.title1,
            onChanged: (text) {
              _added = null;
              _asked = false;
              _typing = true;
              _draft.edit((d) => d.typeName(text));
              _typing = false;
            },
          ),
        ),
      ],
    );
  }

  /// One answer, open: its question, its choices and Done.
  Widget _panel(Setup s) {
    final t = context.type;
    return Padding(
      padding: const EdgeInsets.only(top: Space.x16),
      child: Material(
        color: context.colors.card,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            Space.margin,
            Space.x8,
            Space.margin,
            Space.x20,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(setupQuestion(_draft, s), style: t.headline),
                    ),
                  ),
                  TextButton.icon(
                    key: const ValueKey('panel-done'),
                    onPressed: () => _toggle(s),
                    icon: const LineIcon.ui(
                      UiIcon.tick,
                      size: 16,
                      strokeWidth: 2.6,
                    ),
                    label: const Text('Done'),
                  ),
                ],
              ),
              const SizedBox(height: Space.x8),
              SetupPanel(
                key: ValueKey('panel-${s.name}'),
                draft: _draft,
                setup: s,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---- The sentence -----------------------------------------------------

  List<Widget> _front(
    BuildContext context,
    TendController c,
    LocalDate? first,
  ) {
    final t = context.type;
    final d = _draft;
    if (d.name.trim().isEmpty) {
      return [
        const SizedBox(height: Space.x20),
        _inset(
          Semantics(
            liveRegion: true,
            child: Text(
              _added ?? 'Say it your way. Tend works out the rest.',
              key: const ValueKey('add-hello'),
              style: t.intro,
            ),
          ),
        ),
        const SizedBox(height: Space.x12),
        _inset(
          Wrap(
            spacing: Space.x8,
            runSpacing: Space.x8,
            children: [
              for (final (i, idea) in _ideas.indexed)
                TendChip(
                  key: ValueKey('idea-$i'),
                  label: idea,
                  onCard: false,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    FocusScope.of(context).unfocus();
                    setState(() {
                      _added = null;
                      _startOver(idea);
                    });
                  },
                ),
            ],
          ),
        ),
      ];
    }
    final says = setupSentence(
      d,
      first: first,
      defaultTime: c.settings.defaultReminderTime,
      h24: context.clock24,
    );
    final open = _shownOpen;
    return [
      if (says.isNotEmpty) ...[
        const SizedBox(height: Space.x16),
        _inset(
          Wrap(
            key: const ValueKey('sentence'),
            spacing: Space.x8,
            runSpacing: Space.x4,
            children: [
              for (final (i, p) in says.indexed)
                SentenceWord(
                  key: ValueKey('word-${p.setup.name}'),
                  text: p.text,
                  after: i == says.length - 1 ? '.' : ',',
                  open: open == p.setup,
                  hint: setupName(d, p.setup),
                  onTap: () {
                    c.sentenceTapped = true;
                    _toggle(p.setup);
                  },
                ),
            ],
          ),
        ),
      ],
      if (_note(c, first, says) case final note?) ...[
        const SizedBox(height: Space.x8),
        _inset(note),
      ],
      if (open != null && open != Setup.look) _panel(open),
    ];
  }

  /// The one line under the sentence: what most needs saying, if anything.
  Widget? _note(TendController c, LocalDate? first, List<Phrase> says) {
    final t = context.type;
    final d = _draft;
    Widget line(String key, String text, [String? action, VoidCallback? tap]) =>
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: Space.x8,
          children: [
            Text(text, key: ValueKey(key), style: t.subhead),
            if (action != null)
              TextButton(
                key: ValueKey('$key-action'),
                onPressed: tap,
                child: Text(action),
              ),
          ],
        );
    if (_endsEarly(first)) {
      return line('note-early', 'This ends before the first one.');
    }
    if (_same(c) case final same?) {
      return line('note-same', 'You already have this one.', 'Open it', () {
        final nav = Navigator.of(context);
        _startOver('');
        nav.pop();
        unawaited(openItem(nav.context, same.id));
      });
    }
    if (d.renamed) {
      return line(
        'note-renamed',
        'It’ll be called “${d.name.trim()}”.',
        'Use all my words',
        () {
          _typing = true;
          d.edit((d) => d.useAllWords());
          _typing = false;
        },
      );
    }
    if (d.isAvoided && d.limitKnown) {
      return line('how-it-works', howItWorks(d.kind));
    }
    if (says.isNotEmpty &&
        _shownOpen == null &&
        !c.sentenceTapped &&
        c.reads.activeItems.length < 5) {
      return line('note-tip', 'Tap the underlined words to change them.');
    }
    return null;
  }

  // ---- All settings -----------------------------------------------------

  List<Widget> _settings(BuildContext context) {
    final d = _draft;
    final t = context.type;
    Widget? group(String? title, List<Setup> rows) {
      final shown = rows.where(_applies).toList();
      if (shown.isEmpty) return null;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title == null)
            const SizedBox(height: Space.x20)
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Space.margin,
                Space.x24,
                Space.margin,
                Space.x8,
              ),
              child: Semantics(
                header: true,
                child: Text(title, style: t.headline),
              ),
            ),
          for (final s in shown) _row(context, s),
        ],
      );
    }

    return [
      if (_sharedNote(context) case final note?) ...[
        const SizedBox(height: Space.x16),
        _inset(
          Text(note, key: const ValueKey('edit-shared-note'), style: t.subhead),
        ),
      ],
      ?group(null, const [Setup.what]),
      ?group('When', const [
        Setup.often,
        Setup.limit,
        Setup.time,
        Setup.start,
        Setup.end,
        Setup.remind,
      ]),
      ?group(d.isAvoided ? 'Also' : 'How', const [
        Setup.much,
        Setup.vary,
        Setup.miss,
        Setup.who,
        Setup.note,
      ]),
      if (d.isAvoided) ...[
        const SizedBox(height: Space.x16),
        _inset(
          Text(
            [
              howItWorks(d.kind),
              if (_editing)
                d.kind == HabitKind.limit
                    ? 'A limit stays a limit. For something else, add a new '
                          'one.'
                    : 'This stays something to stop. For something else, add '
                          'a new one.',
            ].join('\n\n'),
            key: const ValueKey('how-it-works'),
            style: t.subhead,
          ),
        ),
      ],
    ];
  }

  /// Whether the person said [s]: theirs is plum, what Tend filled in grey
  /// (rule 26).
  bool _said(Setup s) {
    final d = _draft;
    return switch (s) {
      Setup.often => !d.hasSchedule || d.isSaid(SetupPart.often),
      Setup.time => d.isSaid(SetupPart.time),
      Setup.much => d.isSaid(SetupPart.much),
      Setup.end => d.isSaid(SetupPart.end),
      Setup.remind => d.isSaid(SetupPart.remind),
      Setup.miss => d.isSaid(SetupPart.miss),
      Setup.limit => true,
      Setup.what => d.kind != HabitKind.build,
      Setup.start =>
        d.startsOn != null || d.lastDone != null || d.startedOn != null,
      Setup.vary => d.varies != null,
      Setup.who => d.withSomeone,
      Setup.note => d.notes.trim().isNotEmpty,
      Setup.look => false,
    };
  }

  Widget _row(BuildContext context, Setup s) {
    final t = context.type;
    final colors = context.colors;
    final d = _draft;
    final open = _shownOpen == s;
    final said = _said(s);
    final name = setupName(d, s);
    final value = setupValue(
      d,
      s,
      defaultTime: TendScope.of(context).settings.defaultReminderTime,
      h24: context.clock24,
    );
    return ColoredBox(
      color: colors.card,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CardRow(
            key: ValueKey('row-${s.name}'),
            last: open,
            padding: const EdgeInsets.symmetric(
              horizontal: Space.margin,
              vertical: Space.x16,
            ),
            semanticLabel: '$name: $value, ${open ? 'open' : 'closed'}',
            onTap: () => _toggle(s),
            child: Row(
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: MediaQuery.sizeOf(context).width * 0.4,
                  ),
                  child: Text(name, style: t.chip),
                ),
                const SizedBox(width: Space.x16),
                Expanded(
                  child: Text(
                    value,
                    textAlign: TextAlign.right,
                    style: t.chip
                        .weight(said ? FontWeight.w800 : FontWeight.w600)
                        .copyWith(
                          color: said ? colors.accentText : colors.inkSecondary,
                        ),
                  ),
                ),
                const SizedBox(width: Space.x12),
                RotatedBox(
                  quarterTurns: open ? 2 : 0,
                  child: LineIcon.ui(
                    UiIcon.down,
                    size: 16,
                    color: colors.inkSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (open)
            Material(
              color: colors.card,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  Space.margin,
                  Space.x4,
                  Space.margin,
                  Space.x20,
                ),
                child: SetupPanel(
                  key: ValueKey('panel-${s.name}'),
                  draft: d,
                  setup: s,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
