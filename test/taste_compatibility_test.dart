import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:ps_tracker/core/theme/app_theme.dart';
import 'package:ps_tracker/core/widgets/game_cover_image.dart';
import 'package:ps_tracker/core/widgets/platinum_rank.dart';
import 'package:ps_tracker/features/auth/auth_controller.dart';
import 'package:ps_tracker/features/social/compare_reviews_screen.dart';
import 'package:ps_tracker/models/compatibility.dart';
import 'package:ps_tracker/models/profile.dart';
import 'package:ps_tracker/models/review.dart';
import 'package:ps_tracker/models/user_game.dart';
import 'package:ps_tracker/providers/library_provider.dart';
import 'package:ps_tracker/providers/social_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    GameCoverImage.enableAmbientShimmer = false;
    PlatinumCollectionFrame.enableAmbientShimmer = false;
    SharedPreferences.setMockInitialValues({});
  });

  group('TasteCompatibilityResult', () {
    test('enforces >= 5 shared games and computes exact formula', () {
      final four = List.generate(
        4,
        (i) => SharedRatedGame(
          gameId: 'g$i',
          title: 'Game $i',
          myRating: 8.0,
          friendRating: 8.0,
        ),
      );
      final underThreshold = TasteCompatibilityResult(sharedGames: four);
      expect(underThreshold.hasEnoughGames, isFalse);
      expect(underThreshold.score, isNull);

      // avgAbsDiff = 1.8 -> 100 - (1.8 / 9 * 100) = 80.0
      final five = const [
        SharedRatedGame(gameId: '1', title: 'A', myRating: 9, friendRating: 9),
        SharedRatedGame(gameId: '2', title: 'B', myRating: 8, friendRating: 6),
        SharedRatedGame(gameId: '3', title: 'C', myRating: 7, friendRating: 10),
        SharedRatedGame(gameId: '4', title: 'D', myRating: 6, friendRating: 4),
        SharedRatedGame(gameId: '5', title: 'E', myRating: 5, friendRating: 3),
      ];
      final result = TasteCompatibilityResult(sharedGames: five);
      expect(result.hasEnoughGames, isTrue);
      expect(result.score, closeTo(80.0, 0.001));
      expect(result.biggestDisagreements.first.title, 'C');
    });

    test('identical ratings score 100 and opposite extremes score 0', () {
      const same = [
        SharedRatedGame(gameId: '1', title: 'A', myRating: 10, friendRating: 10),
      ];
      const opposite = [
        SharedRatedGame(gameId: '1', title: 'A', myRating: 10, friendRating: 1),
      ];
      expect(TasteCompatibilityResult.computeScore(same), 100.0);
      expect(TasteCompatibilityResult.computeScore(opposite), 0.0);
    });
  });

  testWidgets(
      'CompareReviewsScreen Compatibility tab renders score, disagreements, and unplayed recs',
      (tester) async {
    const compat = TasteCompatibilityResult(
      allowed: true,
      sharedGames: [
        SharedRatedGame(
          gameId: '1',
          title: 'Bloodborne',
          myRating: 10,
          friendRating: 10,
        ),
        SharedRatedGame(
          gameId: '2',
          title: 'Returnal',
          myRating: 9,
          friendRating: 6,
        ),
        SharedRatedGame(
          gameId: '3',
          title: 'Sifu',
          myRating: 8,
          friendRating: 8,
        ),
        SharedRatedGame(
          gameId: '4',
          title: 'Hades',
          myRating: 9.5,
          friendRating: 8.5,
        ),
        SharedRatedGame(
          gameId: '5',
          title: 'Stray',
          myRating: 7,
          friendRating: 7.5,
        ),
      ],
      recommendations: [
        FriendRecommendation(
          gameId: '99',
          title: 'Nier Automata',
          friendRating: 9.5,
        ),
      ],
    );

    final social = _FakeCompatSocialController(compat);
    for (final size in [const Size(412, 892), const Size(1280, 900)]) {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            libraryProvider.overrideWith(
              (ref) => _EmptyLibraryController(),
            ),
            socialProvider.overrideWith((ref) => social),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme(),
            home: CompareReviewsScreen(key: ValueKey('cmp_${size.width}')),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Compatibility'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('TASTE COMPATIBILITY'), findsOneWidget);
      expect(find.text('5 shared rated games'), findsOneWidget);
      expect(find.text('Returnal'), findsOneWidget);
      expect(find.text('Nier Automata'), findsOneWidget);
    }
    await tester.binding.setSurfaceSize(null);
  });
}

class _EmptyLibraryController extends LibraryController {
  _EmptyLibraryController() : super(const AuthState()) {
    state = const LibraryState();
  }

  @override
  Future<void> load() async {}
}

class _FakeCompatSocialController extends SocialController {
  _FakeCompatSocialController(this._compat) : super(const AuthState()) {
    state = const SocialState(
      friends: [
        UserProfile(
          id: 'f1',
          username: 'alex_ps',
          displayName: 'Alex',
          psnOnlineId: 'AlexPSN',
        ),
      ],
    );
  }

  final TasteCompatibilityResult _compat;

  @override
  Future<List<RatingComparisonEntry>> fetchRatingComparisons(
    List<UserGame> myLibrary,
  ) async =>
      const [];

  @override
  Future<TasteCompatibilityResult> fetchFriendCompatibility({
    required String friendId,
    required List<UserGame> myLibrary,
  }) async =>
      _compat;
}
