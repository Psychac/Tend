import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../../social/app_social.dart';
import '../../words/words.dart';
import '../feedback.dart';
import '../kit/kit.dart';
import '../kit/primitives.dart';
import '../kit/tokens.dart';
import '../scope.dart';
import 'add_item_screen.dart';
import 'amount_sheet.dart';
import 'item_detail_screen.dart';
import 'limit_questions.dart';
import 'line_picker.dart';
import 'note_sheet.dart';
import 'pause_sheet.dart';
import 'people/people_kit.dart';
import 'people/shared_words.dart';
import 'people/together_section.dart';

/// Today (UX spec 3.1, TodayRefined.dc.html; first run 3.2,
/// TodayFirstRun.dc.html).

class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key});

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  /// Finished groups the person opened again today.
  final _opened = <TodayGroup>{};

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    if (!c.loaded) {
      return ListView(
        padding: const EdgeInsets.only(bottom: Space.pageEnd),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Space.margin,
              Space.x24,
              Space.margin,
              Space.x8,
            ),
            child: ScreenHeader(eyebrow: dateLine(c.today), title: 'Today'),
          ),
          const SizedBox(height: Space.x16),
          const TodaySkeleton(),
        ],
      );
    }
    if (c.loadFailed) {
      // Not first run: the data is there but could not be read, and the
      // presets must not offer a write that would replace it.
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Space.margin,
              Space.x24,
              Space.margin,
              Space.x8,
            ),
            child: ScreenHeader(eyebrow: dateLine(c.today), title: 'Today'),
          ),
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
    // Limits and things to stop are nothing to do (AV7), so not counted.
    final toDo = rows.where((r) => !r.isWatched);
    final total = toDo.length;
    final done = toDo.where((r) => r.isDone).length;
    final left = total - done;
    final paused = c.reads.pausedItems;
    final questions = c.reads.limitQuestions;

    final groups = <TodayGroup, List<TodayRow>>{};
    for (final r in rows) {
      groups.putIfAbsent(r.group, () => []).add(r);
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        Space.margin,
        Space.x24,
        Space.margin,
        Space.pageEnd,
      ),
      children: [
        ScreenHeader(
          eyebrow: dateLine(c.today),
          title: left == 0 ? 'All done' : 'Today',
          subtitle: left == 0
              ? 'Nothing left. Enjoy the rest of your day.'
              : left == 1
              ? '1 thing left'
              : '$left things left',
          trailing: total > 0 ? DayRing(done: done, total: total) : null,
        ),
        for (final g in TodayGroup.values)
          if (g == TodayGroup.watched) ...[
            if (groups[g] != null || questions.isNotEmpty) ...[
              const SizedBox(height: Space.group),
              _Watched(
                key: const ValueKey('group-watched'),
                rows: groups[g] ?? const [],
                questions: questions,
              ),
            ],
          ] else if (groups[g] != null) ...[
            const SizedBox(height: Space.group),
            _Group(
              key: ValueKey('group-${g.name}'),
              group: g,
              rows: groups[g]!,
              opened: _opened.contains(g),
              onOpen: () => setState(() => _opened.add(g)),
            ),
          ],
        if (paused.isNotEmpty) ...[
          const SizedBox(height: Space.group),
          _PausedLine(key: const ValueKey('paused-line'), items: paused),
        ],
      ],
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({
    super.key,
    required this.group,
    required this.rows,
    required this.opened,
    required this.onOpen,
  });

  final TodayGroup group;
  final List<TodayRow> rows;
  final bool opened;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final name = todayGroupTitle(group);
    final left = rows.where((r) => !r.isDone).length;
    final allDone = left == 0;
    return AnimatedSize(
      duration: reduceMotion(context) ? Duration.zero : Fade.resize,
      curve: Curves.easeOut,
      alignment: Alignment.topCenter,
      child: allDone && !opened
          ? FoldedGroup(
              name: name,
              doneLine: '${rows.length} done · Show',
              onTap: onOpen,
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                GroupHeader(
                  name: name,
                  note: allDone
                      ? 'All done'
                      : group == TodayGroup.overdue
                      ? null
                      : '$left left',
                ),
                const SizedBox(height: Space.inGroup),
                TileGrid(
                  children: [
                    for (final r in rows)
                      _Tile(key: ValueKey('tile-${r.key}'), row: r),
                  ],
                ),
              ],
            ),
    );
  }
}

/// "Keeping an eye on" (UX 3.10): limits and things to stop. Never folds and
/// says no number left: nothing here is to be done.
class _Watched extends StatelessWidget {
  const _Watched({super.key, required this.rows, required this.questions});
  final List<TodayRow> rows;

  /// The limits to ask about (AV5).
  final List<ItemView> questions;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      GroupHeader(name: todayGroupTitle(TodayGroup.watched)),
      const SizedBox(height: Space.inGroup),
      if (questions.isNotEmpty) ...[
        LimitQuestions(views: questions),
        if (rows.isNotEmpty) const SizedBox(height: Space.inGroup),
      ],
      TileGrid(
        children: [
          for (final r in rows)
            _WatchedTile(key: ValueKey('tile-${r.key}'), view: r.view),
        ],
      ),
    ],
  );
}

/// A limit's tile logs one on a tap; it counts down and never fills as done.
/// The tile of something to stop opens the sheet: a slip is never one stray
/// tap away.
class _WatchedTile extends StatelessWidget {
  const _WatchedTile({super.key, required this.view});
  final ItemView view;

  @override
  Widget build(BuildContext context) {
    final item = view.item;
    final colors = context.colors;
    final limit = kindOf(view.version) == HabitKind.limit;
    final line = statusLine(view, h24: context.clock24);
    void more() => showActions(context, view);
    return Semantics(
      customSemanticsActions: {
        if (limit) const CustomSemanticsAction(label: 'More'): more,
      },
      child: ItemTile(
        name: item.name,
        iconKey: item.icon,
        colourKey: item.colour,
        meta: line,
        done: false,
        // No ring to tick. A limit has a +, since a tap adds one.
        badge: limit
            ? Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: colors.control, width: 2),
                ),
                alignment: Alignment.center,
                child: LineIcon.ui(
                  UiIcon.add,
                  size: 14,
                  color: colors.inkSecondary,
                  strokeWidth: 3.2,
                ),
              )
            : const SizedBox.shrink(),
        semanticLabel: limit
            ? 'Add one to ${item.name}. $line'
            : '${item.name}. $line',
        onTap: limit ? () => doneWithUndo(context, view) : more,
        onLongPress: more,
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({super.key, required this.row});
  final TodayRow row;

  ItemView get view => row.view;

  Future<void> _tap(BuildContext context) async {
    if (row.isDone) {
      final c = TendScope.read(context);
      final item = view.item;
      // On a shared item the last to do it may be someone else, whose entry
      // only they can undo (SY3): take back the person's own, if any.
      final undone = c.reads.doneToday(item);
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
      final message = left != null && left.userId != c.userId
          ? 'Still done: ${_nameIn(names, left.userId)} did it too'
          : '${item.name} not done';
      messenger.sayUndo(c.settings, message, () async {
        // In the slot it had (QS31). A done row has no slot of its own; the
        // entry has.
        await c.redo(undone);
      });
      return;
    }
    await doneWithUndo(context, view, slot: row.slot);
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
    final social = SocialScope.maybeOf(context);
    final together = social?.together(item);
    final partner = together == null || together.waiting ? null : together;
    final sharing = social?.shared(item);
    final shared = sharing == null || sharing.waiting ? null : sharing;
    final turns = shared == null
        ? null
        : TendScope.of(context).reads.turnsOf(view);
    final progress = progressOf(view, slot: row.slot);
    // What the other people have to do with it, or null on an item of one's
    // own. A shared item that is late or part done says that first.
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
        // Part done, there is no room for both: the face says it is mine,
        // the bar how far it got.
        ? progress != null && turns.now == social!.me
              ? null
              : [
                  turnWord(turns.now, me: social!.me, social: social.data),
                  if (row.isOverdue)
                    statusLine(view, slot: row.slot, h24: context.clock24),
                ].join(' · ')
        : row.isOverdue || progress != null
        ? null
        : sharedTileLine(shared);
    final mine =
        !row.isDone || TendScope.of(context).reads.doneToday(item) != null;
    final face =
        partner?.partnerId ??
        (row.isDone && !mine
            ? row.doneEntry!.userId
            : !row.isDone && turns != null
            ? turns.now
            : shared?.others.first.id);
    final label = row.isDone
        ? mine
              ? 'Undo ${item.name}'
              : item.name
        : isCount
        ? 'Add one to ${item.name}'
        : 'Mark done: ${item.name}';
    return Semantics(
      customSemanticsActions: {
        if (!row.isDone)
          const CustomSemanticsAction(label: 'Skip this time'): () =>
              skipWithUndo(context, view),
        const CustomSemanticsAction(label: 'More'): () =>
            showActions(context, view, slot: row.slot),
      },
      child: ItemTile(
        name: item.name,
        iconKey: item.icon,
        colourKey: item.colour,
        meta:
            withOthers ??
            (row.isDone
                ? doneLine(view)
                : statusLine(view, slot: row.slot, h24: context.clock24)),
        done: row.isDone,
        progress: row.isDone
            ? (isCount || countedTrack(view) != null ? 1 : null)
            : progress,
        badge: partner == null && shared == null
            ? null
            : PersonAvatar(
                id: face,
                name: face == null ? null : social!.data.nameOf(face),
                me: face != null && face == social!.me,
                size: 26,
                ring: row.isDone ? context.colors.onItem : null,
              ),
        semanticLabel: withOthers == null ? label : '$label. $withOthers',
        onTap: () => _tap(context),
        onLongPress: () => showActions(context, view, slot: row.slot),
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
  'Health': ['vitamins', 'water', 'read', 'gym'],
  'Home': ['plants', 'bedsheets', 'trash', 'electricity'],
  'People': ['call-parent', 'birthday'],
};

/// Empty first run (UX 3.2, TodayFirstRun.dc.html): preset tiles to pick,
/// then one button that adds them all.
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
    final c = TendScope.of(context);
    final t = context.type;
    final colors = context.colors;
    final n = _picked.length;
    return Stack(
      children: [
        ListView(
          padding: const EdgeInsets.fromLTRB(
            Space.margin,
            Space.x32,
            Space.margin,
            Space.pageEnd + Dim.button,
          ),
          children: [
            Text(dateLine(c.today), style: t.subhead),
            const SizedBox(height: Space.x8),
            const ScreenHeader(
              title: 'What do you want to keep up with?',
              subtitle:
                  'Tap a few to start. Tend works out what is due each day, so '
                  'you only tap when it is done.',
            ),
            for (final g in firstRunGroups.entries) ...[
              const SizedBox(height: Space.group),
              GroupHeader(name: g.key),
              const SizedBox(height: Space.inGroup),
              TileGrid(
                children: [
                  for (final id in g.value)
                    if (presetById(id) case final p?)
                      _PresetTile(
                        key: ValueKey('preset-${p.id}'),
                        preset: p,
                        today: c.today,
                        picked: _picked.contains(p.id),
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
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const [0, 0.28],
                colors: [colors.paper.withValues(alpha: 0), colors.paper],
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                Space.margin,
                Space.x16,
                Space.margin,
                Space.x16,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TendButton(
                    key: const ValueKey('start'),
                    label: n == 0
                        ? 'Pick at least one'
                        : 'Start with $n ${n == 1 ? 'thing' : 'things'}',
                    onPressed: n == 0 || _adding ? null : _start,
                  ),
                  const SizedBox(height: Space.x8),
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
                        'Something else? Type your own',
                        style: t.headline.copyWith(color: colors.accentText),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _PresetTile extends StatelessWidget {
  const _PresetTile({
    super.key,
    required this.preset,
    required this.today,
    required this.picked,
    required this.onTap,
  });

  final Preset preset;
  final LocalDate today;
  final bool picked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ItemTile(
      name: preset.name,
      iconKey: preset.icon,
      colourKey: preset.colour,
      meta: scheduleSentence(preset.definition(today).schedule),
      done: picked,
      selected: picked,
      semanticLabel: preset.name,
      minHeight: 96,
      iconSize: 32,
      onTap: onTap,
      // Unpicked, a + ring where the tick goes.
      badge: picked
          ? null
          : Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: c.control, width: 2),
              ),
              alignment: Alignment.center,
              child: LineIcon.ui(
                UiIcon.add,
                size: 14,
                color: c.inkSecondary,
                strokeWidth: 3.2,
              ),
            ),
    );
  }
}

// ───────────────────────────── Actions ─────────────────────────────

/// The actions sheet (UX 3.2, TodayActions.dc.html): the item on top, an
/// amount entry for counted items, then Skip, another day, Pause, Edit,
/// Open.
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
  final action = await showTendSheet<_SheetAction>(
    context,
    builder: (ctx) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetHeader(
          title: item.name,
          subtitle: [
            ?view.shownOccurrence?.name,
            if (avoided)
              versionSentence(view.version)
            else
              scheduleSentence(view.version.schedule),
            if (slot != null) slotLabel(slot, h24: context.clock24),
          ].join(' · '),
          iconKey: item.icon,
          colourKey: item.colour,
        ),
        if (isCount && kind != HabitKind.stop) ...[
          const SizedBox(height: Space.x16),
          AmountCard(view: view, slot: slot),
        ],
        const SizedBox(height: Space.x8),
        if (kind == HabitKind.stop)
          SheetRow(
            key: const ValueKey('action-slipped'),
            icon: UiIcon.add,
            label: 'I slipped',
            subtitle: 'The days start again. Your longest stays.',
            onTap: () => Navigator.pop(ctx, _SheetAction.slipped),
          ),
        if (canSayNone)
          SheetRow(
            key: const ValueKey('action-none'),
            icon: UiIcon.tick,
            label: 'None today',
            subtitle: 'So it won’t ask tomorrow',
            onTap: () => Navigator.pop(ctx, _SheetAction.none),
          ),
        if (lastUse != null)
          SheetRow(
            key: const ValueKey('action-take-back'),
            icon: UiIcon.back,
            label: 'Take back the last one',
            subtitle: 'Logged by mistake',
            onTap: () => Navigator.pop(ctx, _SheetAction.takeBack),
          ),
        if (view.isDue && view.current?.occurrence.lineId != null)
          SheetRow(
            key: const ValueKey('action-different'),
            icon: UiIcon.tick,
            label: 'I did a different one',
            subtitle: 'Pick which',
            onTap: () => Navigator.pop(ctx, _SheetAction.different),
          ),
        // A counted item is done bit by bit, so it is noted once some is.
        if (noted != null || (view.isDue && !isCount && !avoided))
          SheetRow(
            key: const ValueKey('action-note'),
            icon: UiIcon.edit,
            label: noted == null
                ? 'Done, with a note'
                : noted.note == null
                ? 'Add a note'
                : 'Change the note',
            subtitle: noted?.note == null
                ? 'How it went, or what to remember'
                : oneLine(noted!.note!),
            onTap: () => Navigator.pop(ctx, _SheetAction.note),
          ),
        if (!avoided)
          SheetRow(
            key: const ValueKey('action-skip'),
            icon: UiIcon.skip,
            label: 'Skip today',
            subtitle: 'It will not count against you',
            onTap: () => Navigator.pop(ctx, _SheetAction.skip),
          ),
        SheetRow(
          key: const ValueKey('action-earlier'),
          icon: UiIcon.calendar,
          label: avoided ? 'It was on another day' : 'I did it on another day',
          subtitle: 'Log a past day',
          onTap: () => Navigator.pop(ctx, _SheetAction.earlier),
        ),
        SheetRow(
          key: const ValueKey('action-pause'),
          icon: UiIcon.pause,
          label: 'Pause',
          subtitle: 'Away, ill, or taking a break',
          onTap: () => Navigator.pop(ctx, _SheetAction.pause),
        ),
        SheetRow(
          key: const ValueKey('action-edit'),
          icon: UiIcon.edit,
          label: 'Edit',
          subtitle: switch (kind) {
            HabitKind.build => 'Name, schedule, options',
            HabitKind.limit => 'Name, limit, colour',
            HabitKind.stop => 'Name, colour, icon',
          },
          onTap: () => Navigator.pop(ctx, _SheetAction.edit),
        ),
        SheetRow(
          key: const ValueKey('action-open'),
          icon: UiIcon.open,
          label: 'Open',
          subtitle: avoided ? 'History' : 'History and streak',
          last: true,
          onTap: () => Navigator.pop(ctx, _SheetAction.open),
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
    case _SheetAction.note:
      if (noted == null) await doneWithUndo(page, view, slot: slot);
      if (page.mounted) await editNote(page, item, c.today);
    case _SheetAction.skip:
      await skipWithUndo(context, view);
    case _SheetAction.earlier:
      await logEarlier(context, view);
    case _SheetAction.edit:
      await openEditor(context, item);
    case _SheetAction.pause:
      await pauseFlow(context, item);
    case _SheetAction.open:
      await openItem(context, item.id);
  }
}

/// What the actions sheet offers.
enum _SheetAction {
  slipped,
  none,
  takeBack,
  different,
  note,
  skip,
  earlier,
  pause,
  edit,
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
      color: colors.field,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CountStepper(
            value: formatAmount(total),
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
                      onCard: false,
                      onTap: () => setState(() => _add += q),
                    ),
                  ),
                ),
              if (toFill > 0 && !_isLimit)
                Expanded(
                  child: TendChip(
                    label: 'Fill to ${formatAmount(target)}',
                    onCard: false,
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
            tone: TendButtonTone.ink,
            label: _add <= 0 ? 'Save' : 'Add ${formatAmount(_add)} $unit',
            onPressed: _add <= 0 || tooMany ? null : _save,
          ),
        ],
      ),
    );
  }
}
