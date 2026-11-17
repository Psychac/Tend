import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'scope.dart';

class YouScreen extends StatelessWidget {
  const YouScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final text = Theme.of(context).textTheme;
    final active = c.items.where((i) => i.archivedAt == null).length;
    return ListView(
      padding: const EdgeInsets.only(bottom: 96),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
          child: Text('You', style: text.headlineMedium),
        ),
        ListTile(
          title: const Text('Keeping track of'),
          subtitle: Text(active == 1 ? '1 thing' : '$active things'),
        ),
        ListTile(
          key: const ValueKey('export'),
          leading: const Icon(Icons.download_outlined),
          title: const Text('Export everything'),
          subtitle: const Text('Copies all your items and history as JSON'),
          onTap: () async {
            final messenger = ScaffoldMessenger.of(context);
            await Clipboard.setData(ClipboardData(text: c.exportJson()));
            messenger.showSnackBar(const SnackBar(content: Text('Copied to the clipboard')));
          },
        ),
        const ListTile(
          leading: Icon(Icons.info_outline),
          title: Text('About Tend'),
          subtitle: Text('Remembers everything recurring, so you don’t have to.'),
        ),
      ],
    );
  }
}
