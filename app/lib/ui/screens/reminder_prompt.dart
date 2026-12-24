import 'package:material_ui/material_ui.dart';

import '../kit/kit.dart';
import '../kit/primitives.dart';
import '../kit/tokens.dart';

/// Before Android asks to allow notifications, one plain sentence on why
/// (UX spec 4). Returns whether the person wants to go on to Android's own
/// question.
Future<bool> explainReminders(BuildContext context) async {
  final go = await showTendSheet<bool>(
    context,
    builder: (context) {
      final t = context.type;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text('Let Tend remind you?', style: t.title3),
          ),
          const SizedBox(height: Space.x8),
          Text(
            'At the times you pick, Tend sends a reminder with a Done '
            'button, so you can tick it off without opening the app. '
            'Android asks next.',
            style: t.body,
          ),
          const SizedBox(height: Space.x24),
          TendButton(
            key: const ValueKey('allow-reminders'),
            label: 'Allow reminders',
            onPressed: () => Navigator.of(context).pop(true),
          ),
          const SizedBox(height: Space.x8),
          TendButton(
            key: const ValueKey('not-now'),
            label: 'Not now',
            tone: TendButtonTone.quiet,
            onPressed: () => Navigator.of(context).pop(false),
          ),
        ],
      );
    },
  );
  return go ?? false;
}
