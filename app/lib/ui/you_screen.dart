import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'import_screen.dart';
import 'scope.dart';
import 'settings_screen.dart';
import 'tokens.dart';
import 'widgets.dart';

class YouScreen extends StatelessWidget {
  const YouScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final t = context.type;
    final active = c.activeItems.length;
    return ListView(
      padding: const EdgeInsets.only(bottom: 120),
      children: [
        const ScreenHeader(title: 'You'),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            Space.margin,
            Space.x16,
            Space.margin,
            Space.x8,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              RollingText(
                '$active',
                style: t.numeral.copyWith(fontSize: 56, height: 1),
              ),
              const SizedBox(height: Space.x4),
              Text(
                active == 1
                    ? 'thing you’re keeping up with'
                    : 'things you’re keeping up with',
                style: t.subhead,
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.x24),
        // Until storage is read there is nothing true to export, and import
        // or settings would save over what is stored.
        if (c.canWrite) ...[
          ActionRow(
            key: const ValueKey('export'),
            icon: Icons.download_outlined,
            title: 'Export everything',
            subtitle: 'Saves all your items and history as a file',
            onTap: () async {
              final files = TendScope.filesOf(context);
              final messenger = ScaffoldMessenger.of(context);
              final name = 'tend-export-${c.today.toIso()}.json';
              String? message;
              try {
                if (await files.saveText(name, c.exportJson())) {
                  message = 'Saved $name';
                }
              } catch (_) {
                message = 'Couldn’t save the file. Try copying it instead.';
              }
              if (message == null) return;
              messenger.clearSnackBars();
              messenger.showSnackBar(SnackBar(content: Text(message)));
            },
          ),
          const Hairline(indent: Space.margin + 22 + Space.x16),
          ActionRow(
            key: const ValueKey('export-copy'),
            icon: Icons.copy_outlined,
            title: 'Copy export',
            subtitle: 'Puts the same data on the clipboard',
            onTap: () async {
              final messenger = ScaffoldMessenger.of(context);
              await Clipboard.setData(ClipboardData(text: c.exportJson()));
              messenger.clearSnackBars();
              messenger.showSnackBar(
                const SnackBar(content: Text('Copied to the clipboard')),
              );
            },
          ),
          const Hairline(indent: Space.margin + 22 + Space.x16),
          ActionRow(
            key: const ValueKey('import'),
            icon: Icons.upload_outlined,
            title: 'Import',
            subtitle: 'Add things from an export file; safe to do twice',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const ImportScreen()),
            ),
          ),
          const Hairline(indent: Space.margin + 22 + Space.x16),
          ActionRow(
            key: const ValueKey('settings'),
            icon: Icons.tune,
            title: 'Settings',
            subtitle: 'Week start, day start, reminders',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
            ),
          ),
          const Hairline(indent: Space.margin + 22 + Space.x16),
        ],
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Space.margin,
            vertical: Space.x12,
          ),
          child: Row(
            children: [
              Icon(Icons.info_outline, size: 22, color: context.colors.ink),
              const SizedBox(width: Space.x16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('About Tend', style: t.body),
                    Text(
                      'Remembers everything recurring, so you don’t have to.',
                      style: t.subhead,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
