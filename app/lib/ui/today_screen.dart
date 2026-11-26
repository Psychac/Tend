import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import 'add_item_screen.dart';
import 'counting.dart';
import 'feedback.dart';
import 'item_detail_screen.dart';
import 'scope.dart';
import 'theme.dart';
import 'tokens.dart';
import 'widgets.dart';

const _groupTitles = {
  TodayGroup.overdue: 'Needs attention',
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
const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String _dateLine(LocalDate d) =>
    '${_weekdays[d.weekday0]} ${d.day} ${_months[d.month - 1]}';

class TodayScreen extends StatelessWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    if (!c.loaded) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ScreenHeader(eyebrow: _dateLine(c.today), title: 'Today'),
          const SizedBox(height: Space.x16),
          const TodaySkeleton(),
        ],
      );
    }
    if (c.loadFailed) {
      // Not first run: the data is there but could not be read, and the
      // preset chips must not offer a write that would replace it.
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ScreenHeader(eyebrow: _dateLine(c.today), title: 'Today'),
          const Expanded(
            child: EmptyState(
              icon: Icons.error_outline,
              title: 'Couldn’t read your things',
              body: 'Your saved data is still there and hasn’t been changed. Try again from the message above.',
            ),
          ),
        ],
      );
    }
    final active = c.activeItems;
    if (active.isEmpty) return const _FirstRun();
    final paused = c.pausedItems;
    final pausedLine = paused.isEmpty
        ? null
        : '${paused.length} paused: ${paused.map((i) => i.name).join(', ')}';

    final entries = c.todayRows;
    final eyebrow = _dateLine(c.today);
    if (entries.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ScreenHeader(eyebrow: eyebrow, title: 'Today'),
          Expanded(
            child: EmptyState(
              icon: Icons.eco_outlined,
              title: 'All done for today',
              body: pausedLine == null
                  ? 'Nothing else needs you. Enjoy the rest of your day.'
                  : 'Nothing else needs you. $pausedLine.',
            ),
          ),
        ],
      );
    }

    final children = <Widget>[];
    TodayGroup? last;
    for (final e in entries) {
      final first = e.group != last;
      if (first) {
        last = e.group;
        children.add(
          SectionLabel(
            _groupTitles[e.group]!,
            top: children.isEmpty ? Space.x16 : Space.x32,
          ),
        );
      }
      children.add(
        _TodayRow(
          key: ValueKey('row-${e.view.item.id}-${e.slot ?? ''}'),
          row: e,
          showHairline: !first,
        ),
      );
    }
    final left = entries.length;
    return ListView(
      padding: const EdgeInsets.only(bottom: 120),
      children: [
        ScreenHeader(
          eyebrow: eyebrow,
          title: 'Today',
          count: left,
          countUnit: left == 1 ? 'thing left' : 'things left',
        ),
        ...children,
        if (pausedLine != null)
          Padding(
            key: const ValueKey('paused-line'),
            padding: const EdgeInsets.fromLTRB(
              Space.margin,
              Space.x32,
              Space.margin,
              0,
            ),
            child: Text(pausedLine, style: context.type.subhead),
          ),
      ],
    );
  }
}

class _TodayRow extends StatelessWidget {
  const _TodayRow({super.key, required this.row, required this.showHairline});
  final TodayRow row;
  final bool showHairline;

  ItemView get view => row.view;

  void _open(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ItemDetailScreen(itemId: view.item.id),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final item = view.item;
    final isCount = countsEachTap(view, slot: row.slot);
    final colors = context.colors;
    Widget swipeBackground(
      Alignment align,
      IconData icon,
      Color bg,
      Color fg,
    ) => Container(
      color: bg,
      alignment: align,
      padding: const EdgeInsets.symmetric(horizontal: Space.x24),
      child: Icon(icon, color: fg),
    );
    // Swipe right to finish, left to skip. The row never leaves on its own: the
    // action changes the data, and the list reacts. Release springs back first.
    return Dismissible(
      key: ValueKey('today-${item.id}${row.slot == null ? '' : '-${row.slot}'}'),
      dismissThresholds: const {DismissDirection.horizontal: 0.35},
      background: swipeBackground(
        Alignment.centerLeft,
        isCount ? Icons.add : Icons.check,
        colors.accentTint,
        colors.accent,
      ),
      secondaryBackground: swipeBackground(
        Alignment.centerRight,
        Icons.redo,
        colors.surface,
        colors.inkSecondary,
      ),
      onUpdate: (d) {
        if (d.reached && !d.previousReached) HapticFeedback.mediumImpact();
      },
      confirmDismiss: (dir) async {
        if (dir == DismissDirection.startToEnd) {
          await doneWithUndo(context, view, slot: row.slot);
        } else {
          await skipWithUndo(context, view);
        }
        return false;
      },
      child: Semantics(
        customSemanticsActions: {
          CustomSemanticsAction(label: isCount ? 'Add one' : 'Mark done'): () =>
              doneWithUndo(context, view, slot: row.slot),
          const CustomSemanticsAction(label: 'Skip this time'): () =>
              skipWithUndo(context, view),
        },
        child: _rowBody(context, t, item, isCount),
      ),
    );
  }

  Widget _rowBody(BuildContext context, TendType t, Item item, bool isCount) {
    return Column(
      children: [
        if (showHairline)
          const Hairline(indent: Space.margin + Space.hit + Space.x8),
        Pressable(
          onTap: () => _open(context),
          onLongPress: () => _showActions(context, row),
          pressedScale: 1,
          dim: 0.5,
          minSize: 64,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              Space.x8 + Space.x4,
              Space.x8,
              Space.x4,
              Space.x8,
            ),
            child: Row(
              children: [
                CheckButton(
                  label: isCount ? 'Add one' : 'Done',
                  count: isCount,
                  onDone: () => doneWithUndo(context, view, slot: row.slot),
                ),
                const SizedBox(width: Space.x8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.name,
                        style: t.headline,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: Space.x2),
                      Text(
                        statusLine(view, slot: row.slot),
                        style: t.subhead,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                TendIconButton(
                  icon: Icons.more_horiz,
                  label: 'More',
                  color: context.colors.inkTertiary,
                  onTap: () => _showActions(context, row),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// The long-press and "more" menu: skip, pause, open, amount for counts.
Future<void> _showActions(BuildContext context, TodayRow row) async {
  final view = row.view;
  final item = view.item;
  final isCount = countsEachTap(view, slot: row.slot);
  final action = await showModalBottomSheet<String>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.only(bottom: Space.x8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Space.margin,
                Space.x4,
                Space.margin,
                Space.x8,
              ),
              child: Text(item.name, style: ctx.type.title2),
            ),
            if (isCount)
              ActionRow(
                icon: Icons.edit_outlined,
                title: 'Enter an amount',
                onTap: () => Navigator.pop(ctx, 'amount'),
              ),
            ActionRow(
              icon: Icons.redo,
              title: 'Skip this time',
              onTap: () => Navigator.pop(ctx, 'skip'),
            ),
            ActionRow(
              key: const ValueKey('action-earlier'),
              icon: Icons.history,
              title: 'I did it on another day',
              onTap: () => Navigator.pop(ctx, 'earlier'),
            ),
            ActionRow(
              icon: Icons.pause_outlined,
              title: 'Pause',
              onTap: () => Navigator.pop(ctx, 'pause'),
            ),
            ActionRow(
              key: const ValueKey('action-edit'),
              icon: Icons.edit_outlined,
              title: 'Edit',
              onTap: () => Navigator.pop(ctx, 'edit'),
            ),
            ActionRow(
              icon: Icons.open_in_new,
              title: 'Open',
              onTap: () => Navigator.pop(ctx, 'open'),
            ),
          ],
        ),
      ),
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
    case 'amount':
      await _enterAmount(context, row);
  }
}

Future<void> _enterAmount(BuildContext context, TodayRow row) async {
  final c = TendScope.of(context);
  final unit = unitOf(row.view);
  final amount = await askAmount(context, unit);
  if (amount == null || amount <= 0) return;
  final entry = await c.markDone(row.view, slot: row.slot, amount: amount);
  if (entry == null || !context.mounted) return;
  showUndo(context, 'Added $amount $unit', () => c.undo(entry));
}

/// Empty first run: teach with presets, not a blank list.
class _FirstRun extends StatelessWidget {
  const _FirstRun();

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final t = context.type;
    final quick = presets.where(
      (p) => const {
        'water',
        'gym',
        'vacuum',
        'car-service',
        'bedsheets',
        'walk',
      }.contains(p.id),
    );
    return ListView(
      padding: pagePadding,
      children: [
        const SizedBox(height: Space.x48),
        Text('Tend remembers, so you don’t have to.', style: t.largeTitle),
        const SizedBox(height: Space.x12),
        Text(
          'Tap anything you do regularly. You can change it later.',
          style: t.subhead.copyWith(fontSize: 16),
        ),
        const SizedBox(height: Space.x32),
        Wrap(
          spacing: Space.x8,
          runSpacing: Space.x4,
          children: [
            for (final p in quick)
              TendChip(
                key: ValueKey('preset-${p.id}'),
                label: p.name,
                onTap: () => c.addFromPreset(p),
              ),
          ],
        ),
        const SizedBox(height: Space.x32),
        TendButton(
          label: 'Add your own',
          icon: Icons.add,
          tone: TendButtonTone.secondary,
          expand: false,
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const AddItemScreen(),
              fullscreenDialog: true,
            ),
          ),
        ),
      ],
    );
  }
}
