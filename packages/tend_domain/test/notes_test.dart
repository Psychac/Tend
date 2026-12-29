// Notes on a completion (domain spec E12).
import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

import 'support/fixtures.dart';

final habit = itemOn(daily(), id: 'i1');

ItemView view(List<Entry> es, {Item? of, String today = wed}) =>
    buildItemView(of ?? habit, entries: es, today: d(today));

final now = ctx(at: DateTime.utc(2026, 11, 18, 9));

/// [es] with [note] written on [e].
List<Entry> noted(List<Entry> es, Entry e, String? note) => [
  ...es,
  ...writeNote(
    now,
    view(es),
    itemEntries: es,
    entryId: e.id,
    note: note,
  ).require,
];

void main() {
  group('E12 a note', () {
    test('is written, changed and removed', () {
      final e = done(mon);
      var es = noted([e], e, '  Muddy.\nTook the long way  ');
      Entry on() => noteEntryOn(view(es), d(mon), 'u1')!;
      expect(on().note, 'Muddy.\nTook the long way');
      es = noted(es, on(), 'Dry');
      expect(notesOf(view(es), 'u1').single.note, 'Dry');
      es = noted(es, on(), ' ');
      expect(notesOf(view(es), 'u1'), isEmpty);
      expect(view(es).log.effective, hasLength(1));
    });

    test('changes nothing about what was done, or when', () {
      final a = add(2, on: mon, slot: 'morning');
      final b = add(3, on: mon);
      final copy = noted([a, b], a, 'x').last;
      final same = {...a.toRow()};
      for (final k in ['id', 'supersedes', 'idempotency_key', 'note']) {
        same.remove(k);
      }
      for (final MapEntry(:key, :value) in same.entries) {
        expect(copy.toRow()[key], value, reason: key);
      }
      expect(copy.supersedes, a.id);
    });

    test('keeps the credit on a shared item where it was (SY2)', () {
      final shared = item([ver(daily())], mode: ItemMode.shared);
      final mine = en(EntryOp.complete, on: mon);
      final sams = en(EntryOp.complete, on: mon, user: 'u2');
      final es = noted([mine, sams], mine, 'x');
      expect(whoDidIt(view(es, of: shared)).map((x) => x.userId), ['u1']);
    });

    test('keeps the order of the day: a later set still replaces', () {
      final a = add(2);
      final s = en(EntryOp.set, amount: 1);
      final it = itemOn(daily(), id: 'i1', tracks: [count(1)]);
      num progress(List<Entry> es) => view(es, of: it).periods
          .firstWhere((p) => p.occurrence.contains(d(mon)))
          .result
          .progress;
      expect(progress([a, s]), 1);
      expect(progress(noted([a, s], a, 'x')), 1);
    });

    test('as of a moment before it was written, counts once (E10)', () {
      final a = add(2);
      final es = noted([a], a, 'x');
      final before = EntryLog(es, asOf: DateTime.utc(2026, 11, 17));
      expect(before.effective.map((e) => e.id), [a.id]);
      expect(EntryLog(es, asOf: now.now).effective.single.note, 'x');
    });

    test('on one entry from two phones offline, still counts once (E8)', () {
      final a = add(2);
      final one = noted([a], a, 'one');
      final two = noted([a], a, 'two').skip(1);
      expect(EntryLog([...one, ...two]).effective, hasLength(1));
    });

    test('goes to the last entry of the day, then stays on it', () {
      final a = add(1), b = add(1);
      expect(noteEntryOn(view([a, b]), d(mon), 'u1')!.id, b.id);
      final es = [
        ...noted([a, b], b, 'x'),
        add(1),
      ];
      expect(noteEntryOn(view(es), d(mon), 'u1')!.note, 'x');
    });

    test('is only for a day the person did it themselves (SY3)', () {
      final sams = en(EntryOp.complete, on: mon, user: 'u2');
      final skip = en(EntryOp.skip, on: tue);
      final v = view([sams, skip]);
      expect(noteEntryOn(v, d(mon), 'u1'), isNull);
      expect(noteEntryOn(v, d(tue), 'u1'), isNull);
      final r = writeNote(
        now,
        v,
        itemEntries: [sams, skip],
        entryId: sams.id,
        note: 'x',
      );
      expect(r.issues.map((i) => i.rule), contains('SY3'));
    });

    test('is refused when too long, or on an archived item (L1)', () {
      final e = done(mon);
      List<String> rules(Item it, String note) => [
        for (final i in writeNote(
          now,
          view([e], of: it),
          itemEntries: [e],
          entryId: e.id,
          note: note,
        ).issues)
          i.rule,
      ];
      expect(rules(habit, 'x' * maxNoteLength), isEmpty);
      expect(rules(habit, 'x' * (maxNoteLength + 1)), ['E12']);
      final archived = itemOn(
        daily(),
        id: 'i1',
        events: [event(ItemEventKind.archive, tue)],
      );
      expect(rules(archived, 'x'), contains('L1'));
    });
  });
}
