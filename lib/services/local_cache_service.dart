import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'local_cache_store_stub.dart'
    if (dart.library.io) 'local_cache_store_io.dart'
    if (dart.library.js_interop) 'local_cache_store_web.dart';

/// Hybrid local cache service:
/// - SQLite (`sqflite`) on Android / mobile / desktop
/// - SharedPreferences JSON store on Flutter Web
class LocalCacheService {
  LocalCacheService._();
  static final LocalCacheService instance = LocalCacheService._();

  final LocalCacheStore _store = createLocalCacheStore();

  Future<void> writeJson(String key, Object value) async {
    final encoded = jsonEncode(value);
    await _store.put(key, encoded);
  }

  Future<dynamic> readJson(String key) async {
    final raw = await _store.get(key);
    if (raw == null || raw.isEmpty) return null;
    try {
      return jsonDecode(raw);
    } catch (_) {
      return null;
    }
  }

  Future<void> remove(String key) => _store.delete(key);

  Future<void> clearAll() => _store.clear();

  Future<void> setPrefString(String key, String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, value);
  }

  Future<String?> getPrefString(String key) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(key);
  }

  Future<void> setPrefBool(String key, bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, value);
  }

  Future<bool?> getPrefBool(String key) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(key);
  }
}

abstract class LocalCacheStore {
  Future<void> put(String key, String value);
  Future<String?> get(String key);
  Future<void> delete(String key);
  Future<void> clear();
}
