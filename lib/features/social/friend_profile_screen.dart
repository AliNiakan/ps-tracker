import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/game_cover_image.dart';
import '../../core/widgets/ps_badge.dart';
import '../../core/widgets/ps_card.dart';
import '../../core/widgets/ps_empty_state.dart';
import '../../core/widgets/trophy_icon.dart';
import '../../providers/library_provider.dart';
import '../../providers/social_provider.dart';

class FriendProfileScreen extends ConsumerStatefulWidget {
  const FriendProfileScreen({super.key, required this.userId});
  final String userId;

  @override
  ConsumerState<FriendProfileScreen> createState() =>
      _FriendProfileScreenState();
}

class _FriendProfileScreenState extends ConsumerState<FriendProfileScreen> {
  Future<FriendProfileBundle>? _future;

  @override
  void initState() {
    super.initState();
    _future = ref
        .read(socialProvider.notifier)
        .fetchUserProfileBundle(widget.userId);
  }

  @override
  Widget build(BuildContext context) {
    final myLibrary = ref.watch(libraryProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Player Profile')),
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
                onRetry: () => setState(() {
                  _future = ref
                      .read(socialProvider.notifier)
                      .fetchUserProfileBundle(widget.userId);
                }),
              ),
            );
          }

          final bundle = snap.data!;
          final prof = bundle.profile;
          final psn = bundle.psnAccount;
          final myPlats = myLibrary.platinumGameCount;
          final theirPlats = psn?.platinumCount ??
              bundle.games.where((g) => g.earnedPlatinum > 0).length;

          return SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 880),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PsCard(
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 30,
                            backgroundColor: AppColors.psBlueSubtle,
                            child: Text(
                              prof.displayName[0].toUpperCase(),
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w700,
                                color: AppColors.psBlueBright,
                              ),
                            ),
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
                                Text(
                                  '@${prof.username}'
                                  '${prof.psnOnlineId != null ? ' • PSN: ${prof.psnOnlineId}' : ''}',
                                  style:
                                      Theme.of(context).textTheme.bodySmall,
                                ),
                                if (prof.bio.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Text(prof.bio),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    // Head-to-head comparison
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
                                  label: 'Platinums',
                                  yours: '$myPlats',
                                  theirs: '$theirPlats',
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (psn != null) ...[
                      const SizedBox(height: AppSpacing.md),
                      PsCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'PSN Trophy Level ${psn.trophyLevel}',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 10),
                            TrophyCountsRow(
                              platinum: psn.platinumCount,
                              gold: psn.goldCount,
                              silver: psn.silverCount,
                              bronze: psn.bronzeCount,
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (bundle.latestGoty != null) ...[
                      const SizedBox(height: AppSpacing.md),
                      PsCard(
                        borderColor: AppColors.gold.withValues(alpha: 0.4),
                        child: Row(
                          children: [
                            GameCoverImage(
                              title: bundle.latestGoty!.game.title,
                              coverUrl: bundle.latestGoty!.game.coverUrl,
                              width: 48,
                              height: 64,
                            ),
                            const SizedBox(width: 12),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                PsBadge(
                                  label: '${bundle.latestGoty!.year} GOTY',
                                  color: AppColors.gold,
                                  compact: true,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  bundle.latestGoty!.game.title,
                                  style:
                                      Theme.of(context).textTheme.titleMedium,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.lg),
                    Text(
                      'Visible Collection (${bundle.games.length})',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    for (final g in bundle.games.take(12)) ...[
                      PsCard(
                        child: Row(
                          children: [
                            GameCoverImage(
                              title: g.game.title,
                              coverUrl: g.game.coverUrl,
                              width: 40,
                              height: 54,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(g.game.title,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium),
                                  Text('${g.platform} • ${g.status.label}',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall),
                                ],
                              ),
                            ),
                            if (g.numericRating != null)
                              PsBadge(
                                label:
                                    '${g.numericRating!.toStringAsFixed(1)}/10',
                                color: AppColors.gold,
                                compact: true,
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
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
          'You: $yours  •  Player: $theirs',
          style: Theme.of(context).textTheme.titleMedium,
        ),
      ],
    );
  }
}
