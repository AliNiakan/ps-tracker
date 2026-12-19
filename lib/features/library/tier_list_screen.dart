import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/game_cover_image.dart';
import '../../core/widgets/ps_badge.dart';
import '../../core/widgets/ps_empty_state.dart';
import '../../core/widgets/rating_display.dart';
import '../../models/user_game.dart';
import '../../providers/library_provider.dart';
import '../../providers/profile_provider.dart';
import '../../services/tier_share_service.dart';
import '../auth/auth_controller.dart';

enum _RatingSort {
  highest('Highest Rated'),
  lowest('Lowest Rated'),
  recentlyPlayed('Recently Played'),
  titleAsc('Title A–Z');

  const _RatingSort(this.label);
  final String label;
}

class TierListScreen extends ConsumerStatefulWidget {
  const TierListScreen({super.key});

  @override
  ConsumerState<TierListScreen> createState() => _TierListScreenState();
}

class _TierListScreenState extends ConsumerState<TierListScreen> {
  int _tabIndex = 0;
  _RatingSort _ratingSort = _RatingSort.highest;
  final _exportKey = GlobalKey();
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final state = ref.read(libraryProvider);
      if (!state.isLoading && state.games.isEmpty) {
        ref.read(libraryProvider.notifier).load();
      }
    });
  }

  Color _tierColor(TierRank tier) => switch (tier.canonical) {
        TierRank.goat => AppColors.platinumHighlight,
        TierRank.s => AppColors.gold,
        TierRank.a => AppColors.rankSilver,
        TierRank.b => AppColors.rankBronze,
        _ => AppColors.rankCopper,
      };

  Future<void> _exportTierListImage() async {
    setState(() => _exporting = true);
    try {
      await WidgetsBinding.instance.endOfFrame;
      final boundary =
          _exportKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) {
        throw StateError('Tier list canvas is not ready for capture.');
      }
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) {
        throw StateError('Could not encode PNG image.');
      }
      final bytes = byteData.buffer.asUint8List();
      final xFile = XFile.fromData(
        bytes,
        mimeType: 'image/png',
        name: 'ps_tracker_tier_list.png',
      );
      await Share.shareXFiles(
        [xFile],
        subject: 'My PlayStation Tier List — PS Tracker',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not export tier list image: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  List<UserGame> _sortedRatedGames(List<UserGame> games) {
    final rated = games.where((g) => g.numericRating != null).toList();
    switch (_ratingSort) {
      case _RatingSort.highest:
        rated.sort((a, b) {
          final cmp = b.numericRating!.compareTo(a.numericRating!);
          return cmp != 0 ? cmp : a.game.title.compareTo(b.game.title);
        });
      case _RatingSort.lowest:
        rated.sort((a, b) {
          final cmp = a.numericRating!.compareTo(b.numericRating!);
          return cmp != 0 ? cmp : a.game.title.compareTo(b.game.title);
        });
      case _RatingSort.recentlyPlayed:
        rated.sort((a, b) {
          final da = a.lastPlayedAt ?? a.updatedAt ?? DateTime(1990);
          final db = b.lastPlayedAt ?? b.updatedAt ?? DateTime(1990);
          return db.compareTo(da);
        });
      case _RatingSort.titleAsc:
        rated.sort((a, b) => a.game.title.compareTo(b.game.title));
    }
    return rated;
  }

  Future<void> _openShareLinkSheet() async {
    final auth = ref.read(authControllerProvider);
    final profile = ref.read(profileProvider);
    final library = ref.read(libraryProvider);
    final uid = auth.userId;

    if (!auth.isAuthenticated || uid == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Sign in with Supabase to create a public share link.'),
        ),
      );
      return;
    }

    final displayName = profile.psnAccount?.onlineId ??
        profile.profile?.displayName ??
        'PS Player';
    final avatarUrl = (profile.profile?.avatarUrl?.isNotEmpty ?? false)
        ? profile.profile!.avatarUrl
        : profile.psnAccount?.avatarUrl;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.bgSecondary,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => _PublicShareSheet(
        userId: uid,
        displayName: displayName,
        avatarUrl: avatarUrl,
        library: library,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final library = ref.watch(libraryProvider);
    final profileState = ref.watch(profileProvider);
    final displayOwner = profileState.psnAccount?.onlineId ??
        profileState.profile?.displayName ??
        'PlayStation Collection';
    final unranked =
        library.games.where((g) => g.effectiveTier == null).toList();
    final rankedCount = TierRank.displayTiers
        .fold<int>(0, (acc, t) => acc + library.gamesForTier(t).length);
    final ratedSorted = _sortedRatedGames(library.games);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Rankings'),
        actions: [
          IconButton(
            tooltip: 'Share public link',
            onPressed: _openShareLinkSheet,
            icon: const Icon(Icons.link_rounded, size: 20),
          ),
          IconButton(
            tooltip: 'Refresh rankings',
            onPressed: library.isLoading
                ? null
                : () => ref.read(libraryProvider.notifier).load(),
            icon: const Icon(Icons.refresh_rounded, size: 20),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              0,
              AppSpacing.md,
              AppSpacing.sm,
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: _ModeTabStrip(
                selectedIndex: _tabIndex,
                onChanged: (i) => setState(() => _tabIndex = i),
              ),
            ),
          ),
        ),
      ),
      body: library.isLoading && library.games.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : library.games.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: PsEmptyState(
                    icon: Icons.view_list_rounded,
                    title: 'No games in your library yet',
                    message:
                        'Add games to your library or sync PSN to rank your collection.',
                    actionLabel: 'Go to Library',
                    onAction: () => context.go('/library'),
                  ),
                )
              : _tabIndex == 0
                  ? _buildTierListBody(
                      context,
                      library: library,
                      ownerLabel: displayOwner,
                      rankedCount: rankedCount,
                      unranked: unranked,
                    )
                  : _buildByRatingBody(
                      context,
                      library: library,
                      ratedSorted: ratedSorted,
                    ),
    );
  }

  Widget _buildTierListBody(
    BuildContext context, {
    required LibraryState library,
    required String ownerLabel,
    required int rankedCount,
    required List<UserGame> unranked,
  }) {
    final isWide = MediaQuery.sizeOf(context).width >= 680;
    final tileWidth = isWide ? 86.0 : 72.0;
    final tileHeight = isWide ? 114.0 : 96.0;

    return RefreshIndicator(
      color: AppColors.psBlueBright,
      backgroundColor: AppColors.bgElevated,
      onRefresh: () => ref.read(libraryProvider.notifier).load(),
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
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (rankedCount == 0) ...[
                  const PsEmptyState(
                    icon: Icons.emoji_events_outlined,
                    title: 'No ranked games yet',
                    message:
                        'Drag any cover below into a tier or rate a game to populate your Tier Table.',
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                // Full-height RepaintBoundary captures the entire Tier List for export
                RepaintBoundary(
                  key: _exportKey,
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.bgPrimary,
                      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(4, 2, 4, 10),
                          child: Row(
                            children: [
                              Container(
                                width: 3,
                                height: 16,
                                decoration: BoxDecoration(
                                  color: AppColors.psBlueBright,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '$ownerLabel • Tier List',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                              ),
                              Text(
                                '$rankedCount ranked',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        for (var i = 0;
                            i < TierRank.displayTiers.length;
                            i++) ...[
                          _TierRow(
                            tier: TierRank.displayTiers[i],
                            color: _tierColor(TierRank.displayTiers[i]),
                            games:
                                library.gamesForTier(TierRank.displayTiers[i]),
                            gotyYearsFor: library.gotyYearsFor,
                            tileWidth: tileWidth,
                            tileHeight: tileHeight,
                            onAcceptGame: (ug, pos) => ref
                                .read(libraryProvider.notifier)
                                .assignTier(
                                  userGame: ug,
                                  targetTier: TierRank.displayTiers[i],
                                  targetPosition: pos,
                                ),
                            onClearTier: (ug) => ref
                                .read(libraryProvider.notifier)
                                .clearTier(ug),
                          ),
                          if (i < TierRank.displayTiers.length - 1)
                            const SizedBox(height: 6),
                        ],
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: AppSpacing.md),

                // Unranked pool (drag onto any tier, or drop back here to unrank)
                DragTarget<UserGame>(
                  onAcceptWithDetails: (details) => ref
                      .read(libraryProvider.notifier)
                      .clearTier(details.data),
                  builder: (context, candidateData, _) {
                    final hovering = candidateData.isNotEmpty;
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: hovering
                            ? AppColors.psBlueSubtle.withValues(alpha: 0.5)
                            : AppColors.bgSecondary,
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusMd),
                        border: Border.all(
                          color: hovering
                              ? AppColors.psBlueBright
                              : AppColors.border,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Unranked Library Games (${unranked.length})',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.titleMedium,
                                ),
                              ),
                              if (hovering) ...[
                                const SizedBox(width: 8),
                                const Text(
                                  'Drop to unrank',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: AppColors.psBlueBright,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ],
                          ),
                          if (unranked.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final ug in unranked)
                                  _TierPosterTile(
                                    ug: ug,
                                    width: tileWidth,
                                    height: tileHeight,
                                    gotyYears: library.gotyYearsFor(ug.gameId),
                                    onAssignTier: (t) => ref
                                        .read(libraryProvider.notifier)
                                        .assignTier(
                                          userGame: ug,
                                          targetTier: t,
                                        ),
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                ),

                const SizedBox(height: AppSpacing.md),

                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: (_exporting || rankedCount == 0)
                            ? null
                            : _exportTierListImage,
                        icon: Icon(
                          _exporting
                              ? Icons.hourglass_top_rounded
                              : Icons.ios_share_rounded,
                          size: 18,
                          color: rankedCount > 0
                              ? AppColors.psBlueBright
                              : AppColors.textMuted,
                        ),
                        label: Text(
                          _exporting ? 'Exporting...' : 'Export Image',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _openShareLinkSheet,
                        icon: const Icon(Icons.link_rounded, size: 18),
                        label: const Text('Share Link'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildByRatingBody(
    BuildContext context, {
    required LibraryState library,
    required List<UserGame> ratedSorted,
  }) {
    if (ratedSorted.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: PsEmptyState(
          icon: Icons.star_outline_rounded,
          title: 'No rated games yet',
          message:
              'Open any game in your Library and score it 1–10 to build your ranked list.',
          actionLabel: 'Open Library',
          onAction: () => context.go('/library'),
        ),
      );
    }

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 880),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.sm,
                AppSpacing.md,
                AppSpacing.xs,
              ),
              child: Row(
                children: [
                  Text(
                    '${ratedSorted.length} RATED',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.9,
                      color: AppColors.textMuted,
                    ),
                  ),
                  const Spacer(),
                  PopupMenuButton<_RatingSort>(
                    tooltip: 'Sort ratings',
                    initialValue: _ratingSort,
                    onSelected: (s) => setState(() => _ratingSort = s),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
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
                            size: 15,
                            color: AppColors.psBlueBright,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _ratingSort.label,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    itemBuilder: (_) => _RatingSort.values
                        .map(
                          (s) => PopupMenuItem(
                            value: s,
                            child: Text(s.label),
                          ),
                        )
                        .toList(),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.xs,
                  AppSpacing.md,
                  AppSpacing.xxl,
                ),
                itemCount: ratedSorted.length,
                itemBuilder: (context, index) {
                  final ug = ratedSorted[index];
                  final gotyYears = library.gotyYearsFor(ug.gameId);
                  return _RatingLedgerRow(
                    rank: index + 1,
                    ug: ug,
                    gotyYears: gotyYears,
                    onTap: () => context.push('/game/${ug.gameId}', extra: ug),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ModeTabStrip extends StatelessWidget {
  const _ModeTabStrip({
    required this.selectedIndex,
    required this.onChanged,
  });

  final int selectedIndex;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.bgSecondary,
        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _TabPill(
            label: 'Tier Table',
            selected: selectedIndex == 0,
            onTap: () => onChanged(0),
          ),
          const SizedBox(width: 4),
          _TabPill(
            label: 'By Rating',
            selected: selectedIndex == 1,
            onTap: () => onChanged(1),
          ),
        ],
      ),
    );
  }
}

class _TabPill extends StatelessWidget {
  const _TabPill({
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
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? AppColors.psBlueSubtle : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: selected ? AppColors.psBlueBright : Colors.transparent,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? AppColors.textPrimary : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _TierRow extends StatelessWidget {
  const _TierRow({
    required this.tier,
    required this.color,
    required this.games,
    required this.gotyYearsFor,
    required this.tileWidth,
    required this.tileHeight,
    required this.onAcceptGame,
    required this.onClearTier,
  });

  final TierRank tier;
  final Color color;
  final List<UserGame> games;
  final List<int> Function(String gameId) gotyYearsFor;
  final double tileWidth;
  final double tileHeight;
  final void Function(UserGame ug, int? position) onAcceptGame;
  final ValueChanged<UserGame> onClearTier;

  @override
  Widget build(BuildContext context) {
    final isGoldRank = tier.canonical == TierRank.goat;
    return DragTarget<UserGame>(
      onAcceptWithDetails: (details) => onAcceptGame(details.data, null),
      builder: (context, candidateData, _) {
        final highlighted = candidateData.isNotEmpty;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          constraints: BoxConstraints(minHeight: tileHeight + 14),
          decoration: BoxDecoration(
            color: highlighted
                ? color.withValues(alpha: 0.12)
                : AppColors.bgSecondary,
            borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
            border: Border.all(
              color: highlighted
                  ? color
                  : (isGoldRank
                      ? const Color(0xAA2F78CC)
                      : AppColors.border),
              width: highlighted ? 1.5 : 1.0,
            ),
          ),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  width: 68,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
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
                    color: isGoldRank ? null : color.withValues(alpha: 0.14),
                    borderRadius: const BorderRadius.horizontal(
                      left: Radius.circular(AppSpacing.radiusSm),
                    ),
                    border: Border(
                      right: BorderSide(
                        color: isGoldRank
                            ? const Color(0x882F78CC)
                            : AppColors.border,
                      ),
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (isGoldRank)
                        const Icon(
                          Icons.workspace_premium_rounded,
                          size: 15,
                          color: Color(0xFFBFE0FF),
                        ),
                      Text(
                        tier.displayName,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: isGoldRank
                              ? const Color(0xFFDCEEFF)
                              : color,
                          letterSpacing: 0.3,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        tier.scoreRange,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 8.5,
                          fontWeight: FontWeight.w600,
                          color: color.withValues(alpha: 0.85),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(7),
                    child: games.isEmpty
                        ? const SizedBox.shrink()
                        : Wrap(
                            spacing: 7,
                            runSpacing: 7,
                            children: [
                              for (var i = 0; i < games.length; i++)
                                DragTarget<UserGame>(
                                  onAcceptWithDetails: (details) =>
                                      onAcceptGame(details.data, i),
                                  builder: (context, slotCandidates, _) {
                                    final slotHover = slotCandidates.isNotEmpty &&
                                        slotCandidates.first?.gameId !=
                                            games[i].gameId;
                                    return AnimatedContainer(
                                      duration:
                                          const Duration(milliseconds: 140),
                                      decoration: slotHover
                                          ? const BoxDecoration(
                                              border: Border(
                                                left: BorderSide(
                                                  color: AppColors.psBlueBright,
                                                  width: 3,
                                                ),
                                              ),
                                            )
                                          : null,
                                      padding: EdgeInsets.only(
                                        left: slotHover ? 4 : 0,
                                      ),
                                      child: _TierPosterTile(
                                        ug: games[i],
                                        width: tileWidth,
                                        height: tileHeight,
                                        gotyYears: gotyYearsFor(games[i].gameId),
                                        onAssignTier: (target) =>
                                            onAcceptGame(games[i], target == tier ? i : null),
                                        onMoveLeft: i > 0
                                            ? () => onAcceptGame(games[i], i - 1)
                                            : null,
                                        onMoveRight: i < games.length - 1
                                            ? () => onAcceptGame(games[i], i + 1)
                                            : null,
                                        onClearTier: () => onClearTier(games[i]),
                                      ),
                                    );
                                  },
                                ),
                            ],
                          ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _TierPosterTile extends StatelessWidget {
  const _TierPosterTile({
    required this.ug,
    required this.width,
    required this.height,
    this.gotyYears = const [],
    this.onAssignTier,
    this.onMoveLeft,
    this.onMoveRight,
    this.onClearTier,
  });

  final UserGame ug;
  final double width;
  final double height;
  final List<int> gotyYears;
  final ValueChanged<TierRank>? onAssignTier;
  final VoidCallback? onMoveLeft;
  final VoidCallback? onMoveRight;
  final VoidCallback? onClearTier;

  void _showTileActions(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.bgSecondary,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: GameCoverImage(
                  title: ug.game.title,
                  coverUrl: ug.game.coverUrl,
                  width: 36,
                  height: 48,
                  fit: BoxFit.contain,
                  trophyBorder: ug.trophyBorderTier,
                  isGoty: gotyYears.isNotEmpty,
                  gotyYears: gotyYears,
                ),
                title: Text(ug.game.title),
                subtitle: Text(
                  '${ug.platform}'
                  '${ug.numericRating != null ? ' • ${ug.numericRating!.toStringAsFixed(1)}/10' : ''}',
                ),
                trailing: TextButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    context.push('/game/${ug.gameId}', extra: ug);
                  },
                  child: const Text('Open'),
                ),
              ),
              const Divider(),
              if (onMoveLeft != null)
                ListTile(
                  leading: const Icon(Icons.arrow_back_rounded),
                  title: const Text('Move Earlier in Tier'),
                  onTap: () {
                    Navigator.pop(ctx);
                    onMoveLeft!();
                  },
                ),
              if (onMoveRight != null)
                ListTile(
                  leading: const Icon(Icons.arrow_forward_rounded),
                  title: const Text('Move Later in Tier'),
                  onTap: () {
                    Navigator.pop(ctx);
                    onMoveRight!();
                  },
                ),
              if (onAssignTier != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final t in TierRank.displayTiers)
                        ActionChip(
                          label: Text(t.displayName),
                          onPressed: () {
                            Navigator.pop(ctx);
                            onAssignTier!(t);
                          },
                        ),
                    ],
                  ),
                ),
              if (onClearTier != null)
                ListTile(
                  leading: const Icon(Icons.remove_circle_outline_rounded),
                  title: const Text('Move to Unranked'),
                  onTap: () {
                    Navigator.pop(ctx);
                    onClearTier!();
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasGoty = gotyYears.isNotEmpty;
    final tile = Tooltip(
      message: ug.numericRating != null
          ? '${ug.game.title} (${ug.numericRating!.toStringAsFixed(1)})'
              '${hasGoty ? ' • GOTY ${gotyYears.join(', ')}' : ''}'
          : '${ug.game.title}${hasGoty ? ' • GOTY ${gotyYears.join(', ')}' : ''}',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: width,
            height: height,
            child: Stack(
              children: [
                Positioned.fill(
                  child: GameCoverImage(
                    title: ug.game.title,
                    coverUrl: ug.game.coverUrl,
                    width: width,
                    height: height,
                    fit: BoxFit.contain,
                    borderRadius: 6,
                    trophyBorder: ug.trophyBorderTier,
                    // GOTY year strip sits outside the cover frame below so it never clips or overlaps art
                    isGoty: false,
                  ),
                ),
                if (ug.numericRating != null)
                  Positioned(
                    top: 4,
                    right: 4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 4, vertical: 1.5),
                      decoration: BoxDecoration(
                        color: const Color(0xEB0E1117),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(
                          color: RatingStyle.forScore(ug.numericRating!)
                              .color
                              .withValues(alpha: 0.8),
                          width: 0.9,
                        ),
                      ),
                      child: Text(
                        ug.numericRating!.toStringAsFixed(
                          ug.numericRating! % 1 == 0 ? 0 : 1,
                        ),
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          color: RatingStyle.forScore(ug.numericRating!).color,
                          height: 1.1,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (hasGoty)
            GotyVerticalStrip(
              years: gotyYears,
              height: height,
            ),
        ],
      ),
    );

    return Draggable<UserGame>(
      data: ug,
      feedback: Material(
        color: Colors.transparent,
        child: Transform.scale(
          scale: 1.08,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(7),
              boxShadow: const [
                BoxShadow(
                  color: Color(0xAA000000),
                  blurRadius: 14,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: tile,
          ),
        ),
      ),
      childWhenDragging: Opacity(opacity: 0.25, child: tile),
      child: GestureDetector(
        onSecondaryTap: () => _showTileActions(context),
        child: InkWell(
          onTap: () => context.push('/game/${ug.gameId}', extra: ug),
          onLongPress: (onMoveLeft != null ||
                  onMoveRight != null ||
                  onClearTier != null ||
                  onAssignTier != null)
              ? () => _showTileActions(context)
              : null,
          borderRadius: BorderRadius.circular(6),
          child: tile,
        ),
      ),
    );
  }
}

class _RatingLedgerRow extends StatelessWidget {
  const _RatingLedgerRow({
    required this.rank,
    required this.ug,
    required this.onTap,
    this.gotyYears = const [],
  });

  final int rank;
  final UserGame ug;
  final List<int> gotyYears;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final eff = ug.effectiveStatus;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.border)),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 30,
              child: Text(
                '#$rank',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: rank <= 3
                      ? AppColors.psBlueBright
                      : AppColors.textMuted,
                ),
              ),
            ),
            GameCoverImage(
              title: ug.game.title,
              coverUrl: ug.game.coverUrl,
              width: 56,
              height: 76,
              fit: BoxFit.contain,
              borderRadius: 6,
              trophyBorder: ug.trophyBorderTier,
              isGoty: false,
            ),
            if (gotyYears.isNotEmpty)
              GotyVerticalStrip(
                years: gotyYears,
                height: 76,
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
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${ug.platform}'
                    '${eff != GameStatus.none && eff != GameStatus.completed ? ' • ${eff.label}' : ''}'
                    '${ug.trophyProgress > 0 ? ' • ${ug.trophyProgress}%' : ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (ug.effectiveTier != null) ...[
              TierBadge(tier: ug.effectiveTier!, compact: true),
              const SizedBox(width: 6),
            ],
            RatingBadge(
              rating: ug.numericRating!,
              compact: true,
            ),
          ],
        ),
      ),
    );
  }
}

class _PublicShareSheet extends StatefulWidget {
  const _PublicShareSheet({
    required this.userId,
    required this.displayName,
    required this.avatarUrl,
    required this.library,
  });

  final String userId;
  final String displayName;
  final String? avatarUrl;
  final LibraryState library;

  @override
  State<_PublicShareSheet> createState() => _PublicShareSheetState();
}

class _PublicShareSheetState extends State<_PublicShareSheet> {
  SharedTierListRecord? _record;
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rec = await TierShareService.fetchMyShare(widget.userId);
      if (mounted) {
        setState(() {
          _record = rec;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error =
              'Could not load sharing settings. Ensure migration 0007_public_tier_list_sharing.sql is applied in Supabase.';
          _loading = false;
        });
      }
    }
  }

  Future<void> _updateShare({
    required bool isEnabled,
    bool regenerate = false,
  }) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final updated = await TierShareService.upsertShare(
        userId: widget.userId,
        ownerDisplayName: widget.displayName,
        ownerAvatarUrl: widget.avatarUrl,
        library: widget.library,
        isEnabled: isEnabled,
        existingToken: _record?.shareToken,
        regenerateToken: regenerate,
      );
      if (mounted) {
        setState(() {
          _record = updated;
          _busy = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Failed to update share link: $e';
          _busy = false;
        });
      }
    }
  }

  Future<void> _copyLink(String url) async {
    await Clipboard.setData(ClipboardData(text: url));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Public Tier List link copied!')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEnabled = _record?.isEnabled ?? false;
    final url = (_record != null && isEnabled)
        ? TierShareService.buildPublicShareUrl(_record!.shareToken)
        : null;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.md,
          AppSpacing.md,
          AppSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.public_rounded,
                  size: 20,
                  color: AppColors.psBlueBright,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Share Public Tier List',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded, size: 20),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Only your Tier List snapshot (display name, covers, tiers, and ordering) is shared. Private profile details remain hidden.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 14),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: CircularProgressIndicator()),
              )
            else ...[
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: isEnabled,
                title: const Text('Enable Public Link'),
                subtitle: Text(
                  isEnabled
                      ? 'Anyone with the link can view your Tier List.'
                      : 'Private — only you can see your Tier List.',
                ),
                onChanged: _busy ? null : (v) => _updateShare(isEnabled: v),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppColors.error,
                  ),
                ),
              ],
              if (url != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.bgElevated,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: SelectableText(
                    url,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _busy ? null : () => _copyLink(url),
                        icon: const Icon(Icons.copy_rounded, size: 16),
                        label: const Text('Copy Link'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: _busy
                          ? null
                          : () => _updateShare(isEnabled: true),
                      icon: const Icon(Icons.sync_rounded, size: 16),
                      label: const Text('Sync'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _updateShare(
                              isEnabled: true,
                              regenerate: true,
                            ),
                    icon: const Icon(Icons.refresh_rounded, size: 15),
                    label: const Text('Regenerate Link (invalidates old URL)'),
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
