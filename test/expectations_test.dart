import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:ps_tracker/core/theme/app_theme.dart';
import 'package:ps_tracker/core/widgets/game_cover_image.dart';
import 'package:ps_tracker/core/widgets/platinum_rank.dart';
import 'package:ps_tracker/features/auth/auth_controller.dart';
import 'package:ps_tracker/features/lists/expectations_screen.dart';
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

  group('UserGame expectations', () {
    test('locks once play is detected or marked Playing', () {
      const unplayed = UserGame(
        id: '1',
        userId: 'u1',
        gameId: 'g1',
        game: Game(id: 'g1', title: 'Death Stranding 2'),
        status: GameStatus.wantToPlay,
        predictedRating: 8.5,
      );
      expect(unplayed.isPredictionLocked, isFalse);

      final playing = unplayed.copyWith(status: GameStatus.playing);
      expect(playing.isPredictionLocked, isTrue);

      final playedByTimestamp = unplayed.copyWith(
        lastPlayedAt: DateTime.now(),
      );
      expect(playedByTimestamp.isPredictionLocked, isTrue);

      final playedByTrophy = unplayed.copyWith(trophyProgress: 5);
      expect(playedByTrophy.isPredictionLocked, isTrue);
    });

    test('computes delta, surprise, and letdown accurately', () {
      const surprise = UserGame(
        id: '1',
        userId: 'u1',
        gameId: 'g1',
        game: Game(id: 'g1', title: 'Hi-Fi Rush'),
        predictedRating: 7.0,
        numericRating: 9.0,
      );
      expect(surprise.expectationDelta, 2.0);
      expect(surprise.isSurprise, isTrue);
      expect(surprise.isLetdown, isFalse);

      const letdown = UserGame(
        id: '2',
        userId: 'u1',
        gameId: 'g2',
        game: Game(id: 'g2', title: 'Hype Game'),
        predictedRating: 9.0,
        numericRating: 6.5,
      );
      expect(letdown.expectationDelta, -2.5);
      expect(letdown.isSurprise, isFalse);
      expect(letdown.isLetdown, isTrue);
    });
  });

  testWidgets('ExpectationsScreen filters Surprises and Letdowns cleanly',
      (tester) async {
    const seeded = LibraryState(
      games: [
        UserGame(
          id: '1',
          userId: 'u1',
          gameId: 'g1',
          game: Game(id: 'g1', title: 'Astro Bot'),
          predictedRating: 8.0,
          numericRating: 9.5,
        ),
        UserGame(
          id: '2',
          userId: 'u1',
          gameId: 'g2',
          game: Game(id: 'g2', title: 'Overhyped Game'),
          predictedRating: 9.0,
          numericRating: 6.0,
        ),
      ],
    );

    for (final size in [const Size(412, 892), const Size(1280, 900)]) {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            libraryProvider
                .overrideWith((ref) => _SeededExpLibraryController(seeded)),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme(),
            home: ExpectationsScreen(key: ValueKey('exp_${size.width}')),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Astro Bot'), findsOneWidget);
      expect(find.text('Overhyped Game'), findsOneWidget);

      await tester.ensureVisible(find.text('Surprises (1)'));
      await tester.tap(find.text('Surprises (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Astro Bot'), findsOneWidget);
      expect(find.text('Overhyped Game'), findsNothing);

      await tester.ensureVisible(find.text('Letdowns (1)'));
      await tester.tap(find.text('Letdowns (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Overhyped Game'), findsOneWidget);
      expect(find.text('Astro Bot'), findsNothing);
    }
    await tester.binding.setSurfaceSize(null);
  });
}

class _SeededExpLibraryController extends LibraryController {
  _SeededExpLibraryController(LibraryState initial) : super(const AuthState()) {
    state = initial;
  }

  @override
  Future<void> load() async {}
}
