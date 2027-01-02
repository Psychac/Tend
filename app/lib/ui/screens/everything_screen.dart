import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../../words/words.dart';
import '../kit/kit.dart';
import '../kit/primitives.dart';
import '../kit/tokens.dart';
import '../scope.dart';
import 'add_item_screen.dart';
import 'item_detail_screen.dart';

/// Everything (UX spec 3.3, Everything.dc.html): every item in sections by
/// when it is next for, with search on top of the list it searches.
class EverythingScreen extends StatefulWidget {
  const EverythingScreen({super.key});

  @override
  State<EverythingScreen> createState() => _EverythingScreenState();
}

const _sectionNames = {
  EverythingSection.today: 'Today',
  EverythingSection.thisWeek: 'This week',
  EverythingSection.later: 'Later',
  EverythingSection.paused: 'Paused',
  EverythingSection.finished: 'Done and archived',
};

class _EverythingScreenState extends State<EverythingScreen> {
  final _search = TextEditingController();
  String _query = '';

  /// Done and archived stays folded until asked for.
  bool _showFinished = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final colors = context.colors;
    final t = context.type;
    final q = _query.trim().toLowerCase();
    bool hit(ItemView v) => q.isEmpty || v.item.name.toLowerCase().contains(q);

    final active = c.reads.everything;
    final sections = everythingSections(
      active,
      today: c.today,
      grid: c.settings.weekGrid,
      isPaused: c.reads.isPaused,
      finished: [...c.reads.everythingDone, ...c.reads.archivedViews],
    );
    final total = active.length;
    final shown = {
      for (final e in sections.entries) e.key: e.value.where(hit).toList(),
    };
    final noHits = q.isNotEmpty && shown.values.every((l) => l.isEmpty);
    const sides = EdgeInsets.symmetric(horizontal: Space.margin);

    return ListView(
      padding: const EdgeInsets.only(top: Space.x24, bottom: Space.pageEnd),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        Padding(
          padding: sides,
          child: ScreenHeader(
            title: 'Everything',
            subtitle: total == 0
                ? 'Nothing here yet'
                : '$total ${total == 1 ? 'thing' : 'things'}. '
                      'Nothing here needs remembering.',
          ),
        ),
        const SizedBox(height: Space.x16),
        Padding(
          padding: sides,
          child: TextField(
            key: const ValueKey('search'),
            controller: _search,
            onChanged: (v) => setState(() => _query = v),
            style: t.body,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Search',
              fillColor: colors.card,
              prefixIcon: Padding(
                padding: const EdgeInsets.only(
                  left: Space.x16,
                  right: Space.x8,
                ),
                child: LineIcon.ui(
                  UiIcon.search,
                  size: 20,
                  color: colors.inkSecondary,
                  strokeWidth: 2.2,
                ),
              ),
              prefixIconConstraints: const BoxConstraints(minWidth: 44),
              contentPadding: const EdgeInsets.symmetric(vertical: Space.x16),
            ),
          ),
        ),
        if (total == 0 && sections[EverythingSection.finished]!.isEmpty)
          Padding(
            padding: const EdgeInsets.all(Space.x48),
            child: Text(
              'Tap + to add something you do regularly.',
              style: t.body.copyWith(color: colors.inkSecondary),
              textAlign: TextAlign.center,
            ),
          ),
        for (final s in EverythingSection.values)
          if (shown[s]!.isNotEmpty)
            Column(
              key: ValueKey('section-${s.name}'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (s == EverythingSection.finished && q.isEmpty)
                  _FinishedHeading(
                    count: shown[s]!.length,
                    open: _showFinished,
                    onTap: () => setState(() => _showFinished = !_showFinished),
                  )
                else
                  SectionHeading(_sectionNames[s]!),
                if (s != EverythingSection.finished ||
                    _showFinished ||
                    q.isNotEmpty)
                  for (final (i, v) in shown[s]!.indexed)
                    _row(context, v, section: s, first: i == 0),
              ],
            ),
        if (noHits) ...[
          const SizedBox(height: Space.x24),
          Padding(
            padding: sides,
            child: Text(
              'Nothing called “${_query.trim()}” yet.',
              style: t.body.copyWith(color: colors.inkSecondary),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: Space.x8),
          Center(
            child: TendButton(
              key: const ValueKey('add-it'),
              line: UiIcon.add,
              label: 'Add it',
              tone: TendButtonTone.quiet,
              expand: false,
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => AddItemScreen(initialName: _query.trim()),
                    fullscreenDialog: true,
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }

  Widget _row(
    BuildContext context,
    ItemView v, {
    required EverythingSection section,
    required bool first,
  }) {
    final c = TendScope.of(context);
    final back = c.reads.backOn(v.item);
    return ItemRow(
      key: ValueKey('every-${v.item.id}'),
      name: v.item.name,
      iconKey: v.item.icon,
      colourKey: v.item.colour,
      line: itemSentence(v),
      end: section == EverythingSection.paused
          ? back == null
                ? 'Paused'
                : 'Back ${formatDate(back, c.today)}'
          : everythingWhen(v, minutes: c.minutesNow, settings: c.settings),
      dim:
          section == EverythingSection.paused ||
          section == EverythingSection.finished,
      first: first,
      onOpen: () => openItem(context, v.item.id),
    );
  }
}

/// "Done and archived, 4", folded until tapped.
class _FinishedHeading extends StatelessWidget {
  const _FinishedHeading({
    required this.count,
    required this.open,
    required this.onTap,
  });
  final int count;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final name = _sectionNames[EverythingSection.finished]!;
    return Padding(
      padding: const EdgeInsets.only(top: Space.x12),
      child: Pressable(
        key: const ValueKey('toggle-finished'),
        onTap: onTap,
        pressedScale: 1,
        dim: 0.4,
        semanticLabel: '$name, $count, ${open ? 'shown' : 'folded'}',
        child: ExcludeSemantics(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.margin),
            child: Row(
              children: [
                Flexible(child: Text(name, style: t.headline)),
                const SizedBox(width: Space.x8),
                Text('$count', style: t.subhead),
                const Spacer(),
                AnimatedRotation(
                  turns: open ? 0.5 : 0,
                  duration: reduceMotion(context)
                      ? Duration.zero
                      : Fade.standard,
                  child: LineIcon.ui(
                    UiIcon.down,
                    size: 20,
                    color: context.colors.inkSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
