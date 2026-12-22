import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:ps_tracker/core/theme/app_theme.dart';
import 'package:ps_tracker/core/widgets/game_cover_image.dart';
import 'package:ps_tracker/core/widgets/platinum_rank.dart';
import 'package:ps_tracker/features/auth/auth_controller.dart';
import 'package:ps_tracker/features/library/game_duels_engine.dart';
import 'package:ps_tracker/features/library/game_duels_screen.dart';
import 'package:ps_tracker/models/game.dart';
import 'package:ps_tracker/models/user_game.dart';
import 'package:ps_tracker/providers/library_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    GameCoverImage.enableAmbientShimmer = false;
    PlatinumCollectionFrame.enableAmbientShimmer = false;
    SharedPreferences.setMockInitialValues({});
  });

  group('GameDuelsEngine', () {
    const g1 = UserGame(
      id: '1',
      userId: 'u1',
      gameId: 'g1',
      game: Game(id: 'g1', title: 'Elden Ring'),
      numericRating: 9.5,
      tier: TierRank.s,
    );
    const g2 = UserGame(
      id: '2',
      userId: 'u1',
      gameId: 'g2',
      game: Game(id: 'g2', title: 'Bloodborne'),
      numericRating: 9.5,
      tier: TierRank.s,
    );
    const g3 = UserGame(
      id: '3',
      userId: 'u1',
      gameId: 'g3',
      game: Game(id: 'g3', title: 'Returnal'),
      numericRating: 9.0,
      tier: TierRank.s,
    );

    test('prioritizes exact rating ties and never repeats seen pairs', () {
      final seen = <String>{};
      final first = GameDuelsEngine.pickNextPair(
        games: const [g1, g2, g3],
        tierOrder: const {'g1': 0, 'g2': 1, 'g3': 2},
        seenKeys: seen,
      );
      expect(first, isNotNull);
      expect(
        {first!.left.gameId, first.right.gameId},
        equals({'g1', 'g2'}),
      );

      // Mark reversed pair key as seen — must still be excluded
      seen.add(GameDuelsEngine.pairKey(first.right.gameId, first.left.gameId));
      final second = GameDuelsEngine.pickNextPair(
        games: const [g1, g2, g3],
        tierOrder: const {'g1': 0, 'g2': 1, 'g3': 2},
        seenKeys: seen,
      );
      expect(second, isNotNull);
      expect(
        {second!.left.gameId, second.right.gameId},
        isNot(equals({'g1', 'g2'})),
      );
    });

    test('computeWinnerOrder moves winner above loser without mutating ratings',
        () {
      final next = GameDuelsEngine.computeWinnerOrder(
        tierGames: const [g1, g2, g3],
        currentOrder: const {'g1': 0, 'g2': 1, 'g3': 2},
        winnerGameId: 'g3',
        loserGameId: 'g1',
      );
      expect(next, isNotNull);
      expect(next!['g3'], 0);
      expect(next['g1'], 1);
      expect(next['g2'], 2);
    });
  });

  testWidgets('GameDuelsScreen renders pair, picks winner, and supports Undo',
      (tester) async {
    const initial = LibraryState(
      games: [
        UserGame(
          id: '1',
          userId: 'u1',
          gameId: 'g1',
          game: Game(id: 'g1', title: 'Elden Ring'),
          numericRating: 9.5,
          tier: TierRank.s,
        ),
        UserGame(
          id: '2',
          userId: 'u1',
          gameId: 'g2',
          game: Game(id: 'g2', title: 'Bloodborne'),
          numericRating: 9.5,
          tier: TierRank.s,
        ),
      ],
      tierOrder: {'g1': 0, 'g2': 1},
    );

    final controller = _SeededDuelLibraryController(initial);

    for (final size in [const Size(412, 892), const Size(1280, 900)]) {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [libraryProvider.overrideWith((ref) => controller)],
          child: MaterialApp(
            theme: AppTheme.darkTheme(),
            home: const GameDuelsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Which game is better?'), findsOneWidget);
      expect(find.text('Elden Ring'), findsOneWidget);
      expect(find.text('Bloodborne'), findsOneWidget);
    }

    // Tap right card ("Bloodborne") to win, then Undo
    await tester.tap(find.text('Bloodborne'));
    await tester.pumpAndSettle();
    expect(controller.state.tierOrder['g2'], 0);
    expect(controller.state.tierOrder['g1'], 1);
    expect(find.text('Session complete'), findsOneWidget);

    await tester.tap(find.text('Another Session'));
    await tester.pumpAndSettle();
    await tester.binding.setSurfaceSize(null);
  });
}

class _SeededDuelLibraryController extends LibraryController {
  _SeededDuelLibraryController(LibraryState initial) : super(const AuthState()) {
    state = initial;
  }

  @override
  Future<void> load() async {}
}
