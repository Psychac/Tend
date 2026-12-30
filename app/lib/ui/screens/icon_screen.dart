import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../kit/kit.dart';
import '../kit/primitives.dart';
import '../kit/tokens.dart';

/// Every item icon (AP1), in groups, with a search. Tapping one returns its
/// key.
class IconScreen extends StatefulWidget {
  const IconScreen({super.key, required this.selected, required this.look});

  /// The key of the icon on show.
  final String selected;
  final ItemLook look;

  @override
  State<IconScreen> createState() => _IconScreenState();
}

class _IconScreenState extends State<IconScreen> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final groups = filterIcons(_search.text);
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back',
          onPressed: () => Navigator.of(context).pop(),
          icon: const LineIcon.ui(UiIcon.back, size: 24, strokeWidth: 2.2),
        ),
        centerTitle: true,
        title: Text('Icon', style: t.headline),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Space.margin,
              Space.x8,
              Space.margin,
              Space.x8,
            ),
            child: TendField(
              key: const ValueKey('icon-search'),
              controller: _search,
              hint: 'Search icons',
              style: t.body,
              textInputAction: TextInputAction.search,
              onChanged: (_) => setState(() {}),
            ),
          ),
          Expanded(
            child: ListView(
              key: const ValueKey('icon-list'),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(
                Space.margin,
                Space.x8,
                Space.margin,
                Space.x24,
              ),
              children: [
                if (groups.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: Space.x24),
                    child: Text(
                      'No icon for that. Try a simpler word.',
                      style: t.subhead,
                      textAlign: TextAlign.center,
                    ),
                  ),
                for (final g in groups) ...[
                  Semantics(
                    header: true,
                    child: Text(g.name, style: t.headline),
                  ),
                  const SizedBox(height: Space.x12),
                  Wrap(
                    spacing: Space.x8,
                    runSpacing: Space.x8,
                    children: [
                      for (final i in g.icons)
                        IconChoice(
                          key: ValueKey('icon-${i.key}'),
                          icon: i,
                          look: widget.look,
                          size: Dim.iconSquareLarge,
                          resting: context.colors.card,
                          selected: i.key == widget.selected,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            Navigator.of(context).pop(i.key);
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: Space.x24),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One icon to pick: filled with the item's colour when selected.
class IconChoice extends StatelessWidget {
  const IconChoice({
    super.key,
    required this.icon,
    required this.look,
    required this.selected,
    required this.onTap,
    required this.resting,
    this.size = Dim.iconSquare,
  });
  final ItemIcon icon;
  final ItemLook look;
  final bool selected;
  final VoidCallback onTap;

  /// Behind an icon that is not selected.
  final Color resting;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Pressable(
      selected: selected,
      inMutuallyExclusiveGroup: true,
      onTap: onTap,
      pressedScale: 0.9,
      semanticLabel: icon.label,
      child: AnimatedContainer(
        duration: Fade.state,
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: selected ? look.fill : resting,
          borderRadius: BorderRadius.circular(Corner.xs),
        ),
        alignment: Alignment.center,
        child: LineIcon(
          icon.key,
          size: size / 2,
          color: selected ? colors.onItem : colors.inkSecondary,
        ),
      ),
    );
  }
}
