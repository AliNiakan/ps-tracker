import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:ps_tracker/core/theme/app_theme.dart';
import 'package:ps_tracker/core/widgets/game_cover_image.dart';
import 'package:ps_tracker/core/widgets/ps_badge.dart';
import 'package:ps_tracker/core/widgets/rating_display.dart';
import 'package:ps_tracker/features/auth/auth_controller.dart';
import 'package:ps_tracker/features/library/library_screen.dart';
import 'package:ps_tracker/features/library/tier_list_screen.dart';
import 'package:ps_tracker/features/lists/goty_screen.dart';
import 'package:ps_tracker/features/lists/wrapped_screen.dart';
import 'package:ps_tracker/features/social/friend_profile_screen.dart';
import 'package:ps_tracker/models/game.dart';
import 'package:ps_tracker/models/profile.dart';
import 'package:ps_tracker/models/user_game.dart';
import 'package:ps_tracker/providers/library_provider.dart';
import 'package:ps_tracker/providers/profile_provider.dart';
import 'package:ps_tracker/providers/social_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
      'TierBadge and RatingBadge render luxury GOAT and high-contrast tiers',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme(),
        home: const Scaffold(
          backgroundColor: Colors.white,
          body: Stack(
            children: [
              Positioned(top: 8, left: 8, child: TierBadge(tier: TierRank.goat)),
              Positioned(
                  top: 8,
                  right: 8,
                  child: TierBadge(tier: TierRank.a, compact: true)),
              Positioned(
                  bottom: 8,
                  left: 8,
                  child: RatingBadge(rating: 9.5, compact: true)),
              Positioned(bottom: 8, right: 8, child: RatingBadge(rating: 10.0)),
            ],
          ),
        ),
      ),
    );

    expect(find.text('GOAT'), findsOneWidget);
    expect(find.text('A'), findsOneWidget);
    expect(find.text('9.5'), findsOneWidget);
    expect(find.text('10.0 • GOAT'), findsOneWidget);
  });

  testWidgets('GameCoverImage renders Platinum, Gold, Silver, and GOTY indicator',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme(),
        home: const Scaffold(
          body: Wrap(
            spacing: 8,
            children: [
              GameCoverImage(
                title: 'Bloodborne',
                width: 90,
                height: 120,
                trophyBorder: TrophyBorderTier.platinum,
                isGoty: true,
                gotyYear: 2024,
              ),
              GameCoverImage(
                title: 'Sifu',
                width: 90,
                height: 120,
                trophyBorder: TrophyBorderTier.gold,
              ),
              GameCoverImage(
                title: 'Celeste',
                width: 90,
                height: 120,
                trophyBorder: TrophyBorderTier.silver,
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.byType(GameCoverImage), findsNWidgets(3));
    expect(find.text("GOTY '24"), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'TierListScreen renders compact Tier Table, By Rating, and Export button on mobile and desktop',
      (tester) async {
    const g1 = UserGame(
      id: 'ug1',
      userId: 'local',
      gameId: 'g1',
      game: Game(id: 'g1', title: 'Astro Bot'),
      status: GameStatus.platinumed,
      earnedPlatinum: 1,
      numericRating: 10.0,
      tier: TierRank.goat,
    );
    const g2 = UserGame(
      id: 'ug2',
      userId: 'local',
      gameId: 'g2',
      game: Game(id: 'g2', title: 'Returnal'),
      status: GameStatus.playing,
      trophyProgress: 40,
      numericRating: 9.0,
      tier: TierRank.s,
    );
    const g3 = UserGame(
      id: 'ug3',
      userId: 'local',
      gameId: 'g3',
      game: Game(id: 'g3', title: 'Alan Wake 2'),
      status: GameStatus.wantToPlay,
    );

    for (final size in const [Size(412, 892), Size(1280, 900)]) {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpWidget(
        ProviderScope(
          key: ValueKey('scope_${size.width}'),
          overrides: [
            libraryProvider.overrideWith((ref) {
              return _SeededLibraryController(
                const LibraryState(games: [g1, g2, g3]),
              );
            }),
            profileProvider.overrideWith((ref) => _SeededProfileController()),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme(),
            home: TierListScreen(key: ValueKey('tier_${size.width}')),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Unranked Library Games (1)'), findsOneWidget);
      expect(find.text('Export Tier List as Image'), findsOneWidget);

      await tester.tap(find.text('By Rating'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Astro Bot'), findsOneWidget);
      expect(find.text('Returnal'), findsOneWidget);
    }
    await tester.binding.setSurfaceSize(null);
  });

  testWidgets('LibraryScreen omits Completed filter chip and renders cleanly',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 892));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          libraryProvider.overrideWith(
            (ref) => _SeededLibraryController(
              const LibraryState(
                games: [
                  UserGame(
                    id: 'ug1',
                    userId: 'local',
                    gameId: 'g1',
                    game: Game(id: 'g1', title: 'God of War'),
                    status: GameStatus.platinumed,
                    earnedPlatinum: 1,
                    trophyProgress: 100,
                  ),
                ],
              ),
            ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme(),
          home: const LibraryScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Completed'), findsNothing);
    expect(find.text('God of War'), findsOneWidget);
    await tester.binding.setSurfaceSize(null);
  });

  testWidgets('GotyScreen displays pre-created yearly slots', (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 892));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          libraryProvider.overrideWith(
            (ref) => _SeededLibraryController(const LibraryState()),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme(),
          home: const GotyScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('GOTY 2025'), findsOneWidget);
    expect(find.text('GOTY 2024'), findsOneWidget);
    expect(find.text('GOTY 2023'), findsOneWidget);
    await tester.binding.setSurfaceSize(null);
  });

  testWidgets('WrappedScreen supports switching between Yearly and Monthly recap',
      (tester) async {
    final now = DateTime.now();
    await tester.binding.setSurfaceSize(const Size(412, 892));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          libraryProvider.overrideWith(
            (ref) => _SeededLibraryController(
              LibraryState(
                games: [
                  UserGame(
                    id: '1',
                    userId: 'local',
                    gameId: 'g1',
                    game: const Game(id: 'g1', title: 'Astro Bot'),
                    earnedPlatinum: 1,
                    playtimeMinutes: 1200,
                    numericRating: 10.0,
                    lastPlayedAt: now,
                  ),
                ],
              ),
            ),
          ),
          profileProvider.overrideWith((ref) => _SeededProfileController()),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme(),
          home: const WrappedScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Yearly'), findsOneWidget);
    expect(find.text('Monthly'), findsOneWidget);
    expect(find.text('Completed'), findsNothing);

    await tester.tap(find.text('Monthly'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('GAMES ACTIVE THIS MONTH'), findsOneWidget);
    await tester.binding.setSurfaceSize(null);
  });

  testWidgets(
      'FriendProfileScreen displays clean header without technical ID and omits Completed',
      (tester) async {
    const publicBundle = FriendProfileBundle(
      profile: UserProfile(
        id: 'friend-1',
        username: 'trophy_pro_a1b2c3',
        displayName: 'Trophy Pro',
        psnOnlineId: 'TrophyProPSN',
      ),
      psnAccount: ConnectedPsnAccount(
        id: 'psn-1',
        userId: 'friend-1',
        onlineId: 'TrophyProPSN',
        trophyLevel: 310,
        trophyProgress: 42,
        platinumCount: 15,
        goldCount: 90,
        silverCount: 210,
        bronzeCount: 700,
      ),
      games: [
        UserGame(
          id: 'ug1',
          userId: 'friend-1',
          gameId: 'g1',
          game: Game(id: 'g1', title: 'Bloodborne'),
          status: GameStatus.completed,
          earnedPlatinum: 1,
          trophyProgress: 100,
          isPsnVerified: true,
          numericRating: 10.0,
          tier: TierRank.goat,
        ),
        UserGame(
          id: 'ug2',
          userId: 'friend-1',
          gameId: 'g2',
          game: Game(id: 'g2', title: 'God of War Ragnarok'),
          status: GameStatus.playing,
          earnedBronze: 4,
          trophyProgress: 25,
          isPsnVerified: true,
          numericRating: 9.0,
          tier: TierRank.s,
        ),
      ],
    );

    await tester.binding.setSurfaceSize(const Size(412, 892));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          libraryProvider.overrideWith(
              (ref) => _SeededLibraryController(const LibraryState())),
          socialProvider
              .overrideWith((ref) => _FakeSocialController(publicBundle)),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme(),
          home: const FriendProfileScreen(userId: 'friend-1'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('TrophyProPSN'), findsOneWidget);
    expect(find.text('@trophy_pro_a1b2c3'), findsNothing);
    expect(find.text('Completed'), findsNothing);
    expect(find.text('Platinum Collection (1)'), findsOneWidget);
    expect(find.text('CURRENTLY PLAYING'), findsOneWidget);
    await tester.binding.setSurfaceSize(null);
  });

  testWidgets(
      'FriendProfileScreen strictly hides private stats, trophies, library, and reviews',
      (tester) async {
    const privateBundle = FriendProfileBundle(
      profile: UserProfile(
        id: 'friend-2',
        username: 'private_player_99',
        displayName: 'Private Player',
      ),
      canViewLibrary: false,
      canViewTrophies: false,
      canViewReviews: false,
      canViewStats: false,
    );

    await tester.binding.setSurfaceSize(const Size(412, 892));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          libraryProvider.overrideWith(
              (ref) => _SeededLibraryController(const LibraryState())),
          socialProvider
              .overrideWith((ref) => _FakeSocialController(privateBundle)),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme(),
          home: const FriendProfileScreen(userId: 'friend-2'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(
      find.text('This player keeps their gaming statistics private.'),
      findsOneWidget,
    );
    expect(
      find.text('Trophy details are hidden by this player.'),
      findsOneWidget,
    );
    expect(
      find.text('This player’s game library, lists, and reviews are private.'),
      findsOneWidget,
    );

    await tester.binding.setSurfaceSize(null);
  });
}

class _SeededLibraryController extends LibraryController {
  _SeededLibraryController(LibraryState initial) : super(const AuthState()) {
    state = initial;
  }

  @override
  Future<void> load() async {}
}

class _SeededProfileController extends ProfileController {
  _SeededProfileController() : super(const AuthState()) {
    state = const ProfileState();
  }

  @override
  Future<void> load() async {}
}

class _FakeSocialController extends SocialController {
  _FakeSocialController(this._bundle) : super(const AuthState());

  final FriendProfileBundle _bundle;

  @override
  Future<FriendProfileBundle> fetchUserProfileBundle(String targetUserId) async =>
      _bundle;
}
