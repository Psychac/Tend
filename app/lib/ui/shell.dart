import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../social/app_social.dart';
import 'add_item_screen.dart';
import 'everything_screen.dart';
import 'kit.dart';
import 'people/people_tab.dart';
import 'scope.dart';
import 'today_screen.dart';
import 'tokens.dart';
import 'widgets.dart';
import 'you_screen.dart';

/// Bottom tabs: Today, Everything, People, You (People only when the app
/// has a social model). The add button floats on Today and Everything.
class Shell extends StatefulWidget {
  const Shell({super.key});

  /// Moves to tab [index] (0 Today, 1 Everything) from a screen inside the
  /// shell.
  static void selectTab(BuildContext context, int index) =>
      context.findAncestorStateOfType<_ShellState>()?._select(index);

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _index = 0;

  // One scroll controller per tab, so tapping the active tab can scroll to top.
  final _scrolls = List.generate(4, (_) => ScrollController());

  @override
  void dispose() {
    for (final s in _scrolls) {
      s.dispose();
    }
    super.dispose();
  }

  void _select(int i) {
    if (i == _index) {
      final s = _scrolls[i];
      if (s.hasClients && s.offset > 0) {
        HapticFeedback.selectionClick();
        if (reduceMotion(context)) {
          s.jumpTo(0);
        } else {
          s.animateTo(
            0,
            duration: const Duration(milliseconds: 450),
            curve: Curves.easeOutCubic,
          );
        }
      }
      return;
    }
    HapticFeedback.selectionClick();
    setState(() => _index = i);
  }

  @override
  Widget build(BuildContext context) {
    final controller = TendScope.of(context);
    final social = SocialScope.maybeOf(context);
    final tabs = <Widget>[
      const TodayScreen(),
      const EverythingScreen(),
      if (social != null) const PeopleTab(),
      const YouScreen(),
    ];
    final index = _index.clamp(0, tabs.length - 1);
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            if (controller.loadFailed)
              StatusBanner(
                message:
                    'Couldn’t read your saved data. Nothing has been changed.',
                actionLabel: 'Try again',
                onAction: controller.load,
              ),
            if (controller.saveFailed)
              StatusBanner(
                message: 'Couldn’t save your last change.',
                actionLabel: 'Try again',
                onAction: controller.retrySave,
              ),
            Expanded(
              // Tab switches are instant content swaps with a short crossfade.
              child: AnimatedSwitcher(
                duration: reduceMotion(context) ? Fade.standard : Fade.exit,
                switchInCurve: Fade.curve,
                switchOutCurve: Fade.curveExit,
                child: PrimaryScrollController(
                  key: ValueKey(index),
                  controller: _scrolls[index],
                  child: tabs[index],
                ),
              ),
            ),
          ],
        ),
      ),
      // No adding until storage is read: a save replaces what is stored.
      floatingActionButton: index >= 2 || !controller.canWrite
          ? null
          : AddButton(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const AddItemScreen(),
                  fullscreenDialog: true,
                ),
              ),
            ),
      floatingActionButtonLocation: const AddButtonLocation(),
      bottomNavigationBar: TendTabBar(
        tabs: [
          const TabSpec('Today', UiIcon.today),
          const TabSpec('Everything', UiIcon.everything),
          if (social != null)
            TabSpec('People', UiIcon.people, dot: social.hasNew && index != 2),
          const TabSpec('You', UiIcon.you),
        ],
        index: index,
        onSelect: _select,
      ),
    );
  }
}
