import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import 'item_detail_screen.dart';
import 'scope.dart';
import 'tokens.dart';
import 'widgets.dart';

class EverythingScreen extends StatefulWidget {
  const EverythingScreen({super.key});

  @override
  State<EverythingScreen> createState() => _EverythingScreenState();
}

class _EverythingScreenState extends State<EverythingScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final colors = context.colors;
    final t = context.type;
    final q = _query.trim().toLowerCase();
    final all = c.everything;
    final states = all.where((s) => q.isEmpty || s.item.name.toLowerCase().contains(q)).toList();

    return ListView(
      padding: const EdgeInsets.only(bottom: 120),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        ScreenHeader(
          title: 'Everything',
          count: all.isEmpty ? null : all.length,
          countUnit: all.length == 1 ? 'thing' : 'things',
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.margin, Space.x8, Space.margin, Space.x16),
          child: SearchBar(
            hintText: 'Search',
            leading: Icon(Icons.search, size: 22, color: colors.inkSecondary),
            elevation: WidgetStateProperty.all(0),
            backgroundColor: WidgetStateProperty.all(colors.surface),
            surfaceTintColor: WidgetStateProperty.all(Colors.transparent),
            shape: WidgetStateProperty.all(Corner.shape(Corner.sm)),
            constraints: const BoxConstraints(minHeight: 48),
            textStyle: WidgetStateProperty.all(t.body),
            hintStyle: WidgetStateProperty.all(t.body.copyWith(color: colors.inkTertiary)),
            padding: WidgetStateProperty.all(const EdgeInsets.symmetric(horizontal: Space.x16)),
            onChanged: (v) => setState(() => _query = v),
          ),
        ),
        if (all.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: Space.x64),
            child: _Quiet(
              title: 'Nothing here yet',
              body: 'Tap + to add something you do regularly.',
            ),
          )
        else if (states.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: Space.x48),
            child: _Quiet(
              title: 'No results for “${_query.trim()}”',
              body: 'Check the spelling or try a shorter word.',
              action: TendButton(
                label: 'Clear search',
                tone: TendButtonTone.quiet,
                expand: false,
                onPressed: () => setState(() => _query = ''),
              ),
            ),
          ),
        for (var i = 0; i < states.length; i++) ...[
          if (i > 0) const Hairline(),
          _EverythingRow(state: states[i]),
        ],
      ],
    );
  }
}

class _EverythingRow extends StatelessWidget {
  const _EverythingRow({required this.state});
  final ItemState state;

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final t = context.type;
    final item = state.item;
    final sentence = scheduleSentence(item.schedule);
    final line = c.isPaused(item) ? 'Paused · $sentence' : '$sentence · ${statusLine(state)}';
    return Pressable(
      key: ValueKey('every-${item.id}'),
      pressedScale: 1,
      dim: 0.5,
      minSize: 64,
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => ItemDetailScreen(itemId: item.id)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.margin, vertical: Space.x12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item.name, style: t.headline, maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: Space.x2),
                  Text(line, style: t.subhead, maxLines: 2, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
            const SizedBox(width: Space.x8),
            Icon(Icons.chevron_right, size: 22, color: context.colors.inkTertiary),
          ],
        ),
      ),
    );
  }
}

class _Quiet extends StatelessWidget {
  const _Quiet({required this.title, required this.body, this.action});
  final String title;
  final String body;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.x40),
      child: Column(
        children: [
          Text(title, style: t.title3, textAlign: TextAlign.center),
          const SizedBox(height: Space.x8),
          Text(body, style: t.subhead, textAlign: TextAlign.center),
          if (action != null) ...[const SizedBox(height: Space.x20), action!],
        ],
      ),
    );
  }
}
