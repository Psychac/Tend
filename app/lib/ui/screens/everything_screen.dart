import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../kit/kit.dart';
import '../kit/primitives.dart';
import '../kit/tokens.dart';
import '../scope.dart';
import 'add_item_screen.dart';
import 'item_detail_screen.dart';

/// Everything (UX spec 3.3, EverythingPage.dc.html): every item in sections
/// by when it is due, with search.
class EverythingScreen extends StatefulWidget {
  const EverythingScreen({super.key});

  @override
  State<EverythingScreen> createState() => _EverythingScreenState();
}

enum _Section { waiting, thisWeek, later, paused, finished }

const _sectionNames = {
  _Section.waiting: 'Waiting for you',
  _Section.thisWeek: 'This week',
  _Section.later: 'Later',
  _Section.paused: 'Paused',
  _Section.finished: 'Done and archived',
};

class _EverythingScreenState extends State<EverythingScreen> {
  final _search = TextEditingController();
  String _query = '';

  /// Sections the person folded or opened; Done and archived starts folded.
  final _folded = <_Section>{_Section.finished};

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// The first day of next week, by the person's week start (T2).
  LocalDate _nextWeekStart(LocalDate today, int weekStart) {
    var d = today.addDays(1);
    while (d.weekday0 != weekStart % 7) {
      d = d.addDays(1);
    }
    return d;
  }

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final colors = context.colors;
    final t = context.type;
    final q = _query.trim().toLowerCase();
    bool hit(ItemView v) => q.isEmpty || v.item.name.toLowerCase().contains(q);

    final active = c.everything;
    final weekEnd = _nextWeekStart(c.today, c.settings.weekStart);
    final sections = {for (final s in _Section.values) s: <ItemView>[]};
    for (final v in active) {
      final section = c.isPaused(v.item)
          ? _Section.paused
          : v.isOverdue
          ? _Section.waiting
          : v.isDue || (v.nextDue != null && v.nextDue!.isBefore(weekEnd))
          ? _Section.thisWeek
          : _Section.later;
      sections[section]!.add(v);
    }
    sections[_Section.finished]!
      ..addAll(c.everythingDone)
      ..addAll(c.archivedViews);
    final total = active.length;
    final shown = {
      for (final e in sections.entries) e.key: e.value.where(hit).toList(),
    };
    final noHits = q.isNotEmpty && shown.values.every((l) => l.isEmpty);

    return ListView(
      padding: const EdgeInsets.fromLTRB(Space.margin, 28, Space.margin, 112),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        Semantics(header: true, child: Text('Everything', style: t.largeTitle)),
        const SizedBox(height: 2),
        Text(
          total == 0
              ? 'Nothing here yet'
              : '$total ${total == 1 ? 'thing' : 'things'}, sorted by when '
                    'they are due',
          style: t.subhead.copyWith(fontSize: 14),
        ),
        const SizedBox(height: 18),
        TextField(
          key: const ValueKey('search'),
          controller: _search,
          onChanged: (v) => setState(() => _query = v),
          style: t.body.copyWith(fontSize: 16),
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: 'Search',
            fillColor: colors.card,
            prefixIcon: Padding(
              padding: const EdgeInsets.only(left: 14, right: 10),
              child: LineIcon.ui(
                UiIcon.search,
                size: 20,
                color: colors.inkSecondary,
                strokeWidth: 2.2,
              ),
            ),
            prefixIconConstraints: const BoxConstraints(minWidth: 44),
            contentPadding: const EdgeInsets.symmetric(vertical: 14),
          ),
        ),
        if (total == 0 && sections[_Section.finished]!.isEmpty) ...[
          const SizedBox(height: Space.x48),
          Text(
            'Tap + to add something you do regularly.',
            style: t.body.copyWith(color: colors.inkSecondary),
            textAlign: TextAlign.center,
          ),
        ],
        for (final s in _Section.values)
          if (shown[s]!.isNotEmpty) ...[
            const SizedBox(height: 18),
            _SectionBlock(
              key: ValueKey('section-${s.name}'),
              section: s,
              views: shown[s]!,
              open: q.isNotEmpty || !_folded.contains(s),
              onToggle: () => setState(
                () => _folded.contains(s) ? _folded.remove(s) : _folded.add(s),
              ),
            ),
          ],
        if (noHits) ...[
          const SizedBox(height: Space.x24),
          Text(
            'Nothing called “${_query.trim()}” yet.',
            style: t.body.copyWith(color: colors.inkSecondary),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: Space.x8),
          Center(
            child: TendButton(
              key: const ValueKey('add-it'),
              label: 'Add it',
              tone: TendButtonTone.secondary,
              expand: false,
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => AddItemScreen(initialName: _query.trim()),
                  fullscreenDialog: true,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _SectionBlock extends StatelessWidget {
  const _SectionBlock({
    super.key,
    required this.section,
    required this.views,
    required this.open,
    required this.onToggle,
  });

  final _Section section;
  final List<ItemView> views;
  final bool open;
  final VoidCallback onToggle;

  Color _dot(TendColors c) => switch (section) {
    _Section.waiting => ItemPalette.of('amber'),
    _Section.thisWeek => c.accent,
    _Section.later => ItemPalette.of('blue'),
    _Section.paused => c.muted,
    _Section.finished => c.on,
  };

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.type;
    final name = _sectionNames[section]!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Pressable(
          key: ValueKey('toggle-${section.name}'),
          onTap: onToggle,
          pressedScale: 1,
          dim: 0.4,
          semanticLabel: '$name, ${views.length}, ${open ? 'shown' : 'folded'}',
          child: ExcludeSemantics(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.x4),
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _dot(c),
                    ),
                  ),
                  const SizedBox(width: Space.x8),
                  Flexible(child: Text(name, style: t.headline)),
                  const SizedBox(width: Space.x8),
                  Text(
                    '${views.length}',
                    style: t.subhead.weight(FontWeight.w700),
                  ),
                  const Spacer(),
                  AnimatedRotation(
                    turns: open ? 0 : -0.25,
                    duration: reduceMotion(context)
                        ? Duration.zero
                        : Fade.standard,
                    child: LineIcon.ui(
                      UiIcon.down,
                      size: 18,
                      color: c.inkSecondary,
                      strokeWidth: 2.4,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (open) ...[
          const SizedBox(height: Space.x8),
          TendCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < views.length; i++)
                  _EverythingRow(
                    view: views[i],
                    dim: section == _Section.paused,
                    last: i == views.length - 1,
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _EverythingRow extends StatelessWidget {
  const _EverythingRow({
    required this.view,
    required this.dim,
    required this.last,
  });

  final ItemView view;
  final bool dim;
  final bool last;

  /// What the right side says: when it is next due, or how it stands.
  (String, Color?) _when(BuildContext context) {
    final c = TendScope.of(context);
    final colors = context.colors;
    final today = c.today;
    final item = view.item;
    if (view.archived) return ('Archived', colors.inkSecondary);
    if (view.dropped) return ('Skipped', colors.inkSecondary);
    if (c.isPaused(item)) {
      final until = c.coveringPause(item)?.to;
      return (
        until == null ? 'Paused' : 'Until ${formatDate(until, today)}',
        colors.inkSecondary,
      );
    }
    if (view.done && view.current == null) return ('Done', colors.on);
    if (view.isOverdue && view.overdueSince != null) {
      return (
        'Since ${formatDate(view.overdueSince!, today)}',
        ItemPalette.of('amber'),
      );
    }
    final cur = view.current;
    final track = mainTrack(view.version);
    if (cur != null && track != null && track.target != null) {
      final target = cur.occurrence.targets[track.id] ?? track.target!;
      if (track.measurement.type != MeasureType.boolean && target.value > 1) {
        String n(num v) => v == v.roundToDouble() ? '${v.round()}' : '$v';
        return ('${n(cur.result.progress)} of ${n(target.value)}', null);
      }
    }
    if (view.isDue) return ('Today', null);
    if (view.nextDue != null) return (formatDate(view.nextDue!, today), null);
    return ('', null);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final t = context.type;
    final item = view.item;
    final (whenText, whenColor) = _when(context);
    return Pressable(
      key: ValueKey('every-${item.id}'),
      pressedScale: 1,
      dim: 0.5,
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ItemDetailScreen(itemId: item.id),
        ),
      ),
      child: Opacity(
        opacity: dim ? 0.7 : 1,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            border: last
                ? null
                : Border(bottom: BorderSide(color: colors.rowLine)),
          ),
          child: Row(
            children: [
              IconSquare(iconKey: item.icon, colourKey: item.colour),
              const SizedBox(width: Space.x12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      style: t.callout,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 1),
                    Text(
                      versionSentence(view.version),
                      style: t.subhead,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (whenText.isNotEmpty) ...[
                const SizedBox(width: Space.x8),
                Text(
                  whenText,
                  textAlign: TextAlign.right,
                  style: t.subhead
                      .weight(FontWeight.w800)
                      .copyWith(color: whenColor ?? colors.ink),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
