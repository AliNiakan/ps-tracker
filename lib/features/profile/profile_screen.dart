import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/game_cover_image.dart';
import '../../core/widgets/ps_badge.dart';
import '../../core/widgets/ps_card.dart';
import '../../core/widgets/trophy_icon.dart';
import '../../models/game.dart';
import '../../models/user_game.dart';
import '../../providers/library_provider.dart';
import '../../providers/profile_provider.dart';
import '../auth/auth_controller.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final profileState = ref.watch(profileProvider);
    final libraryState = ref.watch(libraryProvider);

    final profile = profileState.profile;
    final psn = profileState.psnAccount;
    final privacy = profileState.privacy;
    final latestGoty =
        libraryState.gotyList.isEmpty ? null : libraryState.gotyList.first;

    final tierCounts = {
      for (final t in TierRank.values)
        t: libraryState.games.where((g) => g.tier == t).length,
    };

    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile'),
        actions: [
          IconButton(
            tooltip: 'Edit Profile',
            onPressed: () => context.push('/edit-profile'),
            icon: const Icon(Icons.edit_outlined),
          ),
          IconButton(
            tooltip: 'Privacy Settings',
            onPressed: () => context.push('/privacy-settings'),
            icon: const Icon(Icons.lock_outline_rounded),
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
                // Profile Header Banner
                PsCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        height: 110,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: AppColors.psBlueSubtle,
                          image: profile?.coverUrl != null &&
                                  profile!.coverUrl!.isNotEmpty
                              ? DecorationImage(
                                  image: NetworkImage(profile.coverUrl!),
                                  fit: BoxFit.cover,
                                )
                              : null,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                CircleAvatar(
                                  radius: 30,
                                  backgroundColor: AppColors.bgElevated,
                                  backgroundImage: profile?.avatarUrl != null &&
                                          profile!.avatarUrl!.isNotEmpty
                                      ? NetworkImage(profile.avatarUrl!)
                                      : null,
                                  child: (profile?.avatarUrl == null ||
                                          profile!.avatarUrl!.isEmpty)
                                      ? Text(
                                          (profile?.displayName ?? 'P')[0]
                                              .toUpperCase(),
                                          style: const TextStyle(
                                            fontSize: 22,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.psBlueBright,
                                          ),
                                        )
                                      : null,
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              profile?.displayName ??
                                                  'PS Player',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .headlineSmall,
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          PsBadge(
                                            label: (privacy?.isProfilePublic ??
                                                    true)
                                                ? 'Public Profile'
                                                : 'Private Profile',
                                            color: (privacy?.isProfilePublic ??
                                                    true)
                                                ? AppColors.success
                                                : AppColors.warning,
                                            compact: true,
                                          ),
                                        ],
                                      ),
                                      Text(
                                        '@${profile?.username ?? 'player'}'
                                        '${(psn?.onlineId ?? profile?.psnOnlineId) != null ? ' • PSN: ${psn?.onlineId ?? profile?.psnOnlineId}' : ''}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            if (profile?.bio.isNotEmpty ?? false) ...[
                              const SizedBox(height: 10),
                              Text(profile!.bio),
                            ],
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                if (profile?.favoriteGenre != null)
                                  PsBadge(
                                    label: 'Genre: ${profile!.favoriteGenre}',
                                    color: AppColors.violet,
                                    compact: true,
                                  ),
                                if (profile?.favoriteGameTitle != null)
                                  PsBadge(
                                    label:
                                        'Favorite: ${profile!.favoriteGameTitle}',
                                    color: AppColors.psBlueBright,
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
                const SizedBox(height: AppSpacing.md),

                // Stats & Tier Distribution
                PsCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Gaming Statistics',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 16,
                        runSpacing: 10,
                        children: [
                          _MiniMetric(
                            label: 'Total Games',
                            value: '${libraryState.games.length}',
                          ),
                          _MiniMetric(
                            label: 'Completed',
                            value: '${libraryState.completedCount}',
                          ),
                          _MiniMetric(
                            label: 'Platinumed',
                            value: '${libraryState.platinumGameCount}',
                          ),
                          _MiniMetric(
                            label: 'Avg Rating',
                            value: libraryState.averageRating != null
                                ? libraryState.averageRating!.toStringAsFixed(1)
                                : '—',
                          ),
                          _MiniMetric(
                            label: 'Reviews',
                            value: '${libraryState.reviews.length}',
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'Tier Distribution',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: TierRank.values
                            .map((t) => PsBadge(
                                  label: '${t.value}: ${tierCounts[t]}',
                                  color: AppColors.textSecondary,
                                  compact: true,
                                ))
                            .toList(),
                      ),
                    ],
                  ),
                ),

                if (latestGoty != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  PsCard(
                    borderColor: AppColors.gold.withValues(alpha: 0.45),
                    onTap: () => context.push('/goty'),
                    child: Row(
                      children: [
                        GameCoverImage(
                          title: latestGoty.game.title,
                          coverUrl: latestGoty.game.coverUrl,
                          width: 48,
                          height: 64,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              PsBadge(
                                label: '${latestGoty.year} Game of the Year',
                                color: AppColors.gold,
                                compact: true,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                latestGoty.game.title,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                if (libraryState.featuredTrophies.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.md),
                  PsCard(
                    onTap: () => context.push('/trophy-room'),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Featured Platinum Trophies',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          children: libraryState.featuredTrophies
                              .map((ft) => Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const TrophySvgIcon(
                                          type: TrophyType.platinum, size: 16),
                                      const SizedBox(width: 6),
                                      Text(ft.gameTitle),
                                    ],
                                  ))
                              .toList(),
                        ),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: AppSpacing.md),

                // Settings & Tools Menu
                PsCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      _MenuTile(
                        icon: Icons.link_rounded,
                        title: 'PlayStation Network Integration',
                        subtitle: psn != null
                            ? 'Connected as ${psn.onlineId}'
                            : 'Connect NPSSO & sync trophies',
                        onTap: () => context.push('/psn-connect'),
                      ),
                      const Divider(),
                      _MenuTile(
                        icon: Icons.emoji_events_outlined,
                        title: 'Trophy Room',
                        subtitle: 'Platinum showcase & completion overview',
                        onTap: () => context.push('/trophy-room'),
                      ),
                      const Divider(),
                      _MenuTile(
                        icon: Icons.auto_awesome_outlined,
                        title: 'Gaming Wrapped',
                        subtitle: 'Yearly visual recap & PNG export',
                        onTap: () => context.push('/wrapped'),
                      ),
                      const Divider(),
                      _MenuTile(
                        icon: Icons.lock_outline_rounded,
                        title: 'Profile Privacy & Visibility',
                        subtitle: 'Row-level privacy controls per section',
                        onTap: () => context.push('/privacy-settings'),
                      ),
                      const Divider(),
                      _MenuTile(
                        icon: Icons.backup_outlined,
                        title: 'Backup & Restore (JSON)',
                        subtitle: 'Export library or import validated backup',
                        onTap: () => context.push('/backup-restore'),
                      ),
                      const Divider(),
                      _MenuTile(
                        icon: Icons.logout_rounded,
                        title: auth.isLocalPreview
                            ? 'Exit Local Device Mode'
                            : 'Sign Out',
                        subtitle: auth.email ?? '',
                        onTap: () =>
                            ref.read(authControllerProvider.notifier).signOut(),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniMetric extends StatelessWidget {
  const _MiniMetric({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 110,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 2),
          Text(value, style: Theme.of(context).textTheme.titleLarge),
        ],
      ),
    );
  }
}

class _MenuTile extends StatelessWidget {
  const _MenuTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, color: AppColors.psBlueBright),
      title: Text(title),
      subtitle: subtitle.isNotEmpty ? Text(subtitle) : null,
      trailing: const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
      onTap: onTap,
    );
  }
}
