import 'package:dio/dio.dart';
import '../core/config/app_config.dart';
import '../core/utils/playstation_platform_filter.dart';
import '../models/game.dart';

enum DiscoverCategory {
  popular('Popular on PlayStation'),
  upcoming('Upcoming Releases'),
  topRated('Critically Acclaimed'),
  hiddenGems('Hidden Gems'),
  mostPlatinumed('Trophy Hunter Favorites');

  const DiscoverCategory(this.label);
  final String label;
}

class MetadataSearchResult {
  const MetadataSearchResult({
    required this.games,
    required this.sourceLabel,
    this.isFallback = false,
  });

  final List<Game> games;
  final String sourceLabel;
  final bool isFallback;
}

abstract class GameMetadataProvider {
  Future<MetadataSearchResult> searchGames(String query);
  Future<MetadataSearchResult> fetchCategory(DiscoverCategory category);
}

/// Composite provider:
/// 1. Tries Supabase `game-search` Edge Function (keeps RAWG key server-side)
/// 2. Falls back to direct RAWG free API if `RAWG_API_KEY` is provided via `--dart-define`
/// 3. Falls back to built-in curated PlayStation catalog (no external dependency)
class CompositeGameMetadataProvider implements GameMetadataProvider {
  CompositeGameMetadataProvider({Dio? dio})
      : _dio = dio ??
            Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 8),
              receiveTimeout: const Duration(seconds: 10),
            ));

  final Dio _dio;

  @override
  Future<MetadataSearchResult> searchGames(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      return fetchCategory(DiscoverCategory.popular);
    }

    final live = await _tryRemoteRawg(query: trimmed, ordering: '-added');
    if (live != null) {
      return MetadataSearchResult(
        games: live,
        sourceLabel: 'RAWG Metadata API',
      );
    }

    final q = trimmed.toLowerCase();
    final filtered = _curatedPlayStationCatalog.where((g) {
      if (!PlayStationPlatformFilter.hasPlayStationPlatform(g.platforms)) {
        return false;
      }
      return g.title.toLowerCase().contains(q) ||
          g.genres.any((genre) => genre.toLowerCase().contains(q)) ||
          (g.developer?.toLowerCase().contains(q) ?? false);
    }).toList();

    return MetadataSearchResult(
      games: filtered,
      sourceLabel: 'Local PlayStation Catalog',
      isFallback: true,
    );
  }

  @override
  Future<MetadataSearchResult> fetchCategory(DiscoverCategory category) async {
    final ordering = switch (category) {
      DiscoverCategory.popular => '-added',
      DiscoverCategory.upcoming => '-released',
      DiscoverCategory.topRated => '-metacritic',
      DiscoverCategory.hiddenGems => '-rating',
      DiscoverCategory.mostPlatinumed => '-added',
    };

    final live = await _tryRemoteRawg(ordering: ordering);
    if (live != null) {
      return MetadataSearchResult(
        games: live,
        sourceLabel: 'RAWG Metadata API',
      );
    }

    final items = switch (category) {
      DiscoverCategory.popular => _curatedPlayStationCatalog.take(8).toList(),
      DiscoverCategory.upcoming => _curatedUpcomingCatalog,
      DiscoverCategory.topRated => [..._curatedPlayStationCatalog]
        ..sort((a, b) => (b.metacriticScore ?? 0).compareTo(a.metacriticScore ?? 0)),
      DiscoverCategory.hiddenGems => _curatedHiddenGems,
      DiscoverCategory.mostPlatinumed => _curatedMostPlatinumed,
    }
        .where(
          (g) => PlayStationPlatformFilter.hasPlayStationPlatform(g.platforms),
        )
        .toList();

    return MetadataSearchResult(
      games: items,
      sourceLabel: 'Local PlayStation Catalog',
      isFallback: true,
    );
  }

  Future<List<Game>?> _tryRemoteRawg({
    String? query,
    required String ordering,
  }) async {
    try {
      if (AppConfig.isSupabaseConfigured) {
        final res = await _dio.get<Map<String, dynamic>>(
          '${AppConfig.supabaseUrl}/functions/v1/game-search',
          queryParameters: {
            if (query != null && query.isNotEmpty) 'q': query,
            'ordering': ordering,
            'page_size': '20',
          },
          options: Options(headers: {
            'apikey': AppConfig.supabaseAnonKey,
          }),
        );
        final results = res.data?['results'] as List<dynamic>?;
        final source = res.data?['source']?.toString();
        if (results != null && source != 'unconfigured') {
          return parseRawgGames(results);
        }
      }

      if (AppConfig.hasRawgApiKey) {
        final res = await _dio.get<Map<String, dynamic>>(
          'https://api.rawg.io/api/games',
          queryParameters: {
            'key': AppConfig.rawgApiKey,
            'platforms': PlayStationPlatformFilter.rawgPlatformsQueryParam,
            'ordering': ordering,
            'page_size': '20',
            if (query != null && query.isNotEmpty) 'search': query,
          },
        );
        final results = res.data?['results'] as List<dynamic>?;
        if (results != null) {
          return parseRawgGames(results);
        }
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  /// Parses RAWG results and strictly excludes any title without a verified
  /// PlayStation platform (PS5, PS4, PS3, PS2, PS1, PS Vita, PSP).
  static List<Game> parseRawgGames(List<dynamic> results) {
    final out = <Game>[];
    final seen = <String>{};
    for (final entry in results) {
      if (entry is! Map<String, dynamic>) continue;
      final game = parseRawgGame(entry);
      if (game == null) continue;
      final key = game.externalId ?? game.id;
      if (seen.contains(key)) continue;
      seen.add(key);
      out.add(game);
    }
    return out;
  }

  /// Returns `null` if the RAWG item has missing, unknown, or non-PlayStation
  /// platform metadata. Never defaults to PS5/PS4.
  static Game? parseRawgGame(Map<String, dynamic> raw) {
    final platforms = PlayStationPlatformFilter.extractFromRawg(raw['platforms']);
    if (platforms.isEmpty) return null;

    final genresRaw = raw['genres'] as List<dynamic>? ?? const [];
    final genres = genresRaw
        .map((g) => (g as Map<String, dynamic>)['name']?.toString())
        .whereType<String>()
        .toList();

    return Game(
      id: 'rawg_${raw['id']}',
      slug: raw['slug']?.toString(),
      title: raw['name']?.toString() ?? 'Untitled',
      coverUrl: raw['background_image']?.toString(),
      backdropUrl: raw['background_image']?.toString(),
      releaseDate: raw['released'] != null
          ? DateTime.tryParse(raw['released'].toString())
          : null,
      platforms: platforms,
      genres: genres,
      source: 'rawg',
      externalId: raw['id']?.toString(),
      metacriticScore: (raw['metacritic'] as num?)?.toInt(),
    );
  }
}

/// Built-in curated PlayStation catalog exposed for reliable Tier 3 artwork
/// fallback (shared between Discover and GOTY nominee resolution).
List<Game> get curatedPlayStationCatalog => _curatedPlayStationCatalog;

const List<Game> _curatedPlayStationCatalog = [
  Game(
    id: 'curated_astro_bot',
    slug: 'astro-bot',
    title: 'Astro Bot',
    coverUrl: 'https://upload.wikimedia.org/wikipedia/en/a/a9/Astro_Bot_cover_art.jpg',
    platforms: ['PS5'],
    genres: ['Platformer', 'Action'],
    developer: 'Team Asobi',
    publisher: 'Sony Interactive Entertainment',
    summary: 'Join Astro on a galactic rescue mission across more than 50 vibrant worlds celebrating PlayStation history.',
    source: 'curated',
    externalId: 'astro-bot-2024',
    metacriticScore: 94,
  ),
  Game(
    id: 'curated_gow_ragnarok',
    slug: 'god-of-war-ragnarok',
    title: 'God of War Ragnarök',
    coverUrl: 'https://upload.wikimedia.org/wikipedia/en/e/ee/God_of_War_Ragnar%C3%B6k_cover.jpg',
    platforms: ['PS5', 'PS4'],
    genres: ['Action', 'Adventure', 'RPG'],
    developer: 'Santa Monica Studio',
    publisher: 'Sony Interactive Entertainment',
    summary: 'Kratos and Atreus journey through each of the Nine Realms in search of answers as Asgardian forces prepare for war.',
    source: 'curated',
    externalId: 'gow-ragnarok',
    metacriticScore: 94,
  ),
  Game(
    id: 'curated_spider_man_2',
    slug: 'marvels-spider-man-2',
    title: "Marvel's Spider-Man 2",
    coverUrl: 'https://upload.wikimedia.org/wikipedia/en/0/0f/SpiderMan2PS5BoxArt.jpeg',
    platforms: ['PS5'],
    genres: ['Action', 'Adventure', 'Open World'],
    developer: 'Insomniac Games',
    publisher: 'Sony Interactive Entertainment',
    summary: 'Peter Parker and Miles Morales face the ultimate test as Venom threatens New York City.',
    source: 'curated',
    externalId: 'spider-man-2',
    metacriticScore: 90,
  ),
  Game(
    id: 'curated_elden_ring',
    slug: 'elden-ring',
    title: 'Elden Ring',
    coverUrl: 'https://upload.wikimedia.org/wikipedia/en/b/b9/Elden_Ring_Box_art.jpg',
    platforms: ['PS5', 'PS4'],
    genres: ['Action RPG', 'Soulslike', 'Open World'],
    developer: 'FromSoftware',
    publisher: 'Bandai Namco Entertainment',
    summary: 'Rise, Tarnished, and be guided by grace to brandish the power of the Elden Ring in the Lands Between.',
    source: 'curated',
    externalId: 'elden-ring',
    metacriticScore: 96,
  ),
  Game(
    id: 'curated_ghost_tsushima',
    slug: 'ghost-of-tsushima',
    title: "Ghost of Tsushima Director's Cut",
    coverUrl: 'https://upload.wikimedia.org/wikipedia/en/b/b6/Ghost_of_Tsushima.jpg',
    platforms: ['PS5', 'PS4'],
    genres: ['Action', 'Adventure', 'Stealth'],
    developer: 'Sucker Punch Productions',
    publisher: 'Sony Interactive Entertainment',
    summary: 'Jin Sakai must forge a new path as the Ghost to liberate Tsushima Island during the Mongol invasion.',
    source: 'curated',
    externalId: 'ghost-of-tsushima',
    metacriticScore: 87,
  ),
  Game(
    id: 'curated_returnal',
    slug: 'returnal',
    title: 'Returnal',
    coverUrl: 'https://upload.wikimedia.org/wikipedia/en/9/91/Returnal_cover_art.jpg',
    platforms: ['PS5'],
    genres: ['Roguelike', 'Third-Person Shooter', 'Sci-Fi'],
    developer: 'Housemarque',
    publisher: 'Sony Interactive Entertainment',
    summary: 'Break the cycle of chaos on an ever-changing alien planet in this bullet-hell sci-fi roguelike.',
    source: 'curated',
    externalId: 'returnal',
    metacriticScore: 86,
  ),
  Game(
    id: 'curated_bloodborne',
    slug: 'bloodborne',
    title: 'Bloodborne',
    coverUrl: 'https://upload.wikimedia.org/wikipedia/en/6/68/Bloodborne_Cover_Wallpaper.jpg',
    platforms: ['PS4'],
    genres: ['Action RPG', 'Soulslike', 'Gothic Horror'],
    developer: 'FromSoftware',
    publisher: 'Sony Computer Entertainment',
    summary: 'Hunt your nightmares in the cursed gothic city of Yharnam.',
    source: 'curated',
    externalId: 'bloodborne',
    metacriticScore: 92,
  ),
  Game(
    id: 'curated_ff7_rebirth',
    slug: 'final-fantasy-vii-rebirth',
    title: 'Final Fantasy VII Rebirth',
    coverUrl: 'https://upload.wikimedia.org/wikipedia/en/7/75/Boxart_for_Final_Fantasy_VII_Rebirth.png',
    platforms: ['PS5'],
    genres: ['RPG', 'Adventure'],
    developer: 'Square Enix',
    publisher: 'Square Enix',
    summary: 'Cloud and his companions venture beyond Midgar across an expansive world in pursuit of Sephiroth.',
    source: 'curated',
    externalId: 'ff7-rebirth',
    metacriticScore: 92,
  ),
];

final List<Game> _curatedUpcomingCatalog = [
  Game(
    id: 'curated_ghost_yotei',
    slug: 'ghost-of-yotei',
    title: 'Ghost of Yōtei',
    platforms: ['PS5'],
    genres: ['Action', 'Adventure'],
    developer: 'Sucker Punch Productions',
    publisher: 'Sony Interactive Entertainment',
    releaseDate: DateTime(2025, 10, 2),
    summary: 'A new warrior rises in the wilds surrounding Mount Yōtei in 1603 Japan.',
    source: 'curated',
    externalId: 'ghost-of-yotei',
  ),
  Game(
    id: 'curated_death_stranding_2',
    slug: 'death-stranding-2',
    title: 'Death Stranding 2: On the Beach',
    platforms: ['PS5'],
    genres: ['Action', 'Sci-Fi', 'Adventure'],
    developer: 'Kojima Productions',
    publisher: 'Sony Interactive Entertainment',
    releaseDate: DateTime(2025, 6, 26),
    summary: 'Sam and Drawbridge embark on a new journey beyond the UCA to save humanity from extinction.',
    source: 'curated',
    externalId: 'death-stranding-2',
  ),
  Game(
    id: 'curated_gta_vi',
    slug: 'grand-theft-auto-vi',
    title: 'Grand Theft Auto VI',
    platforms: ['PS5'],
    genres: ['Action', 'Open World'],
    developer: 'Rockstar Games',
    publisher: 'Rockstar Games',
    releaseDate: DateTime(2026, 5, 26),
    summary: 'Return to Leonida and Vice City in Rockstar Games next-generation open-world epic.',
    source: 'curated',
    externalId: 'gta-vi',
  ),
];

final List<Game> _curatedHiddenGems = [
  _curatedPlayStationCatalog[5], // Returnal
  const Game(
    id: 'curated_signalis',
    slug: 'signalis',
    title: 'SIGNALIS',
    platforms: ['PS4', 'PS5'],
    genres: ['Survival Horror', 'Indie'],
    developer: 'rose-engine',
    publisher: 'Humble Games',
    summary: 'A classic survival horror experience set in a dystopian future where humanity has uncovered a dark secret.',
    source: 'curated',
    externalId: 'signalis',
    metacriticScore: 85,
  ),
  const Game(
    id: 'curated_outer_wilds',
    slug: 'outer-wilds',
    title: 'Outer Wilds',
    platforms: ['PS5', 'PS4'],
    genres: ['Mystery', 'Exploration', 'Indie'],
    developer: 'Mobius Digital',
    publisher: 'Annapurna Interactive',
    summary: 'Explore a handcrafted solar system trapped in an endless time loop.',
    source: 'curated',
    externalId: 'outer-wilds',
    metacriticScore: 85,
  ),
];

final List<Game> _curatedMostPlatinumed = [
  _curatedPlayStationCatalog[0], // Astro Bot
  _curatedPlayStationCatalog[2], // Spider-Man 2
  _curatedPlayStationCatalog[4], // Ghost of Tsushima
  _curatedPlayStationCatalog[3], // Elden Ring
];
