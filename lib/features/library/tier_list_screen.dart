import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/game_cover_image.dart';
import '../../core/widgets/ps_badge.dart';
import '../../core/widgets/ps_card.dart';
import '../../core/widgets/ps_empty_state.dart';
import '../../models/user_game.dart';
import '../../providers/library_provider.dart';

class TierListScreen extends ConsumerStatefulWidget {
  const TierListScreen({super.key});

  @override
  ConsumerState<TierListScreen> createState() => _TierListScreenState();
}

class _TierListScreenState extends ConsumerState<TierListScreen> {
  int _tabIndex = 0;

  Color _tierColor(TierRank tier) => switch (tier) {
        TierRank.s => AppColors.tierS,
        TierRank.a => AppColors.tierA,
        TierRank.b => AppColors.tierB,
        TierRank.c => AppColors.tierC,
        TierRank.d => AppColors.tierD,
      };

  @override
  Widget build(BuildContext context) {
    final library = ref.watch(libraryProvider);
    final unranked = library.games.where((g) => g.tier == null).toList();
    final ratedSorted = library.games
        .where((g) => g.numericRating != null)
        .toList()
      ..sort((a, b) => b.numericRating!.compareTo(a.numericRating!));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tier List & Rankings'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 0, label: Text('Tier Board')),
                ButtonSegment(value: 1, label: Text('By Rating')),
              ],
              selected: {_tabIndex},
              onSelectionChanged: (s) => setState(() => _tabIndex = s.first),
            ),
          ),
        ],
      ),
      body: library.games.isEmpty
          ? Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: PsEmptyState(
                icon: Icons.view_list_rounded,
                title: 'No games to rank yet',
                message:
                    'Add games to your library first, then drag them into S through D tiers.',
                actionLabel: 'Go to Library',
                onAction: () => context.go('/library'),
              ),
            )
          : _tabIndex == 0
              ? SingleChildScrollView(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: AppSpacing.maxContentWidth,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Drag and drop games between S, A, B, C, and D tiers.',
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          for (final tier in TierRank.values) ...[
                            _TierRow(
                              tier: tier,
                              color: _tierColor(tier),
                              games: library.gamesForTier(tier),
                              onAcceptGame: (ug) => ref
                                  .read(libraryProvider.notifier)
                                  .assignTier(userGame: ug, targetTier: tier),
                            ),
                            const SizedBox(height: AppSpacing.sm),
                          ],
                          const SizedBox(height: AppSpacing.lg),
                          Text(
                            'Unranked Library Games (${unranked.length})',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: unranked
                                .map((ug) => _DraggableGameChip(ug: ug))
                                .toList(),
                          ),
                        ],
                      ),
                    ),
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
                          onTap: () =>
                              context.push('/game/${ug.gameId}', extra: ug),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 32,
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
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      ug.game.title,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                    ),
                                    Text(
                                      '${ug.platform} • ${ug.status.label}',
                                      style:
                                          Theme.of(context).textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              if (ug.tier != null) ...[
                                TierBadge(tier: ug.tier!, compact: true),
                                const SizedBox(width: 8),
                              ],
                              PsBadge(
                                label:
                                    '${ug.numericRating!.toStringAsFixed(1)}/10',
                                color: AppColors.gold,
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
  });

  final TierRank tier;
  final Color color;
  final List<UserGame> games;
  final ValueChanged<UserGame> onAcceptGame;

  @override
  Widget build(BuildContext context) {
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
              color: highlighted ? color : AppColors.border,
              width: highlighted ? 1.6 : 1,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: 64,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.18),
                  borderRadius: const BorderRadius.horizontal(
                    left: Radius.circular(AppSpacing.radiusMd),
                  ),
                ),
                child: Text(
                  tier.value,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: games.isEmpty
                      ? const Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'Drop games here',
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
                              .map((ug) => _DraggableGameChip(ug: ug))
                              .toList(),
                        ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _DraggableGameChip extends StatelessWidget {
  const _DraggableGameChip({required this.ug});
  final UserGame ug;

  @override
  Widget build(BuildContext context) {
    final card = Container(
      width: 150,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: AppColors.bgElevated,
        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
        border: Border.all(color: AppColors.borderStrong),
      ),
      child: Row(
        children: [
          GameCoverImage(
            title: ug.game.title,
            coverUrl: ug.game.coverUrl,
            width: 34,
            height: 46,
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
                if (ug.numericRating != null)
                  Text(
                    ug.numericRating!.toStringAsFixed(1),
                    style: const TextStyle(
                      fontSize: 10.5,
                      color: AppColors.gold,
                    ),
                  ),
              ],
            ),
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
