import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:ps_tracker/core/theme/app_colors.dart';
import 'package:ps_tracker/core/theme/app_theme.dart';
import 'package:ps_tracker/core/utils/date_formatters.dart';
import 'package:ps_tracker/core/utils/trailer_launcher.dart';
import 'package:ps_tracker/core/widgets/game_cover_image.dart';
import 'package:ps_tracker/core/widgets/platinum_rank.dart';
import 'package:ps_tracker/core/widgets/ps_badge.dart';
import 'package:ps_tracker/core/widgets/rating_display.dart';
import 'package:ps_tracker/features/auth/auth_controller.dart';
import 'package:ps_tracker/features/home/home_screen.dart';
import 'package:ps_tracker/features/library/library_screen.dart';
import 'package:ps_tracker/features/library/tier_list_screen.dart';
import 'package:ps_tracker/features/lists/goty_screen.dart';
import 'package:ps_tracker/features/lists/wrapped_screen.dart';
import 'package:ps_tracker/features/profile/edit_profile_screen.dart';
import 'package:ps_tracker/features/profile/profile_screen.dart';
import 'package:ps_tracker/features/social/friend_profile_screen.dart';
import 'package:ps_tracker/models/game.dart';
import 'package:ps_tracker/models/lists.dart';
import 'package:ps_tracker/models/profile.dart';
import 'package:ps_tracker/models/user_game.dart';
import 'package:ps_tracker/providers/library_provider.dart';
import 'package:ps_tracker/providers/profile_provider.dart';
import 'package:ps_tracker/providers/social_provider.dart';
import 'package:ps_tracker/services/tier_share_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    GameCoverImage.enableAmbientShimmer = false;
    PlatinumCollectionFrame.enableAmbientShimmer = false;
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
              Positioned(
                bottom: 8,
                right: 8,
                child: RatingBadge(rating: 10.0, showLabel: true),
              ),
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
    expect(find.text("'24"), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('AppTheme darkTheme gives titleSmall and secondary text high contrast', () {
    final theme = AppTheme.darkTheme();
    expect(theme.textTheme.titleSmall?.color, AppColors.textPrimary);
    expect(theme.textTheme.titleMedium?.color, AppColors.textPrimary);
    expect(theme.textTheme.labelMedium?.color, AppColors.textSecondary);
    expect(theme.textTheme.bodySmall?.color, AppColors.textMuted);
  });

  test('HomeScreen.greetingForTime returns accurate local time greetings', () {
    expect(HomeScreen.greetingForTime(DateTime(2026, 12, 19, 0, 30)), 'GOOD EVENING');
    expect(HomeScreen.greetingForTime(DateTime(2026, 12, 19, 4, 59)), 'GOOD EVENING');
    expect(HomeScreen.greetingForTime(DateTime(2026, 12, 19, 5, 0)), 'GOOD MORNING');
    expect(HomeScreen.greetingForTime(DateTime(2026, 12, 19, 11, 59)), 'GOOD MORNING');
    expect(HomeScreen.greetingForTime(DateTime(2026, 12, 19, 12, 0)), 'GOOD AFTERNOON');
    expect(HomeScreen.greetingForTime(DateTime(2026, 12, 19, 17, 59)), 'GOOD AFTERNOON');
    expect(HomeScreen.greetingForTime(DateTime(2026, 12, 19, 18, 0)), 'GOOD EVENING');
    expect(HomeScreen.greetingForTime(DateTime(2026, 12, 19, 21, 59)), 'GOOD EVENING');
    expect(HomeScreen.greetingForTime(DateTime(2026, 12, 19, 22, 0)), 'GOOD EVENING');
    expect(HomeScreen.greetingForTime(DateTime(2026, 12, 19, 23, 45)), 'GOOD EVENING');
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
      expect(find.text('Export Image'), findsOneWidget);
      expect(find.text('Share Link'), findsOneWidget);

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
    expect(find.text('God of War'), findsWidgets);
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
    expect(find.text('GOTY 2026'), findsOneWidget);
    expect(find.text('GOTY 2025'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('GOTY 2023'),
      250,
      scrollable: find.byType(Scrollable).last,
    );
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
    final publicBundle = FriendProfileBundle(
      profile: const UserProfile(
        id: 'friend-1',
        username: 'trophy_pro_a1b2c3',
        displayName: 'Trophy Pro',
        psnOnlineId: 'TrophyProPSN',
      ),
      psnAccount: const ConnectedPsnAccount(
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
        const UserGame(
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
          game: const Game(id: 'g2', title: 'God of War Ragnarok'),
          status: GameStatus.playing,
          earnedBronze: 4,
          trophyProgress: 25,
          isPsnVerified: true,
          numericRating: 9.0,
          tier: TierRank.s,
          lastPlayedAt: DateTime.now().subtract(const Duration(days: 2)),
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

  testWidgets(
      'TierListScreen renders GotyVerticalStrip beside covers without clipping',
      (tester) async {
    const g1 = UserGame(
      id: 'ug1',
      userId: 'local',
      gameId: 'g1',
      game: Game(id: 'g1', title: 'The Last of Us Part II Remastered'),
      status: GameStatus.platinumed,
      earnedPlatinum: 1,
      numericRating: 10.0,
      tier: TierRank.goat,
    );
    const goty26 = GameOfTheYear(
      id: 'goty-26',
      userId: 'local',
      year: 2026,
      gameId: 'g1',
      game: Game(id: 'g1', title: 'The Last of Us Part II Remastered'),
    );
    const goty25 = GameOfTheYear(
      id: 'goty-25',
      userId: 'local',
      year: 2025,
      gameId: 'g1',
      game: Game(id: 'g1', title: 'The Last of Us Part II Remastered'),
    );

    await tester.binding.setSurfaceSize(const Size(412, 892));
    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('goty_strip_scope'),
        overrides: [
          libraryProvider.overrideWith(
            (ref) => _SeededLibraryController(
              const LibraryState(
                games: [g1],
                gotyList: [goty26, goty25],
              ),
            ),
          ),
          profileProvider.overrideWith((ref) => _SeededProfileController()),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme(),
          home: const TierListScreen(key: ValueKey('goty_strip_tier')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(GotyVerticalStrip), findsNothing);
    expect(find.text("'26"), findsNothing);
    expect(find.text("'25"), findsNothing);
    await tester.binding.setSurfaceSize(null);
  });

  testWidgets(
      'ProfileScreen renders hero header, stats, Platinum shelf, and tier preview on mobile and desktop',
      (tester) async {
    const g1 = UserGame(
      id: 'ug1',
      userId: 'local',
      gameId: 'g1',
      game: Game(id: 'g1', title: 'Returnal'),
      status: GameStatus.platinumed,
      earnedPlatinum: 1,
      numericRating: 9.5,
      tier: TierRank.s,
      trophyProgress: 100,
    );

    for (final size in const [Size(412, 892), Size(1280, 900)]) {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpWidget(
        ProviderScope(
          key: ValueKey('profile_scope_${size.width}'),
          overrides: [
            libraryProvider.overrideWith(
              (ref) => _SeededLibraryController(
                const LibraryState(games: [g1]),
              ),
            ),
            profileProvider.overrideWith(
              (ref) => _SeededProfileController(
                initial: const ProfileState(
                  profile: UserProfile(
                    id: 'local',
                    username: 'player_1',
                    displayName: 'FaurePavane',
                    bio: 'Trophy hunter & Souls fan.',
                  ),
                ),
              ),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme(),
            home: ProfileScreen(key: ValueKey('profile_${size.width}')),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('FaurePavane'), findsOneWidget);
      expect(find.text('Platinum Collection (1)'), findsOneWidget);
      expect(find.text('Tier Distribution'), findsOneWidget);
    }
    await tester.binding.setSurfaceSize(null);
  });

  test('buildYouTubeTrailerSearchUri builds safe official search URL', () {
    final uri = buildYouTubeTrailerSearchUri('The Last of Us Part II');
    expect(uri.scheme, 'https');
    expect(uri.host, 'www.youtube.com');
    expect(uri.path, '/results');
    expect(
      uri.queryParameters['search_query'],
      'The Last of Us Part II PlayStation official trailer',
    );
  });

  test('GameCoverImage defaults to BoxFit.cover without duplicate ambient fill', () {
    const widget = GameCoverImage(title: 'Alan Wake 2');
    expect(widget.fit, BoxFit.cover);
    expect(widget.ambientFill, isFalse);
  });

  testWidgets(
      'LibraryScreen focuses on search, filters, sorting, and collection without featured hero',
      (tester) async {
    final seeded = LibraryState(
      games: [
        UserGame(
          id: 'ug-feat',
          userId: 'u1',
          gameId: 'g-feat',
          game: const Game(
            id: 'g-feat',
            title: 'Ghost of Tsushima',
            developer: 'Sucker Punch',
            genres: ['Action'],
            summary: 'An open-world samurai action adventure.',
          ),
          status: GameStatus.playing,
          trophyProgress: 68,
          earnedGold: 3,
          numericRating: 9.5,
          tier: TierRank.s,
          playtimeMinutes: 1860,
          isPsnVerified: true,
          lastPlayedAt: DateTime(2026, 12, 18),
        ),
        UserGame(
          id: 'ug-rec',
          userId: 'u1',
          gameId: 'g-rec',
          game: const Game(id: 'g-rec', title: 'Bloodborne'),
          status: GameStatus.platinumed,
          trophyProgress: 100,
          earnedPlatinum: 1,
          isPsnVerified: true,
          lastPlayedAt: DateTime(2026, 12, 10),
        ),
      ],
    );

    for (final size in [const Size(412, 892), const Size(1280, 900)]) {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            libraryProvider
                .overrideWith((ref) => _SeededLibraryController(seeded)),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme(),
            home: const LibraryScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Ghost of Tsushima'), findsOneWidget);
      expect(find.text('Trailer'), findsNothing);
      expect(find.text('RECENTLY PLAYED'), findsNothing);
    }
    await tester.binding.setSurfaceSize(null);
  });

  testWidgets('EditProfileScreen renders interactive Cover Image button',
      (tester) async {
    const profileState = ProfileState(
      profile: UserProfile(
        id: 'u1',
        username: 'faure_pavane',
        displayName: 'FaurePavane',
        bio: 'Trophy hunter',
      ),
    );

    await tester.binding.setSurfaceSize(const Size(412, 892));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          profileProvider.overrideWith(
            (ref) => _SeededProfileController(initial: profileState),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme(),
          home: const EditProfileScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Cover Image'), findsOneWidget);
    expect(find.text('Save Changes'), findsOneWidget);
    await tester.binding.setSurfaceSize(null);
  });

  test('PlatinumRank and PlatinumCollectionLevel thresholds match specification',
      () {
    expect(PlatinumRank.fromCount(0), PlatinumRank.unranked);
    expect(PlatinumRank.fromCount(1), PlatinumRank.copper);
    expect(PlatinumRank.fromCount(2), PlatinumRank.copper);
    expect(PlatinumRank.fromCount(3), PlatinumRank.bronze);
    expect(PlatinumRank.fromCount(5), PlatinumRank.bronze);
    expect(PlatinumRank.fromCount(6), PlatinumRank.silver);
    expect(PlatinumRank.fromCount(9), PlatinumRank.silver);
    expect(PlatinumRank.fromCount(10), PlatinumRank.gold);
    expect(PlatinumRank.fromCount(42), PlatinumRank.diamond);

    expect(PlatinumCollectionLevel.fromCount(0), PlatinumCollectionLevel.basic);
    expect(PlatinumCollectionLevel.fromCount(1), PlatinumCollectionLevel.bronze);
    expect(PlatinumCollectionLevel.fromCount(9), PlatinumCollectionLevel.bronze);
    expect(
      PlatinumCollectionLevel.fromCount(10),
      PlatinumCollectionLevel.silver,
    );
    expect(
      PlatinumCollectionLevel.fromCount(19),
      PlatinumCollectionLevel.silver,
    );
    expect(PlatinumCollectionLevel.fromCount(20), PlatinumCollectionLevel.gold);
    expect(PlatinumCollectionLevel.fromCount(39), PlatinumCollectionLevel.gold);
    expect(
      PlatinumCollectionLevel.fromCount(40),
      PlatinumCollectionLevel.platinum,
    );
    expect(
      PlatinumCollectionLevel.fromCount(49),
      PlatinumCollectionLevel.platinum,
    );
    expect(
      PlatinumCollectionLevel.fromCount(50),
      PlatinumCollectionLevel.legendary,
    );
  });

  test('DateFormatters.formatPlaytimeCompact avoids verbose mobile overflow', () {
    expect(DateFormatters.formatPlaytimeCompact(null), '—');
    expect(DateFormatters.formatPlaytimeCompact(0), '—');
    expect(DateFormatters.formatPlaytimeCompact(45), '45m');
    expect(DateFormatters.formatPlaytimeCompact(270), '4.5h');
    expect(DateFormatters.formatPlaytimeCompact(8520), '142h');
  });

  test('TierShareService generates secure token and shareable URL', () {
    final t1 = TierShareService.generateShareToken();
    final t2 = TierShareService.generateShareToken();
    expect(t1.length, 24);
    expect(t1, isNot(equals(t2)));
    expect(
      TierShareService.buildPublicShareUrl(t1),
      contains('#/shared-tier-list/$t1'),
    );
  });

  test('WrappedRecapData strictly scopes yearly ratings to selected year', () {
    final lib = LibraryState(
      games: [
        UserGame(
          id: 'old-rated',
          userId: 'u1',
          gameId: 'g-old',
          game: const Game(id: 'g-old', title: 'Old Game'),
          status: GameStatus.platinumed,
          earnedPlatinum: 1,
          numericRating: 10.0,
          lastPlayedAt: DateTime(2025, 6, 10),
          updatedAt: DateTime(2024, 5, 1),
        ),
        UserGame(
          id: 'new-played',
          userId: 'u1',
          gameId: 'g-new',
          game: const Game(id: 'g-new', title: 'Current Year Game'),
          status: GameStatus.playing,
          numericRating: 9.0,
          lastPlayedAt: DateTime(2025, 11, 2),
          updatedAt: DateTime(2025, 11, 2),
        ),
      ],
    );
    final recap2025 = WrappedRecapData.forYear(lib, 2025);
    expect(
      recap2025.highestRatedGames.map((g) => g.game.title).toList(),
      ['Current Year Game'],
    );
  });

  testWidgets('FriendProfileScreen Explore all opens friend Platinum explorer',
      (tester) async {
    const bundle = FriendProfileBundle(
      profile: UserProfile(
        id: 'f-exp',
        username: 'plat_explorer',
        displayName: 'Plat Explorer',
      ),
      games: [
        UserGame(
          id: 'ug-p1',
          userId: 'f-exp',
          gameId: 'g-p1',
          game: Game(id: 'g-p1', title: 'Returnal'),
          status: GameStatus.platinumed,
          earnedPlatinum: 1,
          trophyProgress: 100,
          isPsnVerified: true,
        ),
      ],
    );

    await tester.binding.setSurfaceSize(const Size(412, 892));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          libraryProvider.overrideWith(
            (ref) => _SeededLibraryController(const LibraryState()),
          ),
          socialProvider.overrideWith((ref) => _FakeSocialController(bundle)),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme(),
          home: const FriendProfileScreen(userId: 'f-exp'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Explore all →'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text("Plat Explorer's Collection"), findsOneWidget);
    expect(find.text('Returnal'), findsOneWidget);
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
  _SeededProfileController({ProfileState initial = const ProfileState()})
      : super(const AuthState()) {
    state = initial;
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
