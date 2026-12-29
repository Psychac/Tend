// Limits and things to stop, typed as a name (domain spec AV6).
import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

void main() {
  void reads(String text, TypedLimit? as) =>
      expect(parseTypedLimit(text), as, reason: text);

  test('AV6 a limit: how much, of what, how often', () {
    const coffees = TypedLimit.limit('Coffees', amount: 2);
    for (final s in [
      'max 2 coffees a day',
      'Max 2 coffees',
      'at most two coffees per day',
      'No more than 2  coffees every day ',
      'maximum 2 coffees daily',
    ]) {
      reads(s, coffees);
    }
    reads(
      'at most 3 takeaways a week',
      const TypedLimit.limit('Takeaways', amount: 3, per: QuotaPeriod.week),
    );
    reads(
      'max a takeaway monthly',
      const TypedLimit.limit('Takeaway', amount: 1, per: QuotaPeriod.month),
    );
  });

  test('AV6 units, times and amounts', () {
    reads(
      'max 2 cups of coffee a day',
      const TypedLimit.limit('Coffee', amount: 2, unit: 'cups'),
    );
    reads(
      'max 1 hour of games a day',
      const TypedLimit.limit('Games', amount: 60, type: MeasureType.duration),
    );
    reads(
      'at most 1.5 hours of TV',
      const TypedLimit.limit('TV', amount: 90, type: MeasureType.duration),
    );
    reads(
      'max 30 min TV a day',
      const TypedLimit.limit('TV', amount: 30, type: MeasureType.duration),
    );
    reads(
      'max 1,5 litres of cola a week',
      const TypedLimit.limit(
        'Cola',
        amount: 1.5,
        type: MeasureType.quantity,
        unit: 'litres',
        per: QuotaPeriod.week,
      ),
    );
  });

  test('AV6 the name can come first', () {
    reads('Coffee, max 2 a day', const TypedLimit.limit('Coffee', amount: 2));
    reads(
      'Smoke at most 3 times a day',
      const TypedLimit.limit('Smoke', amount: 3),
    );
    reads(
      'Games max 2 hours a week',
      const TypedLimit.limit(
        'Games',
        amount: 120,
        type: MeasureType.duration,
        per: QuotaPeriod.week,
      ),
    );
    reads(
      'Coffee max 2 cups',
      const TypedLimit.limit('Coffee', amount: 2, unit: 'cups'),
    );
  });

  test('AV6 something to stop', () {
    reads('no smoking', const TypedLimit.stop('Smoking'));
    reads('No more cigarettes', const TypedLimit.stop('Cigarettes'));
    reads('No sugar in tea', const TypedLimit.stop('Sugar in tea'));
    reads('Quit smoking', const TypedLimit.stop('Smoking'));
    reads('stop biting nails', const TypedLimit.stop('Biting nails'));
    reads('give up sweets', const TypedLimit.stop('Sweets'));
    reads('max 0 cigarettes a day', const TypedLimit.stop('Cigarettes'));
  });

  test('AV6 anything else is left alone', () {
    for (final s in [
      '',
      'no',
      'No ',
      'max',
      'max 2',
      'max 2 a day',
      'Call Max',
      'Call Max 2 times a week',
      'Max',
      'Max to the vet',
      'No. 5 bus pass',
      'No 5 bus pass',
      'Notes',
      'Nora’s birthday',
      'Stop the newspaper',
      'No meat on Mondays',
      'Limit order',
      'Water the plants',
    ]) {
      reads(s, null);
    }
  });
}
