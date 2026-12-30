import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Light or dark (UX spec 3.8): as the phone is, or always one of them.
enum Look { phone, light, dark }

/// The person's choice. Kept on this phone and never synced: two phones can
/// want different looks.
class LookSetting extends ValueNotifier<Look> {
  LookSetting([super.value = Look.phone]);

  static const _key = 'look';

  /// What was chosen on this phone; an unknown word is the phone's own.
  static Future<LookSetting> load() async {
    final saved = (await SharedPreferences.getInstance()).getString(_key);
    return LookSetting(
      Look.values.firstWhere((l) => l.name == saved, orElse: () => Look.phone),
    );
  }

  Future<void> choose(Look look) async {
    value = look;
    await (await SharedPreferences.getInstance()).setString(_key, look.name);
  }
}
