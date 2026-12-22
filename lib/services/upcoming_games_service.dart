import 'package:dio/dio.dart';
import '../core/config/app_config.dart';
import '../models/upcoming_game.dart';
import 'supabase_service.dart';

class UpcomingGamesResult {
  const UpcomingGamesResult({
    required this.games,
    required this.sourceLabel,
    this.note,
  });

  final List<UpcomingGame> games;
  final String sourceLabel;
  final String? note;
}

/// Modular abstraction so RAWG can later be replaced or augmented with IGDB
/// without changing the Prediction Arena UI.
abstract class UpcomingGamesDataSource {
  Future<UpcomingGamesResult> fetchUpcoming();
}

/// Server-side only RAWG adapter: never exposes API keys in Flutter client code.
/// 1. Reads cached records from Supabase `upcoming_games`.
/// 2. Optionally fetches live future PlayStation releases from the
///    `game-search?mode=upcoming` Edge Function (never invents fake games).
class RawgEdgeUpcomingDataSource implements UpcomingGamesDataSource {
  RawgEdgeUpcomingDataSource({Dio? dio})
      : _dio = dio ??
            Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 8),
              receiveTimeout: const Duration(seconds: 12),
            ));

  final Dio _dio;

  static List<UpcomingGame> deduplicate(List<UpcomingGame> raw) {
    final seen = <String>{};
    final out = <UpcomingGame>[];
    for (final g in raw) {
      final key = '${g.externalSource}::${g.externalId}';
      if (g.externalId.isEmpty || seen.contains(key)) continue;
      seen.add(key);
      out.add(g);
    }
    return out;
  }

  static UpcomingGame parseRawgItem(Map<String, dynamic> raw) {
    final platformsRaw = raw['platforms'] as List<dynamic>? ?? const [];
    final platforms = platformsRaw
        .map((p) => (p as Map<String, dynamic>)['platform']?['name']?.toString())
        .whereType<String>()
        .where((name) {
          final lower = name.toLowerCase();
          return lower.contains('playstation') || lower.startsWith('ps');
        })
        .map(_normalizePlatform)
        .toSet()
        .toList();

    final releasedStr = raw['released']?.toString();
    final releaseDate =
        releasedStr != null && releasedStr.isNotEmpty
            ? DateTime.tryParse(releasedStr)
            : null;
    final isTba = raw['tba'] == true || releaseDate == null;

    return UpcomingGame(
      id: 'rawg_${raw['id']}',
      externalSource: 'rawg',
      externalId: '${raw['id']}',
      title: raw['name']?.toString() ?? 'Untitled',
      coverUrl: raw['background_image']?.toString(),
      backdropUrl: raw['background_image']?.toString(),
      releaseDate: releaseDate,
      isTba: isTba,
      platforms: platforms.isEmpty ? const ['PS5'] : platforms,
      predictionStatus: PredictionStatus.open,
    );
  }

  static String _normalizePlatform(String name) {
    final lower = name.toLowerCase();
    if (lower.contains('playstation 5') || lower == 'ps5') return 'PS5';
    if (lower.contains('playstation 4') || lower == 'ps4') return 'PS4';
    if (lower.contains('playstation 3') || lower == 'ps3') return 'PS3';
    if (lower.contains('vita')) return 'PS Vita';
    if (lower.contains('psp')) return 'PSP';
    return name;
  }

  @override
  Future<UpcomingGamesResult> fetchUpcoming() async {
    final client = SupabaseService.instance.client;
    List<UpcomingGame> cached = const [];

    if (client != null) {
      try {
        final rows = await client
            .from('upcoming_games')
            .select()
            .order('release_date', ascending: true, nullsFirst: false);
        cached = (rows as List<dynamic>)
            .whereType<Map<String, dynamic>>()
            .map(UpcomingGame.fromJson)
            .toList();
      } catch (_) {
        // Table may not exist yet if migration 0010 has not been executed.
      }
    }

    if (AppConfig.isSupabaseConfigured) {
      try {
        final res = await _dio.get<Map<String, dynamic>>(
          '${AppConfig.supabaseUrl}/functions/v1/game-search',
          queryParameters: const {
            'mode': 'upcoming',
            'ordering': '-added',
            'page_size': '30',
          },
          options: Options(headers: {'apikey': AppConfig.supabaseAnonKey}),
        );
        final cachedRows = res.data?['cached_games'] as List<dynamic>?;
        final results = res.data?['results'] as List<dynamic>?;
        final source = res.data?['source']?.toString();

        if (cachedRows != null && cachedRows.isNotEmpty) {
          final synced = deduplicate(
            cachedRows
                .whereType<Map<String, dynamic>>()
                .map(UpcomingGame.fromJson)
                .toList(),
          );
          final byKey = <String, UpcomingGame>{
            for (final g in cached) '${g.externalSource}::${g.externalId}': g,
            for (final g in synced) '${g.externalSource}::${g.externalId}': g,
          };
          return UpcomingGamesResult(
            games: byKey.values.toList(),
            sourceLabel: 'RAWG (Edge Function)',
          );
        }

        if (results != null && results.isNotEmpty) {
          final live = deduplicate(
            results
                .whereType<Map<String, dynamic>>()
                .map(parseRawgItem)
                .toList(),
          );
          final byKey = <String, UpcomingGame>{
            for (final g in live) '${g.externalSource}::${g.externalId}': g,
            // Preserve verified DB records (Metascore/status/notes) over live metadata.
            for (final g in cached) '${g.externalSource}::${g.externalId}': g,
          };
          return UpcomingGamesResult(
            games: byKey.values.toList(),
            sourceLabel: 'RAWG (Edge Function)',
          );
        }

        if (source == 'unconfigured') {
          return UpcomingGamesResult(
            games: deduplicate(cached),
            sourceLabel: cached.isNotEmpty ? 'Supabase Cache' : 'Unconfigured',
            note:
                'RAWG_API_KEY is not set in Supabase Edge Function secrets yet.',
          );
        }
      } catch (_) {
        // Return cached DB records honestly without fabricating fake games.
      }
    }

    return UpcomingGamesResult(
      games: deduplicate(cached),
      sourceLabel: cached.isNotEmpty ? 'Supabase Cache' : 'No Live Feed',
      note: cached.isEmpty
          ? 'Apply migration 0010 and set RAWG_API_KEY in Edge Function secrets to load real upcoming PlayStation releases.'
          : null,
    );
  }
}
