import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/date_formatters.dart';
import '../../core/widgets/game_cover_image.dart';
import '../../core/widgets/ps_badge.dart';
import '../../core/widgets/ps_card.dart';
import '../../core/widgets/ps_empty_state.dart';
import '../../core/widgets/ps_skeleton.dart';
import '../../core/widgets/trophy_icon.dart';
import '../../models/user_game.dart';
import '../../providers/library_provider.dart';
import '../../providers/profile_provider.dart';
import '../../providers/social_provider.dart';
import '../auth/auth_controller.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final profileState = ref.watch(profileProvider);
    final libraryState = ref.watch(libraryProvider);
    final socialState = ref.watch(socialProvider);

    final profile = profileState.profile;
    final psn = profileState.psnAccount;
    final recentlyPlayed = [...libraryState.games]..sort((a, b) {
        final da = a.lastPlayedAt ?? a.updatedAt ?? DateTime(1990);
        final db = b.lastPlayedAt ?? b.updatedAt ?? DateTime(1990);
        return db.compareTo(da);
      });
    final currentlyPlaying = recentlyPlayed
        .where((g) =>
            g.status == GameStatus.playing || g.status == GameStatus.replaying)
        .toList();
    final homeShowcaseGames =
        currentlyPlaying.isNotEmpty ? currentlyPlaying : recentlyPlayed.take(10).toList();
    final activeGoals =
        libraryState.goals.where((g) => !g.isCompleted).take(3).toList();
    final nearCompletion =
        libraryState.games.where((g) => g.isNearCompletion).take(4).toList();

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Welcome back, ${psn?.onlineId ?? profile?.displayName ?? 'Player'}',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            Text(
              auth.isLocalPreview
                  ? 'Local Device Mode • Not synced to cloud'
                  : (psn != null
                      ? 'PSN: ${psn.onlineId} • Synced ${DateFormatters.relativeTime(psn.lastSyncedAt)}'
                      : 'Track Your Games. Celebrate Your Journey.'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Notifications',
            onPressed: () => context.push('/notifications'),
            icon: socialState.unreadNotificationCount > 0
                ? Badge.count(
                    count: socialState.unreadNotificationCount,
                    child: const Icon(Icons.notifications_outlined),
                  )
                : const Icon(Icons.notifications_outlined),
          ),
          IconButton(
            tooltip: 'Gaming Wrapped',
            onPressed: () => context.push('/wrapped'),
            icon: const Icon(Icons.auto_awesome_outlined),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await Future.wait([
            ref.read(profileProvider.notifier).load(),
            ref.read(libraryProvider.notifier).load(),
          ]);
        },
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: AppSpacing.maxContentWidth),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (profileState.errorMessage != null ||
                      libraryState.errorMessage != null) ...[
                    PsCard(
                      borderColor: AppColors.warning.withValues(alpha: 0.5),
                      child: Text(
                        profileState.errorMessage ??
                            libraryState.errorMessage!,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.warning,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  // Overview Metrics & PSN Status
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final isWide = constraints.maxWidth >= 720;
                      return GridView.count(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        crossAxisCount: isWide ? 4 : 2,
                        mainAxisSpacing: AppSpacing.sm,
                        crossAxisSpacing: AppSpacing.sm,
                        childAspectRatio: isWide ? 2.2 : 1.75,
                        children: [
                          _StatTile(
                            label: 'Library Games',
                            value: '${libraryState.games.length}',
                            icon: Icons.collections_bookmark_rounded,
                            color: AppColors.psBlueBright,
                            onTap: () => context.go('/library'),
                          ),
                          _StatTile(
                            label: 'Completed',
                            value: '${libraryState.completedCount}',
                            icon: Icons.check_circle_outline_rounded,
                            color: AppColors.success,
                            onTap: () => context.go('/library'),
                          ),
                          _StatTile(
                            label: 'Platinums',
                            value: psn != null
                                ? '${psn.platinumCount}'
                                : '${libraryState.platinumGameCount}',
                            icon: Icons.emoji_events_rounded,
                            color: AppColors.platinum,
                            onTap: () => context.push('/trophy-room'),
                          ),
                          _StatTile(
                            label: 'Avg Rating',
                            value: libraryState.averageRating != null
                                ? libraryState.averageRating!.toStringAsFixed(1)
                                : '—',
                            icon: Icons.star_rounded,
                            color: AppColors.gold,
                            onTap: () => context.push('/tier-list'),
                          ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: AppSpacing.lg),

                  // Quick Navigation Strip
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _QuickChip(
                          label: 'Trophy Room',
                          icon: Icons.emoji_events_outlined,
                          onTap: () => context.push('/trophy-room'),
                        ),
                        const SizedBox(width: 8),
                        _QuickChip(
                          label: 'Tier List',
                          icon: Icons.view_list_rounded,
                          onTap: () => context.push('/tier-list'),
                        ),
                        const SizedBox(width: 8),
                        _QuickChip(
                          label: "Can't Wait For",
                          icon: Icons.upcoming_outlined,
                          onTap: () => context.push('/cant-wait-for'),
                        ),
                        const SizedBox(width: 8),
                        _QuickChip(
                          label: 'Want to Play',
                          icon: Icons.bookmark_border_rounded,
                          onTap: () => context.push('/want-to-play'),
                        ),
                        const SizedBox(width: 8),
                        _QuickChip(
                          label: 'Replay List',
                          icon: Icons.replay_rounded,
                          onTap: () => context.push('/replay-list'),
                        ),
                        const SizedBox(width: 8),
                        _QuickChip(
                          label: 'GOTY',
                          icon: Icons.workspace_premium_outlined,
                          onTap: () => context.push('/goty'),
                        ),
                        const SizedBox(width: 8),
                        _QuickChip(
                          label: 'Goals',
                          icon: Icons.flag_outlined,
                          onTap: () => context.push('/goals'),
                        ),
                        const SizedBox(width: 8),
                        _QuickChip(
                          label: 'Journal',
                          icon: Icons.menu_book_outlined,
                          onTap: () => context.push('/journal'),
                        ),
                        const SizedBox(width: 8),
                        _QuickChip(
                          label: 'Compare Ratings',
                          icon: Icons.compare_arrows_rounded,
                          onTap: () => context.push('/compare-reviews'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),

                  // PSN Banner if not connected
                  if (psn == null) ...[
                    PsCard(
                      borderColor: AppColors.psBlue.withValues(alpha: 0.45),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: AppColors.psBlueSubtle,
                              borderRadius:
                                  BorderRadius.circular(AppSpacing.radiusSm),
                            ),
                            child: const Icon(
                              Icons.link_rounded,
                              color: AppColors.psBlueBright,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Connect PlayStation Network',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                SizedBox(height: 2),
                                Text(
                                  'Sync your trophy level, earned trophies, and played titles securely without sharing your password.',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          OutlinedButton(
                            onPressed: () => context.push('/psn-connect'),
                            child: const Text('Connect'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                  ] else ...[
                    PsCard(
                      onTap: () => context.push('/trophy-room'),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              PsBadge(
                                label: 'Level ${psn.trophyLevel}',
                                color: AppColors.psBlueBright,
                                icon: Icons.shield_outlined,
                              ),
                              const SizedBox(width: 8),
                              VerificationSourceBadge(
                                isPsnVerified: psn.isVerified,
                                compact: true,
                              ),
                              const Spacer(),
                              Text(
                                '${psn.trophyProgress}% to next level',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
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
                  ],

                  // Currently Playing / Recently Played
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        currentlyPlaying.isNotEmpty
                            ? 'Currently Playing'
                            : 'Recently Played',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      TextButton(
                        onPressed: () => context.go('/library'),
                        child: const Text('View Library'),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  if (libraryState.isLoading && libraryState.games.isEmpty)
                    const PsGridSkeleton(itemCount: 4)
                  else if (homeShowcaseGames.isEmpty)
                    PsEmptyState(
                      icon: Icons.sports_esports_outlined,
                      title: 'No active games yet',
                      message:
                          'Add a game from Discover or your Library and set its status to Playing.',
                      actionLabel: 'Browse Discover',
                      onAction: () => context.go('/discover'),
                    )
                  else
                    SizedBox(
                      height: 244,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: homeShowcaseGames.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 12),
                        itemBuilder: (context, index) {
                          final ug = homeShowcaseGames[index];
                          return SizedBox(
                            width: 148,
                            child: PsCard(
                              padding: const EdgeInsets.all(8),
                              onTap: () => context.push(
                                '/game/${ug.gameId}',
                                extra: ug,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: GameCoverImage(
                                      title: ug.game.title,
                                      coverUrl: ug.game.coverUrl,
                                      width: double.infinity,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    ug.game.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context).textTheme.titleMedium,
                                  ),
                                  const SizedBox(height: 4),
                                  Row(
                                    children: [
                                      Text(
                                        ug.platform,
                                        style: Theme.of(context).textTheme.bodySmall,
                                      ),
                                      const Spacer(),
                                      if (ug.trophyProgress > 0)
                                        Text(
                                          '${ug.trophyProgress}%',
                                          style: const TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w600,
                                            color: AppColors.psBlueBright,
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),

                  if (nearCompletion.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.lg),
                    Text(
                      'Near Completion (75%+)',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    for (final ug in nearCompletion) ...[
                      PsCard(
                        onTap: () => context.push('/game/${ug.gameId}', extra: ug),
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
                                  Text(
                                    ug.game.title,
                                    style: Theme.of(context).textTheme.titleMedium,
                                  ),
                                  const SizedBox(height: 6),
                                  LinearProgressIndicator(
                                    value: ug.trophyProgress / 100,
                                    backgroundColor: AppColors.bgElevated,
                                    color: AppColors.psBlueBright,
                                    minHeight: 6,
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

                  if (activeGoals.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.lg),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Active Gaming Goals',
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        TextButton(
                          onPressed: () => context.push('/goals'),
                          child: const Text('Manage'),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    for (final goal in activeGoals) ...[
                      PsCard(
                        onTap: () => context.push('/goals'),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    goal.title,
                                    style: Theme.of(context).textTheme.titleMedium,
                                  ),
                                ),
                                Text(
                                  '${goal.currentValue}/${goal.targetValue}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            LinearProgressIndicator(
                              value: goal.progressRatio,
                              backgroundColor: AppColors.bgElevated,
                              color: AppColors.violet,
                              minHeight: 6,
                              borderRadius: BorderRadius.circular(3),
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
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    this.onTap,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return PsCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          ),
          Text(
            value,
            style: Theme.of(context).textTheme.headlineMedium,
          ),
        ],
      ),
    );
  }
}

class _QuickChip extends StatelessWidget {
  const _QuickChip({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ActionChip(
      avatar: Icon(icon, size: 16, color: AppColors.psBlueBright),
      label: Text(label),
      onPressed: onTap,
    );
  }
}
