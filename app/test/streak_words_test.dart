// What the top of an item's page says (UX spec 3.4, domain K8 and K9).
import 'package:flutter_test/flutter_test.dart';
import 'package:tend/state/controller.dart';
import 'package:tend/words/words.dart';
import 'package:tend_domain/tend_domain.dart';

import 'support/fixtures.dart';

void main() {
  late DateTime now;
  late TendController c;
  late Item item;

  Future<void> start(Schedule schedule) async {
    now = DateTime.utc(2026, 11, 2, 9);
    c = await make(clock: () => now);
    item = (await c.addItem(
      name: 'Read',
      schedule: schedule,
      tracks: [Track.check()],
    ))!;
  }

  Future<void> day(String iso, {bool done = false}) async {
    now = DateTime.utc(2026, 11, int.parse(iso), 9);
    c.refresh();
    if (done) await c.markDone(c.reads.viewFor(item));
  }

  PageHead head() {
    final v = c.reads.viewFor(item);
    return habitHead(v, streakStoryOf(v));
  }

  Schedule daily() => Schedule(Every(1, EveryUnit.day, d('2026-11-02')));

  test(
    'K9 a daily habit: new, going, at risk, ended, and begun again',
    () async {
      await start(daily());
      expect(head().title, 'Not started yet');
      await day('2', done: true);
      expect(head().title, 'Day 1 of a new streak');
      await day('3', done: true);
      expect(head().title, '2 days going');
      expect(head().line, '2 of 2 days so far. Your longest streak yet.');

      await day('5'); // the 4th was missed
      expect(head().title, 'Do it today to keep your 2 days');
      await day('5', done: true);
      expect(head().title, '3 days going');

      await day('8'); // two in a row missed
      expect(head().title, isNot(contains('0')));
      expect(head().title, 'You did it on 3 of 6 days so far');
      expect(head().line, 'Your longest streak was 3 days.');
      await day('8', done: true);
      expect(head().title, 'Day 1 of a new streak');
      expect(head().line, contains('Your longest was 3 days.'));
    },
  );

  test('K9 after a long quiet while, when it was last done', () async {
    await start(daily());
    await day('2', done: true);
    await day('12');
    expect(head().title, 'Last done 10 days ago');
  });

  test('K9 a weekly habit counts in weeks', () async {
    await start(const Schedule(PeriodQuota(QuotaPeriod.week)));
    await day('2', done: true);
    expect(head().title, 'Week 1 of a new streak');
  });
}
