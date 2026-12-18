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
    final displayId = psn?.onlineId ?? profile?.displayName ?? 'Player';

    final recentlyPlayed = [...libraryState.games]..sort((a, b) {
        final da = a.lastPlayedAt ?? a.updatedAt ?? DateTime(1990);
        final db = b.lastPlayedAt ?? b.updatedAt ?? DateTime(1990);
        return db.compareTo(da);
      });
    final currentlyPlaying = recentlyPlayed
        .where((g) =>
            g.status == GameStatus.playing || g.status == GameStatus.replaying)
        .toList();
    final homeShowcaseGames = currentlyPlaying.isNotEmpty
        ? currentlyPlaying
        : recentlyPlayed.take(10).toList();

    final activeGoals =
        libraryState.goals.where((g) => !g.isCompleted).take(3).toList();
    final nearCompletion =
        libraryState.games.where((g) => g.isNearCompletion).take(4).toList();

    final platDisplay =
        psn != null ? psn.platinumCount : libraryState.platinumGameCount;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: AppSpacing.md,
        title: Row(
          children: [
            PsAvatar(
              displayName: displayId,
              imageUrl: (profile?.avatarUrl?.isNotEmpty ?? false)
                  ? profile!.avatarUrl
                  : psn?.avatarUrl,
              radius: 18,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    displayId,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  Text(
                    auth.isLocalPreview
                        ? 'Local Device Mode'
                        : (psn != null
                            ? 'Synced ${DateFormatters.relativeTime(psn.lastSyncedAt)}'
                            : 'PlayStation Companion'),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Gaming Wrapped',
            onPressed: () => context.push('/wrapped'),
            icon: const Icon(Icons.auto_awesome_outlined),
          ),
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
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.xs,
            AppSpacing.md,
            AppSpacing.xl,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints:
                  const BoxConstraints(maxWidth: AppSpacing.maxContentWidth),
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

                  // Unified Player & Trophy Hero Card
                  PsCard(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    borderColor: AppColors.borderStrong,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (psn != null) ...[
                          Row(
                            children: [
                              PsBadge(
                                label: 'Level ${psn.trophyLevel}',
                                color: AppColors.psBlueBright,
                                icon: Icons.shield_outlined,
                              ),
                              const SizedBox(width: 8),
                              PsBadge(
                                label: psn.isVerified
                                    ? 'PSN Verified'
                                    : 'PSN Synced',
                                color: psn.isVerified
                                    ? AppColors.psBlueBright
                                    : AppColors.success,
                                icon: psn.isVerified
                                    ? Icons.verified_rounded
                                    : Icons.sync_rounded,
                                compact: true,
                              ),
                              const Spacer(),
                              Text(
                                '${psn.trophyProgress}% to Lv.${psn.trophyLevel + 1}',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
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
                          const Divider(height: 22),
                        ] else ...[
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(9),
                                decoration: BoxDecoration(
                                  color: AppColors.psBlueSubtle,
                                  borderRadius: BorderRadius.circular(
                                      AppSpacing.radiusSm),
                                ),
                                child: const Icon(
                                  Icons.link_rounded,
                                  color: AppColors.psBlueBright,
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 12),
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
                                      'Import your trophy level, games, and avatar in 1 step.',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              ElevatedButton(
                                onPressed: () => context.push('/psn-connect'),
                                child: const Text('Connect'),
                              ),
                            ],
                          ),
                          const Divider(height: 22),
                        ],
                        Row(
                          children: [
                            Expanded(
                              child: _CompactMetric(
                                label: 'Library Games',
                                value: '${libraryState.games.length}',
                                onTap: () => context.go('/library'),
                              ),
                            ),
                            _MetricDivider(),
                            Expanded(
                              child: _CompactMetric(
                                label: 'Completed',
                                value: '${libraryState.completedCount}',
                                onTap: () => context.go('/library'),
                              ),
                            ),
                            _MetricDivider(),
                            Expanded(
                              child: _CompactMetric(
                                label: 'Platinums',
                                value: '$platDisplay',
                                valueColor: AppColors.platinum,
                                onTap: () => context.push('/trophy-room'),
                              ),
                            ),
                            _MetricDivider(),
                            Expanded(
                              child: _CompactMetric(
                                label: 'Avg Rating',
                                value: libraryState.averageRating != null
                                    ? libraryState.averageRating!
                                        .toStringAsFixed(1)
                                    : '—',
                                valueColor: AppColors.gold,
                                onTap: () => context.push('/tier-list'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),

                  // Recently Played / Currently Playing Posters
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
                        child: const Text('See All'),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  if (libraryState.isLoading && libraryState.games.isEmpty)
                    const PsGridSkeleton(itemCount: 4)
                  else if (homeShowcaseGames.isEmpty)
                    PsEmptyState(
                      icon: Icons.sports_esports_outlined,
                      title: 'No games in your library yet',
                      message:
                          'Browse Discover, add a game manually, or link your PSN Online ID to import your collection.',
                      actionLabel: 'Browse Discover',
                      onAction: () => context.go('/discover'),
                    )
                  else
                    SizedBox(
                      height: 252,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: homeShowcaseGames.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 12),
                        itemBuilder: (context, index) {
                          final ug = homeShowcaseGames[index];
                          return SizedBox(
                            width: 150,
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
                                    child: Stack(
                                      children: [
                                        Positioned.fill(
                                          child: GameCoverImage(
                                            title: ug.game.title,
                                            coverUrl: ug.game.coverUrl,
                                            width: double.infinity,
                                          ),
                                        ),
                                        Positioned(
                                          top: 6,
                                          left: 6,
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: AppColors.bgPrimary
                                                  .withValues(alpha: 0.85),
                                              borderRadius:
                                                  BorderRadius.circular(4),
                                            ),
                                            child: Text(
                                              ug.platform,
                                              style: const TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.w700,
                                                color: AppColors.textPrimary,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    ug.game.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style:
                                        Theme.of(context).textTheme.titleMedium,
                                  ),
                                  const SizedBox(height: 4),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: ClipRRect(
                                          borderRadius:
                                              BorderRadius.circular(2),
                                          child: LinearProgressIndicator(
                                            value: ug.trophyProgress / 100,
                                            minHeight: 4,
                                            backgroundColor:
                                                AppColors.bgElevated,
                                            color: ug.trophyProgress == 100
                                                ? AppColors.platinum
                                                : AppColors.psBlueBright,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        '${ug.trophyProgress}%',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.textSecondary,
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

                  const SizedBox(height: AppSpacing.lg),

                  // Structured Hubs & Collections Grid (replaces old clipped chip bar)
                  Text(
                    'Collections & Hubs',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final cols = constraints.maxWidth >= 780 ? 4 : 2;
                      final ratio = constraints.maxWidth >= 780 ? 2.45 : 2.15;
                      return GridView.count(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        crossAxisCount: cols,
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                        childAspectRatio: ratio,
                        children: [
                          _HubTile(
                            icon: Icons.emoji_events_rounded,
                            color: AppColors.platinum,
                            title: 'Trophy Room',
                            subtitle: '$platDisplay Platinums',
                            onTap: () => context.push('/trophy-room'),
                          ),
                          _HubTile(
                            icon: Icons.view_list_rounded,
                            color: AppColors.psBlueBright,
                            title: 'Tier List',
                            subtitle: 'Rank S through D',
                            onTap: () => context.push('/tier-list'),
                          ),
                          _HubTile(
                            icon: Icons.upcoming_rounded,
                            color: AppColors.violet,
                            title: "Can't Wait For",
                            subtitle:
                                '${libraryState.anticipated.length} anticipated',
                            onTap: () => context.push('/cant-wait-for'),
                          ),
                          _HubTile(
                            icon: Icons.bookmark_rounded,
                            color: AppColors.info,
                            title: 'Want to Play',
                            subtitle:
                                '${libraryState.wantToPlay.length} queued',
                            onTap: () => context.push('/want-to-play'),
                          ),
                          _HubTile(
                            icon: Icons.flag_rounded,
                            color: AppColors.success,
                            title: 'Gaming Goals',
                            subtitle: '${activeGoals.length} active',
                            onTap: () => context.push('/goals'),
                          ),
                          _HubTile(
                            icon: Icons.menu_book_rounded,
                            color: AppColors.gold,
                            title: 'Journal',
                            subtitle: '${libraryState.journal.length} entries',
                            onTap: () => context.push('/journal'),
                          ),
                          _HubTile(
                            icon: Icons.replay_rounded,
                            color: AppColors.textSecondary,
                            title: 'Replay List',
                            subtitle:
                                '${libraryState.replayList.length} games',
                            onTap: () => context.push('/replay-list'),
                          ),
                          _HubTile(
                            icon: Icons.compare_arrows_rounded,
                            color: AppColors.warning,
                            title: 'Compare & GOTY',
                            subtitle: 'Ratings & awards',
                            onTap: () => context.push('/compare-reviews'),
                          ),
                        ],
                      );
                    },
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
                                  Text(
                                    ug.game.title,
                                    style:
                                        Theme.of(context).textTheme.titleMedium,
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
                                    style:
                                        Theme.of(context).textTheme.titleMedium,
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

class _CompactMetric extends StatelessWidget {
  const _CompactMetric({
    required this.label,
    required this.value,
    this.valueColor,
    this.onTap,
  });

  final String label;
  final String value;
  final Color? valueColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
        child: Column(
          children: [
            Text(
              value,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: valueColor ?? AppColors.textPrimary,
                  ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricDivider extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 28,
      color: AppColors.border,
    );
  }
}

class _HubTile extends StatelessWidget {
  const _HubTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PsCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 17, color: color),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
