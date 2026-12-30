import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:tend_domain/tend_domain.dart';

/// Where Tend's data lives: SQLite on a phone (`SqliteStore`), preferences in
/// the browser; the screens never know the difference.
abstract class TendStore {
  Future<TendBackup> load();

  /// Other people's shared entries, received by sync (TX71). Shared items
  /// are judged on them too (SC1); they are never in [load], so never saved
  /// or exported as the person's own. A store with no sync has none.
  Future<List<Entry>> othersEntries() async => const [];

  /// Who is and was on the Shared items, received by sync (12.2): whose turn
  /// it is goes by it (SO3). A store with no sync has none.
  Future<List<ItemMember>> itemMembers() async => const [];

  /// This phone's id, which every entry it writes carries, or null
  /// for a store that keeps none (the controller then makes one per run).
  Future<String?> deviceId() async => null;

  /// Saves [data]. With [base], the state [data] was made from, a store that
  /// can applies only that change, so rows written to it since [base] was
  /// read are kept (tech spec TX82); otherwise it saves [data] whole.
  Future<void> save(TendBackup data, {TendBackup? base});

  /// Adds [entries], which [next] is the data with. A store that can add
  /// rows on their own does, which is much faster than saving everything
  /// (tech spec section 1); otherwise it saves [next].
  Future<void> appendEntries(List<Entry> entries, TendBackup next) =>
      save(next);

  /// Purges the item [itemId] and all its history (L3, TX23), for the
  /// person [userId]. On a shared item only its creator may.
  Future<void> purgeItem(String itemId, {required String userId}) async =>
      save((await load()).withoutItem(itemId));

  /// What the OS was last told to schedule (TX40), which the next reminder
  /// plan is compared with. A store that cannot remember says none.
  Future<List<ScheduledNotification>> scheduled() async => const [];

  /// Records that [remove] were cancelled and [add] were scheduled.
  Future<void> recordScheduled({
    Iterable<ScheduledNotification> add = const [],
    Iterable<ScheduledNotification> remove = const [],
  }) async {}
}

class MemoryStore implements TendStore {
  MemoryStore([this._data = const TendBackup(), this.others = const []]);
  TendBackup _data;

  /// What [othersEntries] returns; a test sets it as sync would.
  List<Entry> others;

  @override
  Future<List<Entry>> othersEntries() async => others;

  /// What [itemMembers] returns; a test sets it as sync would.
  List<ItemMember> members = const [];

  @override
  Future<List<ItemMember>> itemMembers() async => members;

  @override
  Future<void> purgeItem(String itemId, {required String userId}) async =>
      _data = _data.withoutItem(itemId);
  final _scheduled = <String, ScheduledNotification>{};

  @override
  Future<TendBackup> load() async => _data;

  @override
  Future<String?> deviceId() async => null;

  @override
  Future<void> save(TendBackup data, {TendBackup? base}) async => _data = data;

  @override
  Future<void> appendEntries(List<Entry> entries, TendBackup next) async =>
      _data = next;

  @override
  Future<List<ScheduledNotification>> scheduled() async => [
    ..._scheduled.values,
  ];

  @override
  Future<void> recordScheduled({
    Iterable<ScheduledNotification> add = const [],
    Iterable<ScheduledNotification> remove = const [],
  }) async {
    for (final s in remove) {
      _scheduled.remove(s.key);
    }
    for (final s in add) {
      _scheduled[s.key] = s;
    }
  }
}

/// Saves the whole data set as the export JSON in shared preferences. Works
/// in the browser and on a phone, which is enough until real storage lands.
/// The export format already carries an integrity check, so a damaged save
/// is refused on load rather than half read.
class PrefsStore extends TendStore {
  static const _key = 'tend.data.v2';

  @override
  Future<TendBackup> load() async {
    final prefs = await SharedPreferences.getInstance();
    final text = prefs.getString(_key);
    if (text == null) return const TendBackup();
    return importData(jsonDecode(text)).toAdd;
  }

  @override
  Future<void> save(TendBackup data, {TendBackup? base}) async {
    final prefs = await SharedPreferences.getInstance();
    final json = exportData(data, exportedAt: DateTime.now());
    await prefs.setString(_key, jsonEncode(json));
  }
}
