import 'package:tend_data/src/rebase.dart';
import 'package:tend_domain/tend_domain.dart';
import 'package:test/test.dart';

/// The merge behind a stale save (TX82), without a database: rows are plain
/// maps keyed by `id`.
typedef Row = Map<String, Object?>;

List<Row> merge(List<Row> current, List<Row> base, List<Row> next) =>
    mergeRows<Row>(
      current,
      base,
      next,
      idOf: (r) => r['id']! as String,
      rowOf: (r) => r,
      fromRow: (r) => r,
    );

void main() {
  group('QS101 a save makes rows only for what changed', () {
    test('an unchanged row is never made into a row', () {
      final a = {'id': 'a', 'n': 1};
      final b = {'id': 'b', 'n': 2};
      final changed = {'id': 'b', 'n': 3};
      final made = <String>[];
      final out = mergeRows<Row>(
        [a, b],
        [a, b],
        [a, changed],
        idOf: (r) => r['id']! as String,
        rowOf: (r) {
          made.add(r['id']! as String);
          return r;
        },
        fromRow: (r) => r,
      );
      expect(out, [a, changed]);
      expect(made, everyElement('b'));
    });

    test('a table the caller did not touch stays the database\'s list', () {
      const current = TendBackup(entries: [], pauses: []);
      final entries = <Entry>[];
      final base = TendBackup(entries: entries);
      final next = base.copyWith(categories: const []);
      final out = rebase(current, base, next);
      expect(identical(out.entries, current.entries), isTrue);
      expect(identical(out.pauses, current.pauses), isTrue);
    });
  });

  group('mergeRows', () {
    test('keeps rows added underneath, and adds the caller\'s new rows', () {
      final a = {'id': 'a', 'n': 1};
      final b = {'id': 'b', 'n': 2};
      final c = {'id': 'c', 'n': 3};
      expect(merge([a, b], [a], [a, c]), [a, b, c]);
    });

    test('removes a row the caller removed', () {
      final a = {'id': 'a', 'n': 1};
      final b = {'id': 'b', 'n': 2};
      expect(merge([a, b], [a, b], [b]), [b]);
    });

    test('writes only the columns the caller changed', () {
      final base = {'id': 'a', 'name': 'Run', 'note': 'old'};
      final current = {'id': 'a', 'name': 'Run', 'note': 'synced'};
      final next = {'id': 'a', 'name': 'Walk', 'note': 'old'};
      expect(merge([current], [base], [next]), [
        {'id': 'a', 'name': 'Walk', 'note': 'synced'},
      ]);
    });

    test('an unchanged row follows the database, even when gone', () {
      final base = {'id': 'a', 'n': 1};
      final current = {'id': 'a', 'n': 5};
      expect(merge([current], [base], [base]), [current]);
      expect(merge([], [base], [base]), isEmpty);
    });

    test('a changed row gone from the database comes back', () {
      final base = {'id': 'a', 'n': 1};
      final next = {'id': 'a', 'n': 2};
      expect(merge([], [base], [next]), [next]);
    });
  });

  group('sameRow', () {
    test('compares columns and values', () {
      expect(sameRow({'id': 'a', 'n': 1}, {'n': 1, 'id': 'a'}), isTrue);
      expect(sameRow({'id': 'a', 'n': 1}, {'id': 'a', 'n': 2}), isFalse);
      expect(sameRow({'id': 'a', 'n': null}, {'id': 'a'}), isFalse);
      expect(sameRow({'id': 'a'}, {'id': 'a', 'n': null}), isFalse);
    });
  });
}
