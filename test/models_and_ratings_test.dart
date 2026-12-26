import 'package:flutter_test/flutter_test.dart';
import 'package:ps_tracker/core/utils/validators.dart';
import 'package:ps_tracker/features/lists/goty_screen.dart';
import 'package:ps_tracker/features/lists/wrapped_screen.dart';
import 'package:ps_tracker/models/game.dart';
import 'package:ps_tracker/models/lists.dart';
import 'package:ps_tracker/models/profile.dart';
import 'package:ps_tracker/models/review.dart';
import 'package:ps_tracker/models/user_game.dart';
import 'package:ps_tracker/providers/library_provider.dart';
import 'package:ps_tracker/providers/social_provider.dart';

void main() {
  group('Models & Serialization', () {
    test('Game.fromJson and toJson roundtrip preserves fields', () {
      final game = Game(
        id: 'g1',
        title: 'Astro Bot',
        platforms: const ['PS5'],
        genres: const ['Platformer'],
        releaseDate: DateTime(2024, 9, 6),
        source: 'curated',
        metacriticScore: 94,
      );

      final parsed = Game.fromJson(game.toJson());
      expect(parsed.id, 'g1');
      expect(parsed.title, 'Astro Bot');
      expect(parsed.platforms, ['PS5']);
      expect(parsed.metacriticScore, 94);
    });

    test('UserGame.fromJson parses nested games payload and trophy progress', () {
      final ug = UserGame.fromJson({
        'id': 'ug1',
        'user_id': 'u1',
        'game_id': 'g1',
        'status': 'platinumed',
        'platform': 'PS5',
        'numeric_rating': 9.5,
        'tier': 'S',
        'earned_platinum': 1,
        'earned_gold': 4,
        'trophy_progress': 100,
        'is_psn_verified': true,
        'games': {
          'id': 'g1',
          'title': 'Returnal',
          'platforms': ['PS5'],
        },
      });

      expect(ug.status, GameStatus.platinumed);
      expect(ug.numericRating, 9.5);
      expect(ug.tier, TierRank.s);
      expect(ug.isPsnVerified, isTrue);
      expect(ug.game.title, 'Returnal');
    });

    test('GamingGoal progress ratio clamps between 0.0 and 1.0', () {
      const goal = GamingGoal(
        id: 'goal1',
        userId: 'u1',
        title: 'Earn 5 Platinums',
        targetValue: 5,
        currentValue: 3,
      );
      expect(goal.progressRatio, closeTo(0.6, 0.001));

      const done = GamingGoal(
        id: 'goal2',
        userId: 'u1',
        title: 'Complete 10 games',
        targetValue: 10,
        currentValue: 12,
        isCompleted: true,
      );
      expect(done.progressRatio, 1.0);
    });
  });

  group('Rating Calculations & Tier Ranking Logic', () {
    test('Validators.isValidRating allows 1.0..10.0 in 0.5 increments only', () {
      expect(Validators.isValidRating(null), isTrue);
      expect(Validators.isValidRating(1.0), isTrue);
      expect(Validators.isValidRating(7.5), isTrue);
      expect(Validators.isValidRating(10.0), isTrue);

      expect(Validators.isValidRating(0.5), isFalse);
      expect(Validators.isValidRating(10.5), isFalse);
      expect(Validators.isValidRating(8.3), isFalse);
    });

    test('LibraryState calculates averages, completions, and tier order', () {
      const g1 = Game(id: '1', title: 'Bloodborne');
      const g2 = Game(id: '2', title: 'Astro Bot');
      const g3 = Game(id: '3', title: 'Elden Ring');

      const state = LibraryState(
        games: [
          UserGame(
            id: 'ug1',
            userId: 'u1',
            gameId: '1',
            game: g1,
            status: GameStatus.platinumed,
            numericRating: 10.0,
            tier: TierRank.s,
            earnedPlatinum: 1,
          ),
          UserGame(
            id: 'ug2',
            userId: 'u1',
            gameId: '2',
            game: g2,
            status: GameStatus.completed,
            numericRating: 9.0,
            tier: TierRank.s,
          ),
          UserGame(
            id: 'ug3',
            userId: 'u1',
            gameId: '3',
            game: g3,
            status: GameStatus.playing,
            tier: TierRank.a,
          ),
        ],
        tierOrder: {'2': 0, '1': 1},
      );

      expect(state.completedCount, 1);
      expect(state.platinumGameCount, 1);
      expect(state.averageRating, closeTo(9.5, 0.001));

      final sTier = state.gamesForTier(TierRank.s);
      expect(sTier.map((e) => e.gameId).toList(), ['2', '1']);
    });

    test('Platinum vs Completed remains strictly separated via trophy truth', () {
      const game = Game(id: 'g-plat', title: 'Returnal');
      const platSyncedAsCompleted = UserGame(
        id: 'ug-p',
        userId: 'u1',
        gameId: 'g-plat',
        game: game,
        status: GameStatus.completed,
        earnedPlatinum: 1,
        trophyProgress: 100,
        isPsnVerified: true,
      );
      expect(platSyncedAsCompleted.isPlatinum, isTrue);
      expect(platSyncedAsCompleted.effectiveStatus, GameStatus.platinumed);
      expect(platSyncedAsCompleted.effectiveStatus.label, 'Platinum');
      expect(platSyncedAsCompleted.isCompletedWithoutPlatinum, isFalse);

      const hundredPercentNoPlat = UserGame(
        id: 'ug-c',
        userId: 'u1',
        gameId: 'g-comp',
        game: Game(id: 'g-comp', title: 'Inside'),
        status: GameStatus.completed,
        earnedPlatinum: 0,
        trophyProgress: 100,
        isPsnVerified: true,
      );
      expect(hundredPercentNoPlat.isPlatinum, isFalse);
      expect(hundredPercentNoPlat.effectiveStatus, GameStatus.completed);
      expect(hundredPercentNoPlat.isCompletedWithoutPlatinum, isTrue);
    });

    test('0% progress PSN titles never appear as Playing unless manually set', () {
      const game = Game(id: 'g0', title: 'Launched Once');
      const zeroAutoSynced = UserGame(
        id: 'ug0',
        userId: 'u1',
        gameId: 'g0',
        game: game,
        status: GameStatus.playing,
        isManualStatus: false,
        isPsnVerified: true,
        trophyProgress: 0,
      );
      expect(zeroAutoSynced.effectiveStatus, GameStatus.none);
      expect(zeroAutoSynced.effectiveStatus.label, 'No Status');
      expect(zeroAutoSynced.isCurrentlyPlaying, isFalse);

      const zeroManualOverride = UserGame(
        id: 'ug0m',
        userId: 'u1',
        gameId: 'g0',
        game: game,
        status: GameStatus.playing,
        isManualStatus: true,
        isPsnVerified: true,
        trophyProgress: 0,
      );
      expect(zeroManualOverride.effectiveStatus, GameStatus.playing);
      // 0% progress with no lastPlayedAt must not appear as Currently Playing.
      expect(zeroManualOverride.isCurrentlyPlaying, isFalse);

      final startedWithTrophies = UserGame(
        id: 'ug1',
        userId: 'u1',
        gameId: 'g0',
        game: game,
        status: GameStatus.playing,
        isPsnVerified: true,
        earnedBronze: 2,
        trophyProgress: 10,
        lastPlayedAt: DateTime.now().subtract(const Duration(days: 2)),
      );
      expect(startedWithTrophies.effectiveStatus, GameStatus.playing);
      expect(startedWithTrophies.isCurrentlyPlaying, isTrue);
    });

    test('FriendProfileBundle categorizes Platinum, Completed, and Playing accurately', () {
      final bundle = FriendProfileBundle(
        profile: const UserProfile(
          id: 'f1',
          username: 'friend_one',
          displayName: 'Friend One',
        ),
        games: [
          const UserGame(
            id: '1',
            userId: 'f1',
            gameId: 'g1',
            game: Game(id: 'g1', title: 'Elden Ring'),
            status: GameStatus.completed,
            earnedPlatinum: 1,
            trophyProgress: 100,
            isPsnVerified: true,
            tier: TierRank.goat,
          ),
          const UserGame(
            id: '2',
            userId: 'f1',
            gameId: 'g2',
            game: Game(id: 'g2', title: 'Hollow Knight'),
            status: GameStatus.playing,
            isPsnVerified: true,
            trophyProgress: 0,
          ),
          UserGame(
            id: '3',
            userId: 'f1',
            gameId: 'g3',
            game: const Game(id: 'g3', title: 'Alan Wake 2'),
            status: GameStatus.playing,
            isPsnVerified: true,
            earnedSilver: 2,
            trophyProgress: 35,
            lastPlayedAt: DateTime.now().subtract(const Duration(days: 3)),
          ),
          const UserGame(
            id: '4',
            userId: 'f1',
            gameId: 'g4',
            game: Game(id: 'g4', title: 'Journey'),
            status: GameStatus.completed,
            trophyProgress: 100,
            isPsnVerified: true,
          ),
        ],
      );

      expect(bundle.platinumGames.map((g) => g.game.title), ['Elden Ring']);
      expect(bundle.completedGames.map((g) => g.game.title), ['Journey']);
      expect(bundle.currentlyPlayingGames.map((g) => g.game.title), ['Alan Wake 2']);
      expect(bundle.gamesForTier(TierRank.goat).map((g) => g.game.title), ['Elden Ring']);
    });

    test('TierRank.fromRating maps scores 1-10 into D..GOAT', () {
      expect(TierRank.fromRating(null), isNull);
      expect(TierRank.fromRating(10.0), TierRank.goat);
      expect(TierRank.fromRating(10.0)?.displayName, 'GOAT');
      expect(TierRank.fromRating(9.5), TierRank.s);
      expect(TierRank.fromRating(9.0)?.displayName, 'S');
      expect(TierRank.fromRating(8.0), TierRank.a);
      expect(TierRank.fromRating(7.5)?.displayName, 'A');
      expect(TierRank.fromRating(6.5), TierRank.b);
      expect(TierRank.fromRating(5.5)?.displayName, 'B');
      expect(TierRank.fromRating(4.0), TierRank.c);
      expect(TierRank.fromRating(2.0), TierRank.d);
    });

    test('Auto-synced unfinished PSN games inactive >21 days count as Dropped',
        () {
      final recent = UserGame(
        id: 'act-1',
        userId: 'u1',
        gameId: 'g1',
        game: const Game(id: 'g1', title: 'Active Game'),
        status: GameStatus.playing,
        isPsnVerified: true,
        isManualStatus: false,
        earnedBronze: 2,
        trophyProgress: 15,
        lastPlayedAt: DateTime.now().subtract(const Duration(days: 5)),
      );
      final stale = UserGame(
        id: 'stale-1',
        userId: 'u1',
        gameId: 'g2',
        game: const Game(id: 'g2', title: 'Old Game'),
        status: GameStatus.playing,
        isPsnVerified: true,
        isManualStatus: false,
        earnedBronze: 2,
        trophyProgress: 15,
        lastPlayedAt: DateTime.now().subtract(const Duration(days: 25)),
      );
      final manual = stale.copyWith(isManualStatus: true);

      expect(recent.effectiveStatus, GameStatus.playing);
      expect(recent.isCurrentlyPlaying, isTrue);
      expect(stale.effectiveStatus, GameStatus.dropped);
      expect(stale.isCurrentlyPlaying, isFalse);
      // Manual status is preserved, but >23 days inactive removes Currently Playing.
      expect(manual.effectiveStatus, GameStatus.playing);
      expect(manual.isCurrentlyPlaying, isFalse);
    });

    test('RatingComparisonEntry requires >= 3 ratings for community average', () {
      const game = Game(id: 'g1', title: 'Returnal');
      const insufficient = RatingComparisonEntry(
        game: game,
        myRating: 9.0,
        communityAverage: 6.0,
        communityCount: 2,
      );
      expect(insufficient.hasSufficientCommunitySample, isFalse);
      expect(insufficient.communityDelta, isNull);

      const sufficient = RatingComparisonEntry(
        game: game,
        myRating: 9.0,
        communityAverage: 7.0,
        communityCount: 5,
      );
      expect(sufficient.hasSufficientCommunitySample, isTrue);
      expect(sufficient.communityDelta, closeTo(2.0, 0.001));
      expect(sufficient.isSignificantDisagreement, isTrue);
    });

    test('UserGame.trophyBorderTier follows personal quality tier and isNearCompletion follows trophy rules', () {
      const goatGame = UserGame(
        id: 'p1',
        userId: 'u1',
        gameId: 'g1',
        game: Game(id: 'g1', title: 'Spider-Man 2'),
        earnedPlatinum: 1,
        earnedGold: 2,
        trophyProgress: 84,
        tier: TierRank.goat,
        isPsnVerified: true,
      );
      expect(goatGame.trophyBorderTier, TrophyBorderTier.platinum);
      expect(goatGame.isNearCompletion, isFalse);

      const sTierGame = UserGame(
        id: 'p2',
        userId: 'u1',
        gameId: 'g2',
        game: Game(id: 'g2', title: 'Sifu'),
        earnedGold: 3,
        earnedSilver: 5,
        trophyProgress: 80,
        tier: TierRank.s,
        isPsnVerified: true,
      );
      expect(sTierGame.trophyBorderTier, TrophyBorderTier.gold);
      expect(sTierGame.isNearCompletion, isTrue);

      const aTierGame = UserGame(
        id: 'p3',
        userId: 'u1',
        gameId: 'g3',
        game: Game(id: 'g3', title: 'Celeste'),
        earnedSilver: 2,
        trophyProgress: 40,
        tier: TierRank.a,
      );
      expect(aTierGame.trophyBorderTier, TrophyBorderTier.silver);

      const unratedOrLow = UserGame(
        id: 'p4',
        userId: 'u1',
        gameId: 'g4',
        game: Game(id: 'g4', title: 'Stray'),
        earnedPlatinum: 1,
        tier: TierRank.b,
      );
      expect(unratedOrLow.trophyBorderTier, TrophyBorderTier.none);
    });

    test('Tier List directional ordering puts higher->lower at top and lower->higher at bottom', () {
      expect(
        LibraryController.computeTierInsertionIndex(
          fromTier: TierRank.s,
          toTier: TierRank.b,
          existingCount: 4,
        ),
        0,
      );
      expect(
        LibraryController.computeTierInsertionIndex(
          fromTier: TierRank.d,
          toTier: TierRank.b,
          existingCount: 4,
        ),
        4,
      );
      expect(
        LibraryController.computeTierInsertionIndex(
          fromTier: TierRank.b,
          toTier: TierRank.b,
          existingCount: 4,
          explicitPosition: 2,
        ),
        2,
      );
    });

    test('GotyScreen pre-creates yearly categories and filters by release year', () {
      final years = GotyScreen.buildYearList(const [], currentYear: 2026);
      expect(years, [for (var y = 2026; y >= 2014; y--) y]);

      final games = [
        UserGame(
          id: '1',
          userId: 'u1',
          gameId: 'g1',
          game: Game(
            id: 'g1',
            title: 'Astro Bot',
            releaseDate: DateTime(2024, 9, 6),
          ),
        ),
        UserGame(
          id: '2',
          userId: 'u1',
          gameId: 'g2',
          game: Game(
            id: 'g2',
            title: 'Clair Obscur',
            releaseDate: DateTime(2025, 4, 24),
          ),
        ),
      ];
      expect(
        GotyScreen.filterCandidatesForYear(games, 2025, onlyReleaseYear: true)
            .map((g) => g.game.title),
        ['Clair Obscur'],
      );
      expect(
        GotyScreen.filterCandidatesForYear(games, 2025, onlyReleaseYear: false)
            .length,
        2,
      );
    });

    test('WrappedRecapData separates monthly and yearly statistics accurately', () {
      final state = LibraryState(
        games: [
          UserGame(
            id: '1',
            userId: 'u1',
            gameId: 'g1',
            game: const Game(
              id: 'g1',
              title: 'Elden Ring',
              genres: ['Action RPG'],
            ),
            earnedPlatinum: 1,
            earnedGold: 3,
            playtimeMinutes: 4200,
            numericRating: 10.0,
            lastPlayedAt: DateTime(2025, 3, 15),
          ),
          UserGame(
            id: '2',
            userId: 'u1',
            gameId: 'g2',
            game: const Game(
              id: 'g2',
              title: 'Returnal',
              genres: ['Roguelike'],
            ),
            earnedSilver: 4,
            playtimeMinutes: 900,
            numericRating: 9.0,
            lastPlayedAt: DateTime(2025, 7, 10),
          ),
        ],
      );

      final yearly = WrappedRecapData.forYear(state, 2025);
      expect(yearly.games.length, 2);
      expect(yearly.platinumGames.length, 1);
      expect(yearly.totalPlaytimeMinutes, 5100);
      expect(yearly.totalTrophies, 8);
      expect(yearly.mostPlayedGames.first.game.title, 'Elden Ring');

      final march = WrappedRecapData.forMonth(state, 2025, 3);
      expect(march.games.length, 1);
      expect(march.games.first.game.title, 'Elden Ring');
      expect(march.totalPlaytimeMinutes, 4200);

      final april = WrappedRecapData.forMonth(state, 2025, 4);
      expect(april.games, isEmpty);
    });
  });
}
