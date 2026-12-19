import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/game_cover_image.dart';
import '../../core/widgets/platinum_rank.dart';
import '../../core/widgets/ps_avatar.dart';
import '../../core/widgets/ps_badge.dart';
import '../../core/widgets/ps_card.dart';
import '../../core/widgets/rating_display.dart';
import '../../core/widgets/trophy_icon.dart';
import '../../models/game.dart';
import '../../models/user_game.dart';
import '../../providers/library_provider.dart';
import '../../providers/profile_provider.dart';
import '../auth/auth_controller.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  Color _tierColor(TierRank tier) => switch (tier.canonical) {
        TierRank.goat => AppColors.platinumHighlight,
        TierRank.s => AppColors.gold,
        TierRank.a => AppColors.rankSilver,
        TierRank.b => AppColors.rankBronze,
        _ => AppColors.rankCopper,
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final profileState = ref.watch(profileProvider);
    final libraryState = ref.watch(libraryProvider);

    final profile = profileState.profile;
    final psn = profileState.psnAccount;
    final privacy = profileState.privacy;
    final displayName =
        psn?.onlineId ?? profile?.displayName ?? 'PS Player';
    final avatarUrl = (profile?.avatarUrl?.isNotEmpty ?? false)
        ? profile!.avatarUrl
        : psn?.avatarUrl;
    final coverUrl = profile?.coverUrl;

    final platinumGames =
        libraryState.games.where((g) => g.isPlatinum).toList();
    final topRatedGames = libraryState.games
        .where((g) => g.numericRating != null)
        .toList()
      ..sort((a, b) => b.numericRating!.compareTo(a.numericRating!));
    final latestGoty =
        libraryState.gotyList.isEmpty ? null : libraryState.gotyList.first;
    final platDisplay =
        psn != null ? psn.platinumCount : libraryState.platinumGameCount;
    final platRank = PlatinumRank.fromCount(platDisplay);

    final tierCounts = {
      for (final t in TierRank.displayTiers)
        t: libraryState.games
            .where((g) => g.effectiveTier?.canonical == t)
            .length,
    };
    final totalRanked = tierCounts.values.fold<int>(0, (a, b) => a + b);
    final recentGames = [...libraryState.games]..sort((a, b) {
        final da = a.lastPlayedAt ?? a.updatedAt ?? DateTime(1990);
        final db = b.lastPlayedAt ?? b.updatedAt ?? DateTime(1990);
        return db.compareTo(da);
      });
    final lastPlayedGame = recentGames.isNotEmpty ? recentGames.first : null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('My Profile'),
        actions: [
          IconButton(
            tooltip: 'Edit Profile',
            onPressed: () => context.push('/edit-profile'),
            icon: const Icon(Icons.edit_outlined, size: 20),
          ),
          IconButton(
            tooltip: 'Privacy Settings',
            onPressed: () => context.push('/privacy-settings'),
            icon: const Icon(Icons.lock_outline_rounded, size: 20),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.xs,
          AppSpacing.md,
          AppSpacing.xxl,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints:
                const BoxConstraints(maxWidth: AppSpacing.maxContentWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Editorial Hero Cover & Identity Header
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  child: Container(
                    decoration: BoxDecoration(
                      color: AppColors.bgSecondary,
                      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                      border: Border.all(color: AppColors.borderStrong),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          height: 132,
                          width: double.infinity,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              if (coverUrl != null && coverUrl.isNotEmpty)
                                CachedNetworkImage(
                                  imageUrl: GameCoverImage.resolveImageUrl(
                                        coverUrl,
                                      ) ??
                                      coverUrl,
                                  fit: BoxFit.cover,
                                  memCacheWidth: 1200,
                                  placeholder: (_, __) =>
                                      const _DefaultProfileBackdrop(),
                                  errorWidget: (_, __, ___) =>
                                      const _DefaultProfileBackdrop(),
                                )
                              else
                                const _DefaultProfileBackdrop(),
                              const DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      Color(0x220C0D10),
                                      Color(0xEE14161A),
                                    ],
                                  ),
                                ),
                              ),
                              Positioned(
                                right: 12,
                                top: 12,
                                child: PsBadge(
                                  label: (privacy?.isProfilePublic ?? true)
                                      ? 'Public'
                                      : 'Private',
                                  color: (privacy?.isProfilePublic ?? true)
                                      ? AppColors.success
                                      : AppColors.warning,
                                  compact: true,
                                  overlay: true,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(
                            AppSpacing.md,
                            0,
                            AppSpacing.md,
                            AppSpacing.md,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Transform.translate(
                                offset: const Offset(0, -28),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(3),
                                      decoration: const BoxDecoration(
                                        color: AppColors.bgSecondary,
                                        shape: BoxShape.circle,
                                      ),
                                      child: PsAvatar(
                                        displayName: displayName,
                                        imageUrl: avatarUrl,
                                        radius: 34,
                                      ),
                                    ),
                                    const Spacer(),
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 8,
                                        ),
                                      ),
                                      onPressed: () =>
                                          context.push('/edit-profile'),
                                      icon: const Icon(Icons.edit_outlined,
                                          size: 15),
                                      label: const Text('Edit Profile'),
                                    ),
                                  ],
                                ),
                              ),
                              Transform.translate(
                                offset: const Offset(0, -14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      displayName,
                                      style: Theme.of(context)
                                          .textTheme
                                          .headlineMedium,
                                    ),
                                    const SizedBox(height: 3),
                                    Wrap(
                                      spacing: 10,
                                      runSpacing: 4,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        if (psn != null)
                                          Text(
                                            'PSN Lv.${psn.trophyLevel}',
                                            style: const TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w600,
                                              color: AppColors.psBlueBright,
                                            ),
                                          ),
                                        PlatinumRankBadge(
                                          platinumCount: platDisplay,
                                          compact: true,
                                        ),
                                        if (auth.isLocalPreview)
                                          Text(
                                            'Local Device Mode',
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall,
                                          ),
                                      ],
                                    ),
                                    if (profile?.bio.isNotEmpty ?? false) ...[
                                      const SizedBox(height: 8),
                                      Text(
                                        profile!.bio,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodyMedium,
                                      ),
                                    ],
                                    if ((profile?.favoriteGenre?.isNotEmpty ??
                                            false) ||
                                        (profile?.favoriteGameTitle
                                                ?.isNotEmpty ??
                                            false)) ...[
                                      const SizedBox(height: 10),
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 6,
                                        children: [
                                          if (profile?.favoriteGenre
                                                  ?.isNotEmpty ??
                                              false)
                                            PsBadge(
                                              label: profile!.favoriteGenre!,
                                              color: AppColors.psBlueBright,
                                              compact: true,
                                            ),
                                          if (profile?.favoriteGameTitle
                                                  ?.isNotEmpty ??
                                              false)
                                            PsBadge(
                                              label:
                                                  'Fav: ${profile!.favoriteGameTitle}',
                                              color: AppColors.gold,
                                              compact: true,
                                            ),
                                        ],
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: AppSpacing.lg),

                // 2. Typographic Gaming Stats Ledger
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  decoration: const BoxDecoration(
                    border: Border(
                      top: BorderSide(color: AppColors.border),
                      bottom: BorderSide(color: AppColors.border),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: _ProfileLedgerCell(
                          value: '${libraryState.games.length}',
                          label: 'Library',
                          onTap: () => context.go('/library'),
                        ),
                      ),
                      Container(
                          width: 1, height: 28, color: AppColors.border),
                      Expanded(
                        child: _ProfileLedgerCell(
                          value: '$platDisplay',
                          label: 'Platinums',
                          valueColor: AppColors.platinum,
                          onTap: () => context.push('/trophy-room'),
                        ),
                      ),
                      Container(
                          width: 1, height: 28, color: AppColors.border),
                      Expanded(
                        child: _ProfileLedgerCell(
                          value: platRank == PlatinumRank.unranked
                              ? '—'
                              : platRank.label,
                          label: 'Rank',
                          valueColor: platRank.color,
                          onTap: () => context.push('/trophy-room'),
                        ),
                      ),
                      Container(
                          width: 1, height: 28, color: AppColors.border),
                      Expanded(
                        child: _ProfileLedgerCell(
                          value: libraryState.averageRating != null
                              ? libraryState.averageRating!.toStringAsFixed(1)
                              : '—',
                          label: 'Avg Score',
                          valueColor: libraryState.averageRating != null
                              ? AppColors.gold
                              : AppColors.textMuted,
                          onTap: () => context.push('/tier-list'),
                        ),
                      ),
                    ],
                  ),
                ),

                // 3. Trophy Progress Summary (if PSN connected)
                if (psn != null) ...[
                  const SizedBox(height: AppSpacing.lg),
                  _ProfileSectionHeader(
                    title: 'Trophy Overview',
                    actionLabel: 'Trophy Room',
                    onAction: () => context.push('/trophy-room'),
                  ),
                  const SizedBox(height: 8),
                  TrophyCountsRow(
                    platinum: psn.platinumCount,
                    gold: psn.goldCount,
                    silver: psn.silverCount,
                    bronze: psn.bronzeCount,
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(2),
                          child: LinearProgressIndicator(
                            value: psn.trophyProgress / 100,
                            minHeight: 4,
                            backgroundColor: AppColors.bgElevated,
                            color: AppColors.psBlueBright,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        '${psn.trophyProgress}% to Lv.${psn.trophyLevel + 1}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ],

                // 4. Platinum Collection Showcase with Achievement Rank Frame
                if (platinumGames.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.xl),
                  _ProfileSectionHeader(
                    title: 'Platinum Collection (${platinumGames.length})',
                    actionLabel: 'View all',
                    onAction: () => context.push('/trophy-room'),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  PlatinumCollectionFrame(
                    platinumCount: platDisplay,
                    child: SizedBox(
                      height: 184,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: platinumGames.take(12).length,
                        separatorBuilder: (_, __) => const SizedBox(width: 12),
                        itemBuilder: (context, idx) {
                          final ug = platinumGames[idx];
                          return _ProfilePosterCard(
                            ug: ug,
                            gotyYears: libraryState.gotyYearsFor(ug.gameId),
                          );
                        },
                      ),
                    ),
                  ),
                ],

                // 4b. Last Played Spotlight (never displays library count as Playing)
                if (lastPlayedGame != null) ...[
                  const SizedBox(height: AppSpacing.xl),
                  PsCard(
                    onTap: () => context.push(
                      '/game/${lastPlayedGame.gameId}',
                      extra: lastPlayedGame,
                    ),
                    child: Row(
                      children: [
                        GameCoverImage(
                          title: lastPlayedGame.game.title,
                          coverUrl: lastPlayedGame.game.coverUrl,
                          width: 58,
                          height: 78,
                          trophyBorder: lastPlayedGame.trophyBorderTier,
                          gotyYears:
                              libraryState.gotyYearsFor(lastPlayedGame.gameId),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'LAST PLAYED',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 1.0,
                                  color: AppColors.textMuted,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                lastPlayedGame.game.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: 6),
                              GameMetaIconsRow(
                                platform: lastPlayedGame.platform,
                                isPlatinum: lastPlayedGame.isPlatinum,
                                playtimeMinutes: lastPlayedGame.playtimeMinutes,
                                lastPlayedAt: lastPlayedGame.lastPlayedAt,
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: AppColors.textMuted,
                        ),
                      ],
                    ),
                  ),
                ],

                // 5. Highest Rated Games Showcase
                if (topRatedGames.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.xl),
                  _ProfileSectionHeader(
                    title: 'Top Rated',
                    actionLabel: 'By Rating',
                    onAction: () => context.push('/tier-list'),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  SizedBox(
                    height: 184,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: topRatedGames.take(10).length,
                      separatorBuilder: (_, __) => const SizedBox(width: 12),
                      itemBuilder: (context, idx) {
                        final ug = topRatedGames[idx];
                        return _ProfilePosterCard(
                          ug: ug,
                          gotyYears: libraryState.gotyYearsFor(ug.gameId),
                        );
                      },
                    ),
                  ),
                ],

                // 6. Tier List Preview Bar
                if (totalRanked > 0) ...[
                  const SizedBox(height: AppSpacing.xl),
                  _ProfileSectionHeader(
                    title: 'Tier Distribution',
                    actionLabel: 'Open Tier List',
                    onAction: () => context.push('/tier-list'),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  InkWell(
                    onTap: () => context.push('/tier-list'),
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    child: Container(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      decoration: BoxDecoration(
                        color: AppColors.bgSecondary,
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusMd),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: SizedBox(
                              height: 10,
                              child: Row(
                                children: [
                                  for (final t in TierRank.displayTiers)
                                    if ((tierCounts[t] ?? 0) > 0)
                                      Expanded(
                                        flex: tierCounts[t]!,
                                        child: ColoredBox(
                                          color: _tierColor(t),
                                        ),
                                      ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 12,
                            runSpacing: 6,
                            children: [
                              for (final t in TierRank.displayTiers)
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 8,
                                      height: 8,
                                      decoration: BoxDecoration(
                                        color: _tierColor(t),
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      '${t.displayName}: ${tierCounts[t]}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],

                // 7. Personal GOTY Highlight
                if (latestGoty != null) ...[
                  const SizedBox(height: AppSpacing.xl),
                  _ProfileSectionHeader(
                    title: 'Personal Game of the Year',
                    actionLabel: 'All Years',
                    onAction: () => context.push('/goty'),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  PsCard(
                    borderColor:
                        const Color(0xFF28B5A1).withValues(alpha: 0.5),
                    onTap: () => context.push('/goty'),
                    child: Row(
                      children: [
                        GameCoverImage(
                          title: latestGoty.game.title,
                          coverUrl: latestGoty.game.coverUrl,
                          width: 54,
                          height: 74,
                          fit: BoxFit.contain,
                          isGoty: true,
                          gotyYear: latestGoty.year,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              PsBadge(
                                label: '${latestGoty.year} Personal GOTY',
                                color: const Color(0xFF28B5A1),
                                compact: true,
                              ),
                              const SizedBox(height: 5),
                              Text(
                                latestGoty.game.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              if (latestGoty.notes.isNotEmpty)
                                Text(
                                  latestGoty.notes,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: AppColors.textMuted,
                        ),
                      ],
                    ),
                  ),
                ],

                // 8. Featured Platinum Trophies
                if (libraryState.featuredTrophies.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.xl),
                  _ProfileSectionHeader(
                    title: 'Featured Trophies',
                    actionLabel: 'Trophy Room',
                    onAction: () => context.push('/trophy-room'),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: libraryState.featuredTrophies
                        .map(
                          (ft) => Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.bgSecondary,
                              borderRadius:
                                  BorderRadius.circular(AppSpacing.radiusSm),
                              border: Border.all(
                                color: AppColors.platinum
                                    .withValues(alpha: 0.45),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const TrophySvgIcon(
                                  type: TrophyType.platinum,
                                  size: 16,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  ft.gameTitle,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ],

                // 9. Recent Activity Snapshot
                if (recentGames.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.xl),
                  _ProfileSectionHeader(
                    title: 'Recent Activity',
                    actionLabel: 'Wrapped',
                    onAction: () => context.push('/wrapped'),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    decoration: const BoxDecoration(
                      border: Border(top: BorderSide(color: AppColors.border)),
                    ),
                    child: Column(
                      children: [
                        for (final ug in recentGames.take(4))
                          InkWell(
                            onTap: () => context.push(
                              '/game/${ug.gameId}',
                              extra: ug,
                            ),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              decoration: const BoxDecoration(
                                border: Border(
                                  bottom: BorderSide(color: AppColors.border),
                                ),
                              ),
                              child: Row(
                                children: [
                                  GameCoverImage(
                                    title: ug.game.title,
                                    coverUrl: ug.game.coverUrl,
                                    width: 36,
                                    height: 48,
                                    fit: BoxFit.contain,
                                    trophyBorder: ug.trophyBorderTier,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          ug.game.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleSmall,
                                        ),
                                        const SizedBox(height: 3),
                                        GameMetaIconsRow(
                                          platform: ug.platform,
                                          isPlatinum: ug.isPlatinum,
                                          playtimeMinutes: ug.playtimeMinutes,
                                          lastPlayedAt: ug.lastPlayedAt,
                                          trailingText: '${ug.trophyProgress}%',
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (ug.numericRating != null)
                                    RatingBadge(
                                      rating: ug.numericRating!,
                                      compact: true,
                                    ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: AppSpacing.xl),

                // 10. Editorial Account & Settings Index
                const Text(
                  'ACCOUNT & TOOLS',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.9,
                    color: AppColors.textMuted,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  decoration: const BoxDecoration(
                    border: Border(top: BorderSide(color: AppColors.border)),
                  ),
                  child: Column(
                    children: [
                      _ProfileMenuRow(
                        icon: Icons.link_rounded,
                        title: 'PlayStation Network Integration',
                        subtitle: psn != null
                            ? 'Connected as ${psn.onlineId}'
                            : 'Link PSN Online ID & sync trophies',
                        onTap: () => context.push('/psn-connect'),
                      ),
                      _ProfileMenuRow(
                        icon: Icons.emoji_events_outlined,
                        title: 'Trophy Room',
                        subtitle: 'Platinum showcase & completion overview',
                        onTap: () => context.push('/trophy-room'),
                      ),
                      _ProfileMenuRow(
                        icon: Icons.auto_awesome_outlined,
                        title: 'Gaming Wrapped',
                        subtitle: 'Monthly & yearly visual recap & export',
                        onTap: () => context.push('/wrapped'),
                      ),
                      _ProfileMenuRow(
                        icon: Icons.lock_outline_rounded,
                        title: 'Profile Privacy & Visibility',
                        subtitle: 'Control what others can view',
                        onTap: () => context.push('/privacy-settings'),
                      ),
                      _ProfileMenuRow(
                        icon: Icons.backup_outlined,
                        title: 'Backup & Restore (JSON)',
                        subtitle: 'Export library or import validated backup',
                        onTap: () => context.push('/backup-restore'),
                      ),
                      _ProfileMenuRow(
                        icon: Icons.logout_rounded,
                        title: auth.isLocalPreview
                            ? 'Exit Local Device Mode'
                            : 'Sign Out',
                        subtitle: auth.email ?? '',
                        onTap: () => ref
                            .read(authControllerProvider.notifier)
                            .signOut(),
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

class _DefaultProfileBackdrop extends StatelessWidget {
  const _DefaultProfileBackdrop();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF19191E),
            Color(0xFF121215),
            Color(0xFF1B1C22),
          ],
        ),
      ),
    );
  }
}

class _ProfileLedgerCell extends StatelessWidget {
  const _ProfileLedgerCell({
    required this.value,
    required this.label,
    required this.onTap,
    this.valueColor,
  });

  final String value;
  final String label;
  final Color? valueColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: valueColor ?? AppColors.textPrimary,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileSectionHeader extends StatelessWidget {
  const _ProfileSectionHeader({
    required this.title,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
        if (actionLabel != null && onAction != null)
          InkWell(
            onTap: onAction,
            borderRadius: BorderRadius.circular(4),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Text(
                '$actionLabel →',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.psBlueBright,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _ProfilePosterCard extends StatelessWidget {
  const _ProfilePosterCard({
    required this.ug,
    this.gotyYears = const [],
  });

  final UserGame ug;
  final List<int> gotyYears;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 112,
      child: InkWell(
        onTap: () => context.push('/game/${ug.gameId}', extra: ug),
        borderRadius: BorderRadius.circular(6),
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
                      fit: BoxFit.contain,
                      borderRadius: 6,
                      trophyBorder: ug.trophyBorderTier,
                      isGoty: gotyYears.isNotEmpty,
                      gotyYears: gotyYears,
                    ),
                  ),
                  if (ug.numericRating != null)
                    Positioned(
                      top: 5,
                      right: 5,
                      child: RatingBadge(
                        rating: ug.numericRating!,
                        compact: true,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 5),
            Text(
              ug.game.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileMenuRow extends StatelessWidget {
  const _ProfileMenuRow({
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
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 2),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.border)),
        ),
        child: Row(
          children: [
            Icon(icon, size: 19, color: AppColors.psBlueBright),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  if (subtitle.isNotEmpty)
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: AppColors.textMuted,
            ),
          ],
        ),
      ),
    );
  }
}
