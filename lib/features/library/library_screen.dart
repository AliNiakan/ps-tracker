import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/trailer_launcher.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/game_cover_image.dart';
import '../../core/widgets/ps_badge.dart';
import '../../core/widgets/ps_card.dart';
import '../../core/widgets/ps_empty_state.dart';
import '../../core/widgets/ps_skeleton.dart';
import '../../core/widgets/rating_display.dart';
import '../../core/widgets/trophy_icon.dart';
import '../../models/game.dart';
import '../../models/user_game.dart';
import '../../providers/library_provider.dart';

enum LibrarySort {
  recentlyPlayed('Recently Played'),
  highestRated('Highest Rated'),
  titleAsc('Title A–Z'),
  trophyProgress('Trophy Progress');

  const LibrarySort(this.label);
  final String label;
}

class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  final _searchCtrl = TextEditingController();
  GameStatus? _statusFilter;
  String? _platformFilter;
  LibrarySort _sort = LibrarySort.recentlyPlayed;
  bool _showPlatformFilter = false;

  static const _visibleStatuses = [
    GameStatus.playing,
    GameStatus.platinumed,
    GameStatus.replaying,
    GameStatus.backlog,
    GameStatus.wantToPlay,
    GameStatus.onHold,
    GameStatus.dropped,
    GameStatus.none,
  ];

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<UserGame> _applyFilters(List<UserGame> items) {
    final q = _searchCtrl.text.trim().toLowerCase();
    final filtered = items.where((ug) {
      if (_statusFilter != null && ug.effectiveStatus != _statusFilter) {
        return false;
      }
      if (_platformFilter != null && ug.platform != _platformFilter) return false;
      if (q.isNotEmpty && !ug.game.title.toLowerCase().contains(q)) return false;
      return true;
    }).toList();

    switch (_sort) {
      case LibrarySort.recentlyPlayed:
        filtered.sort((a, b) {
          final da = a.lastPlayedAt ?? a.updatedAt ?? DateTime(1990);
          final db = b.lastPlayedAt ?? b.updatedAt ?? DateTime(1990);
          return db.compareTo(da);
        });
      case LibrarySort.highestRated:
        filtered.sort((a, b) =>
            (b.numericRating ?? -1).compareTo(a.numericRating ?? -1));
      case LibrarySort.titleAsc:
        filtered.sort((a, b) => a.game.title.compareTo(b.game.title));
      case LibrarySort.trophyProgress:
        filtered.sort((a, b) => b.trophyProgress.compareTo(a.trophyProgress));
    }
    return filtered;
  }

  UserGame? _pickFeatured(List<UserGame> allGames) {
    if (allGames.isEmpty) return null;
    final sorted = [...allGames]..sort((a, b) {
        final da = a.lastPlayedAt ?? a.updatedAt ?? DateTime(1990);
        final db = b.lastPlayedAt ?? b.updatedAt ?? DateTime(1990);
        return db.compareTo(da);
      });
    return sorted.firstWhere(
      (g) => g.isCurrentlyPlaying && (g.game.coverUrl?.isNotEmpty ?? false),
      orElse: () => sorted.firstWhere(
        (g) => g.game.coverUrl?.isNotEmpty ?? false,
        orElse: () => sorted.first,
      ),
    );
  }

  List<UserGame> _recentShelf(List<UserGame> allGames, String? excludeId) {
    final sorted = [...allGames]..sort((a, b) {
        final da = a.lastPlayedAt ?? a.updatedAt ?? DateTime(1990);
        final db = b.lastPlayedAt ?? b.updatedAt ?? DateTime(1990);
        return db.compareTo(da);
      });
    return sorted
        .where((g) => g.gameId != excludeId)
        .take(10)
        .toList();
  }

  Future<void> _showAddGameDialog() async {
    final formKey = GlobalKey<FormState>();
    final titleCtrl = TextEditingController();
    final coverCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    var platform = 'PS5';
    var status = GameStatus.wantToPlay;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('Add Game to Library'),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Game Title',
                      hintText: "e.g. Demon's Souls",
                    ),
                    validator: (v) =>
                        Validators.requiredField(v, label: 'Game title'),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: platform,
                    decoration: const InputDecoration(labelText: 'Platform'),
                    items: const ['PS5', 'PS4', 'PS3', 'PS Vita', 'PSP']
                        .map((p) => DropdownMenuItem(value: p, child: Text(p)))
                        .toList(),
                    onChanged: (v) => setModalState(() => platform = v ?? 'PS5'),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<GameStatus>(
                    value: status,
                    decoration: const InputDecoration(labelText: 'Status'),
                    items: _visibleStatuses
                        .map((s) => DropdownMenuItem(value: s, child: Text(s.label)))
                        .toList(),
                    onChanged: (v) =>
                        setModalState(() => status = v ?? GameStatus.backlog),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: coverCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Cover Image URL (optional)',
                      hintText: 'https://...',
                    ),
                    validator: Validators.optionalUrl,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: notesCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Personal Notes (optional)',
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                if (formKey.currentState?.validate() ?? false) {
                  Navigator.pop(ctx, true);
                }
              },
              child: const Text('Add Game'),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true) {
      final game = Game(
        id: const Uuid().v4(),
        title: titleCtrl.text.trim(),
        coverUrl: coverCtrl.text.trim().isEmpty ? null : coverCtrl.text.trim(),
        platforms: [platform],
        source: 'manual',
      );
      await ref.read(libraryProvider.notifier).addOrUpdateGame(
            game: game,
            status: status,
            platform: platform,
            notes: notesCtrl.text.trim(),
          );
    }

    titleCtrl.dispose();
    coverCtrl.dispose();
    notesCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final libraryState = ref.watch(libraryProvider);
    final allGames = libraryState.games;
    final items = _applyFilters(allGames);
    final isSearching = _searchCtrl.text.trim().isNotEmpty;
    final showHero =
        !isSearching && _statusFilter == null && _platformFilter == null;
    final featured = showHero ? _pickFeatured(allGames) : null;
    final recentShelf =
        showHero ? _recentShelf(allGames, featured?.gameId) : const <UserGame>[];
    final screenWidth = MediaQuery.sizeOf(context).width;
    final horizontalPad = screenWidth > AppSpacing.maxContentWidth
        ? (screenWidth - AppSpacing.maxContentWidth) / 2 + AppSpacing.md
        : AppSpacing.md;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Game Library'),
        actions: [
          TextButton.icon(
            onPressed: () => context.push('/tier-list'),
            icon: const Icon(Icons.leaderboard_outlined, size: 17),
            label: const Text('Rankings'),
          ),
          IconButton(
            tooltip: 'Add Game Manually',
            onPressed: _showAddGameDialog,
            icon: const Icon(Icons.add_rounded),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: CustomScrollView(
        cacheExtent: 600,
        slivers: [
          // 1. Featured Gaming Hero
          if (featured != null)
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  horizontalPad,
                  AppSpacing.xs,
                  horizontalPad,
                  AppSpacing.md,
                ),
                child: _FeaturedGameHero(
                  ug: featured,
                  gotyYears: libraryState.gotyYearsFor(featured.gameId),
                ),
              ),
            ),

          // 2. Recently Played Horizontal Shelf
          if (recentShelf.isNotEmpty) ...[
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  horizontalPad,
                  0,
                  horizontalPad,
                  AppSpacing.xs,
                ),
                child: Row(
                  children: [
                    Text(
                      'RECENTLY PLAYED',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            letterSpacing: 1.0,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textSecondary,
                          ),
                    ),
                    const Spacer(),
                    Text(
                      '${allGames.length} total',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: SizedBox(
                height: 174,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: EdgeInsets.symmetric(horizontal: horizontalPad),
                  itemCount: recentShelf.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 10),
                  itemBuilder: (context, index) {
                    final ug = recentShelf[index];
                    return RepaintBoundary(
                      child: _RecentShelfCard(
                        ug: ug,
                        gotyYears: libraryState.gotyYearsFor(ug.gameId),
                      ),
                    );
                  },
                ),
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.md)),
          ],

          // 3. Collection Search & Filter Bar
          SliverToBoxAdapter(
            child: Container(
              padding: EdgeInsets.fromLTRB(
                horizontalPad,
                AppSpacing.xs,
                horizontalPad,
                AppSpacing.sm,
              ),
              decoration: const BoxDecoration(
                border: Border(
                  top: BorderSide(color: AppColors.border),
                  bottom: BorderSide(color: AppColors.border),
                ),
              ),
              child: Column(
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
                              hintText: 'Search ${allGames.length} games...',
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              prefixIcon:
                                  const Icon(Icons.search_rounded, size: 18),
                              suffixIcon: _searchCtrl.text.isNotEmpty
                                  ? IconButton(
                                      icon: const Icon(Icons.clear_rounded,
                                          size: 16),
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
                      PopupMenuButton<LibrarySort>(
                        tooltip: 'Sort library',
                        initialValue: _sort,
                        onSelected: (s) => setState(() => _sort = s),
                        child: Container(
                          height: 40,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          decoration: BoxDecoration(
                            color: AppColors.bgElevated,
                            borderRadius:
                                BorderRadius.circular(AppSpacing.radiusSm),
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
                        itemBuilder: (_) => LibrarySort.values
                            .map((s) => PopupMenuItem(
                                  value: s,
                                  child: Text(s.label),
                                ))
                            .toList(),
                      ),
                      const SizedBox(width: 8),
                      InkWell(
                        onTap: () => setState(
                          () => _showPlatformFilter = !_showPlatformFilter,
                        ),
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusSm),
                        child: Container(
                          height: 40,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          decoration: BoxDecoration(
                            color: (_showPlatformFilter ||
                                    _platformFilter != null)
                                ? AppColors.psBlueSubtle
                                : AppColors.bgElevated,
                            borderRadius:
                                BorderRadius.circular(AppSpacing.radiusSm),
                            border: Border.all(
                              color: (_showPlatformFilter ||
                                      _platformFilter != null)
                                  ? AppColors.psBlueBright
                                  : AppColors.border,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.tune_rounded,
                                size: 16,
                                color: (_platformFilter != null ||
                                        _showPlatformFilter)
                                    ? AppColors.psBlueBright
                                    : AppColors.textSecondary,
                              ),
                              if (_platformFilter != null) ...[
                                const SizedBox(width: 5),
                                Text(
                                  _platformFilter!,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _LibraryFilterTab(
                          label: 'All (${allGames.length})',
                          selected: _statusFilter == null,
                          onTap: () => setState(() => _statusFilter = null),
                        ),
                        const SizedBox(width: 6),
                        for (final status in _visibleStatuses) ...[
                          _LibraryFilterTab(
                            label: status.label,
                            selected: _statusFilter == status,
                            onTap: () => setState(() {
                              _statusFilter =
                                  _statusFilter == status ? null : status;
                            }),
                          ),
                          const SizedBox(width: 6),
                        ],
                      ],
                    ),
                  ),
                  if (_showPlatformFilter) ...[
                    const SizedBox(height: 8),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          const Text(
                            'PLATFORM',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8,
                              color: AppColors.textMuted,
                            ),
                          ),
                          const SizedBox(width: 8),
                          for (final p in const [
                            null,
                            'PS5',
                            'PS4',
                            'PS3',
                            'PS Vita',
                          ]) ...[
                            _LibraryFilterTab(
                              label: p ?? 'All Platforms',
                              selected: _platformFilter == p,
                              onTap: () =>
                                  setState(() => _platformFilter = p),
                            ),
                            const SizedBox(width: 6),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),

          // 4. Lazy Collection Grid / States
          if (libraryState.isLoading && allGames.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: horizontalPad,
                  vertical: AppSpacing.md,
                ),
                child: const PsGridSkeleton(),
              ),
            )
          else if (items.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: horizontalPad,
                  vertical: AppSpacing.xl,
                ),
                child: PsEmptyState(
                  icon: Icons.collections_bookmark_outlined,
                  title: allGames.isEmpty
                      ? 'Your PlayStation library is empty'
                      : 'No matching games',
                  message: allGames.isEmpty
                      ? 'Add games manually, search in Discover, or connect your PSN account to import played titles.'
                      : 'Adjust your search query or status filters.',
                  actionLabel: allGames.isEmpty
                      ? 'Add First Game'
                      : 'Clear Filters',
                  onAction: allGames.isEmpty
                      ? _showAddGameDialog
                      : () {
                          _searchCtrl.clear();
                          setState(() {
                            _statusFilter = null;
                            _platformFilter = null;
                          });
                        },
                ),
              ),
            )
          else
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                horizontalPad,
                AppSpacing.md,
                horizontalPad,
                AppSpacing.xxl + 56,
              ),
              sliver: SliverGrid.builder(
                itemCount: items.length,
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 215,
                  mainAxisSpacing: AppSpacing.md,
                  crossAxisSpacing: AppSpacing.md,
                  childAspectRatio: 0.64,
                ),
                itemBuilder: (context, index) {
                  final ug = items[index];
                  return RepaintBoundary(
                    child: _LibraryGameCard(
                      ug: ug,
                      gotyYears: libraryState.gotyYearsFor(ug.gameId),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Add Game',
        onPressed: _showAddGameDialog,
        backgroundColor: AppColors.psBlue,
        foregroundColor: AppColors.textPrimary,
        child: const Icon(Icons.add_rounded),
      ),
    );
  }
}

class _FeaturedGameHero extends StatelessWidget {
  const _FeaturedGameHero({
    required this.ug,
    required this.gotyYears,
  });

  final UserGame ug;
  final List<int> gotyYears;

  @override
  Widget build(BuildContext context) {
    final game = ug.game;
    final bgRaw = (game.backdropUrl?.isNotEmpty ?? false)
        ? game.backdropUrl
        : game.coverUrl;
    final bgResolved = GameCoverImage.resolveImageUrl(bgRaw);
    final isWide = MediaQuery.sizeOf(context).width >= 600;
    final eyebrow = ug.isCurrentlyPlaying
        ? 'FEATURED • PLAYING'
        : (ug.lastPlayedAt != null ? 'FEATURED • RECENTLY PLAYED' : 'FEATURED GAME');

    final metaParts = <String>[
      ug.platform,
      if (game.releaseDate != null) '${game.releaseDate!.year}',
      if (game.genres.isNotEmpty) game.genres.first,
      if (game.developer?.isNotEmpty ?? false) game.developer!,
    ];

    return Container(
      decoration: BoxDecoration(
        color: AppColors.bgSecondary,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(color: AppColors.borderStrong),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          if (bgResolved != null)
            Positioned.fill(
              child: CachedNetworkImage(
                imageUrl: bgResolved,
                fit: BoxFit.cover,
                memCacheWidth: 720,
                filterQuality: FilterQuality.low,
                errorWidget: (_, __, ___) => const SizedBox.shrink(),
              ),
            ),
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [
                    Color(0xF50C0E13),
                    Color(0xDF0F1219),
                    Color(0xB80C0E13),
                  ],
                ),
              ),
            ),
          ),
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0x330C0E13),
                    Color(0xE80C0E13),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.all(isWide ? 18 : 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                GameCoverImage(
                  title: game.title,
                  coverUrl: game.coverUrl,
                  width: isWide ? 104 : 84,
                  height: isWide ? 138 : 112,
                  trophyBorder: ug.trophyBorderTier,
                  gotyYears: gotyYears,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        eyebrow,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.0,
                          color: AppColors.psBlueBright,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        game.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontSize: isWide ? 22 : 18,
                              fontWeight: FontWeight.w800,
                              height: 1.15,
                            ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        metaParts.join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      if (game.summary?.isNotEmpty ?? false) ...[
                        const SizedBox(height: 6),
                        Text(
                          game.summary!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            height: 1.35,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 10,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (ug.numericRating != null)
                            RatingBadge(rating: ug.numericRating!, compact: true),
                          if (ug.effectiveTier != null)
                            TierBadge(tier: ug.effectiveTier!, compact: true),
                          if (ug.trophyProgress > 0 || ug.isPsnVerified)
                            Text(
                              '${ug.trophyProgress}% Trophies',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          if (ug.playtimeMinutes != null &&
                              ug.playtimeMinutes! > 0)
                            Text(
                              '${(ug.playtimeMinutes! / 60).toStringAsFixed(ug.playtimeMinutes! >= 600 ? 0 : 1)}h',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondary,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          ElevatedButton.icon(
                            onPressed: () =>
                                context.push('/game/${ug.gameId}', extra: ug),
                            icon: const Icon(Icons.open_in_new_rounded, size: 15),
                            label: const Text('Details'),
                            style: ElevatedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              minimumSize: const Size(0, 34),
                              textStyle: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          OutlinedButton.icon(
                            onPressed: () =>
                                openOfficialTrailer(context, game.title),
                            icon: const Icon(
                              Icons.play_circle_outline_rounded,
                              size: 16,
                            ),
                            label: const Text('Trailer'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.textPrimary,
                              side: const BorderSide(
                                color: AppColors.borderStrong,
                              ),
                              backgroundColor: const Color(0x9912151C),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              minimumSize: const Size(0, 34),
                              textStyle: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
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

class _RecentShelfCard extends StatelessWidget {
  const _RecentShelfCard({
    required this.ug,
    required this.gotyYears,
  });

  final UserGame ug;
  final List<int> gotyYears;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => context.push('/game/${ug.gameId}', extra: ug),
      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
      child: SizedBox(
        width: 100,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GameCoverImage(
              title: ug.game.title,
              coverUrl: ug.game.coverUrl,
              width: 100,
              height: 132,
              trophyBorder: ug.trophyBorderTier,
              gotyYears: gotyYears,
            ),
            const SizedBox(height: 5),
            Text(
              ug.game.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              ug.trophyProgress > 0
                  ? '${ug.trophyProgress}% • ${ug.platform}'
                  : ug.platform,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 10.5,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LibraryFilterTab extends StatelessWidget {
  const _LibraryFilterTab({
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

class _LibraryGameCard extends StatelessWidget {
  const _LibraryGameCard({
    required this.ug,
    required this.gotyYears,
  });

  final UserGame ug;
  final List<int> gotyYears;

  @override
  Widget build(BuildContext context) {
    final effStatus = ug.effectiveStatus;
    return PsCard(
      padding: const EdgeInsets.all(10),
      isPlatinum: ug.isPlatinum,
      onTap: () => context.push('/game/${ug.gameId}', extra: ug),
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
                    width: double.infinity,
                    trophyBorder: ug.trophyBorderTier,
                    gotyYears: gotyYears,
                  ),
                ),
                Positioned(
                  top: 6,
                  left: 6,
                  child: PsBadge(
                    label: ug.platform,
                    color: AppColors.textPrimary,
                    compact: true,
                    overlay: true,
                  ),
                ),
                if (ug.effectiveTier != null)
                  Positioned(
                    top: 6,
                    right: 6,
                    child: TierBadge(tier: ug.effectiveTier!, compact: true),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            ug.game.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: ug.isPlatinum || effStatus == GameStatus.platinumed
                    ? const Align(
                        alignment: Alignment.centerLeft,
                        child: Tooltip(
                          message: 'Platinum Trophy Earned',
                          child: TrophySvgIcon(
                            type: TrophyType.platinum,
                            size: 24,
                          ),
                        ),
                      )
                    : effStatus != GameStatus.completed
                        ? PsBadge(
                            label: effStatus.label,
                            color: statusColor(effStatus),
                            compact: true,
                          )
                        : Text(
                            ug.platform,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
              ),
              if (ug.numericRating != null) ...[
                const SizedBox(width: 6),
                RatingBadge(rating: ug.numericRating!, compact: true),
              ],
            ],
          ),
          if (ug.isPsnVerified || ug.trophyProgress > 0) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                if (ug.isPsnVerified)
                  const Icon(
                    Icons.verified_rounded,
                    size: 13,
                    color: AppColors.psBlueBright,
                  ),
                if (ug.isPsnVerified) const SizedBox(width: 4),
                Expanded(
                  child: LinearProgressIndicator(
                    value: ug.trophyProgress / 100,
                    minHeight: 4,
                    backgroundColor: AppColors.bgElevated,
                    color: ug.trophyProgress == 100
                        ? AppColors.platinum
                        : AppColors.psBlueBright,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  '${ug.trophyProgress}%',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
