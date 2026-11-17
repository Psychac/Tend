import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import 'add_item_screen.dart';
import 'feedback.dart';
import 'scope.dart';

class ItemDetailScreen extends StatelessWidget {
  const ItemDetailScreen({super.key, required this.itemId});
  final String itemId;

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final item = c.itemById(itemId);
    if (item == null || item.archivedAt != null) {
      return Scaffold(appBar: AppBar(), body: const Center(child: Text('Archived')));
    }
    final s = c.stateFor(item);
    final text = Theme.of(context).textTheme;
    final dates = nextDates(item, facts: c.facts, today: c.today, count: 5);
    final paused = c.isPaused(item);

    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            tooltip: 'Edit',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => AddItemScreen(existing: item)),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 48),
        children: [
          Text(item.name, style: text.headlineMedium),
          const SizedBox(height: 4),
          Text(scheduleSentence(item.schedule), style: text.titleMedium),
          const SizedBox(height: 4),
          Text(paused ? 'Paused' : statusLine(s), style: text.bodyLarge),
          const SizedBox(height: 24),
          if (isFrequent(item.schedule)) ...[
            Text('Last 4 weeks', style: text.labelLarge),
            const SizedBox(height: 8),
            _Grid(item: item),
            const SizedBox(height: 24),
          ],
          if (dates.isNotEmpty) ...[
            Text('Coming up', style: text.labelLarge),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [for (final d in dates) Chip(label: Text(formatDate(d, c.today)))],
            ),
            const SizedBox(height: 24),
          ],
          if (item.schedule is IntervalSchedule || item.schedule is PerPeriodSchedule) ...[
            Text(
              'Best streak ${s.streak.best}',
              style: text.bodyMedium,
            ),
            const SizedBox(height: 24),
          ],
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                onPressed: () {
                  if (paused) {
                    c.resume(item);
                  } else {
                    c.pause(item);
                    showUndo(context, 'Paused ${item.name}', () => c.resume(item));
                  }
                },
                child: Text(paused ? 'Resume' : 'Pause'),
              ),
              OutlinedButton(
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
                      action: SnackBarAction(label: 'Undo', onPressed: () => c.unarchive(item)),
                    ),
                  );
                },
                child: const Text('Archive'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Four weeks, Monday first, a dot per day. Filled means done that day.
class _Grid extends StatelessWidget {
  const _Grid({required this.item});
  final Item item;

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final today = c.today;
    final start = today.mondayOfWeek.addDays(-21);
    final done = c.doneDays(item, days: 35);
    return Column(
      children: [
        for (var w = 0; w < 4; w++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                for (var i = 0; i < 7; i++)
                  Builder(builder: (_) {
                    final day = start.addDays(w * 7 + i);
                    final future = day.isAfter(today);
                    final isDone = done.contains(day);
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Container(
                        key: ValueKey('grid-${day.toIso()}'),
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(6),
                          color: isDone
                              ? scheme.primary
                              : future
                              ? Colors.transparent
                              : scheme.surfaceContainerHighest,
                          border: future ? Border.all(color: scheme.outlineVariant) : null,
                        ),
                      ),
                    );
                  }),
              ],
            ),
          ),
      ],
    );
  }
}
