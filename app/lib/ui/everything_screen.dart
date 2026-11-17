import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import 'item_detail_screen.dart';
import 'scope.dart';

class EverythingScreen extends StatefulWidget {
  const EverythingScreen({super.key});

  @override
  State<EverythingScreen> createState() => _EverythingScreenState();
}

class _EverythingScreenState extends State<EverythingScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final q = _query.trim().toLowerCase();
    final states = c.everything
        .where((s) => q.isEmpty || s.item.name.toLowerCase().contains(q))
        .toList();

    return ListView(
      padding: const EdgeInsets.only(bottom: 96),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
          child: Text('Everything', style: Theme.of(context).textTheme.headlineMedium),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          child: SearchBar(
            hintText: 'Search',
            leading: const Icon(Icons.search),
            onChanged: (v) => setState(() => _query = v),
          ),
        ),
        if (states.isEmpty)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: Text('Nothing here yet. Tap + to add something.')),
          ),
        for (final s in states)
          ListTile(
            key: ValueKey('every-${s.item.id}'),
            title: Text(s.item.name),
            subtitle: Text(
              c.isPaused(s.item)
                  ? 'Paused · ${scheduleSentence(s.item.schedule)}'
                  : '${scheduleSentence(s.item.schedule)} · ${statusLine(s)}',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => ItemDetailScreen(itemId: s.item.id),
              ),
            ),
          ),
      ],
    );
  }
}
