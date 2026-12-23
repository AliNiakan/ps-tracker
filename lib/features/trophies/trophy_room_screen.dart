import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/game_cover_image.dart';
import '../../core/widgets/ps_badge.dart';
import '../../core/widgets/ps_card.dart';
import '../../core/widgets/ps_empty_state.dart';
import '../../core/widgets/trophy_icon.dart';
import '../../models/game.dart';
import '../../providers/library_provider.dart';
import '../../providers/profile_provider.dart';

class TrophyRoomScreen extends ConsumerWidget {
  const TrophyRoomScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileState = ref.watch(profileProvider);
    final libraryState = ref.watch(libraryProvider);
    final psn = profileState.psnAccount;

    final platinumGames = libraryState.games
        .where((g) => g.isPlatinum)
        .toList();
    final nearCompletion = libraryState.games
        .where((g) => g.isNearCompletion)
        .toList()
      ..sort((a, b) => b.trophyProgress.compareTo(a.trophyProgress));

    final libraryPlat = libraryState.games
        .fold<int>(0, (acc, g) => acc + g.earnedPlatinum);
    final libraryGold =
        libraryState.games.fold<int>(0, (acc, g) => acc + g.earnedGold);
    final librarySilver =
        libraryState.games.fold<int>(0, (acc, g) => acc + g.earnedSilver);
    final libraryBronze =
        libraryState.games.fold<int>(0, (acc, g) => acc + g.earnedBronze);

    final totalPlat = psn?.platinumCount ?? libraryPlat;
    final totalGold = psn?.goldCount ?? libraryGold;
    final totalSilver = psn?.silverCount ?? librarySilver;
    final totalBronze = psn?.bronzeCount ?? libraryBronze;

    final avgCompletion = libraryState.games.isEmpty
        ? 0.0
        : libraryState.games.fold<int>(0, (a, g) => a + g.trophyProgress) /
            libraryState.games.length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Trophy Room'),
        actions: [
          IconButton(
            tooltip: 'PSN Sync Settings',
            onPressed: () => context.push('/psn-connect'),
            icon: const Icon(Icons.sync_rounded),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Center(
          child: ConstrainedBox(
            constraints:
                const BoxConstraints(maxWidth: AppSpacing.maxContentWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Overview banner
                PsCard(
                  borderColor: AppColors.platinum.withValues(alpha: 0.35),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const TrophySvgIcon(
                              type: TrophyType.platinum, size: 30),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  psn != null
                                      ? '${psn.onlineId} • Trophy Level ${psn.trophyLevel}'
                                      : 'Personal Trophy Overview',
                                  style: Theme.of(context).textTheme.titleLarge,
                                ),
                                Text(
                                  'Average game completion: ${avgCompletion.toStringAsFixed(1)}%',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          PsBadge(
                            label: psn == null
                                ? 'Manual Entry'
                                : (psn.isVerified
                                    ? 'PSN Verified'
                                    : 'PSN Synced'),
                            color: psn == null
                                ? AppColors.textSecondary
                                : (psn.isVerified
                                    ? AppColors.psBlueBright
                                    : AppColors.success),
                            icon: psn == null
                                ? Icons.edit_note_rounded
                                : (psn.isVerified
                                    ? Icons.verified_rounded
                                    : Icons.sync_rounded),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      TrophyCountsRow(
                        platinum: totalPlat,
                        gold: totalGold,
                        silver: totalSilver,
                        bronze: totalBronze,
                      ),
                      const SizedBox(height: 14),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: LinearProgressIndicator(
                          value: (avgCompletion / 100).clamp(0.0, 1.0),
                          minHeight: 4,
                        ),
                      ),
                      if (psn == null) ...[
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: () => context.push('/psn-connect'),
                          icon: const Icon(Icons.link_rounded, size: 18),
                          label: const Text('Connect PSN for Verified Trophy Sync'),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),

                // Featured Platinum Showcase
                Row(
                  children: [
                    Text(
                      'Profile Platinum Showcase (${libraryState.featuredTrophies.length}/6)',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                if (libraryState.featuredTrophies.isEmpty)
                  PsCard(
                    child: Text(
                      'Open any Platinumed game in your library and tap "Feature Platinum on Profile" to display up to 6 prized Platinums here and on your public profile.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  )
                else
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: libraryState.featuredTrophies
                        .map(
                          (ft) => SizedBox(
                            width: 170,
                            child: PsCard(
                              borderColor:
                                  AppColors.platinum.withValues(alpha: 0.4),
                              padding: const EdgeInsets.all(10),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  GameCoverImage(
                                    title: ft.gameTitle,
                                    coverUrl: ft.gameCoverUrl,
                                    width: double.infinity,
                                    height: 110,
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      const TrophySvgIcon(
                                          type: TrophyType.platinum, size: 16),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          ft.gameTitle,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleMedium,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                const SizedBox(height: AppSpacing.lg),

                // Platinum Collection
                Text(
                  'Platinum Collection (${platinumGames.length})',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: AppSpacing.sm),
                if (platinumGames.isEmpty)
                  PsEmptyState(
                    icon: Icons.emoji_events_outlined,
                    title: 'No Platinum games recorded yet',
                    message:
                        'Mark completed Platinum games in your library or sync your PSN account.',
                    actionLabel: 'Open Library',
                    onAction: () => context.go('/library'),
                  )
                else
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: platinumGames.length,
                    gridDelegate:
                        const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 200,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      childAspectRatio: 0.72,
                    ),
                    itemBuilder: (context, index) {
                      final ug = platinumGames[index];
                      return InkWell(
                        onTap: () =>
                            context.push('/game/${ug.gameId}', extra: ug),
                        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: GameCoverImage(
                                title: ug.game.title,
                                coverUrl: ug.game.coverUrl,
                                width: double.infinity,
                                borderRadius: AppSpacing.radiusMd,
                                isPlatinum: true,
                                isGoty: libraryState.gotyYearFor(ug.gameId) !=
                                    null,
                                gotyYear: libraryState.gotyYearFor(ug.gameId),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              ug.game.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            const SizedBox(height: 3),
                            Row(
                              children: [
                                const TrophySvgIcon(
                                    type: TrophyType.platinum, size: 14),
                                const SizedBox(width: 4),
                                Text(
                                  ug.platform,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                                const Spacer(),
                                if (ug.isPsnVerified)
                                  const Icon(Icons.verified_rounded,
                                      size: 13, color: AppColors.psBlueBright),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),

                // Near completion
                if (nearCompletion.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    'Near Completion (${nearCompletion.length})',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  for (final ug in nearCompletion) ...[
                    PsCard(
                      onTap: () =>
                          context.push('/game/${ug.gameId}', extra: ug),
                      child: Row(
                        children: [
                          GameCoverImage(
                            title: ug.game.title,
                            coverUrl: ug.game.coverUrl,
                            width: 44,
                            height: 58,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(ug.game.title,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium),
                                const SizedBox(height: 6),
                                LinearProgressIndicator(
                                  value: ug.trophyProgress / 100,
                                  minHeight: 6,
                                  backgroundColor: AppColors.bgElevated,
                                  color: AppColors.psBlueBright,
                                  borderRadius: BorderRadius.circular(3),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            '${ug.trophyProgress}%',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppColors.platinum,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
