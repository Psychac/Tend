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
Future<void> doneWithUndo(BuildContext context, ItemState s) async {
  final c = TendScope.of(context);
  final fact = s.item.schedule is NoSchedule ? await c.logNow(s.item) : await c.markDone(s);
  if (fact == null || !context.mounted) return;
  showUndo(context, _doneMessage(c, s), () => c.undo(fact));
}

String _doneMessage(TendController c, ItemState s) {
  final after = c.stateFor(s.item);
  if (after.isDue) return '${s.item.name}: ${_progress(after)}';
  return 'Done: ${s.item.name}';
}

String _progress(ItemState s) => statusLine(s);

Future<void> skipWithUndo(BuildContext context, ItemState s) async {
  final c = TendScope.of(context);
  final fact = await c.skip(s);
  if (fact == null || !context.mounted) return;
  showUndo(context, 'Skipped ${s.item.name}', () => c.undo(fact));
}
