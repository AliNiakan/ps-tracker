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
import '../../models/game.dart';
import '../../models/social.dart';
import '../../models/user_game.dart';
import '../../providers/social_provider.dart';
import '../auth/auth_controller.dart';

class SocialScreen extends ConsumerStatefulWidget {
  const SocialScreen({super.key});

  @override
  ConsumerState<SocialScreen> createState() => _SocialScreenState();
}

class _SocialScreenState extends ConsumerState<SocialScreen> {
  int _tabIndex = 0;
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Color _activityColor(ActivityType type) => switch (type) {
        ActivityType.earnedPlatinum => AppColors.platinum,
        ActivityType.ratedGame => AppColors.gold,
        ActivityType.publishedReview => AppColors.psBlueBright,
        ActivityType.updatedGoty => const Color(0xFF28B5A1),
        ActivityType.reachedGoal => AppColors.success,
        ActivityType.startedGame => AppColors.psBlueBright,
        ActivityType.completedGame => AppColors.textSecondary,
      };

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final social = ref.watch(socialProvider);
    final reqCount =
        social.incomingRequests.length + social.outgoingRequests.length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Social'),
        actions: [
          TextButton.icon(
            onPressed: () => context.push('/compare-reviews'),
            icon: const Icon(Icons.compare_arrows_rounded, size: 17),
            label: const Text('Compare'),
          ),
          IconButton(
            tooltip: 'Notifications',
            onPressed: () => context.push('/notifications'),
            icon: social.unreadNotificationCount > 0
                ? Badge.count(
                    count: social.unreadNotificationCount,
                    child: const Icon(Icons.notifications_outlined, size: 20),
                  )
                : const Icon(Icons.notifications_outlined, size: 20),
          ),
          const SizedBox(width: 4),
        ],
        bottom: auth.isAuthenticated
            ? PreferredSize(
                preferredSize: const Size.fromHeight(48),
                child: Container(
                  decoration: const BoxDecoration(
                    border: Border(bottom: BorderSide(color: AppColors.border)),
                  ),
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    0,
                    AppSpacing.md,
                    AppSpacing.sm,
                  ),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _SocialNavPill(
                            label: 'Activity Feed',
                            selected: _tabIndex == 0,
                            onTap: () => setState(() => _tabIndex = 0),
                          ),
                          const SizedBox(width: 8),
                          _SocialNavPill(
                            label: 'Friends (${social.friends.length})',
                            selected: _tabIndex == 1,
                            onTap: () => setState(() => _tabIndex = 1),
                          ),
                          const SizedBox(width: 8),
                          _SocialNavPill(
                            label: reqCount > 0
                                ? 'Find & Requests ($reqCount)'
                                : 'Find Players',
                            selected: _tabIndex == 2,
                            onTap: () => setState(() => _tabIndex = 2),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              )
            : null,
      ),
      body: !auth.isAuthenticated
          ? Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: PsEmptyState(
                icon: Icons.people_outline_rounded,
                title: 'Sign in with Supabase for Social Features',
                message:
                    'App Friends, public profiles, real-time notifications, and the gaming activity feed require a cloud account.',
                actionLabel: 'Compare Local Ratings',
                onAction: () => context.push('/compare-reviews'),
              ),
            )
          : Center(
              child: ConstrainedBox(
                constraints:
                    const BoxConstraints(maxWidth: AppSpacing.maxContentWidth),
                child: IndexedStack(
                  index: _tabIndex,
                  children: [
                    _buildFeedTab(context, social),
                    _buildFriendsTab(context, social),
                    _buildFindAndRequestsTab(context, social),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildFeedTab(BuildContext context, SocialState social) {
    if (social.isLoading && social.activities.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(AppSpacing.md),
        child: PsGridSkeleton(itemCount: 4),
      );
    }

    return RefreshIndicator(
      color: AppColors.psBlueBright,
      backgroundColor: AppColors.bgElevated,
      onRefresh: () => ref.read(socialProvider.notifier).loadAll(),
      child: social.activities.isEmpty
          ? ListView(
              padding: const EdgeInsets.all(AppSpacing.md),
              children: [
                PsEmptyState(
                  icon: Icons.dynamic_feed_outlined,
                  title: 'No community activity yet',
                  message:
                      'Add friends or log Platinum trophies, ratings, and reviews to see updates here.',
                  actionLabel: 'Find Players',
                  onAction: () => setState(() => _tabIndex = 2),
                ),
              ],
            )
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.xs,
                AppSpacing.md,
                AppSpacing.xxl,
              ),
              itemCount: social.activities.length +
                  (social.hasMoreActivities ? 1 : 0),
              itemBuilder: (context, index) {
                if (index >= social.activities.length) {
                  return Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.md),
                    child: Center(
                      child: OutlinedButton(
                        onPressed: () => ref
                            .read(socialProvider.notifier)
                            .loadMoreActivities(),
                        child: const Text('Load Older Activity'),
                      ),
                    ),
                  );
                }

                final act = social.activities[index];
                final authorName = act.author?.psnOnlineId ??
                    act.author?.displayName ??
                    'Player';
                final accent = _activityColor(act.activityType);

                return Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: 12,
                    horizontal: 4,
                  ),
                  decoration: const BoxDecoration(
                    border: Border(bottom: BorderSide(color: AppColors.border)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      GestureDetector(
                        onTap: () => context.push('/user/${act.userId}'),
                        child: PsAvatar(
                          displayName: authorName,
                          imageUrl: act.author?.avatarUrl,
                          radius: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: InkWell(
                                    onTap: () =>
                                        context.push('/user/${act.userId}'),
                                    borderRadius: BorderRadius.circular(4),
                                    child: Text(
                                      authorName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                if (act.activityType ==
                                    ActivityType.earnedPlatinum)
                                  const Tooltip(
                                    message: 'Earned Platinum',
                                    child: TrophySvgIcon(
                                      type: TrophyType.platinum,
                                      size: 14,
                                    ),
                                  )
                                else
                                  Container(
                                    width: 6,
                                    height: 6,
                                    decoration: BoxDecoration(
                                      color: accent,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                const SizedBox(width: 5),
                                Text(
                                  act.activityType.label,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: accent,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              act.summary,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyMedium
                                  ?.copyWith(color: AppColors.textPrimary),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              DateFormatters.relativeTime(act.createdAt),
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      if (act.gameCoverUrl != null &&
                          act.gameCoverUrl!.isNotEmpty) ...[
                        const SizedBox(width: 10),
                        InkWell(
                          onTap: act.gameId != null
                              ? () => context.push('/game/${act.gameId}')
                              : () => context.push('/user/${act.userId}'),
                          borderRadius: BorderRadius.circular(5),
                          child: GameCoverImage(
                            title: act.summary,
                            coverUrl: act.gameCoverUrl,
                            width: 40,
                            height: 54,
                            borderRadius: 5,
                            trophyBorder:
                                act.activityType == ActivityType.earnedPlatinum
                                    ? TrophyBorderTier.platinum
                                    : TrophyBorderTier.none,
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
    );
  }

  Widget _buildFriendsTab(BuildContext context, SocialState social) {
    return RefreshIndicator(
      color: AppColors.psBlueBright,
      backgroundColor: AppColors.bgElevated,
      onRefresh: () => ref.read(socialProvider.notifier).loadAll(),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.sm,
          AppSpacing.md,
          AppSpacing.xxl,
        ),
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Row(
              children: [
                Text(
                  'APP FRIENDS (${social.friends.length})',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.9,
                    color: AppColors.textMuted,
                  ),
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: () => setState(() => _tabIndex = 2),
                  icon: const Icon(Icons.person_add_outlined, size: 16),
                  label: const Text('Add Friend'),
                ),
              ],
            ),
          ),
          if (social.friends.isEmpty)
            PsEmptyState(
              icon: Icons.group_add_outlined,
              title: 'No App Friends yet',
              message:
                  'Search for PlayStation players to compare Platinum collections, Tier Lists, and game ratings.',
              actionLabel: 'Find Players',
              onAction: () => setState(() => _tabIndex = 2),
            )
          else
            Container(
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: AppColors.border)),
              ),
              child: Column(
                children: [
                  for (final friend in social.friends)
                    InkWell(
                      onTap: () => context.push('/user/${friend.id}'),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          vertical: 12,
                          horizontal: 4,
                        ),
                        decoration: const BoxDecoration(
                          border: Border(
                            bottom: BorderSide(color: AppColors.border),
                          ),
                        ),
                        child: Row(
                          children: [
                            PsAvatar(
                              displayName:
                                  friend.psnOnlineId ?? friend.displayName,
                              imageUrl: friend.avatarUrl,
                              radius: 22,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    friend.psnOnlineId ?? friend.displayName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style:
                                        Theme.of(context).textTheme.titleMedium,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    friend.favoriteGenre != null &&
                                            friend.favoriteGenre!.isNotEmpty
                                        ? 'Favorite genre: ${friend.favoriteGenre}'
                                        : 'Tap to explore collection & trophies',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style:
                                        Theme.of(context).textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            if (friend.psnOnlineId != null &&
                                friend.psnOnlineId!.isNotEmpty) ...[
                              const SizedBox(width: 8),
                              const PsBadge(
                                label: 'PSN',
                                color: AppColors.psBlueBright,
                                compact: true,
                              ),
                            ],
                            PopupMenuButton<String>(
                              icon: const Icon(
                                Icons.more_vert_rounded,
                                size: 18,
                                color: AppColors.textMuted,
                              ),
                              onSelected: (action) async {
                                if (action == 'remove') {
                                  await ref
                                      .read(socialProvider.notifier)
                                      .removeFriend(friend.id);
                                } else if (action == 'block') {
                                  await ref
                                      .read(socialProvider.notifier)
                                      .blockUser(friend.id);
                                }
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(
                                  value: 'remove',
                                  child: Text('Remove Friend'),
                                ),
                                PopupMenuItem(
                                  value: 'block',
                                  child: Text('Block User'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildFindAndRequestsTab(BuildContext context, SocialState social) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        AppSpacing.xxl,
      ),
      children: [
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 42,
                child: TextField(
                  controller: _searchCtrl,
                  onSubmitted: (q) =>
                      ref.read(socialProvider.notifier).searchUsers(q),
                  style: const TextStyle(fontSize: 13.5),
                  decoration: const InputDecoration(
                    hintText: 'Search player name or PSN Online ID...',
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    prefixIcon: Icon(Icons.search_rounded, size: 18),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              height: 42,
              child: ElevatedButton(
                onPressed: () => ref
                    .read(socialProvider.notifier)
                    .searchUsers(_searchCtrl.text),
                child: const Text('Find'),
              ),
            ),
          ],
        ),
        if (social.searchResults.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.lg),
          const Text(
            'SEARCH RESULTS',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.9,
              color: AppColors.textMuted,
            ),
          ),
          const SizedBox(height: 8),
          for (final user in social.searchResults) ...[
            PsCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              onTap: () => context.push('/user/${user.id}'),
              child: Row(
                children: [
                  PsAvatar(
                    displayName: user.psnOnlineId ?? user.displayName,
                    imageUrl: user.avatarUrl,
                    radius: 19,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          user.psnOnlineId ?? user.displayName,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        if (user.psnOnlineId != null &&
                            user.psnOnlineId!.isNotEmpty)
                          Text(
                            'PSN: ${user.psnOnlineId}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                      ],
                    ),
                  ),
                  OutlinedButton(
                    onPressed: () async {
                      final err = await ref
                          .read(socialProvider.notifier)
                          .sendFriendRequest(user.id);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(err ?? 'Friend request sent!'),
                          ),
                        );
                      }
                    },
                    child: const Text('Add'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
        ],
        const SizedBox(height: AppSpacing.lg),
        Text(
          'INCOMING REQUESTS (${social.incomingRequests.length})',
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.9,
            color: AppColors.textMuted,
          ),
        ),
        const SizedBox(height: 8),
        if (social.incomingRequests.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'No incoming friend requests.',
              style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
            ),
          )
        else
          for (final req in social.incomingRequests) ...[
            PsCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  PsAvatar(
                    displayName: req.otherUser?.psnOnlineId ??
                        req.otherUser?.displayName ??
                        'Player',
                    imageUrl: req.otherUser?.avatarUrl,
                    radius: 18,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      req.otherUser?.psnOnlineId ??
                          req.otherUser?.displayName ??
                          'Player',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  ElevatedButton(
                    onPressed: () => ref
                        .read(socialProvider.notifier)
                        .acceptFriendRequest(req.id),
                    child: const Text('Accept'),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: () => ref
                        .read(socialProvider.notifier)
                        .rejectFriendRequest(req.id),
                    child: const Text('Reject'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
        const SizedBox(height: AppSpacing.lg),
        Text(
          'OUTGOING REQUESTS (${social.outgoingRequests.length})',
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.9,
            color: AppColors.textMuted,
          ),
        ),
        const SizedBox(height: 8),
        if (social.outgoingRequests.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'No pending outgoing requests.',
              style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
            ),
          )
        else
          for (final req in social.outgoingRequests) ...[
            PsCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      req.otherUser?.psnOnlineId ??
                          req.otherUser?.displayName ??
                          'Pending Request',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  TextButton(
                    onPressed: () => ref
                        .read(socialProvider.notifier)
                        .cancelOutgoingRequest(req.id),
                    child: const Text('Cancel'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
      ],
    );
  }
}

class _SocialNavPill extends StatelessWidget {
  const _SocialNavPill({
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
      borderRadius: BorderRadius.circular(6),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? AppColors.psBlueSubtle : AppColors.bgSecondary,
          borderRadius: BorderRadius.circular(6),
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
