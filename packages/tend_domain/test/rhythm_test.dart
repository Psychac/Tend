// What a chore's real rhythm is, and offering it (domain spec DV4d).
import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

import 'support/fixtures.dart';

const day = EveryUnit.day, week = EveryUnit.week, month = EveryUnit.month;

Item chore(int n, EveryUnit unit, {List<Track>? tracks}) => item([
  ver(Schedule(AfterCompletion(n, unit)), from: '2026-01-01', tracks: tracks),
]);

/// Done on 1 January, then after each of [gaps].
List<Entry> after(List<int> gaps) {
  var on = d('2026-01-01');
  return [
    done(on.toIso()),
    for (final g in gaps) done((on = on.addDays(g)).toIso()),
  ];
}

/// What is offered the day after the last of [gaps], as (how many, of what).
(int, EveryUnit)? offered(Item i, List<int> gaps, {UserSettings? settings}) {
  final days = gaps.fold(1, (a, b) => a + b);
  final o = rhythmOfferOf(
    buildItemView(
      i,
      entries: after(gaps),
      today: d('2026-01-01').addDays(days),
    ),
    settings ?? UserSettings(),
  );
  return o == null ? null : (o.to.n, o.to.unit);
}

void main() {
  group('DV4d how often it really comes round', () {
    test('always later, or always sooner: offers what it is', () {
      expect(offered(chore(3, day), [5, 5, 6, 5]), (5, day));
      expect(offered(chore(2, week), [9, 10, 9, 10, 9]), (9, day));
    });

    test('as asked, or now and then: nothing', () {
      expect(offered(chore(3, day), [3, 3, 3, 3, 3]), isNull);
      expect(offered(chore(3, day), [5, 3, 5, 3, 3]), isNull);
      expect(offered(chore(5, day), [3, 8, 3, 8, 8]), isNull);
    });

    test('four gaps at least', () {
      expect(offered(chore(3, day), [5, 5, 5]), isNull);
    });

    test('a little off something that comes rarely is not worth a word', () {
      expect(offered(chore(1, month), [33, 34, 33, 35]), isNull);
      expect(offered(chore(1, month), [44, 41, 43, 42]), (6, week));
    });

    test('one long holiday does not move it', () {
      expect(offered(chore(3, day), [5, 5, 30, 5, 5]), (5, day));
    });

    test('said as a person would', () {
      expect(offered(chore(1, week), [14, 15, 13, 14]), (2, week));
      expect(offered(chore(1, month), [90, 92, 91, 93]), (3, month));
    });

    test('ticked done, not part of an amount', () {
      expect(
        offered(chore(3, day, tracks: [amountTrack(2, 'bags')]), [5, 5, 5, 5]),
        isNull,
      );
    });

    test('only what goes from the last time', () {
      final fixed = itemOn(daily(), id: 'i1');
      expect(offered(fixed, [5, 5, 5, 5]), isNull);
    });

    test('never medicine', () {
      final pill = chore(3, day);
      expect(
        offered(
          Item.fromRow(
            {...pill.toRow(), 'icon': 'pill'},
            versions: pill.versions,
            events: pill.events,
          ),
          [5, 5, 5, 5],
        ),
        isNull,
      );
    });

    test('after "Not now" it counts again from there', () {
      final i = chore(3, day);
      UserSettings no(String on) => UserSettings(rhythmNotNow: {i.id: d(on)});
      const gaps = [5, 5, 5, 5];
      expect(offered(i, gaps, settings: no('2026-01-20')), isNull);
      expect(offered(i, gaps, settings: no('2025-12-31')), (5, day));
    });

    test('taking it changes how often, and the next one counts from the last '
        'time', () {
      final i = chore(3, day);
      final es = after(const [5, 5, 5, 5]); // last on 21 January
      final c = ctx(at: DateTime.utc(2026, 1, 22, 9));
      final v = changeRhythm(
        c,
        i,
        to: const AfterCompletion(5, EveryUnit.day),
      ).require;
      final changed = item([...i.versions, v]);
      final view = buildItemView(changed, entries: es, today: d('2026-01-22'));
      expect(view.nextDue, d('2026-01-26'));
      expect(rhythmOfferOf(view, UserSettings()), isNull);
    });
  });
}
