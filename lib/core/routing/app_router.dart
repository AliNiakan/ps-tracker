import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/widgets/adaptive_shell.dart';
import '../../features/auth/auth_controller.dart';
import '../../features/auth/auth_screen.dart';
import '../../features/discover/discover_screen.dart';
import '../../features/home/home_screen.dart';
import '../../features/library/game_detail_screen.dart';
import '../../features/library/game_duels_screen.dart';
import '../../features/library/library_screen.dart';
import '../../features/library/public_tier_list_screen.dart';
import '../../features/library/tier_list_screen.dart';
import '../../features/lists/cant_wait_for_screen.dart';
import '../../features/lists/dropped_insights_screen.dart';
import '../../features/lists/expectations_screen.dart';
import '../../features/lists/goals_screen.dart';
import '../../features/lists/goty_screen.dart';
import '../../features/lists/journal_screen.dart';
import '../../features/lists/replay_list_screen.dart';
import '../../features/lists/want_to_play_screen.dart';
import '../../features/lists/wrapped_screen.dart';
import '../../features/profile/backup_restore_screen.dart';
import '../../features/profile/edit_profile_screen.dart';
import '../../features/profile/privacy_settings_screen.dart';
import '../../features/profile/profile_screen.dart';
import '../../features/social/compare_reviews_screen.dart';
import '../../features/social/friend_profile_screen.dart';
import '../../features/social/notifications_screen.dart';
import '../../features/social/social_screen.dart';
import '../../features/trophies/psn_connect_screen.dart';
import '../../features/trophies/trophy_room_screen.dart';
import '../../features/upcoming/upcoming_games_screen.dart';
import '../../models/game.dart';
import '../../models/user_game.dart';
import '../../providers/social_provider.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  final authState = ref.watch(authControllerProvider);
  final unreadCount = ref.watch(
    socialProvider.select((s) => s.unreadNotificationCount),
  );

  return GoRouter(
    initialLocation: '/home',
    redirect: (context, state) {
      if (authState.isLoading) return null;
      final isPublicShare =
          state.matchedLocation.startsWith('/shared-tier-list/');
      if (isPublicShare) return null;
      final loggingIn = state.matchedLocation == '/auth';
      if (!authState.isSignedIn && !loggingIn) {
        return '/auth';
      }
      if (authState.isSignedIn && loggingIn) {
        return '/home';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/auth',
        builder: (context, state) => const AuthScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return AdaptiveShell(
            navigationShell: navigationShell,
            unreadNotifications: unreadCount,
          );
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/home',
                builder: (context, state) => const HomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/library',
                builder: (context, state) => const LibraryScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/discover',
                builder: (context, state) => const DiscoverScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/social',
                builder: (context, state) => const SocialScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/profile',
                builder: (context, state) => const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/game/:id',
        builder: (context, state) {
          final id = state.pathParameters['id'] ?? '';
          final extra = state.extra;
          return GameDetailScreen(
            gameId: id,
            initialUserGame: extra is UserGame ? extra : null,
            initialGame: extra is Game ? extra : null,
          );
        },
      ),
      GoRoute(
        path: '/tier-list',
        builder: (context, state) => const TierListScreen(),
      ),
      GoRoute(
        path: '/duels',
        builder: (context, state) => const GameDuelsScreen(),
      ),
      GoRoute(
        path: '/shared-tier-list/:token',
        builder: (context, state) => PublicTierListScreen(
          shareToken: state.pathParameters['token'] ?? '',
        ),
      ),
      GoRoute(
        path: '/trophy-room',
        builder: (context, state) => const TrophyRoomScreen(),
      ),
      GoRoute(
        path: '/psn-connect',
        builder: (context, state) => const PsnConnectScreen(),
      ),
      GoRoute(
        path: '/cant-wait-for',
        builder: (context, state) => const CantWaitForScreen(),
      ),
      GoRoute(
        path: '/want-to-play',
        builder: (context, state) => const WantToPlayScreen(),
      ),
      GoRoute(
        path: '/replay-list',
        builder: (context, state) => const ReplayListScreen(),
      ),
      GoRoute(
        path: '/goty',
        builder: (context, state) => const GotyScreen(),
      ),
      GoRoute(
        path: '/goals',
        builder: (context, state) => const GoalsScreen(),
      ),
      GoRoute(
        path: '/journal',
        builder: (context, state) => const JournalScreen(),
      ),
      GoRoute(
        path: '/wrapped',
        builder: (context, state) => const WrappedScreen(),
      ),
      GoRoute(
        path: '/expectations',
        builder: (context, state) => const ExpectationsScreen(),
      ),
      GoRoute(
        path: '/dropped-insights',
        builder: (context, state) => const DroppedInsightsScreen(),
      ),
      GoRoute(
        path: '/upcoming',
        builder: (context, state) => const UpcomingGamesScreen(),
      ),
      GoRoute(
        path: '/compare-reviews',
        builder: (context, state) => const CompareReviewsScreen(),
      ),
      GoRoute(
        path: '/notifications',
        builder: (context, state) => const NotificationsScreen(),
      ),
      GoRoute(
        path: '/edit-profile',
        builder: (context, state) => const EditProfileScreen(),
      ),
      GoRoute(
        path: '/privacy-settings',
        builder: (context, state) => const PrivacySettingsScreen(),
      ),
      GoRoute(
        path: '/backup-restore',
        builder: (context, state) => const BackupRestoreScreen(),
      ),
      GoRoute(
        path: '/user/:id',
        builder: (context, state) => FriendProfileScreen(
          userId: state.pathParameters['id'] ?? '',
        ),
      ),
    ],
    errorBuilder: (context, state) => Scaffold(
      appBar: AppBar(title: const Text('Page Not Found')),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('The requested route does not exist.'),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: () => context.go('/home'),
              child: const Text('Return Home'),
            ),
          ],
        ),
      ),
    ),
  );
});
