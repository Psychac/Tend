import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import 'add_item_screen.dart';
import 'feedback.dart';
import 'item_detail_screen.dart';
import 'scope.dart';
import 'theme.dart';

const _groupTitles = {
  TodayGroup.overdue: 'Needs attention',
  TodayGroup.morning: 'Morning',
  TodayGroup.afternoon: 'Afternoon',
  TodayGroup.evening: 'Evening',
  TodayGroup.anytime: 'Anytime',
};

class TodayScreen extends StatelessWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final active = c.items.where((i) => i.archivedAt == null).toList();
    if (active.isEmpty) return const _FirstRun();

    final entries = c.todayEntries;
    if (entries.isEmpty) return const _AllDone();

    final children = <Widget>[];
    TodayGroup? last;
    for (final e in entries) {
      if (e.group != last) {
        last = e.group;
        children.add(_SectionHeader(_groupTitles[e.group]!));
      }
      children.add(_TodayRow(state: e.state));
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: 96),
      children: [
        const _Heading('Today'),
        ...children,
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
    child: Text(text, style: Theme.of(context).textTheme.headlineMedium),
  );
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 20, 20, 4),
    child: Text(
      text,
      style: Theme.of(context).textTheme.labelLarge?.copyWith(
        color: Theme.of(context).colorScheme.primary,
      ),
    ),
  );
}

class _TodayRow extends StatelessWidget {
  const _TodayRow({required this.state});
  final ItemState state;

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final item = state.item;
    final isCount = item.measure is CountMeasure;
    return ListTile(
      key: ValueKey('today-${item.id}'),
      leading: IconButton.filledTonal(
        tooltip: isCount ? 'Add one' : 'Done',
        icon: Icon(isCount ? Icons.add : Icons.check),
        onPressed: () => doneWithUndo(context, state),
      ),
      title: Text(item.name),
      subtitle: Text(statusLine(state)),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => ItemDetailScreen(itemId: item.id)),
      ),
      onLongPress: isCount ? () => _enterAmount(context, state) : null,
      trailing: PopupMenuButton<String>(
        tooltip: 'More',
        onSelected: (v) {
          switch (v) {
            case 'skip':
              skipWithUndo(context, state);
            case 'pause':
              c.pause(item);
              showUndo(context, 'Paused ${item.name}', () => c.resume(item));
            case 'open':
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ItemDetailScreen(itemId: item.id),
                ),
              );
          }
        },
        itemBuilder: (_) => const [
          PopupMenuItem(value: 'skip', child: Text('Skip this time')),
          PopupMenuItem(value: 'pause', child: Text('Pause')),
          PopupMenuItem(value: 'open', child: Text('Open')),
        ],
      ),
    );
  }

  Future<void> _enterAmount(BuildContext context, ItemState s) async {
    final c = TendScope.of(context);
    final controller = TextEditingController();
    final unit = (s.item.measure as CountMeasure).unit;
    final amount = await showDialog<num>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('How many $unit?'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          onSubmitted: (v) => Navigator.pop(ctx, num.tryParse(v)),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx, num.tryParse(controller.text)),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    if (amount == null || amount <= 0) return;
    final fact = await c.markDone(s, amount: amount);
    if (fact == null || !context.mounted) return;
    showUndo(context, 'Added $amount $unit', () => c.undo(fact));
  }
}

class _AllDone extends StatelessWidget {
  const _AllDone();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: pagePadding,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.spa_outlined, size: 72, color: scheme.primary),
            const SizedBox(height: 16),
            Text('All done for today', style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 8),
            Text(
              'Nothing else needs you. Enjoy the rest of your day.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ],
        ),
      ),
    );
  }
}

/// Empty first run: teach with presets, not a blank list.
class _FirstRun extends StatelessWidget {
  const _FirstRun();

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final quick = presets.where(
      (p) => const {'water', 'gym', 'vacuum', 'car-service', 'bedsheets', 'walk'}.contains(p.id),
    );
    return ListView(
      padding: pagePadding,
      children: [
        const SizedBox(height: 16),
        Text('Tend remembers, so you don’t have to.',
            style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 12),
        Text(
          'Tap anything you do regularly. You can change it later.',
          style: Theme.of(context).textTheme.bodyLarge,
        ),
        const SizedBox(height: 24),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final p in quick)
              ActionChip(
                key: ValueKey('preset-${p.id}'),
                label: Text(p.name),
                onPressed: () => c.addFromPreset(p),
              ),
          ],
        ),
        const SizedBox(height: 24),
        OutlinedButton.icon(
          icon: const Icon(Icons.add),
          label: const Text('Add your own'),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const AddItemScreen()),
          ),
        ),
      ],
    );
  }
}
