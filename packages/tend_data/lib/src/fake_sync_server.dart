import 'package:tend_domain/tend_domain.dart' show SettingRow, formatInstant;

import 'outbox.dart';
import 'schema.dart';
import 'sync_server.dart';

/// The Tend server in memory, with the same contract as the real `push` and
/// `pull` functions (tech spec 9.3, 9.4) and the same rules as the server's
/// triggers and row-level security (section 5). For the sync engine's tests
/// and the simulation harness (TX62), and for the app in Chrome.
///
/// The contract scenarios in `sync-vectors/` run against this and the real
/// server alike (TX89), so the two cannot drift apart.
///
/// Like Postgres, every write is a transaction with an increasing id, and a
/// pull returns what changed between its cursor and the oldest transaction
/// still open (TX78). [hold] opens a transaction and leaves it open, to test
/// exactly that.
class FakeSyncServer {
  FakeSyncServer({this.pageSize = 1000, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  /// The most changes a pull page holds (TX79).
  final int pageSize;
  final DateTime Function() _clock;

  /// The server as [userId] sees it: what the phone of a person signed in
  /// as [userId] talks to.
  SyncServer as(String userId) => _UserView(this, userId);

  // ---- State ---------------------------------------------------------------

  /// Server table name -> row id -> row. Rows are never changed in place.
  Map<String, Map<String, _Row>> _tables = {};
  List<_Removal> _removals = [];
  int _nextXid = 1;
  final _open = <int>{};
  int _keptFrom = 0;
  int _tokens = 0;

  Map<String, _Row> _t(String table) => _tables.putIfAbsent(table, () => {});
  _Row? _get(String table, String id) => _tables[table]?[id];
  Iterable<_Row> _all(String table) => _tables[table]?.values ?? const [];

  /// Runs [body] as one transaction: all of it, or none of it on an error.
  T _tx<T>(T Function(int xid) body, {int? xid}) {
    final id = xid ?? _nextXid++;
    final tables = {
      for (final e in _tables.entries) e.key: {...e.value},
    };
    final removals = [..._removals];
    try {
      return body(id);
    } catch (_) {
      _tables = tables;
      _removals = removals;
      rethrow;
    }
  }

  void _put(String table, Map<String, Object?> row, int xid) =>
      _t(table)[row['id'] as String] = _Row(Map.unmodifiable(row), xid);

  void _remove(String table, String id) => _tables[table]?.remove(id);

  void _removal(
    int xid,
    String table,
    String id,
    Set<String> audience, {
    String? itemId,
  }) {
    if (audience.isEmpty) return;
    _removals.add(_Removal(xid, table, id, itemId, audience));
  }

  String get _now => formatInstant(_clock());

  // ---- Helpers for tests and demos ---------------------------------------

  /// Creates or renames [userId]'s profile, as sign-in does.
  void setProfile(String userId, String displayName) => _tx((xid) {
    final was = _get('profiles', userId);
    _put('profiles', {
      'id': userId,
      'display_name': displayName,
      'created_at': was?.data['created_at'] ?? _now,
    }, xid);
  });

  /// Opens a transaction for [changes] pushed by [userId] and leaves it
  /// open: until [HeldPush.commit], pulls stop before it (TX78).
  HeldPush hold(String userId, List<PushChange> changes) {
    final xid = _nextXid++;
    _open.add(xid);
    return HeldPush._(() {
      _open.remove(xid);
      _tx((x) => _applyPush(userId, changes, x), xid: xid);
    });
  }

  /// Forgets removals older than every transaction so far, as the 90-day
  /// job does (9.4). A cursor from before now gets a reset.
  void pruneRemovals() {
    _keptFrom = _nextXid;
    _removals = [
      for (final r in _removals)
        if (r.xid >= _keptFrom) r,
    ];
  }

  /// The server's copy of a row, for tests.
  Map<String, Object?>? row(String table, String id) => _get(table, id)?.data;

  /// All the server's rows of [table], for tests.
  List<Map<String, Object?>> rows(String table) => [
    for (final r in _all(table)) r.data,
  ];

  // ---- Push (9.3) ----------------------------------------------------------

  /// The synced tables, by write rule, as the schema declares them.
  static final appendOnly = {
    for (final t in tendSchema.tables)
      if (t.synced && t.appendOnly) t.name,
  };
  static final lastWriteWins = {
    for (final t in tendSchema.tables)
      if (t.synced && !t.appendOnly) t.name,
  };

  Never _refuse(String code, String message, int index) =>
      throw SyncError.refused(message, code: code, changeIndex: index);

  /// Each push is its own transaction; a held one does not block it. More
  /// than [maxPushChanges] is refused, as the real server does (QS56).
  void _push(String uid, List<PushChange> changes) {
    if (changes.length > maxPushChanges) {
      _refuse(
        '22023',
        'a push is a list of at most $maxPushChanges changes',
        0,
      );
    }
    _tx((xid) => _applyPush(uid, changes, xid));
  }

  void _applyPush(String uid, List<PushChange> changes, int xid) {
    for (final (i, c) in changes.indexed) {
      if (c.op == OutboxOp.call) {
        _call(uid, c, i, xid);
      } else if (appendOnly.contains(c.table)) {
        _pushAppendOnly(uid, c, i, xid);
      } else if (lastWriteWins.contains(c.table)) {
        _pushLww(uid, c, i, xid);
      } else {
        _refuse('42P01', 'no table ${c.table} to write', i);
      }
    }
  }

  bool _canWrite(String uid, Object? itemId) {
    final a = _get('item_access', '$itemId:$uid');
    return a != null &&
        (a.data['access'] == 'own' || a.data['access'] == 'member');
  }

  void _pushAppendOnly(String uid, PushChange c, int i, int xid) {
    if (c.op != OutboxOp.put) {
      _refuse('42501', '${c.table} is append-only', i);
    }
    final row = {...c.data!, 'id': c.rowId};
    if (_get(c.table, c.rowId) != null) return; // a repeat (TX73)
    final item = row['item_id'];
    switch (c.table) {
      case 'entries':
        // The insert trigger runs before the row-level check (TX26).
        final key = row['idempotency_key'];
        if (_all('entries').any((e) => e.data['idempotency_key'] == key)) {
          return;
        }
        if (row['op'] == 'void') {
          final voids = row['voids'];
          if (voids == null) _refuse('23514', 'a void must name an entry', i);
          final target = _get('entries', voids as String);
          if (target == null) _refuse('23503', 'void of unknown entry', i);
          if (target.data['user_id'] != row['user_id']) {
            _refuse('42501', 'a void may only retract the same user\'s', i);
          }
          if (target.data['op'] == 'void') {
            _refuse('23514', 'a void cannot retract a void', i);
          }
        }
        if (row['user_id'] != uid || !_canWrite(uid, item)) {
          _refuse('42501', 'new row violates row-level security', i);
        }
      case 'item_events':
        if (row['user_id'] != uid || !_canWrite(uid, item)) {
          _refuse('42501', 'new row violates row-level security', i);
        }
      case 'cheers':
        // TX29a: sent as oneself, to the other current member (SO11).
        final pairing = row['pairing_id'];
        bool current(Object? user) => _all('pairing_members').any(
          (m) =>
              m.data['pairing_id'] == pairing &&
              m.data['user_id'] == user &&
              m.data['left_at'] == null,
        );
        final to = row['to_user_id'];
        if (row['from_user_id'] != uid ||
            to == uid ||
            !current(uid) ||
            !current(to)) {
          _refuse('42501', 'new row violates row-level security', i);
        }
      default: // item_versions, occurrence_overrides
        if (row['created_by'] != uid || !_canWrite(uid, item)) {
          _refuse('42501', 'new row violates row-level security', i);
        }
    }
    _put(c.table, row, xid);
  }

  /// Whether [uid] may write [row] of an LWW [table] (the policies).
  bool _owns(String uid, String table, Map<String, Object?> row) =>
      switch (table) {
        'items' => _canWrite(uid, row['id']),
        // On an item, everyone's who may write it (L2c).
        'pauses' =>
          row['item_id'] == null
              ? row['created_by'] == uid
              : _canWrite(uid, row['item_id']),
        'settings' => row['user_id'] == uid,
        'categories' || 'tags' => row['created_by'] == uid,
        // Each person's reminders are their own (TX90).
        'reminders' =>
          row['created_by'] == uid && _canWrite(uid, row['item_id']),
        _ => _canWrite(uid, row['item_id']), // item_tags
      };

  void _pushLww(String uid, PushChange c, int i, int xid) {
    final was = _get(c.table, c.rowId);
    switch (c.op) {
      case OutboxOp.delete:
        if (c.table == 'items') {
          _refuse('42501', 'items are removed only by purge_item', i);
        }
        if (c.table == 'pauses') {
          _refuse('42501', 'permission denied for table pauses', i);
        }
        if (was == null || !_owns(uid, c.table, was.data)) return;
        final audience = _readers(c.table, was.data);
        _remove(c.table, c.rowId);
        _removal(
          xid,
          c.table,
          c.rowId,
          audience,
          itemId: was.data['item_id'] as String?,
        );
      case OutboxOp.patch:
        // An update the policies hide changes nothing, as in Postgres.
        if (was == null || !_owns(uid, c.table, was.data)) return;
        _update(c.table, was.data, {...was.data, ...c.data!}, xid, i);
      case OutboxOp.put:
        final row = {
          ...c.data!,
          'id': c.rowId,
          // The server's own column, the caller by default (TX90).
          if (c.table == 'reminders')
            'created_by': was == null ? uid : was.data['created_by'],
        };
        if (was != null) {
          if (!_owns(uid, c.table, was.data)) {
            _refuse('42501', 'row-level security (ON CONFLICT DO UPDATE)', i);
          }
          _update(c.table, was.data, row, xid, i);
          return;
        }
        final allowed = switch (c.table) {
          'items' => row['created_by'] == uid,
          'pauses' => row['created_by'] == uid && _owns(uid, c.table, row),
          _ => _owns(uid, c.table, row),
        };
        if (!allowed) {
          _refuse('42501', 'new row violates row-level security', i);
        }
        if (c.table == 'settings' &&
            row['id'] != '${row['user_id']}:${row['key']}') {
          _refuse('23514', 'settings id is "<user_id>:<key>"', i);
        }
        if (c.table == 'item_tags' &&
            row['id'] != '${row['item_id']}:${row['tag_id']}') {
          _refuse('23514', 'item_tags id is "<item_id>:<tag_id>"', i);
        }
        _put(c.table, {if (c.table == 'items') 'mode': 'just_me', ...row}, xid);
        if (c.table == 'items') _refreshItemAccess(c.rowId, xid);
      case OutboxOp.call:
        throw StateError('unreachable');
    }
  }

  /// An update through the table's triggers: an item's identity is fixed
  /// (U1, T5); a pause's end only moves earlier and nothing else of it
  /// changes (TX29, L4).
  void _update(
    String table,
    Map<String, Object?> old,
    Map<String, Object?> next,
    int xid,
    int index,
  ) {
    final row = {...next};
    if (table == 'items') {
      for (final k in const ['id', 'structure', 'timezone', 'created_by']) {
        row[k] = old[k];
      }
      row['created_at'] = old['created_at'];
    } else if (table == 'pauses') {
      for (final k in const [
        'item_id',
        'from_date',
        'created_at',
        'created_by',
      ]) {
        row[k] = old[k];
      }
      final was = old['to_date'] as String?;
      final want = row['to_date'] as String?;
      if (was != null && (want == null || want.compareTo(was) > 0)) {
        row['to_date'] = was;
      }
    }
    _put(table, row, xid);
  }

  // ---- Server functions ----------------------------------------------------

  void _call(String uid, PushChange c, int i, int xid) {
    final fn = c.data?['fn'];
    final args = (c.data?['args'] as Map?)?.cast<String, Object?>() ?? {};
    if (fn != 'purge_item') {
      _refuse('42883', 'function $fn does not exist', i);
    }
    _purge(uid, args['p_item_id'] as String, i, xid);
  }

  /// `purge_item` (L3, TX23): only the creator; an item never seen is
  /// already purged.
  void _purge(String uid, String itemId, int i, int xid) {
    final item = _get('items', itemId);
    if (item == null) return;
    if (item.data['created_by'] != uid) {
      _refuse('42501', 'only the creator may purge an item', i);
    }
    for (final m in [..._all('pairing_members')]) {
      if (m.data['item_id'] == itemId && m.data['left_at'] == null) {
        _endPairing(m.data['pairing_id'] as String, xid);
      }
    }
    final audience = {
      for (final a in _all('item_access'))
        if (a.data['item_id'] == itemId) a.data['user_id'] as String,
    };
    for (final table in const [
      'entries',
      'item_versions',
      'item_events',
      'occurrence_overrides',
      'pauses',
      'reminders',
      'item_tags',
      'item_members',
    ]) {
      for (final r in [..._all(table)]) {
        if (r.data['item_id'] == itemId) _remove(table, r.data['id'] as String);
      }
    }
    _tables['invites']?.removeWhere((_, r) => r.data['item_id'] == itemId);
    _remove('items', itemId);
    _removal(xid, PulledRemoval.itemPurged, itemId, audience, itemId: itemId);
    _refreshItemAccess(itemId, xid);
  }

  /// `create_invite`: an invite for one of [uid]'s own items; for Together,
  /// starts the pairing with the goal. Returns the token. Throws
  /// [SyncError] as the real function would.
  String createInvite(
    String uid,
    String itemId,
    String kind, {
    Map<String, Object?>? goal,
  }) => _tx((xid) {
    final item = _get('items', itemId);
    if (item == null || item.data['created_by'] != uid) {
      _refuse('42501', 'only the item\'s creator may invite', 0);
    }
    if (kind == 'together') {
      if (item.data['mode'] == 'shared') {
        _refuse('23514', 'an item is never both shared and together', 0);
      }
      var pairing = _activePairingOf(itemId);
      if (pairing == null) {
        pairing = 'pairing-${_tokens++}';
        _put('pairings', {
          'id': pairing,
          'style': 'collaborate',
          'goal': goal,
          'round': null,
          'created_at': _now,
        }, xid);
        _addPairingMember(pairing, uid, itemId, xid);
      } else if (_activeMembers(pairing).length >= 2) {
        _refuse('23514', 'this item is already kept together', 0);
      }
      _update('items', item.data, {...item.data, 'mode': 'together'}, xid, 0);
    } else if (kind == 'shared') {
      if (item.data['mode'] == 'together') {
        _refuse('23514', 'an item is never both shared and together', 0);
      }
      if (_get('item_members', '$itemId:$uid') == null) {
        _put('item_members', {
          'id': '$itemId:$uid',
          'item_id': itemId,
          'user_id': uid,
          'role': 'creator',
          'joined_at': _now,
          'left_at': null,
        }, xid);
      }
      _update('items', item.data, {...item.data, 'mode': 'shared'}, xid, 0);
      _refreshItemAccess(itemId, xid);
    } else {
      _refuse('22023', 'unknown invite kind $kind', 0);
    }
    final token = 'token-${_tokens++}';
    _put('invites', {
      'id': token,
      'kind': kind,
      'item_id': itemId,
      'created_by': uid,
      'used_by': null,
    }, xid);
    return token;
  });

  /// `accept_invite`: for Together, [itemId] is [uid]'s own copy, already
  /// pushed. Returns the pairing for Together, null for Shared.
  String? acceptInvite(String uid, String token, {String? itemId}) => _tx((
    xid,
  ) {
    final invite = _get('invites', token);
    if (invite == null) _refuse('P0002', 'unknown invite', 0);
    if (invite.data['used_by'] != null) _refuse('23514', 'invite used', 0);
    if (invite.data['created_by'] == uid) {
      _refuse('23514', 'this is your own invite', 0);
    }
    final invited = invite.data['item_id'] as String;
    if (invite.data['kind'] == 'together') {
      final copy = itemId == null ? null : _get('items', itemId);
      if (copy == null || copy.data['created_by'] != uid) {
        _refuse('23503', 'upload your own copy of the item first', 0);
      }
      if (_activePairingOf(itemId!) != null) {
        _refuse('23514', 'your copy is already kept together', 0);
      }
      final pairing = _activePairingOf(invited);
      if (pairing == null) {
        _refuse('23514', 'the inviter is no longer doing this item', 0);
      }
      _addPairingMember(pairing, uid, itemId, xid);
      _update('items', copy.data, {...copy.data, 'mode': 'together'}, xid, 0);
      _put('invites', {...invite.data, 'used_by': uid}, xid);
      return pairing;
    } else {
      _put('item_members', {
        'id': '$invited:$uid',
        'item_id': invited,
        'user_id': uid,
        'role': 'member',
        'joined_at': _now,
        'left_at': null,
      }, xid);
      _copyReminders(invited, xid, from: invite.data['created_by'], to: uid);
      _refreshItemAccess(invited, xid);
      _put('invites', {...invite.data, 'used_by': uid}, xid);
      return null;
    }
  });

  /// The inviter's reminders, as the joiner's own from here on (TX90).
  /// Someone joining again keeps the ones they had.
  void _copyReminders(
    String itemId,
    int xid, {
    required Object? from,
    required String to,
  }) {
    final all = [
      for (final r in _all('reminders'))
        if (r.data['item_id'] == itemId) r.data,
    ];
    if (all.any((r) => r['created_by'] == to)) return;
    for (final r in all) {
      if (r['created_by'] != from) continue;
      final id = 'reminder-${_tokens++}';
      _put('reminders', {
        ...r,
        'id': id,
        'created_by': to,
        'updated_at': _now,
      }, xid);
    }
  }

  /// `leave_item`: a member leaves a Shared item (SO2); the creator purges
  /// instead (L3).
  void leaveItem(String uid, String itemId) => _tx((xid) {
    final m = _get('item_members', '$itemId:$uid');
    if (m == null || m.data['role'] != 'member' || m.data['left_at'] != null) {
      _refuse('42501', 'not a member of this item', 0);
    }
    _put('item_members', {...m.data, 'left_at': _now}, xid);
    _refreshItemAccess(itemId, xid);
  });

  /// `leave_pairing`: ends the pairing for everyone in it (SO10).
  void leavePairing(String uid, String pairingId) => _tx((xid) {
    final mine = _all('pairing_members').any(
      (m) =>
          m.data['pairing_id'] == pairingId &&
          m.data['user_id'] == uid &&
          m.data['left_at'] == null,
    );
    if (!mine) _refuse('42501', 'not in this pairing', 0);
    _endPairing(pairingId, xid);
  });

  String? _activePairingOf(String itemId) {
    for (final m in _all('pairing_members')) {
      if (m.data['item_id'] == itemId && m.data['left_at'] == null) {
        return m.data['pairing_id'] as String;
      }
    }
    return null;
  }

  List<_Row> _activeMembers(String pairingId) => [
    for (final m in _all('pairing_members'))
      if (m.data['pairing_id'] == pairingId && m.data['left_at'] == null) m,
  ];

  void _addPairingMember(String pairingId, String uid, String itemId, int xid) {
    // As the server's index does: one that has not ended per copy (SO10).
    if (_activePairingOf(itemId) != null) {
      _refuse('23505', 'this copy is already in a pairing', 0);
    }
    _put('pairing_members', {
      'id': '$pairingId:$uid',
      'pairing_id': pairingId,
      'user_id': uid,
      'item_id': itemId,
      'joined_at': _now,
      'left_at': null,
    }, xid);
    for (final m in _all('pairing_members')) {
      if (m.data['pairing_id'] == pairingId) {
        _refreshItemAccess(m.data['item_id'] as String, xid);
      }
    }
  }

  void _endPairing(String pairingId, int xid) {
    final members = _activeMembers(pairingId);
    for (final m in members) {
      final item = _get('items', m.data['item_id'] as String);
      if (item != null) {
        _update('items', item.data, {...item.data, 'mode': 'just_me'}, xid, 0);
      }
      _put('pairing_members', {...m.data, 'left_at': _now}, xid);
    }
    for (final m in members) {
      _refreshItemAccess(m.data['item_id'] as String, xid);
    }
  }

  // ---- Derived access (section 5, TX77) -----------------------------------

  /// Brings `item_access` for [itemId] in line with items, item_members and
  /// pairing_members, changing only what differs; then person links.
  void _refreshItemAccess(String itemId, int xid) {
    final want = <String, String>{}; // user -> access
    final item = _get('items', itemId);
    if (item != null) {
      want[item.data['created_by'] as String] = 'own';
      for (final m in _all('item_members')) {
        if (m.data['item_id'] == itemId && m.data['left_at'] == null) {
          want.putIfAbsent(m.data['user_id'] as String, () => 'member');
        }
      }
      final pairing = _activePairingOf(itemId);
      if (pairing != null) {
        for (final m in _activeMembers(pairing)) {
          want.putIfAbsent(m.data['user_id'] as String, () => 'partner');
        }
      }
    }
    final touched = <String>{...want.keys};
    for (final a in [..._all('item_access')]) {
      if (a.data['item_id'] != itemId) continue;
      final user = a.data['user_id'] as String;
      touched.add(user);
      final access = want.remove(user);
      if (access == null) {
        _remove('item_access', a.data['id'] as String);
        _removal(xid, 'item_access', a.data['id'] as String, {
          user,
        }, itemId: itemId);
      } else if (access != a.data['access']) {
        _put('item_access', {...a.data, 'access': access}, xid);
      }
    }
    for (final MapEntry(key: user, value: access) in want.entries) {
      _put('item_access', {
        'id': '$itemId:$user',
        'item_id': itemId,
        'user_id': user,
        'access': access,
      }, xid);
    }
    _refreshPersonLinks(touched, xid);
  }

  void _refreshPersonLinks(Set<String> users, int xid) {
    final byItem = <String, Set<String>>{};
    for (final a in _all('item_access')) {
      byItem
          .putIfAbsent(a.data['item_id'] as String, () => {})
          .add(a.data['user_id'] as String);
    }
    final want = <String>{};
    for (final people in byItem.values) {
      for (final a in people) {
        for (final b in people) {
          if (a != b && (users.contains(a) || users.contains(b))) {
            want.add('$a:$b');
          }
        }
      }
    }
    for (final l in [..._all('person_links')]) {
      final user = l.data['user_id'] as String;
      final person = l.data['person_id'] as String;
      if (!users.contains(user) && !users.contains(person)) continue;
      if (!want.remove(l.data['id'])) {
        _remove('person_links', l.data['id'] as String);
        _removal(xid, 'people', person, {user});
      }
    }
    for (final id in want) {
      final [user, person] = id.split(':');
      _put('person_links', {
        'id': id,
        'user_id': user,
        'person_id': person,
      }, xid);
    }
  }

  /// Everyone whose pull holds [row] of [table] now (for a removal's
  /// audience, TX76).
  Set<String> _readers(String table, Map<String, Object?> row) =>
      switch (table) {
        'settings' => {row['user_id'] as String},
        'categories' || 'tags' => {row['created_by'] as String},
        _ => {
          for (final a in _all('item_access'))
            if (a.data['item_id'] == row['item_id'] &&
                (a.data['access'] == 'own' || a.data['access'] == 'member') &&
                (table != 'reminders' ||
                    a.data['user_id'] == row['created_by']))
              a.data['user_id'] as String,
        },
      };

  // ---- Pull (9.4) ----------------------------------------------------------

  static const _partnerItemColumns = [
    'id',
    'structure',
    'name',
    'colour',
    'icon',
    'timezone',
    'mode',
    'created_by',
    'created_at',
    'preset_id',
  ];
  static const _partnerVersionColumns = [
    'id',
    'item_id',
    'effective_from',
    'schedule',
    'tracks',
    'created_at',
    'created_by',
  ];

  /// The columns of other people's entries (TX27, PV1, PV2): never note,
  /// cost, device, performed_by or duration.
  static const sharedEntryColumns = [
    'id',
    'item_id',
    'user_id',
    'track_id',
    'op',
    'amount',
    'occurred_on',
    'occurred_at',
    'recorded_at',
    'for_period',
    'level',
    'slot',
    'line_id',
    'voids',
    'supersedes',
  ];

  static Map<String, Object?> _only(Map<String, Object?> row, List<String> c) =>
      {for (final k in c) k: row[k]};

  int get _horizon =>
      _open.isEmpty ? _nextXid : _open.reduce((a, b) => a < b ? a : b);

  /// Everything [uid] may read now (the table in 9.4), with the transaction
  /// that last changed each row and, for rows read through access, the one
  /// that granted it.
  Iterable<_Out> _scope(String uid) sync* {
    final access = <String, _Row>{
      for (final a in _all('item_access'))
        if (a.data['user_id'] == uid) a.data['item_id'] as String: a,
    };
    bool own(Object? item) {
      final a = access[item]?.data['access'];
      return a == 'own' || a == 'member';
    }

    for (final r in _all('items')) {
      final a = access[r.data['id']];
      if (a == null) continue;
      if (own(r.data['id'])) {
        yield _Out('items', r.data, r.xid, a.xid);
      } else {
        yield _Out(
          'partner_items',
          _only(r.data, _partnerItemColumns),
          r.xid,
          a.xid,
        );
      }
    }
    for (final table in const [
      'item_versions',
      'item_events',
      'occurrence_overrides',
      'reminders',
      'item_tags',
    ]) {
      for (final r in _all(table)) {
        final a = access[r.data['item_id']];
        if (a == null) continue;
        if (table == 'reminders') {
          if (r.data['created_by'] != uid) continue; // TX90
          yield _Out(table, {...r.data}..remove('created_by'), r.xid, a.xid);
        } else if (own(r.data['item_id'])) {
          yield _Out(table, r.data, r.xid, a.xid);
        } else if (table == 'item_versions') {
          yield _Out(
            'partner_item_versions',
            _only(r.data, _partnerVersionColumns),
            r.xid,
            a.xid,
          );
        }
      }
    }
    for (final r in _all('entries')) {
      if (r.data['user_id'] == uid) {
        // Only with access: a member who left has their entries kept for
        // the others, not sent to them (TX80).
        if (own(r.data['item_id'])) {
          yield _Out('entries', r.data, r.xid, access[r.data['item_id']]!.xid);
        }
      } else if (r.data['visibility'] == 'shared') {
        final a = access[r.data['item_id']];
        if (a != null) {
          yield _Out(
            'shared_entries',
            _only(r.data, sharedEntryColumns),
            r.xid,
            a.xid,
          );
        }
      }
    }
    for (final r in _all('pauses')) {
      final item = r.data['item_id'];
      if (item == null) {
        if (r.data['created_by'] == uid) {
          yield _Out('pauses', r.data, r.xid, null);
        }
      } else if (own(item)) {
        yield _Out('pauses', r.data, r.xid, access[item]!.xid);
      }
    }
    // The person's own, and the week start of whoever made an item they are
    // a member of (SC1a).
    final makers = <Object?, int>{};
    for (final a in access.values) {
      if (a.data['access'] != 'member') continue;
      final maker = _get(
        'items',
        a.data['item_id'] as String,
      )?.data['created_by'];
      final since = makers[maker];
      if (since == null || a.xid > since) makers[maker] = a.xid;
    }
    for (final r in _all('settings')) {
      final user = r.data['user_id'];
      if (user == uid) {
        yield _Out('settings', r.data, r.xid, null);
      } else if (makers[user] case final since?
          when SettingRow.sharedKeys.contains(r.data['key'])) {
        yield _Out('settings', r.data, r.xid, since);
      }
    }
    for (final table in const ['categories', 'tags']) {
      for (final r in _all(table)) {
        if (r.data['created_by'] == uid) yield _Out(table, r.data, r.xid, null);
      }
    }
    for (final a in access.values) {
      yield _Out('item_access', a.data, a.xid, null);
    }
    for (final r in _all('item_members')) {
      final a = access[r.data['item_id']];
      if (a != null) yield _Out('item_members', r.data, r.xid, a.xid);
    }
    final pairings = <String, int>{
      for (final m in _all('pairing_members'))
        if (m.data['user_id'] == uid) m.data['pairing_id'] as String: m.xid,
    };
    for (final r in _all('pairings')) {
      final joined = pairings[r.data['id']];
      if (joined != null) yield _Out('pairings', r.data, r.xid, joined);
    }
    for (final r in _all('pairing_members')) {
      final joined = pairings[r.data['pairing_id']];
      if (joined != null) yield _Out('pairing_members', r.data, r.xid, joined);
    }
    // Cheers to and from the person, also after the pairing ended (SO11).
    for (final r in _all('cheers')) {
      final joined = pairings[r.data['pairing_id']];
      if (joined != null &&
          (r.data['from_user_id'] == uid || r.data['to_user_id'] == uid)) {
        yield _Out('cheers', r.data, r.xid, joined);
      }
    }
    final me = _get('profiles', uid);
    if (me != null) {
      yield _Out(
        'people',
        _only(me.data, const ['id', 'display_name']),
        me.xid,
        null,
      );
    }
    for (final l in _all('person_links')) {
      if (l.data['user_id'] != uid) continue;
      final p = _get('profiles', l.data['person_id'] as String);
      if (p != null) {
        yield _Out(
          'people',
          _only(p.data, const ['id', 'display_name']),
          p.xid,
          l.xid,
        );
      }
    }
  }

  PullPage _pull(String uid, String? cursor, int limit) {
    var from = 0;
    var horizon = _horizon;
    List<Object?>? after;
    if (cursor != null) {
      final c = decodeCursor(cursor);
      from = c['from'] as int;
      horizon = (c['horizon'] as int?) ?? _horizon;
      after = c['after'] as List?;
      // A pull from zero, its later pages included, has missed nothing.
      if (from > 0 && from < _keptFrom) return const PullPage.reset();
    }
    bool inRange(int? x) => x != null && x >= from && x < horizon;

    final found = <(List<Object>, PulledChange)>[];
    for (final o in _scope(uid)) {
      final key = inRange(o.xid)
          ? o.xid
          : inRange(o.grant)
          ? o.grant!
          : null;
      if (key == null) continue;
      found.add((
        [key, o.table, o.row['id'] as String],
        PulledRow(table: o.table, row: {...o.row}),
      ));
    }
    for (final (n, r) in _removals.indexed) {
      if (!inRange(r.xid) || !r.audience.contains(uid)) continue;
      // Removals sort before the rows of their transaction ('' < a table).
      found.add((
        [r.xid, '', n.toString().padLeft(9, '0')],
        PulledRemoval(table: r.table, rowId: r.id, itemId: r.itemId),
      ));
    }
    int compare(List<Object?> a, List<Object?> b) {
      final x = (a[0] as int).compareTo(b[0] as int);
      if (x != 0) return x;
      final y = (a[1] as String).compareTo(b[1] as String);
      if (y != 0) return y;
      return (a[2] as String).compareTo(b[2] as String);
    }

    found.sort((a, b) => compare(a.$1, b.$1));
    final rest = [
      for (final f in found)
        if (after == null || compare(f.$1, after) > 0) f,
    ];
    final size = limit < pageSize ? limit : pageSize;
    final page = rest.take(size).toList();
    final done = rest.length <= size;
    return PullPage(
      changes: [for (final p in page) p.$2],
      cursor: encodeCursor(
        done
            ? {'from': horizon}
            : {'from': from, 'horizon': horizon, 'after': page.last.$1},
      ),
      done: done,
    );
  }
}

/// A push left open by [FakeSyncServer.hold].
class HeldPush {
  HeldPush._(this._commit);
  final void Function() _commit;
  bool _done = false;

  /// Applies the held push now, with the transaction id it was opened with.
  /// Throws [SyncError] if the server refuses it.
  void commit() {
    if (_done) throw StateError('already committed');
    _done = true;
    _commit();
  }
}

class _UserView implements SyncServer {
  _UserView(this._server, this._uid);
  final FakeSyncServer _server;
  final String _uid;

  @override
  Future<void> push(List<PushChange> changes) async =>
      _server._push(_uid, changes);

  @override
  Future<PullPage> pull(String? cursor, {int limit = maxPullChanges}) async =>
      _server._pull(_uid, cursor, limit);
}

class _Row {
  const _Row(this.data, this.xid);
  final Map<String, Object?> data;
  final int xid;
}

class _Removal {
  const _Removal(this.xid, this.table, this.id, this.itemId, this.audience);
  final int xid;
  final String table;
  final String id;
  final String? itemId;
  final Set<String> audience;
}

class _Out {
  const _Out(this.table, this.row, this.xid, this.grant);
  final String table;
  final Map<String, Object?> row;
  final int xid;
  final int? grant;
}
