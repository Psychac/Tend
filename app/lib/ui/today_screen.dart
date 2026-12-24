import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../social/app_social.dart';
import '../state/counting.dart';
import 'add_item_screen.dart';
import 'feedback.dart';
import 'item_detail_screen.dart';
import 'kit.dart';
import 'people/people_kit.dart';
import 'people/together_section.dart';
import 'scope.dart';
import 'tokens.dart';
import 'widgets.dart';

/// Today (UX spec 3.1, TodayRefined.dc.html; first run 3.2,
/// TodayFirstRun.dc.html).

const _groupTitles = {
  TodayGroup.overdue: 'Waiting for you',
  TodayGroup.morning: 'Morning',
  TodayGroup.afternoon: 'Afternoon',
  TodayGroup.evening: 'Evening',
  TodayGroup.anytime: 'Anytime',
};

const _weekdays = [
  'Sunday',
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
];
const _monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// "Friday 4 December".
String dateLine(LocalDate d) =>
    '${_weekdays[d.weekday0]} ${d.day} ${_monthNames[d.month - 1]}';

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
        padding: const EdgeInsets.only(bottom: 120),
        children: [
          ScreenHeader(eyebrow: dateLine(c.today), title: 'Today'),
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
          ScreenHeader(eyebrow: dateLine(c.today), title: 'Today'),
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
    if (c.activeItems.isEmpty) return const FirstRun();

    final rows = c.todayTiles;
    final total = rows.length;
    final done = rows.where((r) => r.isDone).length;
    final left = total - done;
    final paused = c.pausedItems;

    final groups = <TodayGroup, List<TodayRow>>{};
    for (final r in rows) {
      groups.putIfAbsent(r.group, () => []).add(r);
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        Space.margin,
        Space.x24,
        Space.margin,
        112,
      ),
      children: [
        _Header(date: dateLine(c.today), left: left, done: done, total: total),
        for (final g in TodayGroup.values)
          if (groups[g] != null) ...[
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

class _Header extends StatelessWidget {
  const _Header({
    required this.date,
    required this.left,
    required this.done,
    required this.total,
  });

  final String date;
  final int left;
  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final allDone = left == 0;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(date, style: t.subhead),
              const SizedBox(height: Space.x4),
              Semantics(
                header: true,
                child: Text(
                  allDone ? 'All done' : 'Today',
                  style: t.largeTitle,
                ),
              ),
              const SizedBox(height: Space.x4),
              Text(
                allDone
                    ? 'Nothing left. Enjoy the rest of your day.'
                    : left == 1
                    ? '1 thing left'
                    : '$left things left',
                style: t.body.copyWith(color: t.subhead.color),
              ),
            ],
          ),
        ),
        const SizedBox(width: Space.x16),
        if (total > 0) DayRing(done: done, total: total),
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
    final name = _groupTitles[group]!;
    final left = rows.where((r) => !r.isDone).length;
    final allDone = left == 0;
    return AnimatedSize(
      duration: reduceMotion(context)
          ? Duration.zero
          : const Duration(milliseconds: 300),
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

class _Tile extends StatelessWidget {
  const _Tile({super.key, required this.row});
  final TodayRow row;

  ItemView get view => row.view;

  Future<void> _tap(BuildContext context) async {
    if (row.isDone) {
      final c = TendScope.of(context);
      final item = view.item;
      await c.undo(row.doneEntry!);
      if (!context.mounted) return;
      showUndo(context, '${item.name} not done', () async {
        final fresh = c.itemById(item.id);
        if (fresh != null) await c.markDone(c.viewFor(fresh));
      });
      return;
    }
    await doneWithUndo(context, view, slot: row.slot);
  }

  @override
  Widget build(BuildContext context) {
    final item = view.item;
    final isCount = countsEachTap(view, slot: row.slot);
    final together = SocialScope.maybeOf(context)?.together(item);
    final partner = together == null || together.waiting ? null : together;
    final label = row.isDone
        ? 'Undo ${item.name}'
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
        meta: partner != null
            ? togetherTileLine(partner)
            : row.isDone
            ? 'Done'
            : statusLine(view, slot: row.slot),
        done: row.isDone,
        progress: row.isDone
            ? (isCount || countedTrack(view) != null ? 1 : null)
            : progressOf(view, slot: row.slot),
        badge: partner == null
            ? null
            : PersonAvatar(
                id: partner.partnerId,
                name: partner.partnerName,
                size: 26,
                ring: row.isDone ? context.colors.card : null,
              ),
        semanticLabel: partner == null
            ? label
            : '$label. ${togetherTileLine(partner)}',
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
            for (final i in resumed) {
              await c.resume(i);
            }
            if (!context.mounted) return;
            showUndo(
              context,
              resumed.length == 1
                  ? '${resumed.single.name} is back on Today'
                  : '${resumed.length} things are back on Today',
              () async {
                for (final i in resumed) {
                  await c.pause(i);
                }
              },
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
    final c = TendScope.of(context);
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
            180,
          ),
          children: [
            Text(dateLine(c.today), style: t.subhead),
            const SizedBox(height: Space.x8),
            Semantics(
              header: true,
              child: Text(
                'What do you want to keep up with?',
                style: t.largeTitle,
              ),
            ),
            const SizedBox(height: Space.x8),
            Text(
              'Tap a few to start. Tend works out what is due each day, so '
              'you only tap when it is done.',
              style: t.body.copyWith(color: colors.inkSecondary),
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
    final t = context.type;
    final hue = ItemPalette.of(preset.colour);
    final def = preset.definition(today);
    final fill = reduceMotion(context) ? Duration.zero : Fade.fill;
    return Pressable(
      onTap: onTap,
      pressedScale: Fade.pressScale,
      haptic: true,
      semanticLabel: preset.name,
      child: Semantics(
        selected: picked,
        child: AnimatedContainer(
          duration: fill,
          constraints: const BoxConstraints(minHeight: 96),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: picked ? hue : c.card,
            borderRadius: Corner.radius(Corner.lg),
          ),
          child: ExcludeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconSquare(
                      iconKey: preset.icon,
                      colourKey: preset.colour,
                      size: 32,
                      filled: picked,
                    ),
                    picked
                        ? TickMark(done: true, colour: hue)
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
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  preset.name,
                  style: t.callout.copyWith(color: picked ? c.card : c.ink),
                ),
                const SizedBox(height: 2),
                Text(
                  scheduleSentence(def.schedule),
                  style: t.subhead.copyWith(
                    color: picked ? c.card.withValues(alpha: 0.9) : null,
                  ),
                ),
              ],
            ),
          ),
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
  final isCount = countsEachTap(view, slot: slot);
  final action = await showTendSheet<String>(
    context,
    builder: (ctx) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetHeader(
          title: item.name,
          subtitle: [
            scheduleSentence(view.version.schedule),
            if (slot != null) slotLabel(slot),
          ].join(' · '),
          iconKey: item.icon,
          colourKey: item.colour,
        ),
        if (isCount) ...[
          const SizedBox(height: Space.x16),
          AmountCard(view: view, slot: slot),
        ],
        const SizedBox(height: Space.x8),
        SheetRow(
          key: const ValueKey('action-skip'),
          icon: UiIcon.skip,
          label: 'Skip today',
          subtitle: 'It will not count against you',
          onTap: () => Navigator.pop(ctx, 'skip'),
        ),
        SheetRow(
          key: const ValueKey('action-earlier'),
          icon: UiIcon.calendar,
          label: 'I did it on another day',
          subtitle: 'Log a past day',
          onTap: () => Navigator.pop(ctx, 'earlier'),
        ),
        SheetRow(
          key: const ValueKey('action-pause'),
          icon: UiIcon.pause,
          label: 'Pause',
          subtitle: 'Away, ill, or taking a break',
          onTap: () => Navigator.pop(ctx, 'pause'),
        ),
        SheetRow(
          key: const ValueKey('action-edit'),
          icon: UiIcon.edit,
          label: 'Edit',
          subtitle: 'Name, schedule, options',
          onTap: () => Navigator.pop(ctx, 'edit'),
        ),
        SheetRow(
          key: const ValueKey('action-open'),
          icon: UiIcon.open,
          label: 'Open',
          subtitle: 'History and streak',
          last: true,
          onTap: () => Navigator.pop(ctx, 'open'),
        ),
      ],
    ),
  );
  if (action == null || !context.mounted) return;
  switch (action) {
    case 'skip':
      await skipWithUndo(context, view);
    case 'earlier':
      await logEarlier(context, view);
    case 'edit':
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => AddItemScreen(existing: item),
          fullscreenDialog: true,
        ),
      );
    case 'pause':
      await pauseFlow(context, item);
    case 'open':
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ItemDetailScreen(itemId: item.id),
        ),
      );
  }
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

  String _n(num v) => v == v.roundToDouble() ? '${v.round()}' : '$v';

  Future<void> _save() async {
    if (_add <= 0) return;
    final c = TendScope.of(context);
    final view = widget.view;
    final amount = _add;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final entry = await c.markDone(view, slot: widget.slot, amount: amount);
    navigator.pop();
    if (entry == null) return;
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        content: Text('Added ${_n(amount)} ${unitOf(view)}'),
        duration: const Duration(seconds: 5),
        action: SnackBarAction(label: 'Undo', onPressed: () => c.undo(entry)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final t = context.type;
    final unit = unitOf(widget.view);
    final total = _done + _add;
    final target = _target;
    final hue = ItemPalette.of(widget.view.item.colour);
    final toFill = target - _done;
    final tooMany = _add > maxAmount;
    return TendCard(
      color: colors.field,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CountStepper(
            value: _n(total),
            unitLine: target > 0
                ? 'of ${_n(target)} $unit today'
                : '$unit today',
            onMinus: _add > 0 ? () => setState(() => _add -= 1) : null,
            onPlus: () => setState(() => _add += 1),
          ),
          if (target > 0) ...[
            const SizedBox(height: 14),
            ProgressBar(
              value: total / target,
              color: hue,
              trackColor: colors.hairline,
              height: 6,
            ),
          ],
          const SizedBox(height: 14),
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
              if (toFill > 0)
                Expanded(
                  child: TendChip(
                    label: 'Fill to ${_n(target)}',
                    onCard: false,
                    onTap: () => setState(() => _add = toFill),
                  ),
                ),
            ],
          ),
          if (tooMany) ...[
            const SizedBox(height: Space.x8),
            Text(
              'That is more than $maxAmount. Check the number?',
              style: t.subhead
                  .weight(FontWeight.w700)
                  .copyWith(color: colors.warning),
            ),
          ],
          const SizedBox(height: 14),
          TendButton(
            key: const ValueKey('amount-save'),
            tone: TendButtonTone.ink,
            label: _add <= 0 ? 'Save' : 'Add ${_n(_add)} $unit',
            onPressed: _add <= 0 || tooMany ? null : _save,
          ),
        ],
      ),
    );
  }
}
