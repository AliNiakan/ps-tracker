import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:ps_tracker/core/theme/app_theme.dart';
import 'package:ps_tracker/core/widgets/game_cover_image.dart';
import 'package:ps_tracker/core/widgets/platinum_rank.dart';
import 'package:ps_tracker/features/auth/auth_controller.dart';
import 'package:ps_tracker/features/lists/dropped_insights_screen.dart';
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

  group('DropReason & 30-day inactivity helpers', () {
    test('DropReason.fromString parses all valid reasons', () {
      expect(DropReason.fromString('too_hard'), DropReason.tooHard);
      expect(DropReason.fromString('got_boring'), DropReason.gotBoring);
      expect(DropReason.fromString('no_time'), DropReason.noTime);
      expect(DropReason.fromString('other'), DropReason.other);
      expect(DropReason.fromString('unknown'), isNull);
    });

    test('isDropInsightCandidate requires started unfinished game >=30d inactive',
        () {
      final stale = UserGame(
        id: '1',
        userId: 'u1',
        gameId: 'g1',
        game: const Game(id: 'g1', title: 'Sifu'),
        status: GameStatus.playing,
        earnedBronze: 2,
        trophyProgress: 20,
        lastPlayedAt: DateTime.now().subtract(const Duration(days: 45)),
      );
      expect(stale.isDropInsightCandidate, isTrue);
      expect(stale.shouldShowDropPrompt, isTrue);

      final withReason = stale.copyWith(dropReason: 'too_hard');
      expect(withReason.shouldShowDropPrompt, isFalse);

      final dismissed = stale.copyWith(dropPromptDismissedAt: DateTime.now());
      expect(dismissed.shouldShowDropPrompt, isFalse);

      final platinum = stale.copyWith(earnedPlatinum: 1, trophyProgress: 100);
      expect(platinum.isDropInsightCandidate, isFalse);

      final recent = stale.copyWith(
        lastPlayedAt: DateTime.now().subtract(const Duration(days: 10)),
      );
      expect(recent.isDropInsightCandidate, isFalse);
    });
  });

  testWidgets(
      'DroppedInsightsScreen shows fallback trophy note, logs reason, and dismisses',
      (tester) async {
    final seeded = LibraryState(
      games: [
        UserGame(
          id: '1',
          userId: 'u1',
          gameId: 'g1',
          game: const Game(id: 'g1', title: 'Sekiro'),
          status: GameStatus.playing,
          earnedBronze: 3,
          trophyProgress: 25,
          lastPlayedAt: DateTime.now().subtract(const Duration(days: 50)),
        ),
        UserGame(
          id: '2',
          userId: 'u1',
          gameId: 'g2',
          game: const Game(id: 'g2', title: 'Star Wars'),
          status: GameStatus.playing,
          earnedSilver: 1,
          trophyProgress: 18,
          lastPlayedAt: DateTime.now().subtract(const Duration(days: 60)),
        ),
      ],
    );
    final controller = _SeededDropLibraryController(seeded);

    for (final size in [const Size(412, 892), const Size(1280, 900)]) {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [libraryProvider.overrideWith((ref) => controller)],
          child: MaterialApp(
            theme: AppTheme.darkTheme(),
            home: DroppedInsightsScreen(key: ValueKey('drop_${size.width}')),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Last trophy date unavailable'), findsWidgets);
    }

    // Pick "Too hard" on first prompt (Star Wars is oldest)
    await tester.tap(find.text('Too hard').first);
    await tester.pumpAndSettle();
    expect(find.text('COMMON REASONS'), findsOneWidget);
    expect(find.text('Needs Review (1)'), findsOneWidget);
    expect(find.text('Logged (1)'), findsOneWidget);

    // Dismiss the remaining prompt
    await tester.tap(find.byTooltip('Dismiss prompt'));
    await tester.pumpAndSettle();
    expect(find.text('All caught up'), findsOneWidget);
    await tester.binding.setSurfaceSize(null);
  });
}

class _SeededDropLibraryController extends LibraryController {
  _SeededDropLibraryController(LibraryState initial) : super(const AuthState()) {
    state = initial;
  }

  @override
  Future<void> load() async {}
}
