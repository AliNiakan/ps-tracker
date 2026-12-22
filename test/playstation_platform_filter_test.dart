import 'package:flutter_test/flutter_test.dart';
import 'package:ps_tracker/core/utils/playstation_platform_filter.dart';
import 'package:ps_tracker/services/game_metadata_provider.dart';
import 'package:ps_tracker/services/upcoming_games_service.dart';

void main() {
  group('PlayStationPlatformFilter', () {
    test('maps all supported PlayStation platforms by RAWG ID and name/slug', () {
      expect(PlayStationPlatformFilter.mapPlatform(id: 187), 'PS5');
      expect(PlayStationPlatformFilter.mapPlatform(id: 18), 'PS4');
      expect(PlayStationPlatformFilter.mapPlatform(id: 16), 'PS3');
      expect(PlayStationPlatformFilter.mapPlatform(id: 15), 'PS2');
      expect(PlayStationPlatformFilter.mapPlatform(id: 27), 'PS1');
      expect(PlayStationPlatformFilter.mapPlatform(id: 19), 'PS Vita');
      expect(PlayStationPlatformFilter.mapPlatform(id: 17), 'PSP');

      expect(PlayStationPlatformFilter.mapPlatform(slug: 'playstation-5'), 'PS5');
      expect(PlayStationPlatformFilter.mapPlatform(name: 'PlayStation 2'), 'PS2');
      expect(PlayStationPlatformFilter.mapPlatform(name: 'PlayStation'), 'PS1');
      expect(PlayStationPlatformFilter.mapPlatform(name: 'PS1'), 'PS1');
      expect(PlayStationPlatformFilter.mapPlatform(name: 'PSX'), 'PS1');
    });

    test('rejects PC, Xbox, Nintendo, mobile, and unknown platforms', () {
      expect(PlayStationPlatformFilter.mapPlatform(id: 4, name: 'PC'), isNull);
      expect(PlayStationPlatformFilter.mapPlatform(id: 1, name: 'Xbox One'), isNull);
      expect(PlayStationPlatformFilter.mapPlatform(id: 186, name: 'Xbox Series S/X'), isNull);
      expect(PlayStationPlatformFilter.mapPlatform(id: 7, name: 'Nintendo Switch'), isNull);
      expect(PlayStationPlatformFilter.mapPlatform(id: 3, name: 'iOS'), isNull);
      expect(PlayStationPlatformFilter.mapPlatform(id: 21, name: 'Android'), isNull);
      expect(PlayStationPlatformFilter.mapPlatform(name: 'Steam Deck'), isNull);
      expect(PlayStationPlatformFilter.mapPlatform(name: 'Pseudo Console'), isNull);
      expect(PlayStationPlatformFilter.mapPlatform(name: ''), isNull);
      expect(PlayStationPlatformFilter.mapPlatform(), isNull);
    });
  });

  group('Discover & Upcoming strict PlayStation filtering', () {
    final sampleResults = <Map<String, dynamic>>[
      {
        'id': 1,
        'name': 'Astro Bot',
        'platforms': [
          {
            'platform': {'id': 187, 'name': 'PlayStation 5', 'slug': 'playstation5'},
          },
        ],
      },
      {
        'id': 2,
        'name': 'Metal Gear Solid',
        'platforms': [
          {
            'platform': {'id': 27, 'name': 'PlayStation', 'slug': 'playstation1'},
          },
          {
            'platform': {'id': 15, 'name': 'PlayStation 2', 'slug': 'playstation2'},
          },
        ],
      },
      {
        'id': 3,
        'name': 'Counter-Strike 2',
        'platforms': [
          {
            'platform': {'id': 4, 'name': 'PC', 'slug': 'pc'},
          },
          {
            'platform': {'id': 6, 'name': 'Linux', 'slug': 'linux'},
          },
        ],
      },
      {
        'id': 4,
        'name': 'Halo Infinite',
        'platforms': [
          {
            'platform': {'id': 186, 'name': 'Xbox Series S/X', 'slug': 'xbox-series-x'},
          },
          {
            'platform': {'id': 1, 'name': 'Xbox One', 'slug': 'xbox-one'},
          },
        ],
      },
      {
        'id': 5,
        'name': 'Elden Ring',
        'platforms': [
          {
            'platform': {'id': 4, 'name': 'PC', 'slug': 'pc'},
          },
          {
            'platform': {'id': 187, 'name': 'PlayStation 5', 'slug': 'playstation5'},
          },
          {
            'platform': {'id': 18, 'name': 'PlayStation 4', 'slug': 'playstation4'},
          },
          {
            'platform': {'id': 186, 'name': 'Xbox Series S/X', 'slug': 'xbox-series-x'},
          },
        ],
      },
      {
        'id': 6,
        'name': 'Unknown Platform Game',
        'platforms': null,
      },
      {
        'id': 7,
        'name': 'Empty Platform Game',
        'platforms': [],
      },
    ];

    test('Discover keeps PS-only and multiplatform PS games, drops PC/Xbox/unknown', () {
      final games = CompositeGameMetadataProvider.parseRawgGames(sampleResults);
      expect(
        games.map((g) => g.title).toList(),
        ['Astro Bot', 'Metal Gear Solid', 'Elden Ring'],
      );
      expect(games[0].platforms, ['PS5']);
      expect(games[1].platforms, ['PS2', 'PS1']);
      expect(games[2].platforms, ['PS5', 'PS4']);
    });

    test('Upcoming Games keeps only verified PlayStation releases', () {
      final upcoming = sampleResults
          .map(RawgEdgeUpcomingDataSource.parseRawgItem)
          .whereType<Object>()
          .toList();
      expect(upcoming.length, 3);
      expect(RawgEdgeUpcomingDataSource.parseRawgItem(sampleResults[2]), isNull); // Counter-Strike
      expect(RawgEdgeUpcomingDataSource.parseRawgItem(sampleResults[3]), isNull); // Halo
      expect(RawgEdgeUpcomingDataSource.parseRawgItem(sampleResults[5]), isNull); // null platforms
      expect(RawgEdgeUpcomingDataSource.parseRawgItem(sampleResults[6]), isNull); // empty platforms
    });
  });
}
