import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../social/app_social.dart';
import 'kit/kit.dart';
import 'kit/primitives.dart';
import 'kit/tokens.dart';
import 'scope.dart';
import 'screens/add_item_screen.dart';
import 'screens/everything_screen.dart';
import 'screens/people/people_tab.dart';
import 'screens/today_screen.dart';
import 'screens/you_screen.dart';

/// The bottom tabs, in order. People shows only when the app has a social
/// model.
enum ShellTab { today, everything, people, you }

/// Bottom tabs: Today, Everything, People, You (People only when the app
/// has a social model). The add button floats on Today and Everything.
class Shell extends StatefulWidget {
  const Shell({super.key});

  /// Moves to [tab] from a screen inside the shell.
  static void selectTab(BuildContext context, ShellTab tab) {
    final state = context.findAncestorStateOfType<_ShellState>();
    state?._select(state._shown.indexOf(tab));
  }

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _index = 0;

  /// The tabs on show, in order.
  List<ShellTab> _shown = [
    for (final t in ShellTab.values)
      if (t != ShellTab.people) t,
  ];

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
    if (i < 0) return;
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
    _shown = [
      for (final t in ShellTab.values)
        if (t != ShellTab.people || social != null) t,
    ];
    final index = _index.clamp(0, _shown.length - 1);
    final tab = _shown[index];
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
                  child: switch (tab) {
                    ShellTab.today => const TodayScreen(),
                    ShellTab.everything => const EverythingScreen(),
                    ShellTab.people => const PeopleTab(),
                    ShellTab.you => const YouScreen(),
                  },
                ),
              ),
            ),
          ],
        ),
      ),
      // No adding until storage is read: a save replaces what is stored.
      floatingActionButton:
          !const {ShellTab.today, ShellTab.everything}.contains(tab) ||
              !controller.canWrite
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
          for (final t in _shown)
            switch (t) {
              ShellTab.today => const TabSpec('Today', UiIcon.today),
              ShellTab.everything => const TabSpec(
                'Everything',
                UiIcon.everything,
              ),
              ShellTab.people => TabSpec(
                'People',
                UiIcon.people,
                dot: social!.hasNew && tab != ShellTab.people,
              ),
              ShellTab.you => const TabSpec('You', UiIcon.you),
            },
        ],
        index: index,
        onSelect: _select,
      ),
    );
  }
}
