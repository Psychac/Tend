import 'package:flutter_test/flutter_test.dart';
import 'package:tend/ui/screens/people/shared_words.dart';
import 'package:tend/words/words.dart';
import 'package:tend_domain/tend_domain.dart';

/// How a Shared item stands on the People tab (UX 3.9), in each state.
void main() {
  const me = 'u1';
  const social = SocialData(
    people: [Person(id: 'u2', displayName: 'Sam')],
  );
  final monday = LocalDate(2026, 12, 7);
  final recorded = DateTime.utc(2026, 12, 7, 9);

  Item shared(Schedule schedule) => Item(
    id: 'i1',
    structure: Structure.simple,
    name: 'Bins',
    timezone: 'UTC',
    mode: ItemMode.shared,
    createdBy: me,
    createdAt: recorded,
    versions: [
      ItemVersion(
        id: 'v1',
        itemId: 'i1',
        effectiveFrom: monday,
        tracks: [Track.check()],
        schedule: schedule,
        createdAt: recorded,
        createdBy: me,
      ),
    ],
    events: const [],
  );

  Entry did(Item item, String user, LocalDate on) => Entry(
    id: 'e-$user-$on',
    userId: user,
    deviceId: 'd',
    itemId: item.id,
    op: EntryOp.complete,
    occurredOn: on,
    recordedAt: recorded,
    tz: 'UTC',
    idempotencyKey: 'k-$user-$on',
  );

  String? state(
    Item item,
    LocalDate today, {
    List<Entry> entries = const [],
    bool paused = false,
  }) => sharedState(
    buildItemView(item, entries: entries, today: today),
    me: me,
    social: social,
    paused: paused,
  );

  test('every few days: to do, then who did it until it is next due', () {
    final bins = shared(Schedule(Every(7, EveryUnit.day, monday)));
    expect(state(bins, monday), 'To do');
    expect(state(bins, monday, paused: true), 'Paused');
    final done = [did(bins, 'u2', monday)];
    expect(state(bins, monday, entries: done), 'Done by Sam');
    expect(state(bins, monday.addDays(3), entries: done), 'Done by Sam');
    expect(state(bins, monday.addDays(7), entries: done), 'To do');
    expect(
      state(bins, monday, entries: [did(bins, 'u9', monday)]),
      'Done by someone else',
    );
  });

  test('a one-off past its day says since when it waits', () {
    final tap = shared(Schedule(OneTime(monday)));
    expect(
      state(tap, monday.addDays(2)),
      'Waiting since ${formatDate(monday, monday.addDays(2))}',
    );
  });

  test('not due yet: when it is next', () {
    final later = shared(
      Schedule(
        Every(7, EveryUnit.day, monday.addDays(2)),
        startOn: monday.addDays(2),
      ),
    );
    expect(state(later, monday), 'Next: Wed');
  });

  test('no schedule: who did it today, or last', () {
    final light = shared(const Schedule(AsNeeded()));
    expect(state(light, monday), isNull);
    final done = [did(light, me, monday)];
    expect(state(light, monday, entries: done), 'Done by you');
    expect(state(light, monday.addDays(1), entries: done), 'Last: you');
  });
}
