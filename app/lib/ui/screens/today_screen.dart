import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../../social/app_social.dart';
import '../../words/words.dart';
import '../feedback.dart';
import '../kit/kit.dart';
import '../kit/primitives.dart';
import '../kit/tokens.dart';
import '../scope.dart';
import '../shell.dart';
import 'add_item_screen.dart';
import 'amount_sheet.dart';
import 'item_detail_screen.dart';
import 'limit_questions.dart';
import 'line_picker.dart';
import 'note_sheet.dart';
import 'people/people_kit.dart';
import 'people/shared_words.dart';
import 'people/together_section.dart';

/// Today (UX spec 3.1, docs/design/rethink Main.dc.html; first run 3.2,
/// TodayFirstRun.dc.html).

class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key});

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> with WidgetsBindingObserver {
  /// How Today looked when it was opened. Rows keep their places while the
  /// person is here, whatever is ticked or whatever time it gets to, so a
  /// second quick tap never lands on another row.
  _Visit? _visit;

  /// Whether the line of finished things was opened.
  bool _showFinished = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Coming back to the app is a new look at the day.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || _visit == null) return;
    setState(() {
      _visit = null;
      _showFinished = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    if (!c.loaded) {
      return ListView(
        padding: const EdgeInsets.only(bottom: Space.pageEnd),
        children: [
          DayHeader(date: dateLine(c.today), title: 'Today', line: ''),
          const TodaySkeleton(),
        ],
      );
    }
    if (c.loadFailed) {
      // Not first run: the data is there but could not be read, and the
      // presets must not offer a write that would replace it.
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DayHeader(date: dateLine(c.today), title: 'Today', line: ''),
          const Expanded(
            child: EmptyState(
              icon: UiIcon.close,
              title: 'Couldn’t read your things',
              body:
                  'Your saved data is still there and hasn’t been changed. '
                  'Try again from the message above.',
            ),
          ),
        ],
      );
    }
    if (c.reads.activeItems.isEmpty) return const FirstRun();

    final rows = c.reads.todayTiles;
    if (_visit == null || _visit!.today != c.today) {
      _visit = _Visit(c.today, c.minutesNow);
      _showFinished = false;
    }
    final placed = _visit!.place(rows, c.settings);
    final need = [
      for (final p in placed)
        if (p.section == TodaySection.now || p.section == TodaySection.later) p,
    ];
    List<_Placed> open(TodaySection s) => [
      for (final p in placed)
        if (p.section == s && !p.row.isDone) p,
    ];
    final later = open(TodaySection.later);
    final anyDay = open(TodaySection.anyDay);
    final head = todayHeadline(
      now: open(TodaySection.now).length,
      later: later.length,
      total: need.length,
      anyDay: anyDay.length,
      evening: later.every((p) => p.row.group == TodayGroup.evening),
    );
    final finished = [
      for (final p in placed)
        if (p.finishedBefore && p.row.isDone) p,
    ];
    final questions = c.reads.limitQuestions;
    final paused = c.reads.pausedItems;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: _statusBar(
        context,
        done: need.isNotEmpty && need.every((p) => p.row.isDone),
      ),
      child: ListView(
        padding: const EdgeInsets.only(bottom: Space.pageEnd),
        children: [
          DayHeader(
            date: dateLine(c.today),
            title: head.title,
            line: head.line,
            done: need.where((p) => p.row.isDone).length,
            total: need.length,
          ),
          if (finished.isNotEmpty && !_showFinished)
            FinishedLine(
              key: const ValueKey('finished-line'),
              title: '${finished.length} done today',
              names: namesLine([
                for (final p in finished) p.row.view.item.name,
              ]),
              onTap: () => setState(() => _showFinished = true),
            ),
          for (final s in TodaySection.values)
            ..._section(s, [
              for (final p in placed)
                if (p.section == s && (_showFinished || !finished.contains(p)))
                  p.row,
            ], questions: s == TodaySection.watched ? questions : const []),
          _TakenCareOf(
            key: const ValueKey('taken-care-of'),
            shown: {for (final r in rows) r.view.item.id},
          ),
          if (paused.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.margin),
              child: _PausedLine(
                key: const ValueKey('paused-line'),
                items: paused,
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _section(
    TodaySection s,
    List<TodayRow> rows, {
    required List<ItemView> questions,
  }) {
    if (rows.isEmpty && questions.isEmpty) return const [];
    final c = TendScope.of(context);
    final weekEnd = c.today.addDays(
      6 - (c.today.isoWeekday - c.settings.weekStart) % 7,
    );
    final thisWeek = rows.every(
      (r) => !(spareUntil(r)?.isAfter(weekEnd) ?? false),
    );
    return [
      Column(
        key: ValueKey('section-${s.name}'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeading(todaySectionTitle(s, thisWeek: thisWeek)),
          // The limits to ask about (AV5).
          if (questions.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Space.margin,
                0,
                Space.margin,
                Space.x12,
              ),
              child: LimitQuestions(views: questions),
            ),
          for (final (i, r) in rows.indexed)
            s == TodaySection.watched
                ? _WatchedRow(
                    key: ValueKey('tile-${r.key}'),
                    view: r.view,
                    first: i == 0,
                  )
                : _Row(key: ValueKey('tile-${r.key}'), row: r, first: i == 0),
        ],
      ),
    ];
  }
}

/// The clock and battery, readable on the header behind them.
SystemUiOverlayStyle _statusBar(BuildContext context, {required bool done}) =>
    done || Theme.of(context).brightness == Brightness.dark
    ? SystemUiOverlayStyle.light
    : SystemUiOverlayStyle.dark;

typedef _Placed = ({TodayRow row, TodaySection section, bool finishedBefore});

/// One look at Today, from opening it to leaving it: where each row was put.
class _Visit {
  _Visit(this.today, this.minutes);
  final LocalDate today;

  /// What the clock read.
  final int minutes;

  final _places = <String, ({TodaySection section, int at, bool finished})>{};
  bool _looked = false;

  /// [rows] in their sections, each where it was first put.
  List<_Placed> place(List<TodayRow> rows, UserSettings settings) {
    final used = <String>{};
    final out = <(int, _Placed)>[];
    for (final row in rows) {
      // The same thing, done or not. A week in its grace days has a row
      // beside this week's, told apart by being late.
      var id = '${row.view.item.id}|${row.slot ?? ''}';
      if (used.contains(id)) id = '$id|${row.view.current?.occurrence.key}';
      used.add(id);
      final place = _places.putIfAbsent(
        id,
        () => (
          section: sectionOf(row, minutes, settings),
          at: _places.length,
          finished: !_looked && row.isDone,
        ),
      );
      out.add((
        place.at,
        (row: row, section: place.section, finishedBefore: place.finished),
      ));
    }
    _looked = true;
    out.sort((a, b) => a.$1.compareTo(b.$1));
    return [for (final (_, p) in out) p];
  }
}

/// A limit's circle logs one on a tap; it counts down and never fills as
/// done. Something to stop has no circle: a slip is never one stray tap away.
class _WatchedRow extends StatelessWidget {
  const _WatchedRow({super.key, required this.view, required this.first});
  final ItemView view;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final item = view.item;
    final limit = kindOf(view.version) == HabitKind.limit;
    return ItemRow(
      name: item.name,
      iconKey: item.icon,
      colourKey: item.colour,
      line: statusLine(view, h24: context.clock24),
      first: first,
      onOpen: () => showActions(context, view),
      circle: limit ? CircleKind.count : null,
      circleLabel: 'Add one to ${item.name}',
      onCircle: limit ? () => doneWithUndo(context, view) : null,
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({super.key, required this.row, required this.first});
  final TodayRow row;
  final bool first;

  ItemView get view => row.view;

  Future<void> _tap(BuildContext context) async {
    if (row.isDone) {
      final c = TendScope.read(context);
      final item = view.item;
      // On a shared item the last to do it may be someone else, whose entry
      // only they can undo (SY3): take back the person's own, if any.
      final undone = row.doneEntry!.userId == c.userId
          ? row.doneEntry
          : c.reads.doneToday(item);
      if (undone == null) {
        final who = _nameOf(context, row.doneEntry!.userId);
        showMessage(context, 'Only $who can undo this.');
        return;
      }
      final messenger = ScaffoldMessenger.of(context);
      final names = context
          .getInheritedWidgetOfExactType<SocialScope>()
          ?.notifier
          ?.data;
      await c.undo(undone);
      final left = c.reads.todayTiles
          .where((r) => r.isDone && r.view.item.id == item.id)
          .firstOrNull
          ?.doneEntry;
      // The row says it is open again; only this needs explaining.
      if (left != null && left.userId != c.userId) {
        messenger.say('Still done: ${_nameIn(names, left.userId)} did it too');
      }
      return;
    }
    await doneInPlace(context, row);
  }

  /// The member with [id], for a message.
  String _nameOf(BuildContext context, String id) => _nameIn(
    context.getInheritedWidgetOfExactType<SocialScope>()?.notifier?.data,
    id,
  );

  String _nameIn(SocialData? data, String id) =>
      data?.nameOf(id) ?? 'the person who did it';

  @override
  Widget build(BuildContext context) {
    final item = view.item;
    final isCount = countsEachTap(view, slot: row.slot);
    final reads = TendScope.of(context).reads;
    final social = SocialScope.maybeOf(context);
    final together = social?.together(item);
    final partner = together == null || together.waiting ? null : together;
    final sharing = social?.shared(item);
    final shared = sharing == null || sharing.waiting ? null : sharing;
    final turns = shared == null ? null : reads.turnsOf(view);
    final plain = row.isDone
        ? todayDoneLine(
            row,
            next: view.current == null
                ? const []
                : [for (final n in reads.nextDatesOf(view, count: 2)) n.date],
          )
        : todayLine(row, h24: context.clock24);
    // What the other people have to do with it, after what it says by itself.
    final withOthers = partner != null
        ? togetherTileLine(partner)
        : shared == null
        ? null
        : row.isDone
        ? tookTurnLine(
                creditedEntry(view, row.doneEntry!),
                turns,
                me: social!.me,
                social: social.data,
              ) ??
              sharedDoneLine(
                shared,
                creditOfEntry(view, row.doneEntry!),
                me: social.me,
              )
        : turns != null
        ? turnWord(turns.now, me: social!.me, social: social.data)
        : null;
    final mine = !row.isDone || reads.doneToday(item) != null;
    final face =
        partner?.partnerId ??
        (row.isDone && !mine
            ? row.doneEntry!.userId
            : !row.isDone && turns != null
            ? turns.now
            : shared?.others.first.id);
    final said = [
      if (withOthers == null || partner != null || !row.isDone) plain,
      ?withOthers,
    ].join(' · ');
    // Done for one's own turn is the usual, so who is next is what is new.
    final line = !row.isDone || turns == null
        ? said
        : andThen(
            tookTurnLine(
                  creditedEntry(view, row.doneEntry!),
                  turns,
                  me: social!.me,
                  social: social.data,
                ) ??
                (mine ? 'Done' : said),
            '${turnWord(turns.now, me: social.me, social: social.data)} next',
          );
    return Semantics(
      customSemanticsActions: {
        if (!row.isDone)
          const CustomSemanticsAction(label: 'Skip this time'): () =>
              skipWithUndo(context, view),
      },
      child: ItemRow(
        name: item.name,
        iconKey: item.icon,
        colourKey: item.colour,
        line: line,
        first: first,
        onOpen: () => showActions(context, view, slot: row.slot),
        circle: row.isDone
            ? CircleKind.done
            : isCount && !isOneOfSome(view)
            ? CircleKind.count
            : CircleKind.open,
        progress: row.isDone || isOneOfSome(view)
            ? null
            : progressOf(view, slot: row.slot),
        circleLabel: row.isDone
            ? mine
                  ? 'Undo ${item.name}'
                  : '${item.name}, done'
            : isCount
            ? 'Add one to ${item.name}'
            : 'Mark done: ${item.name}',
        onCircle: () => _tap(context),
        badge: partner == null && shared == null
            ? null
            : PersonAvatar(
                id: face,
                name: face == null ? null : social!.data.nameOf(face),
                me: face != null && face == social!.me,
                size: 26,
              ),
      ),
    );
  }
}

/// The end of Today: how much Tend is looking after without being asked, and
/// what comes next. Opens Everything.
class _TakenCareOf extends StatelessWidget {
  const _TakenCareOf({super.key, required this.shown});

  /// The items already on Today.
  final Set<String> shown;

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final others = [
      for (final v in c.reads.everything)
        if (!shown.contains(v.item.id) && !c.reads.isPaused(v.item)) v,
    ];
    if (others.isEmpty) return const SizedBox(height: Space.x24);
    ItemView? next;
    for (final v in others) {
      if (v.nextDue == null) continue;
      if (next == null || v.nextDue!.isBefore(next.nextDue!)) next = v;
    }
    final words = takenCareOf(
      others.length,
      next: next?.item.name,
      on: next?.nextDue,
      today: c.today,
    );
    final t = context.type;
    return Pressable(
      onTap: () => Shell.selectTab(context, ShellTab.everything),
      pressedScale: 1,
      dim: 0.4,
      child: Padding(
        padding: const EdgeInsets.all(Space.margin),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(words.title, style: t.headline),
            if (words.line != null)
              Text(
                words.line!,
                style: t.body.copyWith(color: context.colors.inkSecondary),
              ),
          ],
        ),
      ),
    );
  }
}

/// "Paused: Gym, Walk · Resume" at the bottom of Today (UX 3.1).
class _PausedLine extends StatelessWidget {
  const _PausedLine({super.key, required this.items});
  final List<Item> items;

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final colors = context.colors;
    final t = context.type;
    return Row(
      children: [
        Expanded(
          child: Text(
            'Paused: ${items.map((i) => i.name).join(', ')}',
            style: t.subhead,
          ),
        ),
        Pressable(
          onTap: () async {
            final resumed = [...items];
            final messenger = ScaffoldMessenger.of(context);
            final ends = await c.resumeAll(resumed);
            messenger.sayUndo(
              c.settings,
              resumed.length == 1
                  ? '${resumed.single.name} is back on Today'
                  : '${resumed.length} things are back on Today',
              () => c.pauseAll(ends),
            );
          },
          dim: 0.4,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.x8),
            child: Center(
              widthFactor: 1,
              child: Text(
                'Resume',
                style: t.callout.copyWith(color: colors.accentText),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ───────────────────────────── First run ─────────────────────────────

/// The first-run groups (UX spec 3.6, "First run" column).
const firstRunGroups = {
  'Home': ['plants', 'fridge', 'bedsheets', 'trash'],
  'Health': ['vitamins', 'water', 'gym', 'read'],
  'Life admin': ['electricity', 'car-service', 'insurance', 'call-parent'],
};

/// Empty first run (UX 3.2, FirstRun.dc.html): what would you like off your
/// mind, a few to pick, then one button that adds them all.
class FirstRun extends StatefulWidget {
  const FirstRun({super.key});

  @override
  State<FirstRun> createState() => _FirstRunState();
}

class _FirstRunState extends State<FirstRun> {
  final _picked = <String>{};
  bool _adding = false;

  Future<void> _start() async {
    if (_picked.isEmpty || _adding) return;
    setState(() => _adding = true);
    final c = TendScope.read(context);
    for (final p in presets) {
      if (_picked.contains(p.id)) await c.addFromPreset(p);
    }
    if (mounted) setState(() => _adding = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final n = _picked.length;
    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                Space.margin,
                Space.x32,
                Space.margin,
                Space.x16,
              ),
              children: [
                const ScreenHeader(
                  title: 'What would you like off your mind?',
                  subtitle:
                      'Pick a few. Tend works out when each one is due, and '
                      'you can change anything later.',
                ),
                for (final g in firstRunGroups.entries) ...[
                  const SizedBox(height: Space.x24),
                  Semantics(
                    header: true,
                    child: Text(g.key, style: t.headline),
                  ),
                  const SizedBox(height: Space.x8),
                  Wrap(
                    spacing: Space.x8,
                    runSpacing: Space.x4,
                    children: [
                      for (final id in g.value)
                        if (presetById(id) case final p?)
                          TendChip(
                            key: ValueKey('preset-${p.id}'),
                            label: p.name,
                            itemIcon: p.icon,
                            onCard: false,
                            selected: _picked.contains(p.id),
                            onTap: () => setState(
                              () => _picked.contains(p.id)
                                  ? _picked.remove(p.id)
                                  : _picked.add(p.id),
                            ),
                          ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Space.margin,
              0,
              Space.margin,
              Space.x16,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Pressable(
                  key: const ValueKey('type-your-own'),
                  dim: 0.4,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const AddItemScreen(),
                      fullscreenDialog: true,
                    ),
                  ),
                  child: Center(
                    child: Text(
                      'Something else',
                      style: t.callout.copyWith(
                        color: context.colors.accentText,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: Space.x8),
                TendButton(
                  key: const ValueKey('start'),
                  line: n == 0 ? null : UiIcon.tick,
                  label: n == 0
                      ? 'Pick at least one'
                      : 'Start with $n ${n == 1 ? 'thing' : 'things'}',
                  onPressed: n == 0 || _adding ? null : _start,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ───────────────────────────── Actions ─────────────────────────────

/// The sheet a row of Today opens (UX 3.2, ItemSheet.dc.html, and
/// SlipSheet.dc.html for something to stop): what it is, the main thing to
/// do, a few others beside each other, and the way to its page, where the
/// rest is.
Future<void> showActions(
  BuildContext context,
  ItemView view, {
  String? slot,
}) async {
  final item = view.item;
  // The tile goes when its group folds after a Done; the page stays.
  final page = Navigator.of(context).context;
  final isCount = countsEachTap(view, slot: slot);
  final c = TendScope.read(context);
  final noted = noteEntryOn(view, view.today, c.userId);
  final kind = kindOf(view.version);
  final avoided = kind != HabitKind.build;
  final lastUse = avoided ? c.reads.lastUseToday(view) : null;
  // "None today" is for a day: a week is not over yet.
  final now = kind == HabitKind.limit && limitPeriodOf(view) == null
      ? periodNow(view)
      : null;
  final canSayNone =
      now != null &&
      now.result.state == PeriodState.open &&
      now.result.progress == 0;
  final turns = c.reads.turnsOf(view);
  final social = SocialScope.maybeOf(context);
  final row = c.reads.todayTiles
      .where((r) => r.view.item.id == item.id && r.slot == slot)
      .firstOrNull;
  final doneHere =
      row != null && row.isDone && row.doneEntry!.userId == c.userId
      ? row.doneEntry
      : null;
  final others = [
    if (canSayNone) (_SheetAction.none, UiIcon.tick, 'None today'),
    if (lastUse != null) (_SheetAction.takeBack, UiIcon.undo, 'Take one back'),
    if (!avoided && doneHere == null && view.isDue)
      (_SheetAction.skip, UiIcon.skip, 'Not today'),
    (_SheetAction.earlier, UiIcon.calendar, 'Another day'),
    if (view.isDue && view.current?.occurrence.lineId != null)
      (_SheetAction.different, UiIcon.everything, 'A different one'),
    if (noted != null)
      (
        _SheetAction.note,
        UiIcon.note,
        noted.note == null ? 'Add a note' : 'Change the note',
      ),
  ];
  Widget side(BuildContext sheet, (_SheetAction, UiIcon, String) o) =>
      SideButton(
        key: ValueKey('action-${o.$1.name}'),
        icon: o.$2,
        label: o.$3,
        onTap: () => Navigator.pop(sheet, o.$1),
      );
  final action = await showTendSheet<_SheetAction>(
    context,
    builder: (ctx) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetHeader(
          title: item.name,
          large: true,
          subtitle: [
            ?view.shownOccurrence?.name,
            if (kind == HabitKind.stop)
              statusLine(view)
            else if (avoided)
              versionSentence(view.version)
            else
              scheduleSentence(view.version.schedule),
            if (slot != null) slotLabel(slot, h24: context.clock24),
            if (turns != null && social != null && doneHere == null)
              turnWord(turns.now, me: social.me, social: social.data),
          ].join(' · '),
        ),
        const SizedBox(height: Space.x16),
        if (kind == HabitKind.stop)
          TendButton(
            key: const ValueKey('action-slipped'),
            label: 'I slipped',
            onPressed: () => Navigator.pop(ctx, _SheetAction.slipped),
          )
        else if (isCount && !isOneOfSome(view) && doneHere == null)
          AmountCard(view: view, slot: slot)
        else if (doneHere != null)
          TendButton(
            key: const ValueKey('action-undo'),
            line: UiIcon.undo,
            label: 'Not done after all',
            tone: TendButtonTone.secondary,
            onPressed: () => Navigator.pop(ctx, _SheetAction.undo),
          )
        else if (view.isDue)
          TendButton(
            key: const ValueKey('action-done'),
            line: UiIcon.tick,
            label: 'Done',
            onPressed: () => Navigator.pop(ctx, _SheetAction.done),
          ),
        const SizedBox(height: Space.x8),
        if (others.length == 1)
          side(ctx, others.single)
        else
          TileGrid(
            gap: Space.x8,
            children: [for (final o in others) side(ctx, o)],
          ),
        const SizedBox(height: Space.x8),
        Pressable(
          key: const ValueKey('action-open'),
          dim: 0.4,
          onTap: () => Navigator.pop(ctx, _SheetAction.open),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  avoided
                      ? 'History and changes'
                      : 'History, notes and changes',
                  style: ctx.type.callout.copyWith(
                    color: ctx.colors.inkSecondary,
                  ),
                ),
              ),
              LineIcon.ui(
                UiIcon.chevron,
                size: 18,
                color: ctx.colors.inkSecondary,
              ),
            ],
          ),
        ),
      ],
    ),
  );
  if (action == null || !context.mounted) return;
  switch (action) {
    case _SheetAction.slipped:
      await doneWithUndo(page, view);
    case _SheetAction.none:
      await sayNoneWithUndo(page, view, now!.occurrence.key);
    case _SheetAction.takeBack:
      final messenger = ScaffoldMessenger.of(page);
      await c.undo(lastUse!);
      messenger.sayUndo(
        c.settings,
        'Took back the last one',
        () => c.redo(lastUse),
      );
    case _SheetAction.different:
      await didDifferentOne(context, view, slot: slot);
    case _SheetAction.done:
      // From a row, the row says so; from anywhere else, a message does.
      if (row == null) {
        await doneWithUndo(page, view, slot: slot);
      } else {
        await doneInPlace(page, row);
      }
    case _SheetAction.undo:
      await c.undo(doneHere!);
    case _SheetAction.note:
      if (page.mounted) await editNote(page, item, c.today);
    case _SheetAction.skip:
      await skipWithUndo(context, view);
    case _SheetAction.earlier:
      await logEarlier(context, view);
    case _SheetAction.open:
      await openItem(context, item.id);
  }
}

/// What the actions sheet offers.
enum _SheetAction {
  done,
  undo,
  slipped,
  none,
  takeBack,
  different,
  note,
  skip,
  earlier,
  open,
}

/// The amount entry on top of the actions sheet: a big number with − and +,
/// shortcuts, a bar, and Save. Saving adds the amount and shows Undo.
class AmountCard extends StatefulWidget {
  const AmountCard({super.key, required this.view, this.slot});
  final ItemView view;
  final String? slot;

  @override
  State<AmountCard> createState() => _AmountCardState();
}

class _AmountCardState extends State<AmountCard> {
  num _add = 0;

  num get _done => widget.view.current?.result.progress ?? 0;

  num get _target {
    final track = countedTrack(widget.view);
    if (track == null) return 0;
    return widget.view.current?.occurrence.targets[track.id]?.value ??
        track.target?.value ??
        0;
  }

  /// A limit is not something to fill: no bar, and no "Fill to".
  bool get _isLimit => kindOf(widget.view.version) == HabitKind.limit;

  String get _unitLine {
    final unit = unitWord(widget.view);
    if (_isLimit) {
      final per = limitPeriodOf(widget.view);
      final when = per == null ? 'today' : 'this ${quotaPeriodWord(per)}';
      return '$unit $when, '
          'at most ${_target == 0 ? 'none' : formatAmount(_target)}';
    }
    return _target > 0
        ? 'of ${formatAmount(_target)} $unit today'
        : '$unit today';
  }

  Future<void> _save() async {
    if (_add <= 0) return;
    final c = TendScope.read(context);
    final view = widget.view;
    final amount = _add;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final entry = await c.markDone(view, slot: widget.slot, amount: amount);
    if (entry == null) {
      // Refused (QS69): say so, and leave the sheet open to change it.
      messenger.say('That couldn’t be added. Check the number?');
      return;
    }
    navigator.pop();
    messenger.sayUndo(
      c.settings,
      _isLimit
          ? usedLine(view, c.reads.viewFor(view.item))
          : withWin(c, view, 'Added ${formatAmount(amount)} ${unitWord(view)}'),
      () => c.undo(entry),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final t = context.type;
    final unit = unitWord(widget.view);
    final total = _done + _add;
    final target = _target;
    final look = context.itemLook(widget.view.item.colour);
    final toFill = target - _done;
    final max = amountLimit(context, widget.view);
    final tooMany = max != null && _add > max;
    return TendCard(
      color: colors.card,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CountStepper(
            value: formatAmount(total),
            fill: colors.field,
            unitLine: _unitLine,
            onMinus: _add > 0 ? () => setState(() => _add -= 1) : null,
            onPlus: () => setState(() => _add += 1),
          ),
          if (target > 0 && !_isLimit) ...[
            const SizedBox(height: Space.x16),
            ProgressBar(
              value: total / target,
              color: look.line,
              trackColor: colors.hairline,
              height: 6,
            ),
          ],
          const SizedBox(height: Space.x16),
          Row(
            children: [
              for (final q in [2, 5])
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(right: Space.x8),
                    child: TendChip(
                      label: '+$q',

                      onTap: () => setState(() => _add += q),
                    ),
                  ),
                ),
              if (toFill > 0 && !_isLimit)
                Expanded(
                  child: TendChip(
                    label: 'Fill to ${formatAmount(target)}',

                    onTap: () => setState(() => _add = toFill),
                  ),
                ),
            ],
          ),
          if (tooMany) ...[
            const SizedBox(height: Space.x8),
            Text(
              'That is more than ${formatAmount(max)}. Check the number?',
              style: t.subhead
                  .weight(FontWeight.w700)
                  .copyWith(color: colors.warning),
            ),
          ],
          const SizedBox(height: Space.x16),
          TendButton(
            key: const ValueKey('amount-save'),
            label: _add <= 0 ? 'Save' : 'Add ${formatAmount(_add)} $unit',
            onPressed: _add <= 0 || tooMany ? null : _save,
          ),
        ],
      ),
    );
  }
}
