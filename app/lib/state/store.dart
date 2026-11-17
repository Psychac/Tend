import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:tend_domain/tend_domain.dart';

/// Where Tend's data lives. The Android build will swap this for a
/// PowerSync-backed implementation; the screens never know the difference.
abstract class TendStore {
  Future<TendData> load();
  Future<void> save(TendData data);
}

class MemoryStore implements TendStore {
  MemoryStore([this._data = const TendData()]);
  TendData _data;

  @override
  Future<TendData> load() async => _data;

  @override
  Future<void> save(TendData data) async => _data = data;
}

/// Saves the whole data set as the export JSON in shared preferences. Works
/// in the browser and on a phone, which is enough until real storage lands.
class PrefsStore implements TendStore {
  static const _key = 'tend.data.v1';

  @override
  Future<TendData> load() async {
    final prefs = await SharedPreferences.getInstance();
    final text = prefs.getString(_key);
    if (text == null) return const TendData();
    return importData(jsonDecode(text) as Map<String, dynamic>);
  }

  @override
  Future<void> save(TendData data) async {
    final prefs = await SharedPreferences.getInstance();
    final json = exportData(data, exportedAt: DateTime.now());
    await prefs.setString(_key, jsonEncode(json));
  }
}
