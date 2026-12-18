import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'local_cache_service.dart';

LocalCacheStore createLocalCacheStore() => _SqliteCacheStore();

class _SqliteCacheStore implements LocalCacheStore {
  Database? _db;
  bool _usePrefsFallback = false;
  static const String _prefsPrefix = 'pst_io_cache_';

  Future<Database?> _getDb() async {
    if (_usePrefsFallback) return null;
    if (_db != null) return _db;
    try {
      final dbPath = await getDatabasesPath();
      _db = await openDatabase(
        p.join(dbPath, 'ps_tracker_cache.db'),
        version: 1,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE IF NOT EXISTS kv_cache (
              cache_key TEXT PRIMARY KEY,
              payload TEXT NOT NULL,
              updated_at INTEGER NOT NULL
            )
          ''');
        },
      );
      return _db;
    } on MissingPluginException {
      // Headless unit/widget tests without Android/iOS platform channels.
      _usePrefsFallback = true;
      return null;
    } catch (_) {
      _usePrefsFallback = true;
      return null;
    }
  }

  @override
  Future<void> put(String key, String value) async {
    final db = await _getDb();
    if (db == null) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('$_prefsPrefix$key', value);
      return;
    }
    await db.insert(
      'kv_cache',
      {
        'cache_key': key,
        'payload': value,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<String?> get(String key) async {
    final db = await _getDb();
    if (db == null) {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString('$_prefsPrefix$key');
    }
    final rows = await db.query(
      'kv_cache',
      columns: ['payload'],
      where: 'cache_key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['payload']?.toString();
  }

  @override
  Future<void> delete(String key) async {
    final db = await _getDb();
    if (db == null) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('$_prefsPrefix$key');
      return;
    }
    await db.delete('kv_cache', where: 'cache_key = ?', whereArgs: [key]);
  }

  @override
  Future<void> clear() async {
    final db = await _getDb();
    if (db == null) {
      final prefs = await SharedPreferences.getInstance();
      final keys = prefs.getKeys().where((k) => k.startsWith(_prefsPrefix)).toList();
      for (final k in keys) {
        await prefs.remove(k);
      }
      return;
    }
    await db.delete('kv_cache');
  }
}
