import '../models/game.dart';
import '../models/goty_nominee.dart';
import 'game_metadata_provider.dart';
import 'supabase_service.dart';

/// Loads official historical GOTY nominees (Supabase table when available,
/// falling back to the built-in 2014–2026 dataset) and caches cover lookups.
class GotyNomineesService {
  GotyNomineesService._();
  static final GotyNomineesService instance = GotyNomineesService._();

  final Map<String, String?> _coverCache = {};
  List<GotyNominee>? _cachedDataset;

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

  /// Resolves an exact cover URL for a nominee from the user's library first,
  /// then (optionally) from the metadata provider matching title + release year.
  /// Never returns unrelated artwork when no exact match is found.
  Future<String?> resolveCoverUrl(
    GotyNominee nominee, {
    required List<Game> localGames,
    GameMetadataProvider? metadataProvider,
  }) async {
    final cacheKey = '${nominee.year}::${GotyNominee.normalizeTitle(nominee.gameTitle)}';
    if (_coverCache.containsKey(cacheKey)) return _coverCache[cacheKey];

    final normTarget = GotyNominee.normalizeTitle(nominee.gameTitle);

    // 1. Check user's library first (exact normalized title match).
    for (final g in localGames) {
      if (GotyNominee.normalizeTitle(g.title) == normTarget &&
          (g.coverUrl?.isNotEmpty ?? false)) {
        _coverCache[cacheKey] = g.coverUrl;
        return g.coverUrl;
      }
    }

    // 2. Optionally query metadata provider (strict title + release-year check).
    if (metadataProvider != null) {
      try {
        final res = await metadataProvider.searchGames(nominee.gameTitle);
        for (final g in res.games) {
          final normCandidate = GotyNominee.normalizeTitle(g.title);
          if (normCandidate != normTarget) continue;
          final year = g.releaseDate?.year;
          if (year != null && (year - nominee.year).abs() > 1) continue;
          if (g.coverUrl?.isNotEmpty ?? false) {
            _coverCache[cacheKey] = g.coverUrl;
            return g.coverUrl;
          }
        }
      } catch (_) {
        // Return null cleanly rather than showing wrong cover art.
      }
    }

    _coverCache[cacheKey] = null;
    return null;
  }
}
