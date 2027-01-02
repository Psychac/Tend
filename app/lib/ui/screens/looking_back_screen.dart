import 'package:material_ui/material_ui.dart';
import 'package:tend_domain/tend_domain.dart';

import '../../state/controller.dart';
import '../../words/looking_back.dart';
import '../../words/words.dart';
import '../kit/kit.dart';
import '../kit/primitives.dart';
import '../kit/tokens.dart';
import '../scope.dart';
import 'item_detail_screen.dart';
import 'rhythm_card.dart';
import 'target_card.dart';

/// The last whole week, or null when there is none to look back at yet.
WeekReview? lastWeekOf(TendController c) => weekReviewOf(
  [...c.reads.everything, ...c.reads.everythingDone],
  today: c.today,
  grid: c.settings.weekGrid,
);

/// Looking back (UX spec 3.8, LookingBack.dc.html): the last week in a few
/// words, what was done in it, and at most one thing to consider.
class LookingBackScreen extends StatelessWidget {
  const LookingBackScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = TendScope.of(context);
    final t = context.type;
    final review = lastWeekOf(c);
    if (review == null) {
      return const Scaffold(
        appBar: PageBar(),
        body: EmptyState(
          icon: UiIcon.bars,
          title: 'Nothing to look back at yet',
          body: 'It starts after your first whole week.',
        ),
      );
    }
    final head = lookingBackHead(review);
    final lead = lookingBackLead(review);
    final also = [
      for (final i in review.done)
        if (i != lead) i,
    ];
    final wins = [
      for (final w in review.wins)
        if (!head.title.startsWith('${w.view.item.name}: ')) w,
    ];
    final offer = _offer(c);
    return Scaffold(
      appBar: const PageBar(),
      body: ListView(
        padding: const EdgeInsets.only(bottom: Space.pageEnd),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Space.margin,
              Space.x8,
              Space.margin,
              0,
            ),
            child: ScreenHeader(
              eyebrow: weekSpan(review.start, review.end),
              title: head.title,
              subtitle: head.line,
            ),
          ),
          if (also.isNotEmpty) ...[
            SectionHeading(lead == null ? 'Last week' : 'Also last week'),
            for (final (n, i) in also.indexed)
              ItemRow(
                key: ValueKey('week-${i.view.item.id}'),
                name: i.view.item.name,
                iconKey: i.view.item.icon,
                colourKey: i.view.item.colour,
                line: capitalise(weekOfItem(i)),
                first: n == 0,
                onOpen: () => openItem(context, i.view.item.id),
              ),
          ],
          if (wins.isNotEmpty || review.quiet.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Space.margin,
                Space.x16,
                Space.margin,
                0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final w in wins.take(3))
                    Text(winLine(w.view, w.win), style: t.body),
                  if (quietLine(review) case final quiet?)
                    Text(quiet, style: t.body.copyWith(color: t.subhead.color)),
                ],
              ),
            ),
          if (offer != null) ...[
            const SectionHeading('One thing to consider'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.margin),
              child: offer,
            ),
          ],
        ],
      ),
    );
  }

  /// One offer at most (DV4b): an easier target, then how often something
  /// really comes round (DV4d), then a higher target.
  Widget? _offer(TendController c) {
    Widget? rhythm, up;
    for (final v in c.reads.everything) {
      if (c.reads.isPaused(v.item)) continue;
      final offer = targetOfferOf(v, c.settings);
      if (offer is ShrinkOffer) {
        return TargetCard(view: v, offer: offer, named: true);
      }
      if (offer != null) up ??= TargetCard(view: v, offer: offer, named: true);
      if (rhythmOfferOf(v, c.settings) case final offer?) {
        rhythm ??= RhythmCard(view: v, offer: offer, named: true);
      }
    }
    return rhythm ?? up;
  }
}
