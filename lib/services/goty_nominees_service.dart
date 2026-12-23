import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/config/app_config.dart';
import '../core/utils/playstation_platform_filter.dart';
import '../models/game.dart';
import '../models/goty_nominee.dart';
import 'supabase_service.dart';

/// Result of resolving an official GOTY nominee against existing library/DB
/// records or RAWG metadata.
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
  final String source; // 'library' | 'database' | 'cache' | 'rawg' | 'placeholder'
}

/// Loads official historical GOTY nominees (Supabase table when available,
/// falling back to the built-in 2014–2026 dataset) and resolves canonical
/// game records + artwork using a strict 3-tier strategy:
///   1. User's Library (instant, zero network calls) & global Supabase `games`
///   2. RAWG API via `game-search` Edge Function (`include_all_platforms=true`)
///      with retry on temporary failures
///   3. Clean fallback placeholder (never caches transient network errors!)
class GotyNomineesService {
  GotyNomineesService._();
  static final GotyNomineesService instance = GotyNomineesService._();

  static const String _prefsKey = 'goty_nominee_artwork_cache_v1';

  final Map<String, ResolvedGotyNominee> _resolvedCache = {};
  List<GotyNominee>? _cachedDataset;
  bool _prefsLoaded = false;

  /// Clears in-memory cache (for unit tests).
  void resetForTest() {
    _resolvedCache.clear();
    _cachedDataset = null;
    _prefsLoaded = false;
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
    } catch (_) {
      // Ignore corrupt local cache safely.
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
    } catch (_) {
      // Non-fatal: keep in-memory cache working.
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
      } catch (_) {
        // Migration 0013 may not be applied yet; use static dataset.
      }
    }
    _cachedDataset = kOfficialGotyNominees;
    return kOfficialGotyNominees;
  }

  /// Synchronous Priority-1 check against the user's loaded library so covers
  /// appear on frame 1 without waiting on network calls.
  ResolvedGotyNominee? matchFromLibrarySync(
    GotyNominee nominee,
    List<Game> localGames,
  ) {
    final matched = GotyNominee.findBestMatchingGame(
      nominee,
      localGames,
      requireCover: true,
    );
    if (matched != null) {
      return ResolvedGotyNominee(
        nominee: nominee,
        matchedGame: matched,
        coverUrl: matched.coverUrl,
        source: 'library',
      );
    }
    return null;
  }

  /// Full 3-tier resolution with retry on temporary failures.
  /// Never permanently caches a failed network lookup as `null`.
  Future<ResolvedGotyNominee> resolveNominee(
    GotyNominee nominee, {
    required List<Game> localGames,
    Future<List<Game>> Function(String query)? databaseLookup,
    Future<List<Game>> Function(String query)? rawgLookup,
    int maxRetries = 2,
  }) async {
    // Tier 1A: User's library (always highest priority so artwork matches Library).
    final libraryMatch = matchFromLibrarySync(nominee, localGames);
    if (libraryMatch != null) {
      return libraryMatch;
    }

    await _ensurePrefsLoaded();
    final key = _cacheKey(nominee);
    final cached = _resolvedCache[key];
    if (cached != null && (cached.coverUrl?.isNotEmpty ?? false)) {
      return cached;
    }

    // Tier 1B: Global Supabase `public.games` table.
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
        await _persistCacheEntry(key, resolved);
        return resolved;
      }
    } catch (_) {
      // Fall through to RAWG lookup without caching failure.
    }

    // Tier 2: RAWG metadata search (allows all platforms strictly for official
    // GOTY nominees such as Zelda/Mario/Metroid) with retry on transient errors.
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
          await _persistCacheEntry(key, resolved);
          return resolved;
        }
        // Successful empty/non-matching response — no need to retry.
        break;
      } catch (_) {
        if (attempt < maxRetries) {
          await Future<void>.delayed(Duration(milliseconds: 350 * (attempt + 1)));
        }
      }
    }

    // Tier 3: Clean placeholder (NOT permanently cached so temporary network
    // failures automatically retry on the next visit).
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
    final baseWord = GotyNominee.stripEditionSuffix(
      GotyNominee.normalizeTitle(clean),
    ).split(' ').take(2).join(' ');
    final queryTerm = baseWord.isNotEmpty ? baseWord : clean;

    final rows = await client
        .from('games')
        .select()
        .ilike('title', '%$queryTerm%')
        .limit(12);

    return (rows as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .map(Game.fromJson)
        .toList();
  }

  Future<List<Game>> _searchRawgAnyPlatform(String title) async {
    final dio = Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 7),
      receiveTimeout: const Duration(seconds: 10),
    ));

    if (AppConfig.isSupabaseConfigured) {
      final res = await dio.get<Map<String, dynamic>>(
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
      final res = await dio.get<Map<String, dynamic>>(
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
