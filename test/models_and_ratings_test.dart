import 'package:flutter_test/flutter_test.dart';
import 'package:ps_tracker/core/utils/validators.dart';
import 'package:ps_tracker/models/game.dart';
import 'package:ps_tracker/models/lists.dart';
import 'package:ps_tracker/models/review.dart';
import 'package:ps_tracker/models/user_game.dart';
import 'package:ps_tracker/providers/library_provider.dart';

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

      expect(state.completedCount, 2);
      expect(state.platinumGameCount, 1);
      expect(state.averageRating, closeTo(9.5, 0.001));

      final sTier = state.gamesForTier(TierRank.s);
      expect(sTier.map((e) => e.gameId).toList(), ['2', '1']);
    });

    test('TierRank.fromRating auto-maps scores 1-10 into D..GOAT', () {
      expect(TierRank.fromRating(null), isNull);
      expect(TierRank.fromRating(10.0), TierRank.goat);
      expect(TierRank.fromRating(9.5), TierRank.s);
      expect(TierRank.fromRating(9.0), TierRank.s);
      expect(TierRank.fromRating(8.0), TierRank.a);
      expect(TierRank.fromRating(6.5), TierRank.b);
      expect(TierRank.fromRating(4.0), TierRank.c);
      expect(TierRank.fromRating(2.0), TierRank.d);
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
  });
}
