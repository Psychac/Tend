import 'package:flutter/widgets.dart';

/// Closes the screen [context] is on, and only that one, however long the
/// work before it took. Take it before the work: by the end the person may
/// have closed the screen (then nothing happens) or opened another over it
/// (then that one stays).
void Function([Object? result]) closerOf(BuildContext context) {
  final nav = Navigator.of(context);
  final route = ModalRoute.of(context);
  return ([result]) {
    if (route == null || !route.isActive) return;
    if (route.isCurrent) {
      nav.pop(result);
    } else {
      nav.removeRoute(route);
    }
  };
}
