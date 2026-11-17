import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import 'add_item_screen.dart';
import 'feedback.dart';
import 'scope.dart';
import 'tokens.dart';
import 'widgets.dart';

class ItemDetailScreen extends StatelessWidget {
  const ItemDetailScreen({super.key, required this.itemId});
  final String itemId;

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final item = c.itemById(itemId);
    if (item == null || item.archivedAt != null) {
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyState(
          icon: Icons.inventory_2_outlined,
          title: 'Archived',
          body: 'This one is out of your way. You can bring it back from the undo message.',
        ),
      );
    }
    final s = c.stateFor(item);
    final t = context.type;
    final dates = nextDates(item, facts: c.facts, today: c.today, count: 5);
    final paused = c.isPaused(item);

    return Scaffold(
      appBar: AppBar(
        actions: [
          TendIconButton(
            icon: Icons.edit_outlined,
            label: 'Edit',
            color: context.colors.ink,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => AddItemScreen(existing: item),
                fullscreenDialog: true,
              ),
            ),
          ),
          const SizedBox(width: Space.x8),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          Space.margin,
          Space.x8,
          Space.margin,
          Space.x48,
        ),
        children: [
          Semantics(header: true, child: Text(item.name, style: t.largeTitle)),
          const SizedBox(height: Space.x8),
          Text(
            [
              scheduleSentence(item.schedule),
              if (item.activeSlots.isNotEmpty)
                slotsSentence(item.activeSlots).toLowerCase(),
            ].join(', '),
            style: t.callout,
          ),
          const SizedBox(height: Space.x4),
          Text(paused ? 'Paused' : statusLine(s), style: t.subhead),
          if (item.schedule is IntervalSchedule ||
              item.schedule is PerPeriodSchedule) ...[
            const SizedBox(height: Space.x32),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                RollingText(
                  '${s.streak.best}',
                  style: t.numeral.copyWith(fontSize: 40, height: 1),
                ),
                const SizedBox(width: Space.x8),
                Text('best streak', style: t.subhead),
              ],
            ),
          ],
          if (isFrequent(item.schedule)) ...[
            const SectionLabel('Last 4 weeks'),
            const SizedBox(height: Space.x12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.margin),
              child: _Grid(item: item),
            ),
          ],
          if (dates.isNotEmpty) ...[
            const SectionLabel('Coming up'),
            for (var i = 0; i < dates.length; i++) ...[
              if (i > 0) const Hairline(),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: Space.margin,
                  vertical: Space.x12,
                ),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    formatDate(dates[i], c.today),
                    style: i == 0
                        ? t.headline
                        : t.body.copyWith(color: context.colors.inkSecondary),
                  ),
                ),
              ),
            ],
          ],
          const SizedBox(height: Space.x40),
          Row(
            children: [
              Expanded(
                child: TendButton(
                  label: paused ? 'Resume' : 'Pause',
                  tone: TendButtonTone.quiet,
                  onPressed: () {
                    if (paused) {
                      c.resume(item);
                    } else {
                      c.pause(item);
                      showUndo(
                        context,
                        'Paused ${item.name}',
                        () => c.resume(item),
                      );
                    }
                  },
                ),
              ),
              const SizedBox(width: Space.x12),
              Expanded(
                child: TendButton(
                  label: 'Archive',
                  tone: TendButtonTone.quiet,
                  onPressed: () async {
                    final messenger = ScaffoldMessenger.of(context);
                    final nav = Navigator.of(context);
                    await c.archive(item);
                    nav.pop();
                    messenger.clearSnackBars();
                    messenger.showSnackBar(
                      SnackBar(
                        content: Text('Archived ${item.name}'),
                        duration: const Duration(seconds: 5),
                        action: SnackBarAction(
                          label: 'Undo',
                          onPressed: () => c.unarchive(item),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Four weeks, Monday first, a squircle per day. Filled means done that day.
class _Grid extends StatelessWidget {
  const _Grid({required this.item});
  final Item item;

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final colors = context.colors;
    final today = c.today;
    final start = today.mondayOfWeek.addDays(-21);
    final done = c.doneDays(item, days: 35);
    const labels = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (final l in labels)
              SizedBox(
                width: 32,
                child: Text(
                  l,
                  textAlign: TextAlign.center,
                  style: context.type.caption,
                ),
              ),
          ],
        ),
        const SizedBox(height: Space.x8),
        for (var w = 0; w < 4; w++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.x4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (var i = 0; i < 7; i++)
                  Builder(
                    builder: (_) {
                      final day = start.addDays(w * 7 + i);
                      final future = day.isAfter(today);
                      final isDone = done.contains(day);
                      return Semantics(
                        label: isDone ? 'Done ${formatDate(day, today)}' : null,
                        child: Container(
                          key: ValueKey('grid-${day.toIso()}'),
                          width: 32,
                          height: 32,
                          decoration: ShapeDecoration(
                            shape: Corner.shape(
                              Corner.sm,
                              side: future
                                  ? BorderSide(color: colors.hairline)
                                  : BorderSide.none,
                            ),
                            color: isDone
                                ? colors.accent
                                : future
                                ? Colors.transparent
                                : colors.surface,
                          ),
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
