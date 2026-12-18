import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/date_formatters.dart';
import '../../core/widgets/ps_card.dart';
import '../../core/widgets/ps_empty_state.dart';
import '../../providers/social_provider.dart';

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final social = ref.watch(socialProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          if (social.unreadNotificationCount > 0)
            TextButton(
              onPressed: () =>
                  ref.read(socialProvider.notifier).markAllNotificationsRead(),
              child: const Text('Mark All Read'),
            ),
        ],
      ),
      body: social.notifications.isEmpty
          ? const Padding(
              padding: EdgeInsets.all(AppSpacing.md),
              child: PsEmptyState(
                icon: Icons.notifications_none_rounded,
                title: 'All caught up',
                message:
                    'Friend requests, accepted friendships, and milestone alerts appear here in real time.',
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(AppSpacing.md),
              itemCount: social.notifications.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final n = social.notifications[index];
                return Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: PsCard(
                      borderColor: n.isRead
                          ? null
                          : AppColors.psBlueBright.withValues(alpha: 0.5),
                      onTap: () => ref
                          .read(socialProvider.notifier)
                          .markNotificationRead(n.id),
                      child: Row(
                        children: [
                          Icon(
                            n.isRead
                                ? Icons.notifications_none_rounded
                                : Icons.notifications_active_rounded,
                            color: n.isRead
                                ? AppColors.textMuted
                                : AppColors.psBlueBright,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  n.title,
                                  style:
                                      Theme.of(context).textTheme.titleMedium,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  n.body,
                                  style:
                                      Theme.of(context).textTheme.bodyMedium,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  DateFormatters.relativeTime(n.createdAt),
                                  style:
                                      Theme.of(context).textTheme.bodySmall,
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
    );
  }
}
