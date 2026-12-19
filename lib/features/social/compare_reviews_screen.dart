import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/game_cover_image.dart';
import '../../core/widgets/ps_badge.dart';
import '../../core/widgets/ps_card.dart';
import '../../core/widgets/ps_empty_state.dart';
import '../../models/review.dart';
import '../../providers/library_provider.dart';
import '../../providers/social_provider.dart';

class CompareReviewsScreen extends ConsumerStatefulWidget {
  const CompareReviewsScreen({super.key});

  @override
  ConsumerState<CompareReviewsScreen> createState() =>
      _CompareReviewsScreenState();
}

class _CompareReviewsScreenState extends ConsumerState<CompareReviewsScreen> {
  Future<List<RatingComparisonEntry>>? _future;
  bool _onlyDisagreements = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final games = ref.read(libraryProvider).games;
    _future = ref.read(socialProvider.notifier).fetchRatingComparisons(games);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Compare Ratings & Reviews'),
        actions: [
          FilterChip(
            label: const Text('Hot Takes (≥1.5 diff)'),
            selected: _onlyDisagreements,
            onSelected: (v) => setState(() => _onlyDisagreements = v),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: FutureBuilder<List<RatingComparisonEntry>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: PsErrorState(
                message: '${snap.error}',
                onRetry: () => setState(_load),
              ),
            );
          }

          var entries = snap.data ?? const [];
          if (_onlyDisagreements) {
            entries =
                entries.where((e) => e.isSignificantDisagreement).toList();
          }

          if (entries.isEmpty) {
            return Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: PsEmptyState(
                icon: Icons.compare_arrows_rounded,
                title: 'No rating comparisons yet',
                message: _onlyDisagreements
                    ? 'None of your ratings diverge by 1.5+ points from friends or community averages yet.'
                    : 'Rate games in your library (1.0–10.0) to compare against friends and verified community samples (requires ≥3 community ratings).',
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.all(AppSpacing.md),
            itemCount: entries.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final entry = entries[index];
              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 820),
                  child: PsCard(
                    borderColor: entry.isSignificantDisagreement
                        ? AppColors.warning.withValues(alpha: 0.55)
                        : null,
                    child: Row(
                      children: [
                        GameCoverImage(
                          title: entry.game.title,
                          coverUrl: entry.game.coverUrl,
                          width: 48,
                          height: 64,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                entry.game.title,
                                style:
                                    Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  PsBadge(
                                    label:
                                        'You: ${entry.myRating.toStringAsFixed(1)}',
                                    color: AppColors.gold,
                                    compact: true,
                                  ),
                                  PsBadge(
                                    label: entry.hasSufficientCommunitySample
                                        ? 'Community: ${entry.communityAverage!.toStringAsFixed(1)} (${entry.communityCount} ratings)'
                                        : 'Community: Insufficient sample (${entry.communityCount}/3)',
                                    color: entry.hasSufficientCommunitySample
                                        ? AppColors.psBlueBright
                                        : AppColors.textMuted,
                                    compact: true,
                                  ),
                                  if (entry.friendsAverage != null)
                                    PsBadge(
                                      label:
                                          'Friends: ${entry.friendsAverage!.toStringAsFixed(1)} (${entry.friendsCount})',
                                      color: AppColors.psBlueBright,
                                      compact: true,
                                    ),
                                  if (entry.isSignificantDisagreement)
                                    const PsBadge(
                                      label: 'Notable Divergence',
                                      color: AppColors.warning,
                                      compact: true,
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
