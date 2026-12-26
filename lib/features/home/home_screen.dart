import 'dart:ui' show FontFeature;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/date_formatters.dart';
import '../../core/widgets/game_cover_image.dart';
import '../../core/widgets/ps_avatar.dart';
import '../../core/widgets/ps_badge.dart';
import '../../core/widgets/ps_empty_state.dart';
import '../../core/widgets/ps_skeleton.dart';
import '../../core/widgets/rating_display.dart';
import '../../core/widgets/trophy_icon.dart';
import '../../models/lists.dart';
import '../../models/profile.dart';
import '../../models/social.dart';
import '../../models/user_game.dart';
import '../../providers/library_provider.dart';
import '../../providers/profile_provider.dart';
import '../../providers/social_provider.dart';
import '../auth/auth_controller.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  /// Returns an uppercase greeting matching the user's local device time:
  /// - 05:00–11:59: GOOD MORNING
  /// - 12:00–17:59: GOOD AFTERNOON
  /// - 18:00–04:59: GOOD EVENING
  static String greetingForTime(DateTime localTime) {
    final hour = localTime.hour;
    if (hour >= 5 && hour < 12) return 'GOOD MORNING';
    if (hour >= 12 && hour < 18) return 'GOOD AFTERNOON';
    return 'GOOD EVENING';
  }

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen>
    with WidgetsBindingObserver {
  DateTime _localNow = DateTime.now().toLocal();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      setState(() => _localNow = DateTime.now().toLocal());
    }
  }

  String _timeGreeting() => HomeScreen.greetingForTime(_localNow);

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final profileState = ref.watch(profileProvider);
    final libraryState = ref.watch(libraryProvider);
    final socialState = ref.watch(socialProvider);

    final profile = profileState.profile;
    final psn = profileState.psnAccount;
    final displayId = psn?.onlineId ?? profile?.displayName ?? 'Player';
    final avatarUrl = (profile?.avatarUrl?.isNotEmpty ?? false)
        ? profile!.avatarUrl
        : psn?.avatarUrl;

    final recentlyPlayed = [...libraryState.games]..sort((a, b) {
        final da = a.lastPlayedAt ?? a.updatedAt ?? DateTime(1990);
        final db = b.lastPlayedAt ?? b.updatedAt ?? DateTime(1990);
        return db.compareTo(da);
      });

    final currentlyPlaying =
        recentlyPlayed.where((g) => g.isCurrentlyPlaying).toList();

    final featuredGame = currentlyPlaying.isNotEmpty
        ? currentlyPlaying.first
        : (recentlyPlayed.isNotEmpty ? recentlyPlayed.first : null);

    final shelfGames = (recentlyPlayed.length > 1 && featuredGame != null)
        ? recentlyPlayed
            .where((g) => g.gameId != featuredGame.gameId)
            .take(12)
            .toList()
        : recentlyPlayed.take(12).toList();

    final nearCompletion =
        libraryState.games.where((g) => g.isNearCompletion).take(4).toList();
    final anticipated = libraryState.anticipated.take(3).toList();
    final activeGoals =
        libraryState.goals.where((g) => !g.isCompleted).take(3).toList();

    final platDisplay =
        psn != null ? psn.platinumCount : libraryState.platinumGameCount;

    final activityFeed = _buildHomeActivityItems(
      socialActivities: socialState.activities,
      recentGames: recentlyPlayed,
    );

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          color: AppColors.psBlueBright,
          backgroundColor: AppColors.bgElevated,
          onRefresh: () async {
            setState(() => _localNow = DateTime.now().toLocal());
            await Future.wait([
              ref.read(profileProvider.notifier).load(),
              ref.read(libraryProvider.notifier).load(),
              if (auth.isAuthenticated)
                ref.read(socialProvider.notifier).loadAll(),
            ]);
          },
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.md,
              AppSpacing.md,
              AppSpacing.xxl,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints:
                    const BoxConstraints(maxWidth: AppSpacing.maxContentWidth),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 1. Editorial Profile Masthead (no card box)
                    _EditorialMasthead(
                      greeting: _timeGreeting(),
                      displayId: displayId,
                      avatarUrl: avatarUrl,
                      subtitle: auth.isLocalPreview
                          ? 'Local Device Mode'
                          : (psn != null
                              ? 'PSN Lv. ${psn.trophyLevel} • Synced ${DateFormatters.relativeTime(psn.lastSyncedAt)}'
                              : 'PlayStation Journal & Library'),
                      unreadCount: socialState.unreadNotificationCount,
                      onOpenProfile: () => context.go('/profile'),
                      onOpenWrapped: () => context.push('/wrapped'),
                      onOpenNotifications: () => context.push('/notifications'),
                    ),

                    if (profileState.errorMessage != null ||
                        libraryState.errorMessage != null) ...[
                      const SizedBox(height: AppSpacing.sm),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.bgSecondary,
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusSm),
                          border: Border.all(
                            color: AppColors.warning.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Text(
                          profileState.errorMessage ??
                              libraryState.errorMessage!,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.warning,
                          ),
                        ),
                      ),
                    ],

                    const SizedBox(height: AppSpacing.lg),

                    // 2. Typographic Gaming Statistics Ledger
                    _StatsLedger(
                      totalGames: libraryState.games.length,
                      playingCount: currentlyPlaying.length,
                      platinums: platDisplay,
                      avgRating: libraryState.averageRating,
                      onTapLibrary: () => context.go('/library'),
                      onTapTrophies: () => context.push('/trophy-room'),
                      onTapRankings: () => context.push('/tier-list'),
                    ),

                    const SizedBox(height: AppSpacing.lg),

                    // 3. Featured Game Spotlight
                    if (libraryState.isLoading && libraryState.games.isEmpty)
                      const PsSkeletonBox(
                        width: double.infinity,
                        height: 210,
                        borderRadius: AppSpacing.radiusMd,
                      )
                    else if (featuredGame != null)
                      _FeaturedGameSpotlight(
                        userGame: featuredGame,
                        isCurrentlyPlaying: currentlyPlaying.isNotEmpty,
                        gotyYear:
                            libraryState.gotyYearFor(featuredGame.gameId),
                        onOpen: () => context.push(
                          '/game/${featuredGame.gameId}',
                          extra: featuredGame,
                        ),
                      )
                    else
                      PsEmptyState(
                        icon: Icons.sports_esports_outlined,
                        title: 'Begin Your Collection',
                        message:
                            'Import played titles with your PSN Online ID or browse Discover to curate your PlayStation library.',
                        actionLabel: 'Browse Discover',
                        onAction: () => context.go('/discover'),
                      ),

                    const SizedBox(height: AppSpacing.lg),

                    // 3b. Compact Friends Activity Strip (App Friends only, real timestamps)
                    if (auth.isAuthenticated) ...[
                      _HomeFriendsActivityStrip(
                        activities: socialState.activities,
                        isLoading: socialState.isLoading &&
                            socialState.activities.isEmpty,
                        onSeeAll: () => context.go('/social'),
                        onOpenProfile: (userId) => context.push('/user/$userId'),
                      ),
                      const SizedBox(height: AppSpacing.xl),
                    ] else
                      const SizedBox(height: AppSpacing.xl),

                    // 4. Recently Played Steam-like Poster Shelf
                    _SectionHeader(
                      title: 'Recently Played',
                      actionLabel: 'Library (${libraryState.games.length})',
                      onAction: () => context.go('/library'),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    if (libraryState.isLoading && libraryState.games.isEmpty)
                      const PsGridSkeleton(itemCount: 4)
                    else if (shelfGames.isEmpty && featuredGame == null)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          'Your recently played posters will appear here once games are added.',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      )
                    else
                      SizedBox(
                        height: 248,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          cacheExtent: 600,
                          itemCount: shelfGames.isNotEmpty
                              ? shelfGames.length
                              : (featuredGame != null ? 1 : 0),
                          separatorBuilder: (_, __) =>
                              const SizedBox(width: 14),
                          itemBuilder: (context, index) {
                            final ug = shelfGames.isNotEmpty
                                ? shelfGames[index]
                                : featuredGame!;
                            return _PosterShelfItem(
                              userGame: ug,
                              gotyYear: libraryState.gotyYearFor(ug.gameId),
                              onTap: () => context.push(
                                '/game/${ug.gameId}',
                                extra: ug,
                              ),
                            );
                          },
                        ),
                      ),

                    const SizedBox(height: AppSpacing.xl),

                    // 5. Trophy Progress & Near Completion (asymmetric desktop split)
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final isWide = constraints.maxWidth >= 820;
                        final trophyBlock = _TrophyProgressSection(
                          psn: psn,
                          nearCompletion: nearCompletion,
                          onOpenTrophyRoom: () => context.push('/trophy-room'),
                          onOpenPsnConnect: () => context.push('/psn-connect'),
                          onOpenGame: (ug) =>
                              context.push('/game/${ug.gameId}', extra: ug),
                        );

                        final anticipatedAndActivity = Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _MostAnticipatedSection(
                              items: anticipated,
                              onManage: () => context.push('/cant-wait-for'),
                            ),
                            const SizedBox(height: AppSpacing.xl),
                            _GamingActivitySection(
                              items: activityFeed,
                              hasCloudSocial: auth.isAuthenticated,
                              onOpenSocial: () => context.go('/social'),
                            ),
                          ],
                        );

                        if (!isWide) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              trophyBlock,
                              const SizedBox(height: AppSpacing.xl),
                              anticipatedAndActivity,
                            ],
                          );
                        }

                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(flex: 5, child: trophyBlock),
                            const SizedBox(width: AppSpacing.xl),
                            Expanded(flex: 6, child: anticipatedAndActivity),
                          ],
                        );
                      },
                    ),

                    if (activeGoals.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.xl),
                      _SectionHeader(
                        title: 'Active Goals',
                        actionLabel: 'Manage',
                        onAction: () => context.push('/goals'),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Container(
                        decoration: const BoxDecoration(
                          border: Border(
                            top: BorderSide(color: AppColors.border),
                          ),
                        ),
                        child: Column(
                          children: [
                            for (final goal in activeGoals)
                              InkWell(
                                onTap: () => context.push('/goals'),
                                child: Container(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 12),
                                  decoration: const BoxDecoration(
                                    border: Border(
                                      bottom:
                                          BorderSide(color: AppColors.border),
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              goal.title,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .titleMedium,
                                            ),
                                          ),
                                          Text(
                                            '${goal.currentValue}/${goal.targetValue}',
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall,
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(2),
                                        child: LinearProgressIndicator(
                                          value: goal.progressRatio,
                                          minHeight: 3,
                                          backgroundColor: AppColors.bgElevated,
                                          color: AppColors.psBlueBright,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],

                    const SizedBox(height: AppSpacing.xl),

                    // 6. Editorial Index for Secondary Collections
                    const _SectionHeader(title: 'Collections & Tools'),
                    const SizedBox(height: AppSpacing.xs),
                    _EditorialIndexGrid(
                      items: [
                        _IndexLink(
                          label: 'Tier Table',
                          meta: 'Plat – Copper',
                          icon: Icons.view_list_rounded,
                          onTap: () => context.push('/tier-list'),
                        ),
                        _IndexLink(
                          label: 'Trophy Room',
                          meta: '$platDisplay Platinums',
                          icon: Icons.emoji_events_outlined,
                          onTap: () => context.push('/trophy-room'),
                        ),
                        _IndexLink(
                          label: 'Want to Play',
                          meta: '${libraryState.wantToPlay.length} queued',
                          icon: Icons.bookmark_border_rounded,
                          onTap: () => context.push('/want-to-play'),
                        ),
                        _IndexLink(
                          label: 'Gaming Goals',
                          meta: '${activeGoals.length} active',
                          icon: Icons.flag_outlined,
                          onTap: () => context.push('/goals'),
                        ),
                        _IndexLink(
                          label: 'Gaming Journal',
                          meta: '${libraryState.journal.length} entries',
                          icon: Icons.menu_book_outlined,
                          onTap: () => context.push('/journal'),
                        ),
                        _IndexLink(
                          label: 'Replay List',
                          meta: '${libraryState.replayList.length} titles',
                          icon: Icons.replay_rounded,
                          onTap: () => context.push('/replay-list'),
                        ),
                        _IndexLink(
                          label: 'Game of the Year',
                          meta: '${libraryState.gotyList.length} picks',
                          icon: Icons.workspace_premium_outlined,
                          onTap: () => context.push('/goty'),
                        ),
                        _IndexLink(
                          label: 'Compare Ratings',
                          meta: 'Community & friends',
                          icon: Icons.compare_arrows_rounded,
                          onTap: () => context.push('/compare-reviews'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<_HomeActivityItem> _buildHomeActivityItems({
    required List<SocialActivity> socialActivities,
    required List<UserGame> recentGames,
  }) {
    if (socialActivities.isNotEmpty) {
      return socialActivities.take(4).map((a) {
        final name = a.author?.displayName ?? 'You';
        return _HomeActivityItem(
          title: '$name • ${a.activityType.label}',
          detail: a.summary,
          timestamp: DateFormatters.relativeTime(a.createdAt),
          accent: a.activityType.value == 'earned_platinum'
              ? AppColors.platinum
              : AppColors.psBlueBright,
        );
      }).toList();
    }

    return recentGames.take(4).map((ug) {
      final eff = ug.effectiveStatus;
      final verb = switch (eff) {
        GameStatus.platinumed => 'Platinum',
        GameStatus.playing => 'Playing',
        GameStatus.replaying => 'Replaying',
        GameStatus.completed => 'Synced',
        _ => eff.label,
      };
      return _HomeActivityItem(
        title: '$verb • ${ug.platform}',
        detail: '${ug.game.title} (${ug.trophyProgress}% trophies)',
        timestamp: DateFormatters.relativeTime(ug.lastPlayedAt ?? ug.updatedAt),
        accent: ug.isPlatinum
            ? AppColors.platinum
            : AppColors.textSecondary,
      );
    }).toList();
  }
}

class _EditorialMasthead extends StatelessWidget {
  const _EditorialMasthead({
    required this.greeting,
    required this.displayId,
    required this.avatarUrl,
    required this.subtitle,
    required this.unreadCount,
    required this.onOpenProfile,
    required this.onOpenWrapped,
    required this.onOpenNotifications,
  });

  final String greeting;
  final String displayId;
  final String? avatarUrl;
  final String subtitle;
  final int unreadCount;
  final VoidCallback onOpenProfile;
  final VoidCallback onOpenWrapped;
  final VoidCallback onOpenNotifications;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        GestureDetector(
          onTap: onOpenProfile,
          child: PsAvatar(
            displayName: displayId,
            imageUrl: avatarUrl,
            radius: 23,
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                greeting,
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.2,
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                displayId,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 1),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Gaming Wrapped',
          onPressed: onOpenWrapped,
          icon: const Icon(
            Icons.auto_awesome_outlined,
            color: AppColors.textSecondary,
          ),
        ),
        IconButton(
          tooltip: 'Notifications',
          onPressed: onOpenNotifications,
          icon: unreadCount > 0
              ? Badge.count(
                  count: unreadCount,
                  child: const Icon(
                    Icons.notifications_outlined,
                    color: AppColors.textSecondary,
                  ),
                )
              : const Icon(
                  Icons.notifications_outlined,
                  color: AppColors.textSecondary,
                ),
        ),
      ],
    );
  }
}

class _StatsLedger extends StatelessWidget {
  const _StatsLedger({
    required this.totalGames,
    required this.playingCount,
    required this.platinums,
    required this.avgRating,
    required this.onTapLibrary,
    required this.onTapTrophies,
    required this.onTapRankings,
  });

  final int totalGames;
  final int playingCount;
  final int platinums;
  final double? avgRating;
  final VoidCallback onTapLibrary;
  final VoidCallback onTapTrophies;
  final VoidCallback onTapRankings;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: const BoxDecoration(
        border: Border(
          top: BorderSide(color: AppColors.border),
          bottom: BorderSide(color: AppColors.border),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: _LedgerCell(
              value: '$totalGames',
              label: 'Library Games',
              onTap: onTapLibrary,
            ),
          ),
          const _LedgerRule(),
          Expanded(
            child: _LedgerCell(
              value: '$playingCount',
              label: 'Playing',
              valueColor: AppColors.psBlueBright,
              onTap: onTapLibrary,
            ),
          ),
          const _LedgerRule(),
          Expanded(
            child: _LedgerCell(
              value: '$platinums',
              label: 'Platinums',
              valueColor: AppColors.platinum,
              onTap: onTapTrophies,
            ),
          ),
          const _LedgerRule(),
          Expanded(
            child: _LedgerCell(
              value: avgRating != null ? avgRating!.toStringAsFixed(1) : '—',
              label: 'Avg Score',
              valueColor:
                  avgRating != null ? AppColors.gold : AppColors.textMuted,
              onTap: onTapRankings,
            ),
          ),
        ],
      ),
    );
  }
}

class _LedgerCell extends StatelessWidget {
  const _LedgerCell({
    required this.value,
    required this.label,
    required this.onTap,
    this.valueColor,
  });

  final String value;
  final String label;
  final VoidCallback onTap;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.4,
                fontFeatures: const [FontFeature.tabularFigures()],
                color: valueColor ?? AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: AppColors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LedgerRule extends StatelessWidget {
  const _LedgerRule();

  @override
  Widget build(BuildContext context) {
    return Container(width: 1, height: 32, color: AppColors.border);
  }
}

class _FeaturedGameSpotlight extends StatelessWidget {
  const _FeaturedGameSpotlight({
    required this.userGame,
    required this.isCurrentlyPlaying,
    required this.onOpen,
    this.gotyYear,
  });

  final UserGame userGame;
  final bool isCurrentlyPlaying;
  final VoidCallback onOpen;
  final int? gotyYear;

  @override
  Widget build(BuildContext context) {
    final game = userGame.game;
    final lastDate = userGame.lastPlayedAt ?? userGame.updatedAt;
    final eyebrow = isCurrentlyPlaying ? 'NOW PLAYING' : 'LAST PLAYED';

    return Material(
      color: AppColors.bgSecondary,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        side: const BorderSide(color: AppColors.borderStrong),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 560;
              final posterWidth = isWide ? 126.0 : 96.0;
              final posterHeight = isWide ? 170.0 : 132.0;

              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    decoration: userGame.trophyBorderTier !=
                            TrophyBorderTier.none
                        ? null
                        : BoxDecoration(
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: AppColors.borderStrong),
                          ),
                    child: GameCoverImage(
                      title: game.title,
                      coverUrl: game.coverUrl,
                      width: posterWidth,
                      height: posterHeight,
                      borderRadius: userGame.trophyBorderTier !=
                              TrophyBorderTier.none
                          ? 6
                          : 5,
                      trophyBorder: userGame.trophyBorderTier,
                      isGoty: gotyYear != null,
                      gotyYear: gotyYear,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: isCurrentlyPlaying
                                    ? AppColors.psBlueBright
                                    : AppColors.textMuted,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              eyebrow,
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.1,
                                color: AppColors.textSecondary,
                              ),
                            ),
                            const Spacer(),
                            if (userGame.numericRating != null)
                              RatingBadge(
                                rating: userGame.numericRating!,
                                compact: true,
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          game.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: isWide
                              ? Theme.of(context).textTheme.headlineMedium
                              : Theme.of(context).textTheme.headlineSmall,
                        ),
                        const SizedBox(height: 4),
                        GameMetaIconsRow(
                          platform: userGame.platform,
                          isPlatinum: userGame.isPlatinum,
                          playtimeMinutes: userGame.playtimeMinutes,
                          lastPlayedAt: lastDate,
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(2),
                                child: LinearProgressIndicator(
                                  value: userGame.trophyProgress / 100,
                                  minHeight: 4,
                                  backgroundColor: AppColors.bgElevated,
                                  color: userGame.trophyProgress == 100
                                      ? AppColors.platinum
                                      : AppColors.psBlueBright,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              '${userGame.trophyProgress}%',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: TrophyCountsRow(
                                platinum: userGame.earnedPlatinum,
                                gold: userGame.earnedGold,
                                silver: userGame.earnedSilver,
                                bronze: userGame.earnedBronze,
                                compact: true,
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Text(
                              'Details →',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.psBlueBright,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _PosterShelfItem extends StatelessWidget {
  const _PosterShelfItem({
    required this.userGame,
    required this.onTap,
    this.gotyYear,
  });

  final UserGame userGame;
  final VoidCallback onTap;
  final int? gotyYear;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 136,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Container(
                      decoration: userGame.trophyBorderTier !=
                              TrophyBorderTier.none
                          ? null
                          : BoxDecoration(
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: AppColors.border),
                            ),
                      child: GameCoverImage(
                        title: userGame.game.title,
                        coverUrl: userGame.game.coverUrl,
                        borderRadius: userGame.trophyBorderTier !=
                                TrophyBorderTier.none
                            ? 6
                            : 5,
                        trophyBorder: userGame.trophyBorderTier,
                        isGoty: gotyYear != null,
                        gotyYear: gotyYear,
                      ),
                    ),
                  ),
                  if (userGame.numericRating != null)
                    Positioned(
                      top: 6,
                      right: 6,
                      child: RatingBadge(
                        rating: userGame.numericRating!,
                        compact: true,
                      ),
                    ),
                  if (userGame.isPlatinum)
                    Positioned(
                      bottom: 6,
                      right: 6,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: AppColors.bgPrimary.withValues(alpha: 0.92),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(
                            color: AppColors.platinum.withValues(alpha: 0.65),
                          ),
                        ),
                        child: const Icon(
                          Icons.emoji_events_rounded,
                          size: 13,
                          color: AppColors.platinum,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(1),
              child: LinearProgressIndicator(
                value: userGame.trophyProgress / 100,
                minHeight: 2.5,
                backgroundColor: AppColors.bgElevated,
                color: userGame.trophyProgress == 100
                    ? AppColors.platinum
                    : AppColors.psBlueBright,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              userGame.game.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 2),
            Text(
              '${userGame.platform} • ${userGame.trophyProgress}%',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _TrophyProgressSection extends StatelessWidget {
  const _TrophyProgressSection({
    required this.psn,
    required this.nearCompletion,
    required this.onOpenTrophyRoom,
    required this.onOpenPsnConnect,
    required this.onOpenGame,
  });

  final ConnectedPsnAccount? psn;
  final List<UserGame> nearCompletion;
  final VoidCallback onOpenTrophyRoom;
  final VoidCallback onOpenPsnConnect;
  final ValueChanged<UserGame> onOpenGame;

  @override
  Widget build(BuildContext context) {
    final account = psn;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionHeader(
          title: 'Trophy Progress',
          actionLabel: account != null ? 'Trophy Room' : 'Link PSN',
          onAction: account != null ? onOpenTrophyRoom : onOpenPsnConnect,
        ),
        const SizedBox(height: AppSpacing.sm),
        ClipRRect(
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.bgSecondary,
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              border: Border.all(color: AppColors.border),
            ),
            child: Stack(
              children: [
                const Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: 3,
                  child: ColoredBox(color: AppColors.psBlue),
                ),
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: account == null
                      ? Row(
                          children: [
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Connect PlayStation Network',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                  SizedBox(height: 3),
                                  Text(
                                    'Enter your PSN Online ID to sync trophy level, rarity, and progress.',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            ElevatedButton(
                              onPressed: onOpenPsnConnect,
                              child: const Text('Connect'),
                            ),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  'Level ${account.trophyLevel}',
                                  style:
                                      Theme.of(context).textTheme.headlineSmall,
                                ),
                                const SizedBox(width: 10),
                                PsBadge(
                                  label:
                                      account.isVerified ? 'Verified' : 'Synced',
                                  color: account.isVerified
                                      ? AppColors.psBlueBright
                                      : AppColors.textSecondary,
                                  compact: true,
                                ),
                                const Spacer(),
                                Text(
                                  '${account.trophyProgress}% to Lv.${account.trophyLevel + 1}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(2),
                              child: LinearProgressIndicator(
                                value: account.trophyProgress / 100,
                                minHeight: 4,
                                backgroundColor: AppColors.bgElevated,
                                color: AppColors.psBlueBright,
                              ),
                            ),
                            const SizedBox(height: 14),
                            TrophyCountsRow(
                              platinum: account.platinumCount,
                              gold: account.goldCount,
                              silver: account.silverCount,
                              bronze: account.bronzeCount,
                            ),
                          ],
                        ),
                ),
              ],
            ),
          ),
        ),
        if (nearCompletion.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          const Text(
            'NEAR PLATINUM',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.9,
              color: AppColors.textMuted,
            ),
          ),
          const SizedBox(height: 6),
          for (final ug in nearCompletion)
            InkWell(
              onTap: () => onOpenGame(ug),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: AppColors.border)),
                ),
                child: Row(
                  children: [
                    GameCoverImage(
                      title: ug.game.title,
                      coverUrl: ug.game.coverUrl,
                      width: 36,
                      height: 48,
                      borderRadius: 4,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            ug.game.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(2),
                            child: LinearProgressIndicator(
                              value: ug.trophyProgress / 100,
                              minHeight: 3,
                              backgroundColor: AppColors.bgElevated,
                              color: AppColors.psBlueBright,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      '${ug.trophyProgress}%',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.platinum,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }
}

class _MostAnticipatedSection extends StatelessWidget {
  const _MostAnticipatedSection({
    required this.items,
    required this.onManage,
  });

  final List<AnticipatedGame> items;
  final VoidCallback onManage;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionHeader(
          title: 'Most Anticipated',
          actionLabel: 'All Upcoming',
          onAction: onManage,
        ),
        const SizedBox(height: AppSpacing.xs),
        if (items.isEmpty)
          InkWell(
            onTap: onManage,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: const BoxDecoration(
                border: Border(
                  top: BorderSide(color: AppColors.border),
                  bottom: BorderSide(color: AppColors.border),
                ),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.upcoming_outlined,
                    size: 18,
                    color: AppColors.textMuted,
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      "Track unreleased PlayStation titles in Can't Wait For",
                      style: TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: AppColors.textMuted,
                  ),
                ],
              ),
            ),
          )
        else
          Container(
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: AppColors.border)),
            ),
            child: Column(
              children: [
                for (final item in items)
                  InkWell(
                    onTap: onManage,
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: const BoxDecoration(
                        border: Border(
                          bottom: BorderSide(color: AppColors.border),
                        ),
                      ),
                      child: Row(
                        children: [
                          GameCoverImage(
                            title: item.title,
                            coverUrl: item.coverUrl,
                            width: 38,
                            height: 50,
                            borderRadius: 4,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style:
                                      Theme.of(context).textTheme.titleMedium,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${item.platform} • ${item.expectedReleaseDate != null ? DateFormatters.countdownLabel(item.expectedReleaseDate) : (item.releaseWindowLabel ?? 'TBA')}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'P${item.priority}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.violet,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _HomeActivityItem {
  const _HomeActivityItem({
    required this.title,
    required this.detail,
    required this.timestamp,
    required this.accent,
  });

  final String title;
  final String detail;
  final String timestamp;
  final Color accent;
}

class _GamingActivitySection extends StatelessWidget {
  const _GamingActivitySection({
    required this.items,
    required this.hasCloudSocial,
    required this.onOpenSocial,
  });

  final List<_HomeActivityItem> items;
  final bool hasCloudSocial;
  final VoidCallback onOpenSocial;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionHeader(
          title: 'Gaming Activity',
          actionLabel: hasCloudSocial ? 'Social Feed' : null,
          onAction: hasCloudSocial ? onOpenSocial : null,
        ),
        const SizedBox(height: AppSpacing.xs),
        if (items.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 14),
            decoration: const BoxDecoration(
              border: Border(
                top: BorderSide(color: AppColors.border),
                bottom: BorderSide(color: AppColors.border),
              ),
            ),
            child: const Text(
              'Completions, Platinums, and friend updates appear here as you play.',
              style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
            ),
          )
        else
          Container(
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: AppColors.border)),
            ),
            child: Column(
              children: [
                for (final item in items)
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: const BoxDecoration(
                      border: Border(
                        bottom: BorderSide(color: AppColors.border),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 5),
                          child: Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: item.accent,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.detail,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodyMedium
                                    ?.copyWith(color: AppColors.textPrimary),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${item.title} • ${item.timestamp}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
        ),
        if (actionLabel != null && onAction != null)
          InkWell(
            onTap: onAction,
            borderRadius: BorderRadius.circular(4),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Text(
                '$actionLabel →',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.psBlueBright,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _IndexLink {
  const _IndexLink({
    required this.label,
    required this.meta,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final String meta;
  final IconData icon;
  final VoidCallback onTap;
}

class _EditorialIndexGrid extends StatelessWidget {
  const _EditorialIndexGrid({required this.items});

  final List<_IndexLink> items;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 700;
        final colCount = isWide ? 2 : 1;

        if (colCount == 1) {
          return Container(
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: AppColors.border)),
            ),
            child: Column(
              children: items.map((item) => _IndexRow(item: item)).toList(),
            ),
          );
        }

        final half = (items.length / 2).ceil();
        final left = items.sublist(0, half);
        final right = items.sublist(half);

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Container(
                decoration: const BoxDecoration(
                  border: Border(top: BorderSide(color: AppColors.border)),
                ),
                child: Column(
                  children: left.map((item) => _IndexRow(item: item)).toList(),
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.xl),
            Expanded(
              child: Container(
                decoration: const BoxDecoration(
                  border: Border(top: BorderSide(color: AppColors.border)),
                ),
                child: Column(
                  children: right.map((item) => _IndexRow(item: item)).toList(),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _IndexRow extends StatelessWidget {
  const _IndexRow({required this.item});

  final _IndexLink item;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: item.onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 2),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.border)),
        ),
        child: Row(
          children: [
            Icon(item.icon, size: 18, color: AppColors.textSecondary),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                item.label,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            Text(
              item.meta,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(width: 8),
            const Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: AppColors.textMuted,
            ),
          ],
        ),
      ),
    );
  }
}

/// Compact Friends Activity strip shown directly below Currently Playing on Home.
/// Displays up to 5 real recent activities from App Friends, sorted newest first.
class _HomeFriendsActivityStrip extends StatelessWidget {
  const _HomeFriendsActivityStrip({
    required this.activities,
    required this.isLoading,
    required this.onSeeAll,
    required this.onOpenProfile,
  });

  final List<SocialActivity> activities;
  final bool isLoading;
  final VoidCallback onSeeAll;
  final ValueChanged<String> onOpenProfile;

  @override
  Widget build(BuildContext context) {
    final sorted = [...activities]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final recent = sorted.take(5).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionHeader(
          title: 'Friends Activity',
          actionLabel: 'See All',
          onAction: onSeeAll,
        ),
        const SizedBox(height: AppSpacing.xs),
        if (isLoading)
          const SizedBox(
            height: 76,
            child: PsSkeletonBox(
              width: double.infinity,
              height: 76,
              borderRadius: AppSpacing.radiusSm,
            ),
          )
        else if (recent.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.bgSecondary,
              borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
              border: Border.all(color: AppColors.border),
            ),
            child: const Text(
              'No recent friend activity yet.',
              style: TextStyle(fontSize: 12.5, color: AppColors.textMuted),
            ),
          )
        else
          SizedBox(
            height: 82,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: recent.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final event = recent[index];
                final actorName = event.author?.psnOnlineId ??
                    event.author?.displayName ??
                    'Player';
                return Container(
                  width: 264,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.bgSecondary,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: [
                      InkWell(
                        onTap: () => onOpenProfile(event.userId),
                        borderRadius: BorderRadius.circular(20),
                        child: PsAvatar(
                          displayName: actorName,
                          imageUrl: event.author?.avatarUrl,
                          radius: 17,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: InkWell(
                          onTap: () => onOpenProfile(event.userId),
                          borderRadius: BorderRadius.circular(4),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      actorName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.textPrimary,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    DateFormatters.relativeTime(event.createdAt),
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                event.summary,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  height: 1.25,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (event.gameCoverUrl?.isNotEmpty ?? false) ...[
                        const SizedBox(width: 8),
                        GameCoverImage(
                          title: event.summary,
                          coverUrl: event.gameCoverUrl,
                          width: 34,
                          height: 48,
                          borderRadius: 4,
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}
