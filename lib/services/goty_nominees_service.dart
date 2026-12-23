import 'dart:async';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/config/app_config.dart';
import '../core/utils/playstation_platform_filter.dart';
import '../models/game.dart';
import '../models/goty_nominee.dart';
import 'game_metadata_provider.dart';
import 'supabase_service.dart';

/// Result of resolving an official GOTY nominee against existing library/DB
/// records, persistent server mappings, RAWG metadata, or curated fallback.
class ResolvedGotyNominee {
  const ResolvedGotyNominee({
    required this.nominee,
    this.matchedGame,
    this.coverUrl,
    this.source = 'placeholder',
  });

  final GotyNominee nominee;
  final Game? matchedGame;
  final String? coverUrl;

  /// One of: 'library' | 'persistent' | 'database' | 'cache' | 'rawg' | 'curated' | 'placeholder'
  final String source;
}

/// Shared artwork resolution & caching service with:
/// - In-flight request deduplication (concurrent callers share one Future)
/// - Bounded concurrency (max 3 external lookups at a time)
/// - Shared Dio client with sensible timeouts
/// - Persistent Supabase `official_goty_nominees` mapping + local SharedPreferences cache
/// - Exponential backoff retries for transient errors + short 60s failure cooldown
/// - Strict canonical matching (never substitutes wrong editions/remakes)
class GotyNomineesService {
  GotyNomineesService._();
  static final GotyNomineesService instance = GotyNomineesService._();

  static const String _prefsKey = 'goty_nominee_artwork_cache_v2';
  static const int maxConcurrentLookups = 3;
  static const Duration _failureCooldown = Duration(seconds: 60);

  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 6),
      receiveTimeout: const Duration(seconds: 8),
    ),
  );

  final Map<String, ResolvedGotyNominee> _resolvedCache = {};
  final Map<String, Future<ResolvedGotyNominee>> _inFlight = {};
  final Map<String, DateTime> _failedAt = {};
  List<GotyNominee>? _cachedDataset;
  bool _prefsLoaded = false;

  // Lightweight async semaphore to cap concurrent network requests.
  int _activeCount = 0;
  final List<Completer<void>> _waiters = [];

  Future<T> _withConcurrencyLimit<T>(Future<T> Function() task) async {
    if (_activeCount >= maxConcurrentLookups) {
      final completer = Completer<void>();
      _waiters.add(completer);
      await completer.future;
    }
    _activeCount++;
    try {
      return await task();
    } finally {
      _activeCount--;
      if (_waiters.isNotEmpty) {
        _waiters.removeAt(0).complete();
      }
    }
  }

  /// Clears in-memory state (for unit tests).
  void resetForTest() {
    _resolvedCache.clear();
    _inFlight.clear();
    _failedAt.clear();
    _cachedDataset = null;
    _prefsLoaded = false;
    _activeCount = 0;
    _waiters.clear();
  }

  Future<void> _ensurePrefsLoaded() async {
    if (_prefsLoaded) return;
    _prefsLoaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      decoded.forEach((key, value) {
        if (value is Map<String, dynamic>) {
          final cover = value['cover_url']?.toString();
          if (cover != null && cover.isNotEmpty) {
            final title = value['title']?.toString() ?? '';
            final year = (value['year'] as num?)?.toInt() ?? 0;
            final gameId = value['game_id']?.toString() ?? '';
            final extId = value['external_id']?.toString();
            _resolvedCache[key] = ResolvedGotyNominee(
              nominee: GotyNominee(
                year: year,
                gameId: gameId,
                gameTitle: title,
                coverUrl: cover,
              ),
              matchedGame: Game(
                id: gameId,
                title: title,
                coverUrl: cover,
                releaseDate: year > 0 ? DateTime(year) : null,
                externalId: extId,
                source: value['source']?.toString() ?? 'rawg',
              ),
              coverUrl: cover,
              source: 'cache',
            );
          }
        }
      });
    } catch (e) {
      debugPrint('GOTY artwork cache load skipped: $e');
    }
  }

  Future<void> _persistCacheEntry(String key, ResolvedGotyNominee res) async {
    final cover = res.coverUrl;
    if (cover == null || cover.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      final map = raw != null && raw.isNotEmpty
          ? Map<String, dynamic>.from(jsonDecode(raw) as Map)
          : <String, dynamic>{};
      map[key] = {
        'game_id': res.matchedGame?.id ?? res.nominee.gameId,
        'external_id': res.matchedGame?.externalId,
        'title': res.matchedGame?.title ?? res.nominee.gameTitle,
        'year': res.matchedGame?.releaseDate?.year ?? res.nominee.year,
        'cover_url': cover,
        'source': res.source,
      };
      await prefs.setString(_prefsKey, jsonEncode(map));
    } catch (e) {
      debugPrint('GOTY artwork cache write skipped: $e');
    }
  }

  String _cacheKey(GotyNominee n) =>
      '${n.year}::${GotyNominee.normalizeTitle(n.gameTitle)}';

  Future<List<GotyNominee>> fetchAllNominees() async {
    if (_cachedDataset != null) return _cachedDataset!;
    final client = SupabaseService.instance.client;
    if (client != null) {
      try {
        final rows = await client
            .from('official_goty_nominees')
            .select()
            .order('year', ascending: false);
        final list = (rows as List<dynamic>)
            .whereType<Map<String, dynamic>>()
            .map(GotyNominee.fromJson)
            .toList();
        if (list.isNotEmpty) {
          _cachedDataset = list;
          return list;
        }
      } catch (e) {
        debugPrint('GOTY nominees DB fetch failed (using static dataset): $e');
      }
    }
    _cachedDataset = kOfficialGotyNominees;
    return kOfficialGotyNominees;
  }

  /// Synchronous Priority-1 check against the user's loaded library AND any
  /// persistent server artwork URL already present on the nominee row.
  ResolvedGotyNominee? matchInstantSync(
    GotyNominee nominee,
    List<Game> localGames,
  ) {
    final libMatch = GotyNominee.findBestMatchingGame(
      nominee,
      localGames,
      requireCover: true,
    );
    if (libMatch != null) {
      return ResolvedGotyNominee(
        nominee: nominee,
        matchedGame: libMatch,
        coverUrl: libMatch.coverUrl,
        source: 'library',
      );
    }

    if (nominee.hasVerifiedArtwork) {
      return ResolvedGotyNominee(
        nominee: nominee,
        matchedGame: Game(
          id: nominee.canonicalGameId ?? nominee.gameId,
          title: nominee.gameTitle,
          coverUrl: nominee.coverUrl,
          releaseDate: DateTime(nominee.year),
          externalId: nominee.externalGameId,
          source: nominee.externalProvider ?? 'tga_nominee',
        ),
        coverUrl: nominee.coverUrl,
        source: 'persistent',
      );
    }

    final key = _cacheKey(nominee);
    final cached = _resolvedCache[key];
    if (cached != null && (cached.coverUrl?.isNotEmpty ?? false)) {
      return cached;
    }

    // Built-in curated PlayStation catalog check (instant, zero network calls).
    final curatedMatch = GotyNominee.findBestMatchingGame(
      nominee,
      curatedPlayStationCatalog,
      requireCover: true,
    );
    if (curatedMatch != null) {
      return ResolvedGotyNominee(
        nominee: nominee,
        matchedGame: curatedMatch,
        coverUrl: curatedMatch.coverUrl,
        source: 'curated',
      );
    }

    return null;
  }

  /// Full 3-tier resolution with deduplication, bounded concurrency, exponential
  /// backoff retries, and short cooldown for failed lookups.
  Future<ResolvedGotyNominee> resolveNominee(
    GotyNominee nominee, {
    required List<Game> localGames,
    Future<List<Game>> Function(String query)? databaseLookup,
    Future<List<Game>> Function(String query)? rawgLookup,
    List<Game>? curatedFallback,
    int maxRetries = 2,
    bool ignoreCooldown = false,
  }) async {
    // Tier 1A: User's library (always highest priority so artwork matches Library).
    final libMatch = GotyNominee.findBestMatchingGame(
      nominee,
      localGames,
      requireCover: true,
    );
    if (libMatch != null) {
      return ResolvedGotyNominee(
        nominee: nominee,
        matchedGame: libMatch,
        coverUrl: libMatch.coverUrl,
        source: 'library',
      );
    }

    // Tier 1B: Persistent server mapping attached directly to the nominee row.
    if (nominee.hasVerifiedArtwork) {
      return ResolvedGotyNominee(
        nominee: nominee,
        matchedGame: Game(
          id: nominee.canonicalGameId ?? nominee.gameId,
          title: nominee.gameTitle,
          coverUrl: nominee.coverUrl,
          releaseDate: DateTime(nominee.year),
          externalId: nominee.externalGameId,
          source: nominee.externalProvider ?? 'tga_nominee',
        ),
        coverUrl: nominee.coverUrl,
        source: 'persistent',
      );
    }

    await _ensurePrefsLoaded();
    final key = _cacheKey(nominee);

    final cached = _resolvedCache[key];
    if (cached != null && (cached.coverUrl?.isNotEmpty ?? false)) {
      return cached;
    }

    // Deduplicate concurrent requests for the same nominee.
    final existing = _inFlight[key];
    if (existing != null) return existing;

    // Avoid hammering external APIs if this exact nominee just failed recently.
    final lastFailure = _failedAt[key];
    if (!ignoreCooldown &&
        lastFailure != null &&
        DateTime.now().difference(lastFailure) < _failureCooldown) {
      return ResolvedGotyNominee(nominee: nominee, source: 'placeholder');
    }

    final future = _withConcurrencyLimit(
      () => _performLookup(
        key: key,
        nominee: nominee,
        databaseLookup: databaseLookup,
        rawgLookup: rawgLookup,
        curatedFallback: curatedFallback ?? curatedPlayStationCatalog,
        maxRetries: maxRetries,
      ),
    );
    _inFlight[key] = future;
    try {
      return await future;
    } finally {
      _inFlight.remove(key);
    }
  }

  Future<ResolvedGotyNominee> _performLookup({
    required String key,
    required GotyNominee nominee,
    Future<List<Game>> Function(String query)? databaseLookup,
    Future<List<Game>> Function(String query)? rawgLookup,
    required List<Game> curatedFallback,
    required int maxRetries,
  }) async {
    // Tier 1C: Global Supabase `public.games` table (full exact title search).
    try {
      final dbCandidates = databaseLookup != null
          ? await databaseLookup(nominee.gameTitle)
          : await _querySupabaseGames(nominee.gameTitle);
      final dbMatch = GotyNominee.findBestMatchingGame(
        nominee,
        dbCandidates,
        requireCover: true,
      );
      if (dbMatch != null) {
        final resolved = ResolvedGotyNominee(
          nominee: nominee,
          matchedGame: dbMatch,
          coverUrl: dbMatch.coverUrl,
          source: 'database',
        );
        _resolvedCache[key] = resolved;
        _failedAt.remove(key);
        await _persistCacheEntry(key, resolved);
        return resolved;
      }
    } catch (e) {
      debugPrint('GOTY DB lookup failed for "${nominee.gameTitle}": $e');
    }

    // Tier 2: RAWG metadata search (all platforms allowed strictly for official
    // GOTY nominees) with exponential backoff retry on transient errors.
    for (var attempt = 0; attempt <= maxRetries; attempt++) {
      try {
        final rawgCandidates = rawgLookup != null
            ? await rawgLookup(nominee.gameTitle)
            : await _searchRawgAnyPlatform(nominee.gameTitle);
        final rawgMatch = GotyNominee.findBestMatchingGame(
          nominee,
          rawgCandidates,
          requireCover: true,
        );
        if (rawgMatch != null) {
          final resolved = ResolvedGotyNominee(
            nominee: nominee,
            matchedGame: rawgMatch,
            coverUrl: rawgMatch.coverUrl,
            source: 'rawg',
          );
          _resolvedCache[key] = resolved;
          _failedAt.remove(key);
          await _persistCacheEntry(key, resolved);
          return resolved;
        }
        // Successful empty/non-matching response — stop retrying.
        break;
      } catch (e) {
        debugPrint(
          'GOTY RAWG lookup attempt ${attempt + 1} failed for "${nominee.gameTitle}": $e',
        );
        if (attempt < maxRetries) {
          await Future<void>.delayed(
            Duration(milliseconds: 350 * (attempt + 1)),
          );
        }
      }
    }

    // Tier 3: Existing built-in curated PlayStation catalog (reliable offline fallback).
    final curatedMatch = GotyNominee.findBestMatchingGame(
      nominee,
      curatedFallback,
      requireCover: true,
    );
    if (curatedMatch != null) {
      final resolved = ResolvedGotyNominee(
        nominee: nominee,
        matchedGame: curatedMatch,
        coverUrl: curatedMatch.coverUrl,
        source: 'curated',
      );
      _resolvedCache[key] = resolved;
      _failedAt.remove(key);
      await _persistCacheEntry(key, resolved);
      return resolved;
    }

    // Short cooldown only — never permanently blocks future retries.
    _failedAt[key] = DateTime.now();
    return ResolvedGotyNominee(
      nominee: nominee,
      matchedGame: null,
      coverUrl: null,
      source: 'placeholder',
    );
  }

  Future<List<Game>> _querySupabaseGames(String title) async {
    final client = SupabaseService.instance.client;
    if (client == null) return const [];
    final clean = title.trim().replaceAll('%', '');
    if (clean.isEmpty) return const [];

    // Use the FULL title so "Final Fantasy VII Rebirth" doesn't get buried
    // beneath unrelated Final Fantasy titles.
    final rows = await client
        .from('games')
        .select()
        .ilike('title', '%$clean%')
        .limit(12);

    final parsed = (rows as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .map(Game.fromJson)
        .toList();
    if (parsed.isNotEmpty) return parsed;

    // Fallback when colon/punctuation formatting differs (e.g. "Alan Wake II").
    final normalized = GotyNominee.normalizeTitle(clean);
    if (normalized.isNotEmpty && normalized != clean.toLowerCase()) {
      final altRows = await client
          .from('games')
          .select()
          .ilike('title', '%$normalized%')
          .limit(12);
      return (altRows as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .map(Game.fromJson)
          .toList();
    }
    return const [];
  }

  Future<List<Game>> _searchRawgAnyPlatform(String title) async {
    if (AppConfig.isSupabaseConfigured) {
      final res = await _dio.get<Map<String, dynamic>>(
        '${AppConfig.supabaseUrl}/functions/v1/game-search',
        queryParameters: {
          'q': title,
          'ordering': '-added',
          'page_size': '10',
          'include_all_platforms': 'true',
        },
        options: Options(headers: {'apikey': AppConfig.supabaseAnonKey}),
      );
      final results = res.data?['results'] as List<dynamic>?;
      final source = res.data?['source']?.toString();
      if (results != null && source != 'unconfigured') {
        return _parseRawgCandidates(results);
      }
    }

    if (AppConfig.hasRawgApiKey) {
      final res = await _dio.get<Map<String, dynamic>>(
        'https://api.rawg.io/api/games',
        queryParameters: {
          'key': AppConfig.rawgApiKey,
          'search': title,
          'ordering': '-added',
          'page_size': '10',
        },
      );
      final results = res.data?['results'] as List<dynamic>?;
      if (results != null) {
        return _parseRawgCandidates(results);
      }
    }

    return const [];
  }

  static List<Game> _parseRawgCandidates(List<dynamic> results) {
    final out = <Game>[];
    for (final item in results) {
      if (item is! Map<String, dynamic>) continue;
      final cover = item['background_image']?.toString();
      final psPlatforms =
          PlayStationPlatformFilter.extractFromRawg(item['platforms']);
      out.add(
        Game(
          id: 'rawg_${item['id']}',
          slug: item['slug']?.toString(),
          title: item['name']?.toString() ?? 'Untitled',
          coverUrl: cover,
          backdropUrl: cover,
          releaseDate: item['released'] != null
              ? DateTime.tryParse(item['released'].toString())
              : null,
          platforms: psPlatforms,
          source: 'rawg',
          externalId: item['id']?.toString(),
          metacriticScore: (item['metacritic'] as num?)?.toInt(),
        ),
      );
    }
    return out;
  }
}
