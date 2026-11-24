import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../state/controller.dart';
import 'scope.dart';

/// Shows a short message with Undo for about 5 seconds. Undo, never confirm.
void showUndo(BuildContext context, String message, Future<void> Function() undo) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.clearSnackBars();
  messenger.showSnackBar(
    SnackBar(
      content: Text(message),
      duration: const Duration(seconds: 5),
      action: SnackBarAction(label: 'Undo', onPressed: undo),
    ),
  );
}

/// One tap done. Count items add one. Shows the undo toast.
Future<void> doneWithUndo(
  BuildContext context,
  ItemView view, {
  String? slot,
}) async {
  final c = TendScope.of(context);
  final entry = await c.markDone(view, slot: slot);
  if (entry == null || !context.mounted) return;
  showUndo(context, _doneMessage(c, view), () => c.undo(entry));
}

String _doneMessage(TendController c, ItemView view) {
  final after = c.viewFor(view.item);
  if (after.isDue) return '${view.item.name}: ${statusLine(after)}';
  return 'Done: ${view.item.name}';
}

Future<void> skipWithUndo(BuildContext context, ItemView view) async {
  final c = TendScope.of(context);
  final entry = await c.skip(view);
  if (entry == null || !context.mounted) return;
  showUndo(context, 'Skipped ${view.item.name}', () => c.undo(entry));
}
