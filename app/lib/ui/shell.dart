import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'add_item_screen.dart';
import 'everything_screen.dart';
import 'scope.dart';
import 'today_screen.dart';
import 'tokens.dart';
import 'widgets.dart';
import 'you_screen.dart';

/// Bottom tabs: Today, Everything, You. "+" lives on the first two.
class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _index = 0;

  static const _tabs = [TodayScreen(), EverythingScreen(), YouScreen()];

  // One scroll controller per tab, so tapping the active tab can scroll to top.
  final _scrolls = List.generate(3, (_) => ScrollController());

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
    final c = context.colors;
    final controller = TendScope.of(context);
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
                  key: ValueKey(_index),
                  controller: _scrolls[_index],
                  child: _tabs[_index],
                ),
              ),
            ),
          ],
        ),
      ),
      // No adding until storage is read: a save replaces what is stored.
      floatingActionButton: _index == 2 || !controller.canWrite
          ? null
          : const _AddButton(),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          color: c.paper,
          border: Border(top: BorderSide(color: c.hairline, width: 0.5)),
        ),
        child: SafeArea(
          top: false,
          // Grows with large text instead of clipping.
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 60),
            child: Row(
              children: [
                _Tab(
                  label: 'Today',
                  icon: Icons.wb_sunny_outlined,
                  selectedIcon: Icons.wb_sunny,
                  selected: _index == 0,
                  onTap: () => _select(0),
                ),
                _Tab(
                  label: 'Everything',
                  icon: Icons.format_list_bulleted,
                  selectedIcon: Icons.format_list_bulleted,
                  selected: _index == 1,
                  onTap: () => _select(1),
                ),
                _Tab(
                  label: 'You',
                  icon: Icons.person_outline,
                  selectedIcon: Icons.person,
                  selected: _index == 2,
                  onTap: () => _select(2),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final color = selected ? c.accent : c.inkSecondary;
    return Expanded(
      child: Pressable(
        onTap: onTap,
        pressedScale: 0.94,
        minSize: 60,
        child: Semantics(
          selected: selected,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedSwitcher(
                duration: Fade.fast,
                child: Icon(
                  selected ? selectedIcon : icon,
                  key: ValueKey(selected),
                  size: 24,
                  color: color,
                ),
              ),
              const SizedBox(height: Space.x2),
              Text(
                label,
                style: context.type.footnote.copyWith(
                  color: color,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The primary action of the root screens. Lives in the thumb zone.
class _AddButton extends StatelessWidget {
  const _AddButton();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Tooltip(
      message: 'Add',
      child: Pressable(
        key: const ValueKey('add'),
        pressedScale: 0.94,
        dim: 0.08,
        minSize: 56,
        haptic: true,
        semanticLabel: 'Add',
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const AddItemScreen(),
            fullscreenDialog: true,
          ),
        ),
        child: Container(
          width: 56,
          height: 56,
          decoration: ShapeDecoration(
            color: c.accent,
            shape: Corner.shape(Corner.lg),
          ),
          child: Icon(Icons.add, size: 28, color: c.onAccent),
        ),
      ),
    );
  }
}
