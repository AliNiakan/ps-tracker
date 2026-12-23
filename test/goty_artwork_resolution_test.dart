import 'package:flutter_test/flutter_test.dart';
import 'package:ps_tracker/models/game.dart';
import 'package:ps_tracker/models/goty_nominee.dart';
import 'package:ps_tracker/services/goty_nominees_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    GotyNomineesService.instance.resetForTest();
  });

  group('GotyNominee canonical game matching', () {
    test('matches Alan Wake II in library to Alan Wake 2 nominee and reuses numeric RAWG ID', () {
      const nominee = GotyNominee(
        year: 2023,
        gameId: 'tga_2023_alan_wake_2',
        gameTitle: 'Alan Wake 2',
      );
      final libraryGame = Game(
        id: 'rawg_326243',
        title: 'Alan Wake II',
        coverUrl: 'https://media.rawg.io/media/games/alan-wake-2.jpg',
        releaseDate: DateTime(2023, 10, 27),
        externalId: '326243',
        source: 'rawg',
      );

      final match = GotyNominee.findBestMatchingGame(
        nominee,
        [libraryGame],
        requireCover: true,
      );

      expect(match, isNotNull);
      expect(match!.id, 'rawg_326243');
      expect(match.externalId, '326243');
      expect(match.coverUrl, libraryGame.coverUrl);
    });

    test('distinguishes remake from original using release year', () {
      const nominee = GotyNominee(
        year: 2023,
        gameId: 'tga_2023_resident_evil_4',
        gameTitle: 'Resident Evil 4',
      );
      final original2005 = Game(
        id: 're4_2005',
        title: 'Resident Evil 4',
        coverUrl: 'https://example.com/re4-2005.jpg',
        releaseDate: DateTime(2005, 1, 11),
      );
      final remake2023 = Game(
        id: 're4_2023',
        title: 'Resident Evil 4',
        coverUrl: 'https://example.com/re4-2023.jpg',
        releaseDate: DateTime(2023, 3, 24),
        externalId: '793532',
      );

      final match = GotyNominee.findBestMatchingGame(
        nominee,
        [original2005, remake2023],
        requireCover: true,
      );

      expect(match?.id, 're4_2023');
      expect(match?.externalId, '793532');
    });

    test('matches edition suffix only when release year matches', () {
      const nominee = GotyNominee(
        year: 2020,
        gameId: 'tga_2020_ghost_of_tsushima',
        gameTitle: 'Ghost of Tsushima',
      );
      final directorsCut = Game(
        id: 'got_dc',
        title: "Ghost of Tsushima: Director's Cut",
        coverUrl: 'https://example.com/got-dc.jpg',
        releaseDate: DateTime(2021, 8, 20),
      );
      final wrongSequel = Game(
        id: 'got_yotei',
        title: 'Ghost of Yōtei',
        coverUrl: 'https://example.com/yotei.jpg',
        releaseDate: DateTime(2025, 10, 2),
      );

      final match = GotyNominee.findBestMatchingGame(
        nominee,
        [wrongSequel, directorsCut],
        requireCover: true,
      );

      expect(match?.id, 'got_dc');
    });

    test('rejects entries without usable cover when requireCover is true', () {
      const nominee = GotyNominee(
        year: 2023,
        gameId: 'tga_2023_alan_wake_2',
        gameTitle: 'Alan Wake 2',
      );
      final noCover = Game(
        id: 'aw2_no_cover',
        title: 'Alan Wake 2',
        coverUrl: null,
        releaseDate: DateTime(2023, 10, 27),
      );

      expect(
        GotyNominee.findBestMatchingGame(nominee, [noCover], requireCover: true),
        isNull,
      );
    });
  });

  group('GotyNomineesService 3-tier resolution & retry', () {
    test('reuses library record without calling DB or RAWG', () async {
      const nominee = GotyNominee(
        year: 2023,
        gameId: 'tga_2023_alan_wake_2',
        gameTitle: 'Alan Wake 2',
      );
      final libGame = Game(
        id: 'rawg_326243',
        title: 'Alan Wake 2',
        coverUrl: 'https://media.rawg.io/media/aw2.jpg',
        releaseDate: DateTime(2023, 10, 27),
        externalId: '326243',
      );
      var dbCalls = 0;
      var rawgCalls = 0;

      final resolved = await GotyNomineesService.instance.resolveNominee(
        nominee,
        localGames: [libGame],
        databaseLookup: (_) async {
          dbCalls++;
          return const [];
        },
        rawgLookup: (_) async {
          rawgCalls++;
          return const [];
        },
      );

      expect(resolved.source, 'library');
      expect(resolved.coverUrl, libGame.coverUrl);
      expect(resolved.matchedGame?.externalId, '326243');
      expect(dbCalls, 0);
      expect(rawgCalls, 0);
    });

    test('falls back to global DB record before RAWG', () async {
      const nominee = GotyNominee(
        year: 2022,
        gameId: 'tga_2022_elden_ring',
        gameTitle: 'Elden Ring',
      );
      final dbGame = Game(
        id: 'db_elden',
        title: 'Elden Ring',
        coverUrl: 'https://example.com/elden.jpg',
        releaseDate: DateTime(2022, 2, 25),
        externalId: '326244',
      );
      var rawgCalls = 0;

      final resolved = await GotyNomineesService.instance.resolveNominee(
        nominee,
        localGames: const [],
        databaseLookup: (_) async => [dbGame],
        rawgLookup: (_) async {
          rawgCalls++;
          return const [];
        },
      );

      expect(resolved.source, 'database');
      expect(resolved.coverUrl, dbGame.coverUrl);
      expect(rawgCalls, 0);
    });

    test('retries temporary RAWG failure and succeeds without permanent negative cache', () async {
      const nominee = GotyNominee(
        year: 2017,
        gameId: 'tga_2017_zelda',
        gameTitle: 'The Legend of Zelda: Breath of the Wild',
      );
      var attempts = 0;

      final firstAttempt = await GotyNomineesService.instance.resolveNominee(
        nominee,
        localGames: const [],
        databaseLookup: (_) async => const [],
        rawgLookup: (_) async {
          attempts++;
          throw Exception('Temporary network timeout');
        },
        maxRetries: 1,
      );
      expect(firstAttempt.source, 'placeholder');
      expect(attempts, 2);

      // Next visit retries cleanly because failure was NOT permanently cached.
      final secondAttempt = await GotyNomineesService.instance.resolveNominee(
        nominee,
        localGames: const [],
        databaseLookup: (_) async => const [],
        rawgLookup: (_) async => [
          Game(
            id: 'rawg_22511',
            title: 'The Legend of Zelda: Breath of the Wild',
            coverUrl: 'https://media.rawg.io/media/botw.jpg',
            releaseDate: DateTime(2017, 3, 3),
            externalId: '22511',
          ),
        ],
      );
      expect(secondAttempt.source, 'rawg');
      expect(secondAttempt.coverUrl, 'https://media.rawg.io/media/botw.jpg');
      expect(secondAttempt.matchedGame?.externalId, '22511');
    });
  });
}
