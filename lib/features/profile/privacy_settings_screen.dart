import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/ps_card.dart';
import '../../models/profile.dart';
import '../../providers/profile_provider.dart';

class PrivacySettingsScreen extends ConsumerWidget {
  const PrivacySettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileState = ref.watch(profileProvider);
    final privacy = profileState.privacy ?? const PrivacySettings(userId: '');

    void update(PrivacySettings next) {
      ref.read(profileProvider.notifier).updatePrivacy(next);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Profile Privacy & Visibility')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const PsCard(
                  child: Text(
                    'Privacy rules are enforced directly in PostgreSQL via Supabase Row Level Security (RLS), not only in the user interface.',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                PsCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      SwitchListTile(
                        title: const Text('Public Profile'),
                        subtitle: const Text(
                          'New accounts start Public. Turn off to make your profile Private.',
                        ),
                        value: privacy.isProfilePublic,
                        onChanged: (v) =>
                            update(privacy.copyWith(isProfilePublic: v)),
                      ),
                      const Divider(),
                      SwitchListTile(
                        title: const Text('Allow Accepted Friends When Private'),
                        subtitle: const Text(
                          'When Private, still allow accepted App Friends to view enabled sections.',
                        ),
                        value: privacy.allowFriendsWhenPrivate,
                        onChanged: privacy.isProfilePublic
                            ? null
                            : (v) => update(
                                  privacy.copyWith(allowFriendsWhenPrivate: v),
                                ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    'Granular Section Visibility',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                PsCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      SwitchListTile(
                        title: const Text('Profile Details'),
                        value: privacy.showProfileDetails,
                        onChanged: (v) =>
                            update(privacy.copyWith(showProfileDetails: v)),
                      ),
                      const Divider(),
                      SwitchListTile(
                        title: const Text('Game Library & Rankings'),
                        value: privacy.showLibrary,
                        onChanged: (v) =>
                            update(privacy.copyWith(showLibrary: v)),
                      ),
                      const Divider(),
                      SwitchListTile(
                        title: const Text('Trophy Information & Showcase'),
                        value: privacy.showTrophies,
                        onChanged: (v) =>
                            update(privacy.copyWith(showTrophies: v)),
                      ),
                      const Divider(),
                      SwitchListTile(
                        title: const Text('Game Reviews'),
                        value: privacy.showReviews,
                        onChanged: (v) =>
                            update(privacy.copyWith(showReviews: v)),
                      ),
                      const Divider(),
                      SwitchListTile(
                        title: const Text('Activity Feed'),
                        value: privacy.showActivity,
                        onChanged: (v) =>
                            update(privacy.copyWith(showActivity: v)),
                      ),
                      const Divider(),
                      SwitchListTile(
                        title: const Text('Friends List'),
                        value: privacy.showFriends,
                        onChanged: (v) =>
                            update(privacy.copyWith(showFriends: v)),
                      ),
                      const Divider(),
                      SwitchListTile(
                        title: const Text('Personal Gaming Statistics'),
                        value: privacy.showStats,
                        onChanged: (v) => update(privacy.copyWith(showStats: v)),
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
