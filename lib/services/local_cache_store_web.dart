import 'package:shared_preferences/shared_preferences.dart';
import 'local_cache_service.dart';

LocalCacheStore createLocalCacheStore() => _WebPrefsCacheStore();

class _WebPrefsCacheStore implements LocalCacheStore {
  static const String _prefix = 'pst_cache_';

  @override
  Future<void> put(String key, String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('$_prefix$key', value);
  }

  @override
  Future<String?> get(String key) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('$_prefix$key');
  }

  @override
  Future<void> delete(String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('$_prefix$key');
  }

  @override
  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    final keys = prefs.getKeys().where((k) => k.startsWith(_prefix)).toList();
    for (final k in keys) {
      await prefs.remove(k);
    }
  }
}
