import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:tend_domain/tend_domain.dart';

/// Where Tend's data lives. The Android build will swap this for a
/// PowerSync-backed implementation; the screens never know the difference.
abstract class TendStore {
  Future<TendBackup> load();
  Future<void> save(TendBackup data);
}

class MemoryStore implements TendStore {
  MemoryStore([this._data = const TendBackup()]);
  TendBackup _data;

  @override
  Future<TendBackup> load() async => _data;

  @override
  Future<void> save(TendBackup data) async => _data = data;
}

/// Saves the whole data set as the export JSON in shared preferences. Works
/// in the browser and on a phone, which is enough until real storage lands.
/// The export format already carries an integrity check, so a damaged save
/// is refused on load rather than half read.
class PrefsStore implements TendStore {
  static const _key = 'tend.data.v2';

  @override
  Future<TendBackup> load() async {
    final prefs = await SharedPreferences.getInstance();
    final text = prefs.getString(_key);
    if (text == null) return const TendBackup();
    return importData(jsonDecode(text)).toAdd;
  }

  @override
  Future<void> save(TendBackup data) async {
    final prefs = await SharedPreferences.getInstance();
    final json = exportData(data, exportedAt: DateTime.now());
    await prefs.setString(_key, jsonEncode(json));
  }
}
