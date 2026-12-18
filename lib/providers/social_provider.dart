import 'dart:async';
import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../features/auth/auth_controller.dart';
import '../models/game.dart';
import '../models/profile.dart';
import '../models/review.dart';
import '../models/social.dart';
import '../models/user_game.dart';
import '../services/supabase_service.dart';

class FriendRequestValidation {
  const FriendRequestValidation({required this.allowed, this.reason});
  final bool allowed;
  final String? reason;
}

class SocialState extends Equatable {
  const SocialState({
    this.isLoading = false,
    this.friends = const [],
    this.incomingRequests = const [],
    this.outgoingRequests = const [],
    this.blockedUserIds = const [],
    this.activities = const [],
    this.hasMoreActivities = true,
    this.notifications = const [],
    this.searchResults = const [],
    this.errorMessage,
  });

  final bool isLoading;
  final List<UserProfile> friends;
  final List<FriendRequest> incomingRequests;
  final List<FriendRequest> outgoingRequests;
  final List<String> blockedUserIds;
  final List<SocialActivity> activities;
  final bool hasMoreActivities;
  final List<AppNotification> notifications;
  final List<UserProfile> searchResults;
  final String? errorMessage;

  int get unreadNotificationCount =>
      notifications.where((n) => !n.isRead).length;

  SocialState copyWith({
    bool? isLoading,
    List<UserProfile>? friends,
    List<FriendRequest>? incomingRequests,
    List<FriendRequest>? outgoingRequests,
    List<String>? blockedUserIds,
    List<SocialActivity>? activities,
    bool? hasMoreActivities,
    List<AppNotification>? notifications,
    List<UserProfile>? searchResults,
    String? errorMessage,
    bool clearError = false,
  }) {
    return SocialState(
      isLoading: isLoading ?? this.isLoading,
      friends: friends ?? this.friends,
      incomingRequests: incomingRequests ?? this.incomingRequests,
      outgoingRequests: outgoingRequests ?? this.outgoingRequests,
      blockedUserIds: blockedUserIds ?? this.blockedUserIds,
      activities: activities ?? this.activities,
      hasMoreActivities: hasMoreActivities ?? this.hasMoreActivities,
      notifications: notifications ?? this.notifications,
      searchResults: searchResults ?? this.searchResults,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  List<Object?> get props => [
        isLoading,
        friends,
        incomingRequests,
        outgoingRequests,
        blockedUserIds,
        activities,
        hasMoreActivities,
        notifications,
        searchResults,
        errorMessage,
      ];
}

class SocialController extends StateNotifier<SocialState> {
  SocialController(this._auth) : super(const SocialState()) {
    if (_auth.isAuthenticated) {
      loadAll();
      _subscribeNotifications();
    }
  }

  final AuthState _auth;
  RealtimeChannel? _notifChannel;
  static const int _pageSize = 20;

  String get _uid => _auth.userId ?? '';

  /// Pure validation helper (also unit-tested directly)
  static FriendRequestValidation validateFriendRequest({
    required String currentUserId,
    required String targetUserId,
    required Set<String> friendIds,
    required Set<String> pendingOtherUserIds,
    required Set<String> blockedUserIds,
  }) {
    if (currentUserId == targetUserId) {
      return const FriendRequestValidation(
        allowed: false,
        reason: 'You cannot send a friend request to yourself.',
      );
    }
    if (blockedUserIds.contains(targetUserId)) {
      return const FriendRequestValidation(
        allowed: false,
        reason: 'Unblock this user before sending a friend request.',
      );
    }
    if (friendIds.contains(targetUserId)) {
      return const FriendRequestValidation(
        allowed: false,
        reason: 'You are already friends with this player.',
      );
    }
    if (pendingOtherUserIds.contains(targetUserId)) {
      return const FriendRequestValidation(
        allowed: false,
        reason: 'A pending friend request already exists.',
      );
    }
    return const FriendRequestValidation(allowed: true);
  }

  void _subscribeNotifications() {
    final client = SupabaseService.instance.client;
    if (client == null || !_auth.isAuthenticated) return;

    _notifChannel = client
        .channel('notifications_$_uid')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'notifications',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: _uid,
          ),
          callback: (payload) {
            final row = payload.newRecord;
            if (row.isNotEmpty) {
              final notif = AppNotification.fromJson(row);
              state = state.copyWith(
                notifications: [notif, ...state.notifications],
              );
            }
          },
        )
        .subscribe();
  }

  Future<void> loadAll() async {
    final client = SupabaseService.instance.client;
    if (client == null || !_auth.isAuthenticated) return;

    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final results = await Future.wait([
        client
            .from('friendships')
            .select('friend_id, profiles!friendships_friend_id_fkey(*)')
            .eq('user_id', _uid),
        client
            .from('friend_requests')
            .select('*')
            .or('sender_id.eq.$_uid,receiver_id.eq.$_uid')
            .eq('status', 'pending')
            .order('created_at', ascending: false),
        client.from('blocked_users').select('blocked_id').eq('blocker_id', _uid),
        client
            .from('activities')
            .select('*, profiles(*), games(cover_url)')
            .order('created_at', ascending: false)
            .range(0, _pageSize - 1),
        client
            .from('notifications')
            .select()
            .eq('user_id', _uid)
            .order('created_at', ascending: false)
            .limit(40),
      ]);

      final friends = <UserProfile>[];
      for (final row in (results[0] as List<dynamic>)) {
        final m = row as Map<String, dynamic>;
        final prof = m['profiles'];
        if (prof is Map<String, dynamic>) {
          friends.add(UserProfile.fromJson(prof));
        }
      }

      final rawRequests = (results[1] as List<dynamic>)
          .map((e) => e as Map<String, dynamic>)
          .toList();
      final otherIds = rawRequests
          .map((r) => r['sender_id'] == _uid
              ? r['receiver_id'].toString()
              : r['sender_id'].toString())
          .toSet()
          .toList();

      final profileMap = <String, UserProfile>{};
      if (otherIds.isNotEmpty) {
        final profs = await client
            .from('profiles')
            .select()
            .inFilter('id', otherIds);
        for (final p in (profs as List<dynamic>)) {
          final parsed = UserProfile.fromJson(p as Map<String, dynamic>);
          profileMap[parsed.id] = parsed;
        }
      }

      final incoming = <FriendRequest>[];
      final outgoing = <FriendRequest>[];
      for (final r in rawRequests) {
        final isIncoming = r['receiver_id'] == _uid;
        final otherId = isIncoming
            ? r['sender_id'].toString()
            : r['receiver_id'].toString();
        final req = FriendRequest.fromJson(r, otherUser: profileMap[otherId]);
        if (isIncoming) {
          incoming.add(req);
        } else {
          outgoing.add(req);
        }
      }

      final blocked = (results[2] as List<dynamic>)
          .map((e) => (e as Map<String, dynamic>)['blocked_id'].toString())
          .toList();

      final activities = (results[3] as List<dynamic>)
          .map((e) => SocialActivity.fromJson(e as Map<String, dynamic>))
          .toList();

      final notifications = (results[4] as List<dynamic>)
          .map((e) => AppNotification.fromJson(e as Map<String, dynamic>))
          .toList();

      state = state.copyWith(
        isLoading: false,
        friends: friends,
        incomingRequests: incoming,
        outgoingRequests: outgoing,
        blockedUserIds: blocked,
        activities: activities,
        hasMoreActivities: activities.length >= _pageSize,
        notifications: notifications,
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Failed to load social data: $e',
      );
    }
  }

  Future<void> loadMoreActivities() async {
    final client = SupabaseService.instance.client;
    if (client == null || !_auth.isAuthenticated || !state.hasMoreActivities) {
      return;
    }

    final start = state.activities.length;
    final rows = await client
        .from('activities')
        .select('*, profiles(*), games(cover_url)')
        .order('created_at', ascending: false)
        .range(start, start + _pageSize - 1);

    final next = (rows as List<dynamic>)
        .map((e) => SocialActivity.fromJson(e as Map<String, dynamic>))
        .toList();

    state = state.copyWith(
      activities: [...state.activities, ...next],
      hasMoreActivities: next.length >= _pageSize,
    );
  }

  Future<void> searchUsers(String query) async {
    final client = SupabaseService.instance.client;
    if (client == null || !_auth.isAuthenticated) return;
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      state = state.copyWith(searchResults: []);
      return;
    }

    final rows = await client
        .from('profiles')
        .select()
        .or('username.ilike.%$trimmed%,display_name.ilike.%$trimmed%,psn_online_id.ilike.%$trimmed%')
        .neq('id', _uid)
        .limit(20);

    state = state.copyWith(
      searchResults: (rows as List<dynamic>)
          .map((e) => UserProfile.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  Future<String?> sendFriendRequest(String targetUserId) async {
    final client = SupabaseService.instance.client;
    if (client == null || !_auth.isAuthenticated) {
      return 'Cloud connection required for social features.';
    }

    final pendingIds = {
      ...state.incomingRequests.map((r) => r.senderId),
      ...state.outgoingRequests.map((r) => r.receiverId),
    };
    final validation = validateFriendRequest(
      currentUserId: _uid,
      targetUserId: targetUserId,
      friendIds: state.friends.map((f) => f.id).toSet(),
      pendingOtherUserIds: pendingIds,
      blockedUserIds: state.blockedUserIds.toSet(),
    );
    if (!validation.allowed) {
      return validation.reason;
    }

    await client.from('friend_requests').insert({
      'sender_id': _uid,
      'receiver_id': targetUserId,
      'status': 'pending',
    });

    await client.from('notifications').insert({
      'user_id': targetUserId,
      'actor_id': _uid,
      'notification_type': 'friend_request',
      'title': 'New Friend Request',
      'body': 'Someone sent you a PS Tracker friend request.',
      'reference_id': _uid,
    });

    await loadAll();
    return null;
  }

  Future<void> acceptFriendRequest(String requestId) async {
    final client = SupabaseService.instance.client;
    if (client == null || !_auth.isAuthenticated) return;
    await client.rpc('accept_friend_request', params: {'request_id': requestId});
    await loadAll();
  }

  Future<void> rejectFriendRequest(String requestId) async {
    final client = SupabaseService.instance.client;
    if (client == null || !_auth.isAuthenticated) return;
    await client
        .from('friend_requests')
        .update({'status': 'rejected'})
        .eq('id', requestId);
    await loadAll();
  }

  Future<void> cancelOutgoingRequest(String requestId) async {
    final client = SupabaseService.instance.client;
    if (client == null || !_auth.isAuthenticated) return;
    await client
        .from('friend_requests')
        .update({'status': 'cancelled'})
        .eq('id', requestId);
    await loadAll();
  }

  Future<void> removeFriend(String friendId) async {
    final client = SupabaseService.instance.client;
    if (client == null || !_auth.isAuthenticated) return;
    await client.rpc('remove_friend', params: {'target_user_id': friendId});
    await loadAll();
  }

  Future<void> blockUser(String targetUserId) async {
    final client = SupabaseService.instance.client;
    if (client == null || !_auth.isAuthenticated) return;
    await client.rpc('block_user', params: {'target_user_id': targetUserId});
    await loadAll();
  }

  Future<void> unblockUser(String targetUserId) async {
    final client = SupabaseService.instance.client;
    if (client == null || !_auth.isAuthenticated) return;
    await client
        .from('blocked_users')
        .delete()
        .eq('blocker_id', _uid)
        .eq('blocked_id', targetUserId);
    await loadAll();
  }

  Future<void> markNotificationRead(String id) async {
    state = state.copyWith(
      notifications: state.notifications
          .map((n) => n.id == id ? n.copyWith(isRead: true) : n)
          .toList(),
    );
    final client = SupabaseService.instance.client;
    if (client != null && _auth.isAuthenticated) {
      await client.from('notifications').update({'is_read': true}).eq('id', id);
    }
  }

  Future<void> markAllNotificationsRead() async {
    state = state.copyWith(
      notifications: state.notifications.map((n) => n.copyWith(isRead: true)).toList(),
    );
    final client = SupabaseService.instance.client;
    if (client != null && _auth.isAuthenticated) {
      await client
          .from('notifications')
          .update({'is_read': true})
          .eq('user_id', _uid)
          .eq('is_read', false);
    }
  }

  /// Fetches real community & friends rating comparisons for the user's rated games.
  /// Never fabricates averages when cloud data is absent or sample size is insufficient.
  Future<List<RatingComparisonEntry>> fetchRatingComparisons(
    List<UserGame> myLibrary,
  ) async {
    final myRated = myLibrary.where((g) => g.numericRating != null).toList();
    if (myRated.isEmpty) return const [];

    final client = SupabaseService.instance.client;
    if (client == null || !_auth.isAuthenticated) {
      return myRated
          .map((ug) => RatingComparisonEntry(
                game: ug.game,
                myRating: ug.numericRating!,
              ))
          .toList();
    }

    final gameIds = myRated.map((g) => g.gameId).toList();
    final friendIds = state.friends.map((f) => f.id).toSet();

    final rows = await client
        .from('user_games')
        .select('game_id, user_id, numeric_rating')
        .inFilter('game_id', gameIds)
        .not('numeric_rating', 'is', null);

    final byGame = <String, List<Map<String, dynamic>>>{};
    for (final r in (rows as List<dynamic>)) {
      final m = r as Map<String, dynamic>;
      final gid = m['game_id'].toString();
      byGame.putIfAbsent(gid, () => []).add(m);
    }

    return myRated.map((ug) {
      final entries = byGame[ug.gameId] ?? const [];
      final communityRatings = entries
          .map((e) => (e['numeric_rating'] as num).toDouble())
          .toList();
      final friendRatings = entries
          .where((e) => friendIds.contains(e['user_id'].toString()))
          .map((e) => (e['numeric_rating'] as num).toDouble())
          .toList();

      return RatingComparisonEntry(
        game: ug.game,
        myRating: ug.numericRating!,
        communityAverage: communityRatings.isEmpty
            ? null
            : communityRatings.reduce((a, b) => a + b) / communityRatings.length,
        communityCount: communityRatings.length,
        friendsAverage: friendRatings.isEmpty
            ? null
            : friendRatings.reduce((a, b) => a + b) / friendRatings.length,
        friendsCount: friendRatings.length,
      );
    }).toList();
  }

  /// Fetch another user's public profile bundle (enforced by Supabase RLS).
  Future<FriendProfileBundle> fetchUserProfileBundle(String targetUserId) async {
    final client = SupabaseService.instance.client;
    if (client == null || !_auth.isAuthenticated) {
      throw StateError('Supabase connection is required to view remote profiles.');
    }

    final profRow = await client
        .from('profiles')
        .select()
        .eq('id', targetUserId)
        .maybeSingle();
    if (profRow == null) {
      throw StateError('This profile is private or unavailable.');
    }

    final gamesRows = await client
        .from('user_games')
        .select('*, games(*)')
        .eq('user_id', targetUserId)
        .order('updated_at', ascending: false);

    final reviewRows = await client
        .from('game_reviews')
        .select('*, games(*)')
        .eq('user_id', targetUserId)
        .order('reviewed_at', ascending: false);

    final featuredRows = await client
        .from('featured_trophies')
        .select()
        .eq('user_id', targetUserId)
        .order('display_order');

    final psnRow = await client
        .from('connected_accounts')
        .select()
        .eq('user_id', targetUserId)
        .eq('provider', 'psn')
        .maybeSingle();

    final gotyRows = await client
        .from('game_of_the_year')
        .select('*, games(*)')
        .eq('user_id', targetUserId)
        .order('year', ascending: false)
        .limit(1);

    return FriendProfileBundle(
      profile: UserProfile.fromJson(profRow),
      psnAccount: psnRow != null ? ConnectedPsnAccount.fromJson(psnRow) : null,
      games: (gamesRows as List<dynamic>)
          .map((e) => UserGame.fromJson(e as Map<String, dynamic>))
          .toList(),
      reviews: (reviewRows as List<dynamic>)
          .map((e) => GameReview.fromJson(e as Map<String, dynamic>))
          .toList(),
      featuredTrophies: (featuredRows as List<dynamic>)
          .map((e) => FeaturedTrophy.fromJson(e as Map<String, dynamic>))
          .toList(),
      latestGoty: (gotyRows as List<dynamic>).isNotEmpty
          ? GameOfTheYear.fromJson(gotyRows.first as Map<String, dynamic>)
          : null,
    );
  }

  @override
  void dispose() {
    _notifChannel?.unsubscribe();
    super.dispose();
  }
}

class FriendProfileBundle {
  const FriendProfileBundle({
    required this.profile,
    this.psnAccount,
    this.games = const [],
    this.reviews = const [],
    this.featuredTrophies = const [],
    this.latestGoty,
  });

  final UserProfile profile;
  final ConnectedPsnAccount? psnAccount;
  final List<UserGame> games;
  final List<GameReview> reviews;
  final List<FeaturedTrophy> featuredTrophies;
  final GameOfTheYear? latestGoty;
}

final socialProvider =
    StateNotifierProvider<SocialController, SocialState>((ref) {
  final auth = ref.watch(authControllerProvider);
  return SocialController(auth);
});
