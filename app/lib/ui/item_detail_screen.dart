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
    if (item == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyState(
          icon: Icons.inventory_2_outlined,
          title: 'Not found',
          body: 'This one is no longer here.',
        ),
      );
    }
    if (isArchived(item.events)) {
      // L1: archived, with its history kept; Restore brings it back (N5).
      return Scaffold(
        appBar: AppBar(),
        body: EmptyState(
          icon: Icons.inventory_2_outlined,
          title: 'Archived',
          body: 'This one is out of your way, with its history kept.',
          action: TendButton(
            key: const ValueKey('restore'),
            label: 'Restore',
            expand: false,
            onPressed: () => c.unarchive(item),
          ),
        ),
      );
    }
    final v = c.viewFor(item);
    final slots = v.version.schedule.slots;
    final t = context.type;
    final dates = c.nextDatesOf(v);
    final cover = c.coveringPause(item);
    final paused = cover != null;
    final canResume = cover != null && cover.itemId == item.id;

    return Scaffold(
      appBar: AppBar(
        actions: [
          TendIconButton(
            key: const ValueKey('export-item'),
            icon: Icons.download_outlined,
            label: 'Export',
            color: context.colors.ink,
            onTap: () async {
              final files = TendScope.filesOf(context);
              final messenger = ScaffoldMessenger.of(context);
              final slug = item.name
                  .toLowerCase()
                  .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
                  .replaceAll(RegExp(r'^-|-$'), '');
              final name =
                  'tend-${slug.isEmpty ? 'item' : slug}-${c.today.toIso()}.json';
              String? message;
              try {
                if (await files.saveText(name, c.exportItemJson(item))) {
                  message = 'Saved $name';
                }
              } catch (_) {
                message = 'Couldn’t save the file.';
              }
              if (message == null) return;
              messenger.clearSnackBars();
              messenger.showSnackBar(SnackBar(content: Text(message)));
            },
          ),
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
              versionSentence(v.version),
              if (slots.isNotEmpty) slotsSentence(slots).toLowerCase(),
            ].join(', '),
            style: t.callout,
          ),
          const SizedBox(height: Space.x4),
          Text(
            paused
                ? (cover.to == null
                      ? 'Paused'
                      : 'Paused until ${formatDate(cover.to!, c.today)}')
                : statusLine(v),
            style: t.subhead,
          ),
          // FP3: kept and counted in history, but no longer on the schedule.
          if (v.unmatchedLogs > 0) ...[
            const SizedBox(height: Space.x8),
            Text(
              v.unmatchedLogs == 1
                  ? '1 time you logged is for a day no longer on the schedule, so it doesn’t count.'
                  : '${v.unmatchedLogs} times you logged are for days no longer on the schedule, so they don’t count.',
              key: const ValueKey('unmatched-logs'),
              style: t.footnote,
            ),
          ],
          if (v.info.trackStreak) ...[
            const SizedBox(height: Space.x32),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                RollingText(
                  '${v.streak.best}',
                  style: t.numeral.copyWith(fontSize: 40, height: 1),
                ),
                const SizedBox(width: Space.x8),
                Text('best streak', style: t.subhead),
              ],
            ),
          ],
          if (v.info.trackStreak) ...[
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
          TendButton(
            key: const ValueKey('log-earlier'),
            label: 'I did it on another day',
            tone: TendButtonTone.secondary,
            onPressed: () => logEarlier(context, v),
          ),
          const SizedBox(height: Space.x12),
          Row(
            children: [
              if (!paused || canResume)
                Expanded(
                  child: TendButton(
                    key: const ValueKey('pause-button'),
                    label: canResume ? 'Resume' : 'Pause',
                    tone: TendButtonTone.quiet,
                    onPressed: () {
                      if (canResume) {
                        c.resume(item);
                      } else {
                        pauseFlow(context, item);
                      }
                    },
                  ),
                ),
              if (!paused || canResume) const SizedBox(width: Space.x12),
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

/// Four weeks starting on the week-start setting (N4), a squircle per day.
/// Filled means done that day.
class _Grid extends StatelessWidget {
  const _Grid({required this.item});
  final Item item;

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final colors = context.colors;
    final today = c.today;
    final weekStart = c.settings.weekStart;
    final start = weekStartOf(today, weekStart).addDays(-21);
    final done = c.doneDays(item, days: 35);
    const letters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    final labels = [
      for (var i = 0; i < 7; i++) letters[(weekStart - 1 + i) % 7],
    ];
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
