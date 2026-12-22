import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthState;
import '../features/auth/auth_controller.dart';
import '../models/compatibility.dart';
import '../models/game.dart';
import '../models/lists.dart';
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
  Future<void>? _loadInFlight;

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

  Future<void> loadAll() {
    return _loadInFlight ??= _performLoadAll().whenComplete(() {
      _loadInFlight = null;
    });
  }

  Future<void> _performLoadAll() async {
    final client = SupabaseService.instance.client;
    if (client == null || !_auth.isAuthenticated) return;

    state = state.copyWith(
      isLoading: state.activities.isEmpty && state.friends.isEmpty,
      clearError: true,
    );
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

      final rawActivities = (results[3] as List<dynamic>)
          .map((e) => SocialActivity.fromJson(e as Map<String, dynamic>))
          .toList();
      final activities = await _hydrateActivityAuthors(client, rawActivities);

      final notifications = (results[4] as List<dynamic>)
          .map((e) => AppNotification.fromJson(e as Map<String, dynamic>))
          .toList();

      if (!mounted) return;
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

  Future<List<SocialActivity>> _hydrateActivityAuthors(
    SupabaseClient client,
    List<SocialActivity> raw,
  ) async {
    final missingIds = raw
        .where((a) => a.author == null && a.userId.isNotEmpty)
        .map((a) => a.userId)
        .toSet()
        .toList();
    if (missingIds.isEmpty) return raw;

    try {
      final rows = await client
          .from('profiles')
          .select()
          .inFilter('id', missingIds);
      final map = <String, UserProfile>{};
      for (final row in (rows as List<dynamic>)) {
        final p = UserProfile.fromJson(row as Map<String, dynamic>);
        map[p.id] = p;
      }
      return raw
          .map((a) => a.author == null && map.containsKey(a.userId)
              ? SocialActivity(
                  id: a.id,
                  userId: a.userId,
                  activityType: a.activityType,
                  summary: a.summary,
                  createdAt: a.createdAt,
                  gameId: a.gameId,
                  visibility: a.visibility,
                  author: map[a.userId],
                  gameCoverUrl: a.gameCoverUrl,
                  metadata: a.metadata,
                )
              : a)
          .toList();
    } catch (_) {
      return raw;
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

    final rawNext = (rows as List<dynamic>)
        .map((e) => SocialActivity.fromJson(e as Map<String, dynamic>))
        .toList();
    final next = await _hydrateActivityAuthors(client, rawNext);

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

  /// Computes taste compatibility strictly for App Friends (not PSN friends),
  /// enforcing server-side privacy via `get_friend_compatibility` RPC with an
  /// RLS-checked fallback if migration 0009 has not yet been applied.
  Future<TasteCompatibilityResult> fetchFriendCompatibility({
    required String friendId,
    required List<UserGame> myLibrary,
  }) async {
    final client = SupabaseService.instance.client;
    if (client == null || !_auth.isAuthenticated) {
      return const TasteCompatibilityResult(
        allowed: false,
        blockedReason: 'Sign in with Supabase to compare taste with friends.',
      );
    }

    final isAppFriend = state.friends.any((f) => f.id == friendId);
    if (!isAppFriend) {
      return const TasteCompatibilityResult(
        allowed: false,
        blockedReason: 'Taste compatibility is available for App Friends only.',
      );
    }

    try {
      final res = await client.rpc(
        'get_friend_compatibility',
        params: {'target_friend_id': friendId},
      );
      if (res is Map<String, dynamic>) {
        final allowed = res['allowed'] == true;
        final sharedRaw = (res['shared_games'] as List<dynamic>?) ?? const [];
        final recsRaw = (res['recommendations'] as List<dynamic>?) ?? const [];
        return TasteCompatibilityResult(
          allowed: allowed,
          blockedReason: res['reason']?.toString(),
          sharedGames: sharedRaw
              .whereType<Map<String, dynamic>>()
              .map(SharedRatedGame.fromJson)
              .toList(),
          recommendations: recsRaw
              .whereType<Map<String, dynamic>>()
              .map(FriendRecommendation.fromJson)
              .toList(),
        );
      }
    } catch (_) {
      // Fallback using existing RLS-enforced tables if RPC 0009 is not deployed.
    }

    final bundle = await fetchUserProfileBundle(friendId);
    if (!bundle.canViewLibrary || !bundle.canViewStats) {
      return const TasteCompatibilityResult(
        allowed: false,
        blockedReason: 'This friend keeps their library or stats private.',
      );
    }

    final myById = {for (final ug in myLibrary) ug.gameId: ug};
    final shared = <SharedRatedGame>[];
    final recs = <FriendRecommendation>[];

    for (final fg in bundle.games) {
      if (fg.numericRating == null) continue;
      final mine = myById[fg.gameId];
      if (mine == null) {
        recs.add(FriendRecommendation(
          gameId: fg.gameId,
          title: fg.game.title,
          coverUrl: fg.game.coverUrl,
          friendRating: fg.numericRating!,
        ));
      } else if (mine.numericRating != null) {
        shared.add(SharedRatedGame(
          gameId: fg.gameId,
          title: fg.game.title,
          coverUrl: fg.game.coverUrl,
          myRating: mine.numericRating!,
          friendRating: fg.numericRating!,
        ));
      }
    }

    recs.sort((a, b) => b.friendRating.compareTo(a.friendRating));
    return TasteCompatibilityResult(
      allowed: true,
      sharedGames: shared,
      recommendations: recs.take(10).toList(),
    );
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

    Future<bool> checkSection(String section) async {
      try {
        final res = await client.rpc(
          'can_view_section',
          params: {
            'viewer_id': _auth.userId,
            'owner_id': targetUserId,
            'section_name': section,
          },
        );
        if (res is bool) return res;
      } catch (_) {}
      return true;
    }

    final visibility = await Future.wait([
      checkSection('library'),
      checkSection('trophies'),
      checkSection('reviews'),
      checkSection('stats'),
    ]);
    final canViewLibrary = visibility[0];
    final canViewTrophies = visibility[1];
    final canViewReviews = visibility[2];
    final canViewStats = visibility[3];

    Future<List<dynamic>> safeList(Future<List<dynamic>> future) async {
      try {
        return await future;
      } catch (_) {
        return const [];
      }
    }

    Future<Map<String, dynamic>?> safeSingle(
        Future<Map<String, dynamic>?> future) async {
      try {
        return await future;
      } catch (_) {
        return null;
      }
    }

    final results = await Future.wait([
      canViewLibrary
          ? safeList(client
              .from('user_games')
              .select('*, games(*)')
              .eq('user_id', targetUserId)
              .order('last_played_at', ascending: false, nullsFirst: false)
              .order('updated_at', ascending: false))
          : Future.value(const <dynamic>[]),
      canViewReviews
          ? safeList(client
              .from('game_reviews')
              .select('*, games(*)')
              .eq('user_id', targetUserId)
              .order('reviewed_at', ascending: false))
          : Future.value(const <dynamic>[]),
      canViewTrophies
          ? safeList(client
              .from('featured_trophies')
              .select()
              .eq('user_id', targetUserId)
              .order('display_order'))
          : Future.value(const <dynamic>[]),
      canViewTrophies
          ? safeSingle(client
              .from('connected_accounts')
              .select()
              .eq('user_id', targetUserId)
              .eq('provider', 'psn')
              .maybeSingle())
          : Future.value(null),
      canViewLibrary
          ? safeList(client
              .from('game_of_the_year')
              .select('*, games(*)')
              .eq('user_id', targetUserId)
              .order('year', ascending: false)
              .limit(1))
          : Future.value(const <dynamic>[]),
      canViewLibrary
          ? safeList(client
              .from('game_rankings')
              .select()
              .eq('user_id', targetUserId))
          : Future.value(const <dynamic>[]),
      canViewLibrary
          ? safeList(client
              .from('want_to_play')
              .select('*, games(*)')
              .eq('user_id', targetUserId)
              .order('priority', ascending: false))
          : Future.value(const <dynamic>[]),
      canViewLibrary
          ? safeList(client
              .from('anticipated_games')
              .select()
              .eq('user_id', targetUserId)
              .order('priority', ascending: false))
          : Future.value(const <dynamic>[]),
    ]);

    final gamesRows = results[0] as List<dynamic>;
    final reviewRows = results[1] as List<dynamic>;
    final featuredRows = results[2] as List<dynamic>;
    final psnRow = results[3] as Map<String, dynamic>?;
    final gotyRows = results[4] as List<dynamic>;
    final rankingRows = results[5] as List<dynamic>;
    final wantRows = results[6] as List<dynamic>;
    final anticipatedRows = results[7] as List<dynamic>;

    final tierOrder = <String, int>{};
    final rankingTiers = <String, TierRank>{};
    for (final raw in rankingRows) {
      final m = raw as Map<String, dynamic>;
      final gid = m['game_id']?.toString();
      if (gid != null) {
        tierOrder[gid] = (m['rank_position'] as num?)?.toInt() ?? 0;
        final t = TierRank.fromString(m['tier']?.toString());
        if (t != null) rankingTiers[gid] = t;
      }
    }

    final games = gamesRows.map((e) {
      var ug = UserGame.fromJson(e as Map<String, dynamic>);
      final mergedTier = ug.tier ?? rankingTiers[ug.gameId];
      if (mergedTier != ug.tier) {
        ug = ug.copyWith(tier: mergedTier);
      }
      return ug;
    }).toList();

    return FriendProfileBundle(
      profile: UserProfile.fromJson(profRow),
      psnAccount: psnRow != null ? ConnectedPsnAccount.fromJson(psnRow) : null,
      games: games,
      reviews: reviewRows
          .map((e) => GameReview.fromJson(e as Map<String, dynamic>))
          .toList(),
      featuredTrophies: featuredRows
          .map((e) => FeaturedTrophy.fromJson(e as Map<String, dynamic>))
          .toList(),
      latestGoty: gotyRows.isNotEmpty
          ? GameOfTheYear.fromJson(gotyRows.first as Map<String, dynamic>)
          : null,
      wantToPlay: wantRows
          .map((e) => WantToPlayItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      anticipated: anticipatedRows
          .map((e) => AnticipatedGame.fromJson(e as Map<String, dynamic>))
          .toList(),
      tierOrder: tierOrder,
      canViewLibrary: canViewLibrary,
      canViewTrophies: canViewTrophies,
      canViewReviews: canViewReviews,
      canViewStats: canViewStats,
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
    this.wantToPlay = const [],
    this.anticipated = const [],
    this.tierOrder = const {},
    this.canViewLibrary = true,
    this.canViewTrophies = true,
    this.canViewReviews = true,
    this.canViewStats = true,
  });

  final UserProfile profile;
  final ConnectedPsnAccount? psnAccount;
  final List<UserGame> games;
  final List<GameReview> reviews;
  final List<FeaturedTrophy> featuredTrophies;
  final GameOfTheYear? latestGoty;
  final List<WantToPlayItem> wantToPlay;
  final List<AnticipatedGame> anticipated;
  final Map<String, int> tierOrder;
  final bool canViewLibrary;
  final bool canViewTrophies;
  final bool canViewReviews;
  final bool canViewStats;

  List<UserGame> get currentlyPlayingGames =>
      games.where((g) => g.isCurrentlyPlaying).toList();

  List<UserGame> get platinumGames =>
      games.where((g) => g.isPlatinum).toList();

  List<UserGame> get completedGames =>
      games.where((g) => g.isCompletedWithoutPlatinum).toList();

  List<UserGame> get recentlyPlayedGames {
    final played = games
        .where((g) =>
            g.lastPlayedAt != null ||
            g.trophyProgress > 0 ||
            (g.playtimeMinutes ?? 0) > 0 ||
            g.isCurrentlyPlaying ||
            g.isPlatinum ||
            g.isCompletedWithoutPlatinum)
        .toList();
    played.sort((a, b) {
      final da = a.lastPlayedAt ?? a.updatedAt ?? DateTime(1990);
      final db = b.lastPlayedAt ?? b.updatedAt ?? DateTime(1990);
      return db.compareTo(da);
    });
    return played;
  }

  List<UserGame> gamesForTier(TierRank tier) {
    final target = tier.canonical;
    final list = games.where((g) => g.effectiveTier?.canonical == target).toList();
    list.sort((a, b) {
      final posA = tierOrder[a.gameId] ?? 9999;
      final posB = tierOrder[b.gameId] ?? 9999;
      if (posA != posB) return posA.compareTo(posB);
      final ra = a.numericRating ?? -1;
      final rb = b.numericRating ?? -1;
      if (ra != rb) return rb.compareTo(ra);
      return a.game.title.compareTo(b.game.title);
    });
    return list;
  }

  double? get averageRating {
    final rated = games.where((g) => g.numericRating != null).toList();
    if (rated.isEmpty) return null;
    return rated.fold<double>(0, (acc, g) => acc + g.numericRating!) /
        rated.length;
  }

  double? get averageTrophyProgress {
    if (games.isEmpty) return null;
    return games.fold<int>(0, (acc, g) => acc + g.trophyProgress) /
        games.length;
  }
}

final socialProvider =
    StateNotifierProvider<SocialController, SocialState>((ref) {
  final auth = ref.watch(authControllerProvider);
  return SocialController(auth);
});
