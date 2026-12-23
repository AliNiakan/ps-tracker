import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/game_cover_image.dart';
import '../../core/widgets/ps_avatar.dart';
import '../../core/widgets/ps_badge.dart';
import '../../core/widgets/ps_card.dart';
import '../../core/widgets/ps_empty_state.dart';
import '../../core/widgets/ps_skeleton.dart';
import '../../core/widgets/rating_display.dart';
import '../../models/compatibility.dart';
import '../../models/profile.dart';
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
  Future<TasteCompatibilityResult>? _compatFuture;
  String? _selectedFriendId;
  bool _onlyDisagreements = false;
  int _tabIndex = 0; // 0 = Community, 1 = Compatibility

  @override
  void initState() {
    super.initState();
    _loadCommunity();
    final friends = ref.read(socialProvider).friends;
    if (friends.isNotEmpty) {
      _selectedFriendId = friends.first.id;
      _loadCompatibility(friends.first.id);
    }
  }

  void _loadCommunity() {
    final games = ref.read(libraryProvider).games;
    _future = ref.read(socialProvider.notifier).fetchRatingComparisons(games);
  }

  void _loadCompatibility(String friendId) {
    final games = ref.read(libraryProvider).games;
    _compatFuture = ref.read(socialProvider.notifier).fetchFriendCompatibility(
          friendId: friendId,
          myLibrary: games,
        );
  }

  @override
  Widget build(BuildContext context) {
    final friends = ref.watch(socialProvider.select((s) => s.friends));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Compare & Compatibility'),
        actions: [
          if (_tabIndex == 0) ...[
            FilterChip(
              label: const Text('Hot Takes (≥1.5)'),
              selected: _onlyDisagreements,
              onSelected: (v) => setState(() => _onlyDisagreements = v),
            ),
            const SizedBox(width: 12),
          ],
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
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _CompareTabPill(
                    label: 'Community',
                    selected: _tabIndex == 0,
                    onTap: () => setState(() => _tabIndex = 0),
                  ),
                  const SizedBox(width: 8),
                  _CompareTabPill(
                    label: 'Compatibility',
                    selected: _tabIndex == 1,
                    onTap: () {
                      setState(() {
                        _tabIndex = 1;
                        if (_selectedFriendId == null && friends.isNotEmpty) {
                          _selectedFriendId = friends.first.id;
                          _loadCompatibility(friends.first.id);
                        }
                      });
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      body: _tabIndex == 0
          ? _buildCommunityBody()
          : _buildCompatibilityBody(friends),
    );
  }

  Widget _buildCommunityBody() {
    return FutureBuilder<List<RatingComparisonEntry>>(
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
              message: '${snap.error}',
              onRetry: () => setState(_loadCommunity),
            ),
          );
        }

        var entries = snap.data ?? const [];
        if (_onlyDisagreements) {
          entries = entries.where((e) => e.isSignificantDisagreement).toList();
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
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                RatingBadge(
                                  rating: entry.myRating,
                                  compact: true,
                                ),
                                PsBadge(
                                  label: entry.hasSufficientCommunitySample
                                      ? 'Community: ${entry.communityAverage!.toStringAsFixed(1)} (${entry.communityCount})'
                                      : 'Community: Insufficient (${entry.communityCount}/3)',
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
    );
  }

  Widget _buildCompatibilityBody(List<UserProfile> friends) {
    if (friends.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(AppSpacing.md),
        child: PsEmptyState(
          icon: Icons.people_outline_rounded,
          title: 'No App Friends yet',
          message:
              'Taste compatibility compares rated games with App Friends (not PSN friends). Add a friend in Social first.',
        ),
      );
    }

    final selectedId =
        friends.any((f) => f.id == _selectedFriendId)
            ? _selectedFriendId!
            : friends.first.id;
    final activeFriend = friends.firstWhere((f) => f.id == selectedId);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final f in friends) ...[
                      ChoiceChip(
                        avatar: PsAvatar(
                          displayName: f.psnOnlineId ?? f.displayName,
                          imageUrl: f.avatarUrl,
                          radius: 12,
                        ),
                        label: Text(f.psnOnlineId ?? f.displayName),
                        selected: f.id == selectedId,
                        onSelected: (_) {
                          setState(() {
                            _selectedFriendId = f.id;
                            _loadCompatibility(f.id);
                          });
                        },
                      ),
                      const SizedBox(width: 8),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              FutureBuilder<TasteCompatibilityResult>(
                future: _compatFuture,
                builder: (context, snap) {
                  if (snap.connectionState == ConnectionState.waiting) {
                    return const Padding(
                      padding: EdgeInsets.all(AppSpacing.md),
                      child: PsGridSkeleton(itemCount: 2),
                    );
                  }
                  if (snap.hasError) {
                    return PsErrorState(
                      message: '${snap.error}',
                      onRetry: () => setState(
                        () => _loadCompatibility(selectedId),
                      ),
                    );
                  }
                  final result = snap.data;
                  if (result == null) return const SizedBox.shrink();

                  if (!result.allowed) {
                    return PsEmptyState(
                      icon: Icons.lock_outline_rounded,
                      title: 'Compatibility Unavailable',
                      message: result.blockedReason ??
                          'Privacy settings prevent comparing with this friend.',
                    );
                  }

                  if (!result.hasEnoughGames) {
                    return PsEmptyState(
                      icon: Icons.compare_arrows_rounded,
                      title: 'Need more shared rated games',
                      message:
                          'Rate at least ${TasteCompatibilityResult.minimumSharedGames} games in common with ${activeFriend.psnOnlineId ?? activeFriend.displayName} (currently ${result.sharedCount}/${TasteCompatibilityResult.minimumSharedGames}).',
                    );
                  }

                  final score = result.score!;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        decoration: BoxDecoration(
                          color: AppColors.bgSecondary,
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusMd),
                          border: Border.all(color: AppColors.borderStrong),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'TASTE COMPATIBILITY',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelMedium
                                        ?.copyWith(letterSpacing: 0.9),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    activeFriend.psnOnlineId ??
                                        activeFriend.displayName,
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineSmall,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${result.sharedCount} shared rated games',
                                    style:
                                        Theme.of(context).textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            Column(
                              children: [
                                Text(
                                  '${score.round()}%',
                                  style: const TextStyle(
                                    fontSize: 32,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.psBlueBright,
                                  ),
                                ),
                                Text(
                                  score >= 80
                                      ? 'Close Match'
                                      : (score >= 60
                                          ? 'Similar Taste'
                                          : 'Different Vibes'),
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Text(
                        'BIGGEST DISAGREEMENTS',
                        style: Theme.of(context).textTheme.labelMedium?.copyWith(
                              letterSpacing: 0.9,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      const SizedBox(height: 8),
                      for (final g in result.biggestDisagreements)
                        Container(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: const BoxDecoration(
                            border: Border(
                              bottom: BorderSide(color: AppColors.border),
                            ),
                          ),
                          child: Row(
                            children: [
                              GameCoverImage(
                                title: g.title,
                                coverUrl: g.coverUrl,
                                width: 42,
                                height: 56,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      g.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall,
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      'You ${g.myRating.toStringAsFixed(1)}  ·  Friend ${g.friendRating.toStringAsFixed(1)}',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                'Δ ${g.absDiff.toStringAsFixed(1)}',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: g.absDiff >= 2.0
                                      ? AppColors.warning
                                      : AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (result.recommendations.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.lg),
                        Text(
                          "TOP-RATED GAMES YOU HAVEN'T PLAYED",
                          style: Theme.of(context)
                              .textTheme
                              .labelMedium
                              ?.copyWith(
                                letterSpacing: 0.9,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                        const SizedBox(height: 8),
                        for (final rec in result.recommendations)
                          Container(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            decoration: const BoxDecoration(
                              border: Border(
                                bottom: BorderSide(color: AppColors.border),
                              ),
                            ),
                            child: Row(
                              children: [
                                GameCoverImage(
                                  title: rec.title,
                                  coverUrl: rec.coverUrl,
                                  width: 42,
                                  height: 56,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    rec.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style:
                                        Theme.of(context).textTheme.titleSmall,
                                  ),
                                ),
                                RatingBadge(
                                  rating: rec.friendRating,
                                  compact: true,
                                ),
                              ],
                            ),
                          ),
                      ],
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompareTabPill extends StatelessWidget {
  const _CompareTabPill({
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
      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? AppColors.psBlueSubtle : AppColors.bgSecondary,
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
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
