import 'package:shared_preferences/shared_preferences.dart';

/// What this phone keeps about the signed-in user.
class LocalStorage {
  LocalStorage(this._prefs);

  static Future<LocalStorage> open() async =>
      LocalStorage(await SharedPreferences.getInstance());

  final SharedPreferences _prefs;

  String? getString(String key) => _prefs.getString(key);
  bool getBool(String key) => _prefs.getBool(key) ?? false;
  Future<void> setString(String key, String value) =>
      _prefs.setString(key, value);
  Future<void> setBool(String key, bool value) => _prefs.setBool(key, value);
  Future<void> remove(String key) => _prefs.remove(key);
  Future<void> clear() => _prefs.clear();
}
