import 'dart:convert';
import 'dart:io';

import 'package:tend_data/tend_data.dart';
import 'package:tend_data/testing.dart';
import 'package:test/test.dart';

/// Runs every contract scenario in `sync-vectors/` against [FakeSyncServer]
/// (tech spec TX89). The same files run against the real `push` and `pull`
/// functions (TX88), so the fake cannot drift from the server. The format is
/// in `sync-vectors/README.md`.
final _dir = Directory('../../sync-vectors');

void main() {
  final templates = (jsonDecode(
    File('${_dir.path}/templates.json').readAsStringSync(),
  ) as Map).cast<String, Object?>();
  final files =
      _dir
          .listSync()
          .whereType<File>()
          .where(
            (f) =>
                f.path.endsWith('.json') && !f.path.endsWith('templates.json'),
          )
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));

  test('there are scenarios to run', () => expect(files, isNotEmpty));

  for (final file in files) {
    final scenario = (jsonDecode(file.readAsStringSync()) as Map)
        .cast<String, Object?>();
    final name = file.uri.pathSegments.last.replaceAll('.json', '');
    test('${scenario['rules']} $name: ${scenario['title']}', () async {
      await _run(scenario, templates);
    });
  }
}

/// On the fake, `@name` is just `name`; the real runner maps each to a
/// UUID.
String _alias(String name) => name;

Future<void> _run(
  Map<String, Object?> scenario,
  Map<String, Object?> templates,
) async {
  final server = FakeSyncServer(clock: () => DateTime.utc(2026, 12, 2, 10));
  final saved = <String, String>{};
  final cursors = <String, String?>{};

  Object? resolve(Object? v) => switch (v) {
    final String s
        when s.startsWith(r'$') && saved.containsKey(s.substring(1)) =>
      saved[s.substring(1)],
    final String s => s.replaceAllMapped(
      RegExp(r'@([A-Za-z0-9_]+)'),
      (m) => _alias(m[1]!),
    ),
    final Map<Object?, Object?> m => {
      for (final e in m.entries) e.key as String: resolve(e.value),
    },
    final List<Object?> l => [for (final x in l) resolve(x)],
    _ => v,
  };

  Map<String, Object?>? data(Object? raw, String id) {
    if (raw == null) return null;
    final m = (raw as Map).cast<String, Object?>();
    final template = m[r'$template'] as String?;
    return resolve({
      if (template != null)
        ...(templates[template]! as Map).cast<String, Object?>(),
      for (final e in m.entries)
        if (e.key != r'$template') e.key: e.value,
      if (template != null) 'id': id,
    }) as Map<String, Object?>;
  }

  (scenario['profiles'] as Map? ?? {}).forEach(
    (user, name) => server.setProfile(_alias(user as String), name as String),
  );

  for (final (n, raw) in (scenario['steps'] as List).indexed) {
    final step = (raw as Map).cast<String, Object?>();
    final who = resolve(step['as']) as String;
    final at = 'step ${n + 1} (${step.keys.where((k) => k != 'as').first})';

    if (step['push'] case final List<Object?> changes) {
      final push = [
        for (final c in changes.cast<Map<Object?, Object?>>())
          () {
            final id = resolve(c['id']) as String;
            return PushChange(
              table: c['table'] as String,
              rowId: id,
              op: OutboxOp.values.byName(c['op'] as String),
              data: data(c['data'], id),
            );
          }(),
      ];
      final refused = step['refused'] as String?;
      try {
        await server.as(who).push(push);
        if (refused != null) fail('$at: expected the push to be refused');
      } on SyncError catch (e) {
        if (refused == null) fail('$at: push refused: $e');
        expect(e.kind, SyncErrorKind.refused, reason: at);
        expect(e.code, refused, reason: at);
        if (step['change'] case final int index) {
          expect(e.changeIndex, index, reason: at);
        }
      }
    } else if (step['call'] case final String fn) {
      final args = resolve(step['args'] ?? const {}) as Map;
      final String? result = switch (fn) {
        'create_invite' => server.createInvite(
          who,
          args['item_id'] as String,
          args['kind'] as String,
          goal: (args['goal'] as Map?)?.cast<String, Object?>(),
        ),
        'accept_invite' => server.acceptInvite(
          who,
          args['token'] as String,
          itemId: args['item_id'] as String?,
        ),
        'leave_pairing' => () {
          server.leavePairing(who, args['pairing_id'] as String);
          return null;
        }(),
        _ => fail('$at: unknown function $fn'),
      };
      if (step['save'] case final String key) saved[key] = result!;
    } else if (step['pull'] case final String from) {
      final pulled = <PulledChange>[];
      String? cursor = from == 'start' ? null : cursors[who];
      while (true) {
        final page = await server.as(who).pull(cursor);
        expect(page.reset, isFalse, reason: at);
        pulled.addAll(page.changes);
        cursor = page.cursor;
        if (page.done) break;
      }
      cursors[who] = cursor;
      if (step['expect'] case final Map<Object?, Object?> expected) {
        _check(at, pulled, resolve(expected) as Map);
      }
    } else {
      fail('$at: unknown step $step');
    }
  }
}

/// Compares what a pull returned with `expect` (see the README).
void _check(String at, List<PulledChange> pulled, Map<Object?, Object?> want) {
  final rows = <String, Map<String, Map<String, Object?>>>{};
  final removals = <PulledRemoval>[];
  for (final c in pulled) {
    switch (c) {
      case PulledRow():
        rows.putIfAbsent(c.table, () => {})[c.id] = c.row;
      case PulledRemoval():
        removals.add(c);
    }
  }

  final wantRows = (want['rows'] as Map? ?? {}).cast<String, Object?>();
  expect(
    rows.keys.toSet(),
    wantRows.keys.toSet(),
    reason: '$at: tables with rows (got ${_ids(rows)})',
  );
  wantRows.forEach((table, expected) {
    final got = {...rows[table]!};
    final list = (expected as List).cast<Map<Object?, Object?>>();
    expect(
      got.length,
      list.length,
      reason: '$at: $table rows (got ${got.keys.toList()})',
    );
    for (final e in list) {
      final id = e['id'] as String?;
      final match = id != null
          ? got[id]
          : got.values.where((r) => _fits(r, e)).firstOrNull;
      expect(match, isNotNull, reason: '$at: $table has no row like $e');
      _expectFits(at, table, match!, e);
      got.remove(match['id']);
    }
  });

  final wantRemovals = (want['removals'] as List? ?? const [])
      .cast<Map<Object?, Object?>>();
  expect(
    removals.length,
    wantRemovals.length,
    reason: '$at: removals (got $removals)',
  );
  for (final e in wantRemovals) {
    final found = removals.any(
      (r) =>
          r.table == e['table'] &&
          r.rowId == e['id'] &&
          (!e.containsKey('item_id') || r.itemId == e['item_id']),
    );
    expect(found, isTrue, reason: '$at: no removal like $e (got $removals)');
  }
}

String _ids(Map<String, Map<String, Object?>> rows) =>
    rows.map((t, r) => MapEntry(t, r.keys.toList())).toString();

/// `"<absent>"`: the column must not be sent at all. `"<present>"`: it must
/// be sent and not be null. Anything else: equal (numbers by value).
bool _fits(Map<String, Object?> row, Map<Object?, Object?> e) =>
    e.entries.every((x) => _fitsValue(row, x.key as String, x.value));

bool _fitsValue(Map<String, Object?> row, String k, Object? v) => switch (v) {
  '<absent>' => !row.containsKey(k),
  '<present>' => row[k] != null,
  final num n => row[k] is num && (row[k] as num) == n,
  final String s when _jsonText(s) != null && row[k] is String => equals(
    _jsonText(s),
  ).matches(_jsonText(row[k] as String), {}),
  _ => row.containsKey(k) && row[k] == v,
};

/// The object or list in [s] if it is JSON text, so it compares by meaning:
/// Postgres changes key order and spacing (README).
Object? _jsonText(String s) {
  if (!s.startsWith('{') && !s.startsWith('[')) return null;
  try {
    return jsonDecode(s);
  } on FormatException {
    return null;
  }
}

void _expectFits(
  String at,
  String table,
  Map<String, Object?> row,
  Map<Object?, Object?> e,
) {
  for (final MapEntry(:key, :value) in e.entries) {
    expect(
      _fitsValue(row, key as String, value),
      isTrue,
      reason: '$at: $table/${row['id']}.$key is ${row[key]}, expected $value',
    );
  }
}
