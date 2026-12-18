import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/game_cover_image.dart';
import '../../core/widgets/ps_badge.dart';
import '../../core/widgets/ps_card.dart';
import '../../core/widgets/ps_empty_state.dart';
import '../../core/widgets/rating_display.dart';
import '../../models/user_game.dart';
import '../../providers/library_provider.dart';

class TierListScreen extends ConsumerStatefulWidget {
  const TierListScreen({super.key});

  @override
  ConsumerState<TierListScreen> createState() => _TierListScreenState();
}

class _TierListScreenState extends ConsumerState<TierListScreen> {
  int _tabIndex = 0;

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
    final library = ref.watch(libraryProvider);
    final unranked =
        library.games.where((g) => g.effectiveTier == null).toList();
    final rankedCount = TierRank.values
        .fold<int>(0, (acc, t) => acc + library.gamesForTier(t).length);
    final ratedSorted = library.games
        .where((g) => g.numericRating != null)
        .toList()
      ..sort((a, b) => b.numericRating!.compareTo(a.numericRating!));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tier Table & Rankings'),
        actions: [
          IconButton(
            tooltip: 'Refresh rankings',
            onPressed: library.isLoading
                ? null
                : () => ref.read(libraryProvider.notifier).load(),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(52),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              0,
              AppSpacing.md,
              AppSpacing.sm,
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 0, label: Text('Tier Table')),
                  ButtonSegment(value: 1, label: Text('By Rating')),
                ],
                selected: {_tabIndex},
                onSelectionChanged: (s) => setState(() => _tabIndex = s.first),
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
                        'Add games to your library or sync your PSN account, then rate or drag games into GOAT through D.',
                    actionLabel: 'Go to Library',
                    onAction: () => context.go('/library'),
                  ),
                )
              : _tabIndex == 0
                  ? RefreshIndicator(
                      onRefresh: () =>
                          ref.read(libraryProvider.notifier).load(),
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
                                if (rankedCount == 0) ...[
                                  const PsEmptyState(
                                    icon: Icons.emoji_events_outlined,
                                    title: 'No ranked games yet',
                                    message:
                                        'Drag any game from Unranked Library Games below into a tier, tap Quick Rank, or rate a game 1–10.',
                                  ),
                                  const SizedBox(height: AppSpacing.md),
                                ] else ...[
                                  PsCard(
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            '$rankedCount ranked • ${unranked.length} unranked. Drag games between rows (10 = GOAT • 9–9.5 = S • 7.5–8.5 = A • 5.5–7 = B • 3.5–5 = C • 1–3 = D).',
                                            style: const TextStyle(
                                              fontSize: 12.5,
                                              color: AppColors.textSecondary,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: AppSpacing.md),
                                ],
                                for (final tier in TierRank.values) ...[
                                  _TierRow(
                                    tier: tier,
                                    color: _tierColor(tier),
                                    games: library.gamesForTier(tier),
                                    onAcceptGame: (ug) => ref
                                        .read(libraryProvider.notifier)
                                        .assignTier(
                                          userGame: ug,
                                          targetTier: tier,
                                        ),
                                    onAssignTier: (ug, target) => ref
                                        .read(libraryProvider.notifier)
                                        .assignTier(
                                          userGame: ug,
                                          targetTier: target,
                                        ),
                                    onClearTier: (ug) => ref
                                        .read(libraryProvider.notifier)
                                        .clearTier(ug),
                                  ),
                                  const SizedBox(height: AppSpacing.sm),
                                ],
                                const SizedBox(height: AppSpacing.lg),
                                DragTarget<UserGame>(
                                  onAcceptWithDetails: (details) => ref
                                      .read(libraryProvider.notifier)
                                      .clearTier(details.data),
                                  builder: (context, candidateData, _) {
                                    final hovering = candidateData.isNotEmpty;
                                    return Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: hovering
                                            ? AppColors.bgElevated
                                            : AppColors.bgSecondary,
                                        borderRadius: BorderRadius.circular(
                                            AppSpacing.radiusMd),
                                        border: Border.all(
                                          color: hovering
                                              ? AppColors.psBlueBright
                                              : AppColors.border,
                                        ),
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Unranked Library Games (${unranked.length})',
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleLarge,
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            unranked.isEmpty
                                                ? 'All games in your library are ranked. Drag a game here to unrank it.'
                                                : 'Drag a game into any tier above, or tap its menu to assign a tier.',
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall,
                                          ),
                                          if (unranked.isNotEmpty) ...[
                                            const SizedBox(height: AppSpacing.sm),
                                            Wrap(
                                              spacing: 10,
                                              runSpacing: 10,
                                              children: unranked
                                                  .map((ug) =>
                                                      _DraggableGameChip(
                                                        ug: ug,
                                                        onAssignTier: (target) =>
                                                            ref
                                                                .read(libraryProvider
                                                                    .notifier)
                                                                .assignTier(
                                                                  userGame: ug,
                                                                  targetTier:
                                                                      target,
                                                                ),
                                                      ))
                                                  .toList(),
                                            ),
                                          ],
                                        ],
                                      ),
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    )
                  : ratedSorted.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: PsEmptyState(
                        icon: Icons.star_outline_rounded,
                        title: 'No rated games yet',
                        message:
                            'Open any game in your Library and rate it 1–10 to rank your collection.',
                        actionLabel: 'Open Library',
                        onAction: () => context.go('/library'),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      itemCount: ratedSorted.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final ug = ratedSorted[index];
                        return Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 820),
                            child: PsCard(
                              onTap: () => context.push(
                                '/game/${ug.gameId}',
                                extra: ug,
                              ),
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 34,
                                    child: Text(
                                      '#${index + 1}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                  ),
                                  GameCoverImage(
                                    title: ug.game.title,
                                    coverUrl: ug.game.coverUrl,
                                    width: 42,
                                    height: 56,
                                    isPlatinum: ug.isPlatinum,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          ug.game.title,
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleMedium,
                                        ),
                                        Text(
                                          '${ug.platform} • ${ug.effectiveStatus.label}',
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall,
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (ug.effectiveTier != null) ...[
                                    TierBadge(
                                      tier: ug.effectiveTier!,
                                      compact: true,
                                    ),
                                    const SizedBox(width: 8),
                                  ],
                                  RatingBadge(
                                    rating: ug.numericRating!,
                                    showLabel: true,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
    );
  }
}

class _TierRow extends StatelessWidget {
  const _TierRow({
    required this.tier,
    required this.color,
    required this.games,
    required this.onAcceptGame,
    required this.onAssignTier,
    required this.onClearTier,
  });

  final TierRank tier;
  final Color color;
  final List<UserGame> games;
  final ValueChanged<UserGame> onAcceptGame;
  final void Function(UserGame ug, TierRank tier) onAssignTier;
  final ValueChanged<UserGame> onClearTier;

  @override
  Widget build(BuildContext context) {
    final isGoat = tier == TierRank.goat;
    return DragTarget<UserGame>(
      onAcceptWithDetails: (details) => onAcceptGame(details.data),
      builder: (context, candidateData, _) {
        final highlighted = candidateData.isNotEmpty;
        return Container(
          constraints: const BoxConstraints(minHeight: 92),
          decoration: BoxDecoration(
            color: highlighted
                ? color.withValues(alpha: 0.14)
                : AppColors.bgSecondary,
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            border: Border.all(
              color: highlighted
                  ? color
                  : (isGoat ? color.withValues(alpha: 0.5) : AppColors.border),
              width: highlighted ? 1.6 : 1,
            ),
          ),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  width: 84,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: isGoat ? 0.24 : 0.16),
                    borderRadius: const BorderRadius.horizontal(
                      left: Radius.circular(AppSpacing.radiusMd),
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (isGoat)
                        Icon(Icons.workspace_premium_rounded,
                            size: 18, color: color),
                      Text(
                        tier.value,
                        style: TextStyle(
                          fontSize: isGoat ? 17 : 22,
                          fontWeight: FontWeight.w800,
                          color: color,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        tier.scoreRange,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: color.withValues(alpha: 0.85),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: games.isEmpty
                        ? const Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              'Drop games here or rate to auto-rank',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: AppColors.textMuted,
                              ),
                            ),
                          )
                        : Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: games
                                .map((ug) => _DraggableGameChip(
                                      ug: ug,
                                      onAssignTier: (target) =>
                                          onAssignTier(ug, target),
                                      onClearTier: () => onClearTier(ug),
                                    ))
                                .toList(),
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

class _DraggableGameChip extends StatelessWidget {
  const _DraggableGameChip({
    required this.ug,
    this.onAssignTier,
    this.onClearTier,
  });

  final UserGame ug;
  final ValueChanged<TierRank>? onAssignTier;
  final VoidCallback? onClearTier;

  @override
  Widget build(BuildContext context) {
    final card = Container(
      width: 192,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: AppColors.bgElevated,
        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
        border: Border.all(
          color: ug.isPlatinum
              ? AppColors.platinum.withValues(alpha: 0.65)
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
              crossAxisAlignment: CrossAxisAlignment.start,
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
                  RatingBadge(rating: ug.numericRating!, compact: true),
                ],
              ],
            ),
          ),
          if (onAssignTier != null || onClearTier != null)
            PopupMenuButton<String>(
              tooltip: 'Move tier',
              padding: EdgeInsets.zero,
              child: const Padding(
                padding: EdgeInsets.all(3),
                child: Icon(
                  Icons.more_vert_rounded,
                  size: 16,
                  color: AppColors.textMuted,
                ),
              ),
              onSelected: (value) {
                if (value == 'unrank') {
                  onClearTier?.call();
                  return;
                }
                final parsed = TierRank.fromString(value);
                if (parsed != null) onAssignTier?.call(parsed);
              },
              itemBuilder: (_) => [
                for (final t in TierRank.values)
                  PopupMenuItem<String>(
                    value: t.value,
                    child: Text('Move to ${t.label}'),
                  ),
                if (onClearTier != null)
                  const PopupMenuItem<String>(
                    value: 'unrank',
                    child: Text('Move to Unranked'),
                  ),
              ],
            ),
        ],
      ),
    );

    return Draggable<UserGame>(
      data: ug,
      feedback: Material(
        color: Colors.transparent,
        child: Opacity(opacity: 0.9, child: card),
      ),
      childWhenDragging: Opacity(opacity: 0.35, child: card),
      child: InkWell(
        onTap: () => context.push('/game/${ug.gameId}', extra: ug),
        child: card,
      ),
    );
  }
}
