import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/date_formatters.dart';
import '../../core/widgets/ps_badge.dart';
import '../../core/widgets/ps_card.dart';
import '../../core/widgets/ps_empty_state.dart';
import '../../providers/social_provider.dart';
import '../auth/auth_controller.dart';

class SocialScreen extends ConsumerStatefulWidget {
  const SocialScreen({super.key});

  @override
  ConsumerState<SocialScreen> createState() => _SocialScreenState();
}

class _SocialScreenState extends ConsumerState<SocialScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController =
      TabController(length: 3, vsync: this);
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _tabController.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final social = ref.watch(socialProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Social'),
        actions: [
          IconButton(
            tooltip: 'Compare Ratings',
            onPressed: () => context.push('/compare-reviews'),
            icon: const Icon(Icons.compare_arrows_rounded),
          ),
          IconButton(
            tooltip: 'Notifications',
            onPressed: () => context.push('/notifications'),
            icon: social.unreadNotificationCount > 0
                ? Badge.count(
                    count: social.unreadNotificationCount,
                    child: const Icon(Icons.notifications_outlined),
                  )
                : const Icon(Icons.notifications_outlined),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppColors.psBlueBright,
          tabs: [
            const Tab(text: 'Activity Feed'),
            Tab(text: 'Friends (${social.friends.length})'),
            Tab(
              text:
                  'Requests (${social.incomingRequests.length + social.outgoingRequests.length})',
            ),
          ],
        ),
      ),
      body: !auth.isAuthenticated
          ? Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: PsEmptyState(
                icon: Icons.people_outline_rounded,
                title: 'Sign in with Supabase for Social Features',
                message:
                    'App Friends, public profiles, real-time notifications, and the activity feed require a cloud Supabase account.',
                actionLabel: 'Compare Local Ratings',
                onAction: () => context.push('/compare-reviews'),
              ),
            )
          : TabBarView(
              controller: _tabController,
              children: [
                // 1. Activity Feed
                RefreshIndicator(
                  onRefresh: () => ref.read(socialProvider.notifier).loadAll(),
                  child: social.activities.isEmpty
                      ? ListView(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          children: const [
                            PsEmptyState(
                              icon: Icons.dynamic_feed_outlined,
                              title: 'No activity yet',
                              message:
                                  'Add friends or log completions, Platinums, and reviews to populate the feed.',
                            ),
                          ],
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          itemCount: social.activities.length +
                              (social.hasMoreActivities ? 1 : 0),
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            if (index >= social.activities.length) {
                              return Center(
                                child: OutlinedButton(
                                  onPressed: () => ref
                                      .read(socialProvider.notifier)
                                      .loadMoreActivities(),
                                  child: const Text('Load Older Activity'),
                                ),
                              );
                            }
                            final act = social.activities[index];
                            return Center(
                              child: ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 780),
                                child: PsCard(
                                  onTap: () =>
                                      context.push('/user/${act.userId}'),
                                  child: Row(
                                    children: [
                                      CircleAvatar(
                                        radius: 20,
                                        backgroundColor: AppColors.psBlueSubtle,
                                        child: Text(
                                          (act.author?.displayName ?? 'P')[0]
                                              .toUpperCase(),
                                          style: const TextStyle(
                                            color: AppColors.psBlueBright,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Text(
                                                  act.author?.displayName ??
                                                      'Player',
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .titleMedium,
                                                ),
                                                const SizedBox(width: 8),
                                                PsBadge(
                                                  label:
                                                      act.activityType.label,
                                                  color: AppColors.psBlueBright,
                                                  compact: true,
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              act.summary,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodyMedium,
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              DateFormatters.relativeTime(
                                                  act.createdAt),
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodySmall,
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
                        ),
                ),

                // 2. Friends List + PSN Friends Notice
                ListView(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  children: [
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 780),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const PsCard(
                              child: Text(
                                'PS Tracker App Friends are managed via Supabase independently of PlayStation Network friends.',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            if (social.friends.isEmpty)
                              const PsEmptyState(
                                icon: Icons.group_add_outlined,
                                title: 'No App Friends yet',
                                message:
                                    'Search for players in the Requests tab to send friend requests.',
                              )
                            else
                              for (final friend in social.friends) ...[
                                PsCard(
                                  onTap: () =>
                                      context.push('/user/${friend.id}'),
                                  child: Row(
                                    children: [
                                      CircleAvatar(
                                        backgroundColor: AppColors.psBlueSubtle,
                                        child: Text(
                                          friend.displayName[0].toUpperCase(),
                                          style: const TextStyle(
                                            color: AppColors.psBlueBright,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              friend.displayName,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .titleMedium,
                                            ),
                                            Text(
                                              '@${friend.username}'
                                              '${friend.psnOnlineId != null ? ' • PSN: ${friend.psnOnlineId}' : ''}',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodySmall,
                                            ),
                                          ],
                                        ),
                                      ),
                                      PopupMenuButton<String>(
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
                                const SizedBox(height: 8),
                              ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),

                // 3. Search & Friend Requests
                ListView(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  children: [
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 780),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _searchCtrl,
                                    onSubmitted: (q) => ref
                                        .read(socialProvider.notifier)
                                        .searchUsers(q),
                                    decoration: const InputDecoration(
                                      hintText:
                                          'Search PS Tracker username or PSN Online ID...',
                                      prefixIcon: Icon(Icons.search_rounded),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                ElevatedButton(
                                  onPressed: () => ref
                                      .read(socialProvider.notifier)
                                      .searchUsers(_searchCtrl.text),
                                  child: const Text('Find'),
                                ),
                              ],
                            ),
                            if (social.searchResults.isNotEmpty) ...[
                              const SizedBox(height: 16),
                              Text(
                                'Search Results',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: 8),
                              for (final user in social.searchResults) ...[
                                PsCard(
                                  onTap: () => context.push('/user/${user.id}'),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              user.displayName,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .titleMedium,
                                            ),
                                            Text(
                                              '@${user.username}',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodySmall,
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
                                            ScaffoldMessenger.of(context)
                                                .showSnackBar(
                                              SnackBar(
                                                content: Text(
                                                  err ?? 'Friend request sent!',
                                                ),
                                              ),
                                            );
                                          }
                                        },
                                        child: const Text('Add Friend'),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 8),
                              ],
                            ],
                            const SizedBox(height: 16),
                            Text(
                              'Incoming Requests (${social.incomingRequests.length})',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 8),
                            for (final req in social.incomingRequests) ...[
                              PsCard(
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        req.otherUser?.displayName ??
                                            req.senderId,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium,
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
                            const SizedBox(height: 16),
                            Text(
                              'Outgoing Requests (${social.outgoingRequests.length})',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 8),
                            for (final req in social.outgoingRequests) ...[
                              PsCard(
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        req.otherUser?.displayName ??
                                            req.receiverId,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium,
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
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
    );
  }
}
