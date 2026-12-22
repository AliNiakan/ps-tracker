import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/date_formatters.dart';
import '../../core/widgets/game_cover_image.dart';
import '../../core/widgets/platinum_rank.dart';
import '../../core/widgets/ps_avatar.dart';
import '../../core/widgets/ps_badge.dart';
import '../../core/widgets/ps_card.dart';
import '../../core/widgets/ps_empty_state.dart';
import '../../core/widgets/ps_skeleton.dart';
import '../../core/widgets/user_predictions_section.dart';
import '../../core/widgets/rating_display.dart';
import '../../core/widgets/trophy_icon.dart';
import '../../models/game.dart';
import '../../models/lists.dart';
import '../../models/review.dart';
import '../../models/user_game.dart';
import '../../providers/library_provider.dart';
import '../../providers/social_provider.dart';

enum _FriendSectionTab {
  overview('Overview'),
  all('All Games'),
  playing('Playing'),
  recent('Recently Played'),
  platinum('Platinum'),
  wantToPlay('Want to Play'),
  cantWait("Can't Wait For"),
  tiers('Tier List'),
  reviews('Reviews');

  const _FriendSectionTab(this.label);
  final String label;
}

enum _FriendSort {
  recentlyPlayed('Recently Played'),
  highestRated('Highest Rated'),
  trophyProgress('Trophy Progress'),
  titleAsc('Title A–Z');

  const _FriendSort(this.label);
  final String label;
}

class FriendProfileScreen extends ConsumerStatefulWidget {
  const FriendProfileScreen({super.key, required this.userId});
  final String userId;

  @override
  ConsumerState<FriendProfileScreen> createState() =>
      _FriendProfileScreenState();
}

class _FriendProfileScreenState extends ConsumerState<FriendProfileScreen> {
  Future<FriendProfileBundle>? _future;
  _FriendSectionTab _selectedTab = _FriendSectionTab.overview;
  _FriendSort _sort = _FriendSort.recentlyPlayed;
  String? _platformFilter;
  final _searchCtrl = TextEditingController();
  final Set<String> _revealedSpoilers = {};

  @override
  void initState() {
    super.initState();
    _future = ref
        .read(socialProvider.notifier)
        .fetchUserProfileBundle(widget.userId);
  }

  @override
  void didUpdateWidget(covariant FriendProfileScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.userId != widget.userId) {
      _selectedTab = _FriendSectionTab.overview;
      _platformFilter = null;
      _searchCtrl.clear();
      _revealedSpoilers.clear();
      _future = ref
          .read(socialProvider.notifier)
          .fetchUserProfileBundle(widget.userId);
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _reload() {
    setState(() {
      _future = ref
          .read(socialProvider.notifier)
          .fetchUserProfileBundle(widget.userId);
    });
  }

  List<UserGame> _sortAndFilterGames(List<UserGame> input) {
    final q = _searchCtrl.text.trim().toLowerCase();
    final filtered = input.where((g) {
      if (_platformFilter != null && g.platform != _platformFilter) return false;
      if (q.isNotEmpty && !g.game.title.toLowerCase().contains(q)) return false;
      return true;
    }).toList();

    switch (_sort) {
      case _FriendSort.recentlyPlayed:
        filtered.sort((a, b) {
          final da = a.lastPlayedAt ?? a.updatedAt ?? DateTime(1990);
          final db = b.lastPlayedAt ?? b.updatedAt ?? DateTime(1990);
          return db.compareTo(da);
        });
      case _FriendSort.highestRated:
        filtered.sort((a, b) =>
            (b.numericRating ?? -1).compareTo(a.numericRating ?? -1));
      case _FriendSort.trophyProgress:
        filtered.sort((a, b) => b.trophyProgress.compareTo(a.trophyProgress));
      case _FriendSort.titleAsc:
        filtered.sort((a, b) => a.game.title.compareTo(b.game.title));
    }
    return filtered;
  }

  @override
  Widget build(BuildContext context) {
    final myLibrary = ref.watch(libraryProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Player Profile'),
        actions: [
          IconButton(
            tooltip: 'Refresh profile',
            onPressed: _reload,
            icon: const Icon(Icons.refresh_rounded, size: 20),
          ),
        ],
      ),
      body: FutureBuilder<FriendProfileBundle>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Padding(
              padding: EdgeInsets.all(AppSpacing.md),
              child: PsGridSkeleton(itemCount: 4),
            );
          }
          if (snap.hasError) {
            return Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: PsErrorState(
                title: 'Profile Unavailable',
                message: '${snap.error}',
                onRetry: _reload,
              ),
            );
          }

          final bundle = snap.data!;
          final prof = bundle.profile;
          final psn = bundle.psnAccount;
          final primaryName = psn?.onlineId ??
              ((prof.psnOnlineId?.isNotEmpty ?? false)
                  ? prof.psnOnlineId!
                  : prof.displayName);
          final myPlats = myLibrary.platinumGameCount;
          final theirPlats = psn?.platinumCount ?? bundle.platinumGames.length;

          // Determine most recently played game and whether activity is live/active vs historical
          final recentGames = bundle.recentlyPlayedGames;
          final spotlightGame = bundle.currentlyPlayingGames.isNotEmpty
              ? bundle.currentlyPlayingGames.first
              : (recentGames.isNotEmpty ? recentGames.first : null);
          final spotlightIsLive = spotlightGame != null &&
              spotlightGame.isCurrentlyPlaying &&
              (spotlightGame.lastPlayedAt == null ||
                  DateTime.now().difference(spotlightGame.lastPlayedAt!).inDays <=
                      14);

          final topRatedGames = bundle.games
              .where((g) => g.numericRating != null)
              .toList()
            ..sort((a, b) => b.numericRating!.compareTo(a.numericRating!));

          // Want to Play unified list
          final wantIds = bundle.wantToPlay.map((w) => w.gameId).toSet();
          final extraWant = bundle.games
              .where((g) =>
                  g.effectiveStatus == GameStatus.wantToPlay &&
                  !wantIds.contains(g.gameId))
              .map((g) => WantToPlayItem(
                    id: g.id,
                    userId: g.userId,
                    gameId: g.gameId,
                    game: g.game,
                    platform: g.platform,
                    notes: g.notes,
                  ))
              .toList();
          final allWantToPlay = [...bundle.wantToPlay, ...extraWant];

          final availableTabs = <_FriendSectionTab>[
            _FriendSectionTab.overview,
            if (bundle.canViewLibrary) ...[
              _FriendSectionTab.all,
              if (recentGames.isNotEmpty) _FriendSectionTab.recent,
              if (bundle.platinumGames.isNotEmpty) _FriendSectionTab.platinum,
              if (allWantToPlay.isNotEmpty) _FriendSectionTab.wantToPlay,
              if (bundle.anticipated.isNotEmpty) _FriendSectionTab.cantWait,
              if (bundle.games.any((g) => g.effectiveTier != null))
                _FriendSectionTab.tiers,
            ],
            if (bundle.canViewReviews && bundle.reviews.isNotEmpty)
              _FriendSectionTab.reviews,
          ];

          final activeTab = availableTabs.contains(_selectedTab)
              ? _selectedTab
              : _FriendSectionTab.overview;

          return RefreshIndicator(
            color: AppColors.psBlueBright,
            backgroundColor: AppColors.bgElevated,
            onRefresh: () async => _reload(),
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.sm,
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
                      // 1. Clean Editorial Profile Header (no @username_id clutter)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          PsAvatar(
                            displayName: primaryName,
                            imageUrl: (prof.avatarUrl?.isNotEmpty ?? false)
                                ? prof.avatarUrl
                                : psn?.avatarUrl,
                            radius: 30,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  primaryName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineMedium,
                                ),
                                const SizedBox(height: 3),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    if (psn != null)
                                      Text(
                                        'PSN Lv.${psn.trophyLevel}',
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.psBlueBright,
                                        ),
                                      ),
                                    if (bundle.canViewTrophies ||
                                        bundle.canViewLibrary)
                                      PlatinumRankBadge(
                                        platinumCount: theirPlats,
                                        compact: true,
                                      ),
                                    if (prof.favoriteGenre != null &&
                                        prof.favoriteGenre!.isNotEmpty)
                                      Text(
                                        prof.favoriteGenre!,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                  ],
                                ),
                                if (prof.bio.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    prof.bio,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style:
                                        Theme.of(context).textTheme.bodyMedium,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: AppSpacing.lg),

                      // 2. Editorial Stats Ledger (Rank replaces misleading Playing count)
                      if (bundle.canViewStats && bundle.canViewLibrary) ...[
                        _FriendStatsLedger(
                          totalGames: bundle.games.length,
                          platinums: theirPlats,
                          avgRating: bundle.averageRating,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Compared to you: ${myLibrary.games.length} tracked • $myPlats Platinum',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        const SizedBox(height: AppSpacing.lg),
                      ] else if (!bundle.canViewStats) ...[
                        const _PrivacyRowNotice(
                          text:
                              'This player keeps their gaming statistics private.',
                        ),
                        const SizedBox(height: AppSpacing.md),
                      ],

                      // 3. Platinum Collection Showcase with Progressive Achievement Frame
                      if (bundle.canViewLibrary &&
                          bundle.platinumGames.isNotEmpty) ...[
                        _FriendSectionHeader(
                          title:
                              'Platinum Collection (${bundle.platinumGames.length})',
                          actionLabel: 'Explore all',
                          onAction: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => _FriendCollectionExplorerScreen(
                                ownerName: primaryName,
                                bundle: bundle,
                                initialPlatinumOnly: true,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        PlatinumCollectionFrame(
                          platinumCount: theirPlats,
                          child: SizedBox(
                            height: 186,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: bundle.platinumGames.take(12).length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(width: 12),
                              itemBuilder: (context, idx) {
                                final g = bundle.platinumGames[idx];
                                return _FriendPlatinumTile(
                                  ug: g,
                                  isGoty: bundle.latestGoty?.gameId == g.gameId,
                                  gotyYear:
                                      bundle.latestGoty?.gameId == g.gameId
                                          ? bundle.latestGoty?.year
                                          : null,
                                );
                              },
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.lg),
                      ],

                      // 4. Currently Playing / Last Played Spotlight
                      if (bundle.canViewLibrary && spotlightGame != null) ...[
                        _FriendSpotlightCard(
                          ug: spotlightGame,
                          isLivePlaying: spotlightIsLive,
                          gotyYear:
                              bundle.latestGoty?.gameId == spotlightGame.gameId
                                  ? bundle.latestGoty?.year
                                  : null,
                        ),
                        const SizedBox(height: AppSpacing.lg),
                      ],

                      // 5. PSN Trophy Progress Bar (when trophies visible)
                      if (bundle.canViewTrophies && psn != null) ...[
                        Container(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          decoration: BoxDecoration(
                            color: AppColors.bgSecondary,
                            borderRadius:
                                BorderRadius.circular(AppSpacing.radiusMd),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'PSN Trophy Level ${psn.trophyLevel}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    '${psn.trophyProgress}% to Lv.${psn.trophyLevel + 1}',
                                    style:
                                        Theme.of(context).textTheme.bodySmall,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(2),
                                child: LinearProgressIndicator(
                                  value: psn.trophyProgress / 100,
                                  minHeight: 4,
                                  backgroundColor: AppColors.bgElevated,
                                  color: AppColors.psBlueBright,
                                ),
                              ),
                              const SizedBox(height: 12),
                              TrophyCountsRow(
                                platinum: psn.platinumCount,
                                gold: psn.goldCount,
                                silver: psn.silverCount,
                                bronze: psn.bronzeCount,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: AppSpacing.lg),
                      ] else if (!bundle.canViewTrophies) ...[
                        const _PrivacyRowNotice(
                          text: 'Trophy details are hidden by this player.',
                        ),
                        const SizedBox(height: AppSpacing.md),
                      ],

                      // 6. Navigation Tabs & Detailed Collection Explorer
                      if (!bundle.canViewLibrary && !bundle.canViewReviews)
                        const _PrivacyRowNotice(
                          text:
                              'This player’s game library, lists, and reviews are private.',
                        )
                      else ...[
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              for (final tab in availableTabs) ...[
                                _FriendFilterPill(
                                  label:
                                      _tabLabel(tab, bundle, allWantToPlay),
                                  selected: activeTab == tab,
                                  onTap: () =>
                                      setState(() => _selectedTab = tab),
                                ),
                                const SizedBox(width: 6),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        _buildTabBody(
                          context,
                          bundle: bundle,
                          tab: activeTab,
                          topRatedGames: topRatedGames,
                          allWantToPlay: allWantToPlay,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  String _tabLabel(
    _FriendSectionTab tab,
    FriendProfileBundle bundle,
    List<WantToPlayItem> wantList,
  ) {
    return switch (tab) {
      _FriendSectionTab.overview => 'Overview',
      _FriendSectionTab.all => 'All Games (${bundle.games.length})',
      _FriendSectionTab.playing =>
        'Playing (${bundle.currentlyPlayingGames.length})',
      _FriendSectionTab.recent =>
        'Recent (${bundle.recentlyPlayedGames.length})',
      _FriendSectionTab.platinum => 'Platinum (${bundle.platinumGames.length})',
      _FriendSectionTab.wantToPlay => 'Want to Play (${wantList.length})',
      _FriendSectionTab.cantWait =>
        "Can't Wait (${bundle.anticipated.length})",
      _FriendSectionTab.tiers => 'Tier List',
      _FriendSectionTab.reviews => 'Reviews (${bundle.reviews.length})',
    };
  }

  Widget _buildTabBody(
    BuildContext context, {
    required FriendProfileBundle bundle,
    required _FriendSectionTab tab,
    required List<UserGame> topRatedGames,
    required List<WantToPlayItem> allWantToPlay,
  }) {
    if (!bundle.canViewLibrary && tab != _FriendSectionTab.reviews) {
      return const _PrivacyRowNotice(
        text: 'This player’s game library is set to private.',
      );
    }

    switch (tab) {
      case _FriendSectionTab.overview:
        final sections = <Widget>[];
        final gotyId = bundle.latestGoty?.gameId;
        final gotyYear = bundle.latestGoty?.year;

        if (topRatedGames.isNotEmpty) {
          sections.add(_FriendPosterShelf(
            title: 'Highest Rated & Favorites',
            games: topRatedGames.take(10).toList(),
            gotyGameId: gotyId,
            gotyYear: gotyYear,
            onViewAll: () => setState(() {
              _sort = _FriendSort.highestRated;
              _selectedTab = _FriendSectionTab.all;
            }),
          ));
        }

        if (bundle.recentlyPlayedGames.isNotEmpty) {
          sections.add(_FriendPosterShelf(
            title: 'Recently Played',
            games: bundle.recentlyPlayedGames.take(10).toList(),
            gotyGameId: gotyId,
            gotyYear: gotyYear,
            onViewAll: () =>
                setState(() => _selectedTab = _FriendSectionTab.recent),
          ));
        }

        if (bundle.latestGoty != null) {
          sections.add(_FriendGotyBanner(goty: bundle.latestGoty!));
        }

        sections.add(
          UserPredictionsSection(
            userId: widget.userId,
            title: 'Metascore Predictions',
            actionLabel: 'Upcoming Games',
            onAction: () => context.push('/upcoming'),
            showEmptyHint: false,
          ),
        );

        if (allWantToPlay.isNotEmpty) {
          sections.add(_FriendWantToPlaySection(
            items: allWantToPlay.take(5).toList(),
            onViewAll: allWantToPlay.length > 5
                ? () =>
                    setState(() => _selectedTab = _FriendSectionTab.wantToPlay)
                : null,
          ));
        }

        if (bundle.anticipated.isNotEmpty) {
          sections.add(_FriendAnticipatedSection(
            items: bundle.anticipated.take(5).toList(),
            onViewAll: bundle.anticipated.length > 5
                ? () =>
                    setState(() => _selectedTab = _FriendSectionTab.cantWait)
                : null,
          ));
        }

        if (bundle.canViewReviews && bundle.reviews.isNotEmpty) {
          sections.add(_FriendReviewsSection(
            reviews: bundle.reviews.take(4).toList(),
            revealedSpoilers: _revealedSpoilers,
            onToggleSpoiler: (id) => setState(() {
              if (!_revealedSpoilers.add(id)) _revealedSpoilers.remove(id);
            }),
          ));
        }

        if (sections.isEmpty) {
          return const PsEmptyState(
            icon: Icons.collections_bookmark_outlined,
            title: 'Nothing shared yet',
            message:
                'This player has not added any visible games, ratings, or reviews yet.',
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final s in sections) ...[
              s,
              const SizedBox(height: AppSpacing.lg),
            ],
          ],
        );

      case _FriendSectionTab.all:
        return _buildFilterableGameList(
          context,
          games: bundle.games,
          bundle: bundle,
          emptyTitle: 'No games in collection',
        );
      case _FriendSectionTab.playing:
        return _buildFilterableGameList(
          context,
          games: bundle.currentlyPlayingGames,
          bundle: bundle,
          emptyTitle: 'Not currently playing anything',
        );
      case _FriendSectionTab.recent:
        return _buildFilterableGameList(
          context,
          games: bundle.recentlyPlayedGames,
          bundle: bundle,
          emptyTitle: 'No recently played activity',
        );
      case _FriendSectionTab.platinum:
        return _buildFilterableGameList(
          context,
          games: bundle.platinumGames,
          bundle: bundle,
          emptyTitle: 'No Platinum games recorded',
        );
      case _FriendSectionTab.wantToPlay:
        return _FriendWantToPlaySection(items: allWantToPlay);
      case _FriendSectionTab.cantWait:
        return _FriendAnticipatedSection(items: bundle.anticipated);
      case _FriendSectionTab.tiers:
        return _FriendTierListView(bundle: bundle);
      case _FriendSectionTab.reviews:
        if (!bundle.canViewReviews) {
          return const _PrivacyRowNotice(text: 'Reviews are private.');
        }
        return _FriendReviewsSection(
          reviews: bundle.reviews,
          revealedSpoilers: _revealedSpoilers,
          onToggleSpoiler: (id) => setState(() {
            if (!_revealedSpoilers.add(id)) _revealedSpoilers.remove(id);
          }),
        );
    }
  }

  Widget _buildFilterableGameList(
    BuildContext context, {
    required List<UserGame> games,
    required FriendProfileBundle bundle,
    required String emptyTitle,
  }) {
    final platforms = games.map((g) => g.platform).toSet().toList()..sort();
    final filtered = _sortAndFilterGames(games);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 40,
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (_) => setState(() {}),
                  style: const TextStyle(fontSize: 13.5),
                  decoration: InputDecoration(
                    hintText: 'Search ${games.length} games...',
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    prefixIcon: const Icon(Icons.search_rounded, size: 18),
                    suffixIcon: _searchCtrl.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 16),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() {});
                            },
                          )
                        : null,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            PopupMenuButton<_FriendSort>(
              tooltip: 'Sort games',
              initialValue: _sort,
              onSelected: (s) => setState(() => _sort = s),
              child: Container(
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: AppColors.bgElevated,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.sort_rounded,
                      size: 16,
                      color: AppColors.psBlueBright,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _sort.label,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              itemBuilder: (_) => _FriendSort.values
                  .map((s) => PopupMenuItem(value: s, child: Text(s.label)))
                  .toList(),
            ),
          ],
        ),
        if (platforms.length > 1) ...[
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _FriendFilterPill(
                  label: 'All Platforms',
                  selected: _platformFilter == null,
                  onTap: () => setState(() => _platformFilter = null),
                ),
                const SizedBox(width: 6),
                for (final p in platforms) ...[
                  _FriendFilterPill(
                    label: p,
                    selected: _platformFilter == p,
                    onTap: () => setState(
                      () => _platformFilter = _platformFilter == p ? null : p,
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
              ],
            ),
          ),
        ],
        const SizedBox(height: 12),
        if (filtered.isEmpty)
          PsEmptyState(
            icon: Icons.videogame_asset_off_outlined,
            title: emptyTitle,
            message: _searchCtrl.text.isNotEmpty || _platformFilter != null
                ? 'Try clearing your search or platform filter.'
                : 'No entries available in this section.',
          )
        else
          for (final ug in filtered)
            _FriendGameLedgerRow(
              ug: ug,
              gotyYear: bundle.latestGoty?.gameId == ug.gameId
                  ? bundle.latestGoty?.year
                  : null,
            ),
      ],
    );
  }
}

class _FriendStatsLedger extends StatelessWidget {
  const _FriendStatsLedger({
    required this.totalGames,
    required this.platinums,
    required this.avgRating,
  });

  final int totalGames;
  final int platinums;
  final double? avgRating;

  @override
  Widget build(BuildContext context) {
    final rank = PlatinumRank.fromCount(platinums);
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
            child: _LedgerStat(value: '$totalGames', label: 'Library'),
          ),
          Container(width: 1, height: 28, color: AppColors.border),
          Expanded(
            child: _LedgerStat(
              value: '$platinums',
              label: 'Platinums',
              valueColor: AppColors.platinum,
            ),
          ),
          Container(width: 1, height: 28, color: AppColors.border),
          Expanded(
            child: _LedgerStat(
              value: rank == PlatinumRank.unranked ? '—' : rank.label,
              label: 'Rank',
              valueColor: rank.color,
            ),
          ),
          Container(width: 1, height: 28, color: AppColors.border),
          Expanded(
            child: _LedgerStat(
              value: avgRating != null ? avgRating!.toStringAsFixed(1) : '—',
              label: 'Avg Score',
              valueColor:
                  avgRating != null ? AppColors.gold : AppColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

class _LedgerStat extends StatelessWidget {
  const _LedgerStat({
    required this.value,
    required this.label,
    this.valueColor,
  });

  final String value;
  final String label;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: valueColor ?? AppColors.textPrimary,
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _FriendSpotlightCard extends StatelessWidget {
  const _FriendSpotlightCard({
    required this.ug,
    required this.isLivePlaying,
    this.gotyYear,
  });

  final UserGame ug;
  final bool isLivePlaying;
  final int? gotyYear;

  @override
  Widget build(BuildContext context) {
    final lastDate = ug.lastPlayedAt ?? ug.updatedAt;
    final eyebrow = isLivePlaying ? 'CURRENTLY PLAYING' : 'LAST PLAYED';

    return Material(
      color: AppColors.bgSecondary,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        side: const BorderSide(color: AppColors.borderStrong),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push('/game/${ug.gameId}', extra: ug.game),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GameCoverImage(
                title: ug.game.title,
                coverUrl: ug.game.coverUrl,
                width: 92,
                height: 126,
                borderRadius: 6,
                trophyBorder: ug.trophyBorderTier,
                isGoty: gotyYear != null,
                gotyYear: gotyYear,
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
                            color: isLivePlaying
                                ? AppColors.psBlueBright
                                : AppColors.textMuted,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            eyebrow,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.0,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                        if (ug.numericRating != null)
                          RatingBadge(rating: ug.numericRating!, compact: true),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      ug.game.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 5),
                    GameMetaIconsRow(
                      platform: ug.platform,
                      isPlatinum: ug.isPlatinum,
                      playtimeMinutes: ug.playtimeMinutes,
                      lastPlayedAt: lastDate,
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(2),
                            child: LinearProgressIndicator(
                              value: ug.trophyProgress / 100,
                              minHeight: 4,
                              backgroundColor: AppColors.bgElevated,
                              color: ug.isPlatinum
                                  ? AppColors.platinum
                                  : AppColors.psBlueBright,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          '${ug.trophyProgress}%',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TrophyCountsRow(
                      platinum: ug.earnedPlatinum,
                      gold: ug.earnedGold,
                      silver: ug.earnedSilver,
                      bronze: ug.earnedBronze,
                      compact: true,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FriendPlatinumTile extends StatelessWidget {
  const _FriendPlatinumTile({
    required this.ug,
    this.isGoty = false,
    this.gotyYear,
  });

  final UserGame ug;
  final bool isGoty;
  final int? gotyYear;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 112,
      child: InkWell(
        onTap: () => context.push('/game/${ug.gameId}', extra: ug.game),
        borderRadius: BorderRadius.circular(6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: GameCoverImage(
                      title: ug.game.title,
                      coverUrl: ug.game.coverUrl,
                      borderRadius: 6,
                      trophyBorder: TrophyBorderTier.platinum,
                      isGoty: isGoty,
                      gotyYear: gotyYear,
                    ),
                  ),
                  if (ug.numericRating != null)
                    Positioned(
                      top: 5,
                      right: 5,
                      child: RatingBadge(
                        rating: ug.numericRating!,
                        compact: true,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 5),
            Text(
              ug.game.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FriendPosterShelf extends StatelessWidget {
  const _FriendPosterShelf({
    required this.title,
    required this.games,
    required this.onViewAll,
    this.gotyGameId,
    this.gotyYear,
  });

  final String title;
  final List<UserGame> games;
  final VoidCallback onViewAll;
  final String? gotyGameId;
  final int? gotyYear;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _FriendSectionHeader(
          title: title,
          actionLabel: 'View all',
          onAction: onViewAll,
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 210,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: games.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (context, idx) {
              final g = games[idx];
              final isGoty = gotyGameId == g.gameId;
              return SizedBox(
                width: 124,
                child: InkWell(
                  onTap: () =>
                      context.push('/game/${g.gameId}', extra: g.game),
                  borderRadius: BorderRadius.circular(6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: GameCoverImage(
                                title: g.game.title,
                                coverUrl: g.game.coverUrl,
                                borderRadius: 6,
                                trophyBorder: g.trophyBorderTier,
                                isGoty: isGoty,
                                gotyYear: isGoty ? gotyYear : null,
                              ),
                            ),
                            if (g.effectiveTier != null)
                              Positioned(
                                top: 5,
                                right: 5,
                                child: TierBadge(
                                  tier: g.effectiveTier!,
                                  compact: true,
                                ),
                              ),
                            if (g.numericRating != null)
                              Positioned(
                                bottom: 5,
                                right: 5,
                                child: RatingBadge(
                                  rating: g.numericRating!,
                                  compact: true,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        g.game.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                      Text(
                        '${g.platform} • ${g.trophyProgress}%',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _FriendGameLedgerRow extends StatelessWidget {
  const _FriendGameLedgerRow({required this.ug, this.gotyYear});
  final UserGame ug;
  final int? gotyYear;

  @override
  Widget build(BuildContext context) {
    final eff = ug.effectiveStatus;
    return InkWell(
      onTap: () => context.push('/game/${ug.gameId}', extra: ug.game),
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.border)),
        ),
        child: Row(
          children: [
            GameCoverImage(
              title: ug.game.title,
              coverUrl: ug.game.coverUrl,
              width: 54,
              height: 74,
              borderRadius: 6,
              trophyBorder: ug.trophyBorderTier,
              isGoty: gotyYear != null,
              gotyYear: gotyYear,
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
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                  const SizedBox(height: 4),
                  GameMetaIconsRow(
                    platform: ug.platform,
                    isPlatinum: ug.isPlatinum,
                    playtimeMinutes: ug.playtimeMinutes,
                    trailingText:
                        (!ug.isPlatinum &&
                                eff != GameStatus.none &&
                                eff != GameStatus.completed)
                            ? eff.label
                            : null,
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(2),
                          child: LinearProgressIndicator(
                            value: ug.trophyProgress / 100,
                            minHeight: 3,
                            backgroundColor: AppColors.bgElevated,
                            color: ug.isPlatinum
                                ? AppColors.platinum
                                : AppColors.psBlueBright,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${ug.trophyProgress}%',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (ug.effectiveTier != null) ...[
              TierBadge(tier: ug.effectiveTier!, compact: true),
              const SizedBox(width: 6),
            ],
            if (ug.numericRating != null)
              RatingBadge(rating: ug.numericRating!, compact: true),
          ],
        ),
      ),
    );
  }
}

class _FriendGotyBanner extends StatelessWidget {
  const _FriendGotyBanner({required this.goty});
  final GameOfTheYear goty;

  @override
  Widget build(BuildContext context) {
    return PsCard(
      borderColor: const Color(0xFF28B5A1).withValues(alpha: 0.45),
      onTap: () => context.push('/game/${goty.gameId}', extra: goty.game),
      child: Row(
        children: [
          GameCoverImage(
            title: goty.game.title,
            coverUrl: goty.game.coverUrl,
            width: 52,
            height: 70,
            isGoty: true,
            gotyYear: goty.year,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PsBadge(
                  label: '${goty.year} Personal GOTY',
                  color: const Color(0xFF28B5A1),
                  icon: Icons.emoji_events_outlined,
                  compact: true,
                ),
                const SizedBox(height: 4),
                Text(
                  goty.game.title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                if (goty.notes.isNotEmpty)
                  Text(
                    goty.notes,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
        ],
      ),
    );
  }
}

class _FriendWantToPlaySection extends StatelessWidget {
  const _FriendWantToPlaySection({required this.items, this.onViewAll});
  final List<WantToPlayItem> items;
  final VoidCallback? onViewAll;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return const PsEmptyState(
        icon: Icons.bookmark_border_rounded,
        title: 'Want to Play list is empty',
        message: 'No released wishlist games added yet.',
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _FriendSectionHeader(
          title: 'Want to Play',
          actionLabel: onViewAll != null ? 'View all' : null,
          onAction: onViewAll,
        ),
        const SizedBox(height: 6),
        for (final item in items)
          InkWell(
            onTap: () =>
                context.push('/game/${item.gameId}', extra: item.game),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 9),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: AppColors.border)),
              ),
              child: Row(
                children: [
                  GameCoverImage(
                    title: item.game.title,
                    coverUrl: item.game.coverUrl,
                    width: 42,
                    height: 58,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.game.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(
                          '${item.platform} • Priority ${item.priority}/5',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded,
                      size: 18, color: AppColors.textMuted),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _FriendAnticipatedSection extends StatelessWidget {
  const _FriendAnticipatedSection({required this.items, this.onViewAll});
  final List<AnticipatedGame> items;
  final VoidCallback? onViewAll;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return const PsEmptyState(
        icon: Icons.upcoming_outlined,
        title: "Can't Wait For list is empty",
        message: 'No upcoming games tracked yet.',
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _FriendSectionHeader(
          title: "Can't Wait For",
          actionLabel: onViewAll != null ? 'View all' : null,
          onAction: onViewAll,
        ),
        const SizedBox(height: 6),
        for (final item in items)
          InkWell(
            onTap: item.gameId != null
                ? () => context.push(
                      '/game/${item.gameId}',
                      extra: Game(
                        id: item.gameId!,
                        title: item.title,
                        coverUrl: item.coverUrl,
                        releaseDate: item.expectedReleaseDate,
                        platforms: [item.platform],
                      ),
                    )
                : null,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 9),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: AppColors.border)),
              ),
              child: Row(
                children: [
                  GameCoverImage(
                    title: item.title,
                    coverUrl: item.coverUrl,
                    width: 42,
                    height: 58,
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
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(
                          '${item.platform} • Hype ${item.priority}/5',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  if (item.expectedReleaseDate != null)
                    PsBadge(
                      label: DateFormatters.countdownLabel(
                        item.expectedReleaseDate,
                      ),
                      color: AppColors.psBlueBright,
                      compact: true,
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _FriendTierListView extends StatelessWidget {
  const _FriendTierListView({required this.bundle});
  final FriendProfileBundle bundle;

  Color _tierColor(TierRank tier) => switch (tier) {
        TierRank.goat => AppColors.tierGoat,
        TierRank.s => AppColors.tierS,
        TierRank.a => AppColors.tierA,
        TierRank.b => AppColors.tierB,
        TierRank.c => AppColors.tierC,
        TierRank.d => AppColors.tierD,
      };

  @override
  Widget build(BuildContext context) {
    final hasAny = bundle.games.any((g) => g.effectiveTier != null);
    if (!hasAny) {
      return const PsEmptyState(
        icon: Icons.view_list_rounded,
        title: 'No Tier Rankings yet',
        message: 'This player has not ranked any games into tiers yet.',
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final tier in TierRank.displayTiers) ...[
          Builder(builder: (context) {
            final tierGames = bundle.gamesForTier(tier);
            if (tierGames.isEmpty) return const SizedBox.shrink();
            final color = _tierColor(tier);
            final isGoldRank = tier.canonical == TierRank.goat;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.bgSecondary,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                  border: Border.all(
                    color: isGoldRank
                        ? const Color(0xAA2F78CC)
                        : AppColors.border,
                  ),
                ),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        width: 66,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 4, vertical: 6),
                        decoration: BoxDecoration(
                          gradient: isGoldRank
                              ? const LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Color(0xFF14355C),
                                    Color(0xFF0C203A),
                                  ],
                                )
                              : null,
                          color:
                              isGoldRank ? null : color.withValues(alpha: 0.14),
                          borderRadius: const BorderRadius.horizontal(
                            left: Radius.circular(AppSpacing.radiusSm),
                          ),
                        ),
                        child: Center(
                          child: Text(
                            tier.displayName,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: isGoldRank ? 14 : 18,
                              fontWeight: FontWeight.w900,
                              color: color,
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final ug in tierGames)
                                Tooltip(
                                  message: ug.game.title,
                                  child: InkWell(
                                    onTap: () => context.push(
                                      '/game/${ug.gameId}',
                                      extra: ug.game,
                                    ),
                                    borderRadius: BorderRadius.circular(6),
                                    child: GameCoverImage(
                                      title: ug.game.title,
                                      coverUrl: ug.game.coverUrl,
                                      width: 54,
                                      height: 74,
                                      borderRadius: 6,
                                      trophyBorder: ug.trophyBorderTier,
                                      isGoty: bundle.latestGoty?.gameId ==
                                          ug.gameId,
                                      gotyYear: bundle.latestGoty?.gameId ==
                                              ug.gameId
                                          ? bundle.latestGoty?.year
                                          : null,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
        ],
      ],
    );
  }
}

class _FriendReviewsSection extends StatelessWidget {
  const _FriendReviewsSection({
    required this.reviews,
    required this.revealedSpoilers,
    required this.onToggleSpoiler,
  });

  final List<GameReview> reviews;
  final Set<String> revealedSpoilers;
  final ValueChanged<String> onToggleSpoiler;

  @override
  Widget build(BuildContext context) {
    if (reviews.isEmpty) {
      return const PsEmptyState(
        icon: Icons.rate_review_outlined,
        title: 'No reviews published',
        message: 'This player has not written any public reviews yet.',
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Reviews', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        for (final r in reviews) ...[
          PsCard(
            onTap: r.game != null
                ? () => context.push('/game/${r.gameId}', extra: r.game)
                : null,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (r.game != null) ...[
                      GameCoverImage(
                        title: r.game!.title,
                        coverUrl: r.game!.coverUrl,
                        width: 44,
                        height: 60,
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            r.game?.title ?? 'Game Review',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          Text(
                            r.title,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ],
                      ),
                    ),
                    if (r.tier != null) ...[
                      TierBadge(tier: r.tier!, compact: true),
                      const SizedBox(width: 6),
                    ],
                    if (r.numericRating != null)
                      RatingBadge(rating: r.numericRating!, compact: true),
                  ],
                ),
                const SizedBox(height: 8),
                if (r.hasSpoilers && !revealedSpoilers.contains(r.id))
                  OutlinedButton.icon(
                    onPressed: () => onToggleSpoiler(r.id),
                    icon: const Icon(Icons.visibility_outlined, size: 16),
                    label: const Text('Contains spoilers • Tap to reveal'),
                  )
                else
                  Text(
                    r.body,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                const SizedBox(height: 6),
                Text(
                  DateFormatters.shortDate(r.reviewedAt),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}

class _FriendSectionHeader extends StatelessWidget {
  const _FriendSectionHeader({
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
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleLarge,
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

class _FriendFilterPill extends StatelessWidget {
  const _FriendFilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? AppColors.psBlueSubtle : AppColors.bgSecondary,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: selected ? AppColors.psBlueBright : AppColors.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? AppColors.textPrimary : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _PrivacyRowNotice extends StatelessWidget {
  const _PrivacyRowNotice({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return PsCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          const Icon(Icons.lock_outline_rounded,
              size: 18, color: AppColors.textMuted),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FriendCollectionExplorerScreen extends StatefulWidget {
  const _FriendCollectionExplorerScreen({
    required this.ownerName,
    required this.bundle,
    this.initialPlatinumOnly = false,
  });

  final String ownerName;
  final FriendProfileBundle bundle;
  final bool initialPlatinumOnly;

  @override
  State<_FriendCollectionExplorerScreen> createState() =>
      _FriendCollectionExplorerScreenState();
}

class _FriendCollectionExplorerScreenState
    extends State<_FriendCollectionExplorerScreen> {
  final _searchCtrl = TextEditingController();
  late int _filterIndex; // 0 = Platinum, 1 = All, 2 = Recent

  @override
  void initState() {
    super.initState();
    _filterIndex = widget.initialPlatinumOnly ? 0 : 1;
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<UserGame> _filteredGames() {
    final base = switch (_filterIndex) {
      0 => widget.bundle.platinumGames,
      2 => widget.bundle.recentlyPlayedGames,
      _ => widget.bundle.games,
    };
    final q = _searchCtrl.text.trim().toLowerCase();
    if (q.isEmpty) return base;
    return base.where((g) => g.game.title.toLowerCase().contains(q)).toList();
  }

  @override
  Widget build(BuildContext context) {
    final bundle = widget.bundle;
    final items = _filteredGames();
    final gotyId = bundle.latestGoty?.gameId;
    final gotyYear = bundle.latestGoty?.year;

    return Scaffold(
      appBar: AppBar(
        title: Text("${widget.ownerName}'s Collection"),
      ),
      body: !bundle.canViewLibrary
          ? const Padding(
              padding: EdgeInsets.all(AppSpacing.md),
              child: _PrivacyRowNotice(
                text: 'This player’s game library is set to private.',
              ),
            )
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    AppSpacing.xs,
                    AppSpacing.md,
                    AppSpacing.sm,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        height: 40,
                        child: TextField(
                          controller: _searchCtrl,
                          onChanged: (_) => setState(() {}),
                          style: const TextStyle(fontSize: 13.5),
                          decoration: InputDecoration(
                            hintText: 'Search games...',
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            prefixIcon:
                                const Icon(Icons.search_rounded, size: 18),
                            suffixIcon: _searchCtrl.text.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(
                                      Icons.clear_rounded,
                                      size: 16,
                                    ),
                                    onPressed: () {
                                      _searchCtrl.clear();
                                      setState(() {});
                                    },
                                  )
                                : null,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _FriendFilterPill(
                              label: 'Platinum (${bundle.platinumGames.length})',
                              selected: _filterIndex == 0,
                              onTap: () => setState(() => _filterIndex = 0),
                            ),
                            const SizedBox(width: 6),
                            _FriendFilterPill(
                              label: 'All Games (${bundle.games.length})',
                              selected: _filterIndex == 1,
                              onTap: () => setState(() => _filterIndex = 1),
                            ),
                            const SizedBox(width: 6),
                            _FriendFilterPill(
                              label:
                                  'Recent (${bundle.recentlyPlayedGames.length})',
                              selected: _filterIndex == 2,
                              onTap: () => setState(() => _filterIndex = 2),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: items.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          child: PsEmptyState(
                            icon: Icons.emoji_events_outlined,
                            title: _filterIndex == 0
                                ? 'No Platinum games recorded'
                                : 'No matching games',
                            message: _searchCtrl.text.isNotEmpty
                                ? 'Try a different search term.'
                                : 'Nothing shared in this section yet.',
                          ),
                        )
                      : GridView.builder(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          cacheExtent: 500,
                          itemCount: items.length,
                          gridDelegate:
                              const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 190,
                            mainAxisSpacing: 12,
                            crossAxisSpacing: 12,
                            childAspectRatio: 0.66,
                          ),
                          itemBuilder: (context, idx) {
                            final ug = items[idx];
                            return RepaintBoundary(
                              child: InkWell(
                                onTap: () => context.push(
                                  '/game/${ug.gameId}',
                                  extra: ug.game,
                                ),
                                borderRadius: BorderRadius.circular(8),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Stack(
                                        children: [
                                          Positioned.fill(
                                            child: GameCoverImage(
                                              title: ug.game.title,
                                              coverUrl: ug.game.coverUrl,
                                              trophyBorder: ug.trophyBorderTier,
                                              isGoty: gotyId == ug.gameId,
                                              gotyYear: gotyId == ug.gameId
                                                  ? gotyYear
                                                  : null,
                                            ),
                                          ),
                                          if (ug.numericRating != null)
                                            Positioned(
                                              top: 5,
                                              right: 5,
                                              child: RatingBadge(
                                                rating: ug.numericRating!,
                                                compact: true,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 5),
                                    Text(
                                      ug.game.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall,
                                    ),
                                    const SizedBox(height: 2),
                                    GameMetaIconsRow(
                                      platform: ug.platform,
                                      isPlatinum: ug.isPlatinum,
                                      playtimeMinutes: ug.playtimeMinutes,
                                      trailingText: ug.isPlatinum
                                          ? null
                                          : '${ug.trophyProgress}%',
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }
}
