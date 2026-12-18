import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/date_formatters.dart';
import '../../core/widgets/game_cover_image.dart';
import '../../core/widgets/ps_avatar.dart';
import '../../core/widgets/ps_badge.dart';
import '../../core/widgets/ps_card.dart';
import '../../core/widgets/ps_empty_state.dart';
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
  completed('Completed'),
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
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: FutureBuilder<FriendProfileBundle>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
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
          final myPlats = myLibrary.platinumGameCount;
          final theirPlats = psn?.platinumCount ?? bundle.platinumGames.length;

          // Build Want to Play unified list (table items + library items tagged want_to_play)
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
              if (bundle.currentlyPlayingGames.isNotEmpty)
                _FriendSectionTab.playing,
              if (bundle.recentlyPlayedGames.isNotEmpty)
                _FriendSectionTab.recent,
              if (bundle.platinumGames.isNotEmpty) _FriendSectionTab.platinum,
              if (bundle.completedGames.isNotEmpty) _FriendSectionTab.completed,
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
            onRefresh: () async => _reload(),
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: AppSpacing.maxContentWidth,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Profile identity card
                      PsCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                PsAvatar(
                                  displayName: psn?.onlineId ?? prof.displayName,
                                  imageUrl: (prof.avatarUrl?.isNotEmpty ?? false)
                                      ? prof.avatarUrl
                                      : psn?.avatarUrl,
                                  radius: 32,
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        prof.displayName,
                                        style: Theme.of(context)
                                            .textTheme
                                            .headlineSmall,
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '@${prof.username}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                      const SizedBox(height: 6),
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 6,
                                        children: [
                                          if (prof.psnOnlineId != null &&
                                              prof.psnOnlineId!.isNotEmpty)
                                            PsBadge(
                                              label: 'PSN: ${prof.psnOnlineId}',
                                              color: AppColors.psBlueBright,
                                              icon: Icons.sports_esports_rounded,
                                              compact: true,
                                            ),
                                          if (prof.favoriteGenre != null &&
                                              prof.favoriteGenre!.isNotEmpty)
                                            PsBadge(
                                              label: prof.favoriteGenre!,
                                              color: AppColors.violet,
                                              compact: true,
                                            ),
                                          if (prof.favoriteGameTitle != null &&
                                              prof.favoriteGameTitle!.isNotEmpty)
                                            PsBadge(
                                              label:
                                                  'Fav: ${prof.favoriteGameTitle}',
                                              color: AppColors.gold,
                                              compact: true,
                                            ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            if (prof.bio.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              Text(
                                prof.bio,
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),

                      // Stats & Head-to-Head (respecting privacy)
                      if (bundle.canViewStats && bundle.canViewLibrary) ...[
                        _StatsSummaryGrid(bundle: bundle, psnPlats: theirPlats),
                        const SizedBox(height: AppSpacing.md),
                        PsCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Head-to-Head Comparison',
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: _CompareStat(
                                      label: 'Games Tracked',
                                      yours: '${myLibrary.games.length}',
                                      theirs: '${bundle.games.length}',
                                    ),
                                  ),
                                  Expanded(
                                    child: _CompareStat(
                                      label: 'Platinum Games',
                                      yours: '$myPlats',
                                      theirs: '$theirPlats',
                                    ),
                                  ),
                                  Expanded(
                                    child: _CompareStat(
                                      label: 'Completed',
                                      yours: '${myLibrary.completedCount}',
                                      theirs: '${bundle.completedGames.length}',
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                      ] else if (!bundle.canViewStats) ...[
                        const PsCard(
                          child: Row(
                            children: [
                              Icon(Icons.lock_outline_rounded,
                                  size: 18, color: AppColors.textMuted),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'This player keeps their gaming statistics private.',
                                  style: TextStyle(color: AppColors.textSecondary),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                      ],

                      // PSN Trophies card (respecting trophies privacy)
                      if (bundle.canViewTrophies && psn != null) ...[
                        PsCard(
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
                                    '${psn.trophyProgress}% to next level',
                                    style:
                                        Theme.of(context).textTheme.bodySmall,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(3),
                                child: LinearProgressIndicator(
                                  value: psn.trophyProgress / 100,
                                  minHeight: 5,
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
                        const SizedBox(height: AppSpacing.md),
                      ] else if (!bundle.canViewTrophies) ...[
                        const PsCard(
                          child: Row(
                            children: [
                              Icon(Icons.lock_outline_rounded,
                                  size: 18, color: AppColors.textMuted),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Trophy details are hidden by this player.',
                                  style: TextStyle(color: AppColors.textSecondary),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                      ],

                      // Featured Trophies Showcase (if trophies public and non-empty)
                      if (bundle.canViewTrophies &&
                          bundle.featuredTrophies.isNotEmpty) ...[
                        Text(
                          'Platinum & Trophy Showcase',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          height: 112,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: bundle.featuredTrophies.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(width: 10),
                            itemBuilder: (context, idx) {
                              final ft = bundle.featuredTrophies[idx];
                              final isPlat =
                                  ft.trophyType == TrophyType.platinum;
                              return SizedBox(
                                width: 230,
                                child: PsCard(
                                  isPlatinum: isPlat,
                                  padding: const EdgeInsets.all(10),
                                  onTap: ft.gameId != null
                                      ? () => context.push('/game/${ft.gameId}')
                                      : null,
                                  child: Row(
                                    children: [
                                      GameCoverImage(
                                        title: ft.gameTitle,
                                        coverUrl: ft.gameCoverUrl ?? ft.iconUrl,
                                        width: 56,
                                        height: 76,
                                        isPlatinum: isPlat,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Text(
                                              ft.trophyName,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .titleSmall,
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              ft.gameTitle,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodySmall,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                      ],

                      // GOTY Highlight
                      if (bundle.canViewLibrary &&
                          bundle.latestGoty != null) ...[
                        PsCard(
                          borderColor: AppColors.gold.withValues(alpha: 0.45),
                          onTap: () => context.push(
                            '/game/${bundle.latestGoty!.gameId}',
                            extra: bundle.latestGoty!.game,
                          ),
                          child: Row(
                            children: [
                              GameCoverImage(
                                title: bundle.latestGoty!.game.title,
                                coverUrl: bundle.latestGoty!.game.coverUrl,
                                width: 52,
                                height: 70,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    PsBadge(
                                      label:
                                          '${bundle.latestGoty!.year} Game of the Year',
                                      color: AppColors.gold,
                                      compact: true,
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      bundle.latestGoty!.game.title,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                    ),
                                    if (bundle.latestGoty!.notes.isNotEmpty)
                                      Text(
                                        bundle.latestGoty!.notes,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                  ],
                                ),
                              ),
                              const Icon(Icons.chevron_right_rounded,
                                  color: AppColors.textMuted),
                            ],
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                      ],

                      // Section Explorer Navigation (hidden cleanly if library & reviews private)
                      if (!bundle.canViewLibrary && !bundle.canViewReviews)
                        const PsCard(
                          child: Row(
                            children: [
                              Icon(Icons.lock_outline_rounded,
                                  color: AppColors.textMuted),
                              SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'This player’s game library, lists, and reviews are private.',
                                  style: TextStyle(color: AppColors.textSecondary),
                                ),
                              ),
                            ],
                          ),
                        )
                      else ...[
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              for (final tab in availableTabs) ...[
                                ChoiceChip(
                                  label: Text(_tabLabel(tab, bundle, allWantToPlay)),
                                  selected: activeTab == tab,
                                  onSelected: (_) =>
                                      setState(() => _selectedTab = tab),
                                ),
                                const SizedBox(width: 8),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        _buildTabBody(
                          context,
                          bundle: bundle,
                          tab: activeTab,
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
        'Recently Played (${bundle.recentlyPlayedGames.length})',
      _FriendSectionTab.platinum =>
        'Platinum (${bundle.platinumGames.length})',
      _FriendSectionTab.completed =>
        'Completed (${bundle.completedGames.length})',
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
    required List<WantToPlayItem> allWantToPlay,
  }) {
    if (!bundle.canViewLibrary && tab != _FriendSectionTab.reviews) {
      return const PsCard(
        child: Row(
          children: [
            Icon(Icons.lock_outline_rounded, color: AppColors.textMuted),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'This player’s game library is set to private.',
                style: TextStyle(color: AppColors.textSecondary),
              ),
            ),
          ],
        ),
      );
    }

    switch (tab) {
      case _FriendSectionTab.overview:
        final sections = <Widget>[];

        if (bundle.currentlyPlayingGames.isNotEmpty) {
          sections.add(_FriendPosterShelf(
            title: 'Currently Playing',
            games: bundle.currentlyPlayingGames.take(10).toList(),
            onViewAll: () =>
                setState(() => _selectedTab = _FriendSectionTab.playing),
          ));
        }
        if (bundle.recentlyPlayedGames.isNotEmpty) {
          sections.add(_FriendPosterShelf(
            title: 'Recently Played',
            games: bundle.recentlyPlayedGames.take(10).toList(),
            onViewAll: () =>
                setState(() => _selectedTab = _FriendSectionTab.recent),
          ));
        }
        if (bundle.platinumGames.isNotEmpty) {
          sections.add(_FriendPosterShelf(
            title: 'Platinum Collection',
            games: bundle.platinumGames.take(10).toList(),
            onViewAll: () =>
                setState(() => _selectedTab = _FriendSectionTab.platinum),
          ));
        }
        if (bundle.completedGames.isNotEmpty) {
          sections.add(_FriendPosterShelf(
            title: 'Completed Games',
            games: bundle.completedGames.take(10).toList(),
            onViewAll: () =>
                setState(() => _selectedTab = _FriendSectionTab.completed),
          ));
        }
        if (allWantToPlay.isNotEmpty) {
          sections.add(_FriendWantToPlaySection(
            items: allWantToPlay.take(6).toList(),
            onViewAll: allWantToPlay.length > 6
                ? () =>
                    setState(() => _selectedTab = _FriendSectionTab.wantToPlay)
                : null,
          ));
        }
        if (bundle.anticipated.isNotEmpty) {
          sections.add(_FriendAnticipatedSection(
            items: bundle.anticipated.take(6).toList(),
            onViewAll: bundle.anticipated.length > 6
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
                'This player has not added any visible games, lists, or reviews yet.',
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
          emptyTitle: 'No games in collection',
        );
      case _FriendSectionTab.playing:
        return _buildFilterableGameList(
          context,
          games: bundle.currentlyPlayingGames,
          emptyTitle: 'Not currently playing anything',
        );
      case _FriendSectionTab.recent:
        return _buildFilterableGameList(
          context,
          games: bundle.recentlyPlayedGames,
          emptyTitle: 'No recently played activity',
        );
      case _FriendSectionTab.platinum:
        return _buildFilterableGameList(
          context,
          games: bundle.platinumGames,
          emptyTitle: 'No Platinum games recorded',
        );
      case _FriendSectionTab.completed:
        return _buildFilterableGameList(
          context,
          games: bundle.completedGames,
          emptyTitle: 'No non-Platinum completed games recorded',
        );
      case _FriendSectionTab.wantToPlay:
        return _FriendWantToPlaySection(items: allWantToPlay);
      case _FriendSectionTab.cantWait:
        return _FriendAnticipatedSection(items: bundle.anticipated);
      case _FriendSectionTab.tiers:
        return _FriendTierListView(bundle: bundle);
      case _FriendSectionTab.reviews:
        if (!bundle.canViewReviews) {
          return const PsCard(
            child: Row(
              children: [
                Icon(Icons.lock_outline_rounded, color: AppColors.textMuted),
                SizedBox(width: 10),
                Expanded(child: Text('Reviews are private.')),
              ],
            ),
          );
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
              child: TextField(
                controller: _searchCtrl,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Search ${games.length} games...',
                  prefixIcon: const Icon(Icons.search_rounded, size: 19),
                  suffixIcon: _searchCtrl.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear_rounded, size: 18),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() {});
                          },
                        )
                      : null,
                ),
              ),
            ),
            const SizedBox(width: 8),
            PopupMenuButton<_FriendSort>(
              tooltip: 'Sort games',
              initialValue: _sort,
              onSelected: (s) => setState(() => _sort = s),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                decoration: BoxDecoration(
                  color: AppColors.bgElevated,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.sort_rounded, size: 18),
                    const SizedBox(width: 6),
                    Text(
                      _sort.label,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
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
                FilterChip(
                  label: const Text('All Platforms'),
                  selected: _platformFilter == null,
                  onSelected: (_) => setState(() => _platformFilter = null),
                ),
                const SizedBox(width: 8),
                for (final p in platforms) ...[
                  FilterChip(
                    label: Text(p),
                    selected: _platformFilter == p,
                    onSelected: (_) => setState(() =>
                        _platformFilter = _platformFilter == p ? null : p),
                  ),
                  const SizedBox(width: 8),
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
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: filtered.length,
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 340,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              mainAxisExtent: 152,
            ),
            itemBuilder: (context, index) => _FriendGameCard(ug: filtered[index]),
          ),
      ],
    );
  }
}

class _StatsSummaryGrid extends StatelessWidget {
  const _StatsSummaryGrid({
    required this.bundle,
    required this.psnPlats,
  });

  final FriendProfileBundle bundle;
  final int psnPlats;

  @override
  Widget build(BuildContext context) {
    final avgRating = bundle.averageRating;
    final avgProg = bundle.averageTrophyProgress;
    final items = [
      ('Games', '${bundle.games.length}', AppColors.textPrimary),
      ('Playing', '${bundle.currentlyPlayingGames.length}',
          AppColors.psBlueBright),
      ('Platinum', '$psnPlats', AppColors.platinum),
      ('Completed', '${bundle.completedGames.length}', AppColors.success),
      (
        'Avg Rating',
        avgRating != null ? avgRating.toStringAsFixed(1) : '—',
        AppColors.gold
      ),
      (
        'Avg Trophies',
        avgProg != null ? '${avgProg.round()}%' : '—',
        AppColors.info
      ),
    ];

    return PsCard(
      child: Wrap(
        spacing: 20,
        runSpacing: 12,
        children: [
          for (final item in items)
            SizedBox(
              width: 96,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item.$1, style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 2),
                  Text(
                    item.$2,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          color: item.$3,
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _FriendPosterShelf extends StatelessWidget {
  const _FriendPosterShelf({
    required this.title,
    required this.games,
    required this.onViewAll,
  });

  final String title;
  final List<UserGame> games;
  final VoidCallback onViewAll;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            TextButton(
              onPressed: onViewAll,
              child: const Text('View all'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 222,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: games.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (context, idx) {
              final g = games[idx];
              final eff = g.effectiveStatus;
              return SizedBox(
                width: 132,
                child: InkWell(
                  onTap: () =>
                      context.push('/game/${g.gameId}', extra: g.game),
                  borderRadius: BorderRadius.circular(8),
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
                                isPlatinum: g.isPlatinum,
                              ),
                            ),
                            Positioned(
                              top: 6,
                              left: 6,
                              child: PsBadge(
                                label: g.platform,
                                color: AppColors.textPrimary,
                                compact: true,
                                overlay: true,
                              ),
                            ),
                            if (g.effectiveTier != null)
                              Positioned(
                                top: 6,
                                right: 6,
                                child: TierBadge(
                                  tier: g.effectiveTier!,
                                  compact: true,
                                ),
                              ),
                            if (g.numericRating != null)
                              Positioned(
                                bottom: 6,
                                right: 6,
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
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${eff.label} • ${g.trophyProgress}%',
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

class _FriendGameCard extends StatelessWidget {
  const _FriendGameCard({required this.ug});
  final UserGame ug;

  @override
  Widget build(BuildContext context) {
    final eff = ug.effectiveStatus;
    return PsCard(
      padding: const EdgeInsets.all(10),
      isPlatinum: ug.isPlatinum,
      onTap: () => context.push('/game/${ug.gameId}', extra: ug.game),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Stack(
            children: [
              GameCoverImage(
                title: ug.game.title,
                coverUrl: ug.game.coverUrl,
                width: 82,
                height: 114,
                isPlatinum: ug.isPlatinum,
              ),
              if (ug.effectiveTier != null)
                Positioned(
                  top: 4,
                  right: 4,
                  child: TierBadge(tier: ug.effectiveTier!, compact: true),
                ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ug.game.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    PsBadge(
                      label: eff.label,
                      color: statusColor(eff),
                      compact: true,
                    ),
                    PsBadge(
                      label: ug.platform,
                      color: AppColors.textSecondary,
                      compact: true,
                    ),
                    if (ug.numericRating != null)
                      RatingBadge(rating: ug.numericRating!, compact: true),
                  ],
                ),
                const Spacer(),
                Row(
                  children: [
                    Expanded(
                      child: LinearProgressIndicator(
                        value: ug.trophyProgress / 100,
                        minHeight: 4,
                        backgroundColor: AppColors.bgElevated,
                        color: ug.isPlatinum
                            ? AppColors.platinum
                            : AppColors.psBlueBright,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${ug.trophyProgress}%',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: TrophyCountsRow(
                        platinum: ug.earnedPlatinum,
                        gold: ug.earnedGold,
                        silver: ug.earnedSilver,
                        bronze: ug.earnedBronze,
                        compact: true,
                      ),
                    ),
                    if (ug.lastPlayedAt != null)
                      Text(
                        DateFormatters.relativeTime(ug.lastPlayedAt),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                  ],
                ),
              ],
            ),
          ),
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
        message: 'No released backlog wishlist games added yet.',
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Want to Play',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            if (onViewAll != null)
              TextButton(onPressed: onViewAll, child: const Text('View all')),
          ],
        ),
        const SizedBox(height: 8),
        for (final item in items) ...[
          PsCard(
            onTap: () =>
                context.push('/game/${item.gameId}', extra: item.game),
            child: Row(
              children: [
                GameCoverImage(
                  title: item.game.title,
                  coverUrl: item.game.coverUrl,
                  width: 44,
                  height: 60,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item.game.title,
                          style: Theme.of(context).textTheme.titleMedium),
                      Text(
                        '${item.platform} • Priority ${item.priority}/5',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      if (item.notes.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          item.notes,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded,
                    color: AppColors.textMuted),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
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
        Row(
          children: [
            Expanded(
              child: Text(
                "Can't Wait For",
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            if (onViewAll != null)
              TextButton(onPressed: onViewAll, child: const Text('View all')),
          ],
        ),
        const SizedBox(height: 8),
        for (final item in items) ...[
          PsCard(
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
            child: Row(
              children: [
                GameCoverImage(
                  title: item.title,
                  coverUrl: item.coverUrl,
                  width: 44,
                  height: 60,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item.title,
                          style: Theme.of(context).textTheme.titleMedium),
                      Text(
                        '${item.platform} • Hype ${item.priority}/5'
                        '${item.expectedReleaseDate != null ? ' • ${DateFormatters.shortDate(item.expectedReleaseDate)}' : (item.releaseWindowLabel != null ? ' • ${item.releaseWindowLabel}' : '')}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      if (item.notes.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          item.notes,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ],
                  ),
                ),
                if (item.expectedReleaseDate != null)
                  PsBadge(
                    label:
                        DateFormatters.countdownLabel(item.expectedReleaseDate),
                    color: AppColors.psBlueBright,
                    compact: true,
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
        for (final tier in TierRank.values) ...[
          Builder(builder: (context) {
            final tierGames = bundle.gamesForTier(tier);
            if (tierGames.isEmpty) return const SizedBox.shrink();
            final color = _tierColor(tier);
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.bgSecondary,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  border: Border.all(color: AppColors.border),
                ),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        width: 72,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 8),
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.18),
                          borderRadius: const BorderRadius.horizontal(
                            left: Radius.circular(AppSpacing.radiusMd),
                          ),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              tier.value,
                              style: TextStyle(
                                fontSize: tier == TierRank.goat ? 16 : 20,
                                fontWeight: FontWeight.w800,
                                color: color,
                              ),
                            ),
                            Text(
                              tier.scoreRange,
                              style: TextStyle(
                                fontSize: 9.5,
                                color: color.withValues(alpha: 0.85),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.all(10),
                          child: Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: [
                              for (final ug in tierGames)
                                InkWell(
                                  onTap: () => context.push(
                                    '/game/${ug.gameId}',
                                    extra: ug.game,
                                  ),
                                  borderRadius:
                                      BorderRadius.circular(AppSpacing.radiusSm),
                                  child: Container(
                                    width: 172,
                                    padding: const EdgeInsets.all(6),
                                    decoration: BoxDecoration(
                                      color: AppColors.bgElevated,
                                      borderRadius: BorderRadius.circular(
                                          AppSpacing.radiusSm),
                                      border: Border.all(
                                        color: ug.isPlatinum
                                            ? AppColors.platinum
                                                .withValues(alpha: 0.65)
                                            : AppColors.borderStrong,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        GameCoverImage(
                                          title: ug.game.title,
                                          coverUrl: ug.game.coverUrl,
                                          width: 34,
                                          height: 46,
                                          isPlatinum: ug.isPlatinum,
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                ug.game.title,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w600,
                                                  color: AppColors.textPrimary,
                                                ),
                                              ),
                                              if (ug.numericRating != null) ...[
                                                const SizedBox(height: 3),
                                                RatingBadge(
                                                  rating: ug.numericRating!,
                                                  compact: true,
                                                ),
                                              ],
                                            ],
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
                        width: 40,
                        height: 54,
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

class _CompareStat extends StatelessWidget {
  const _CompareStat({
    required this.label,
    required this.yours,
    required this.theirs,
  });

  final String label;
  final String yours;
  final String theirs;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 4),
        Text(
          'You: $yours  •  Friend: $theirs',
          style: Theme.of(context).textTheme.titleSmall,
        ),
      ],
    );
  }
}
