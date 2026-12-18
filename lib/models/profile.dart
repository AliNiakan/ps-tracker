import 'package:equatable/equatable.dart';

class UserProfile extends Equatable {
  const UserProfile({
    required this.id,
    required this.username,
    required this.displayName,
    this.psnOnlineId,
    this.avatarUrl,
    this.coverUrl,
    this.bio = '',
    this.favoriteGameId,
    this.favoriteGameTitle,
    this.favoriteGenre,
    this.createdAt,
  });

  final String id;
  final String username;
  final String displayName;
  final String? psnOnlineId;
  final String? avatarUrl;
  final String? coverUrl;
  final String bio;
  final String? favoriteGameId;
  final String? favoriteGameTitle;
  final String? favoriteGenre;
  final DateTime? createdAt;

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      id: json['id']?.toString() ?? '',
      username: json['username']?.toString() ?? 'player',
      displayName: json['display_name']?.toString() ?? 'PS Player',
      psnOnlineId: json['psn_online_id']?.toString(),
      avatarUrl: json['avatar_url']?.toString(),
      coverUrl: json['cover_url']?.toString(),
      bio: json['bio']?.toString() ?? '',
      favoriteGameId: json['favorite_game_id']?.toString(),
      favoriteGameTitle: json['favorite_game_title']?.toString(),
      favoriteGenre: json['favorite_genre']?.toString(),
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'username': username,
        'display_name': displayName,
        'psn_online_id': psnOnlineId,
        'avatar_url': avatarUrl,
        'cover_url': coverUrl,
        'bio': bio,
        'favorite_game_id': favoriteGameId,
        'favorite_genre': favoriteGenre,
      };

  UserProfile copyWith({
    String? username,
    String? displayName,
    String? psnOnlineId,
    String? avatarUrl,
    String? coverUrl,
    String? bio,
    String? favoriteGameId,
    String? favoriteGameTitle,
    String? favoriteGenre,
  }) {
    return UserProfile(
      id: id,
      username: username ?? this.username,
      displayName: displayName ?? this.displayName,
      psnOnlineId: psnOnlineId ?? this.psnOnlineId,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      coverUrl: coverUrl ?? this.coverUrl,
      bio: bio ?? this.bio,
      favoriteGameId: favoriteGameId ?? this.favoriteGameId,
      favoriteGameTitle: favoriteGameTitle ?? this.favoriteGameTitle,
      favoriteGenre: favoriteGenre ?? this.favoriteGenre,
      createdAt: createdAt,
    );
  }

  @override
  List<Object?> get props => [id, username, displayName, psnOnlineId, bio];
}

class PrivacySettings extends Equatable {
  const PrivacySettings({
    required this.userId,
    this.isProfilePublic = true,
    this.allowFriendsWhenPrivate = true,
    this.showLibrary = true,
    this.showTrophies = true,
    this.showReviews = true,
    this.showActivity = true,
    this.showFriends = true,
    this.showStats = true,
    this.showProfileDetails = true,
  });

  final String userId;
  final bool isProfilePublic;
  final bool allowFriendsWhenPrivate;
  final bool showLibrary;
  final bool showTrophies;
  final bool showReviews;
  final bool showActivity;
  final bool showFriends;
  final bool showStats;
  final bool showProfileDetails;

  factory PrivacySettings.fromJson(Map<String, dynamic> json) {
    return PrivacySettings(
      userId: json['user_id']?.toString() ?? '',
      isProfilePublic: json['is_profile_public'] ?? true,
      allowFriendsWhenPrivate: json['allow_friends_when_private'] ?? true,
      showLibrary: json['show_library'] ?? true,
      showTrophies: json['show_trophies'] ?? true,
      showReviews: json['show_reviews'] ?? true,
      showActivity: json['show_activity'] ?? true,
      showFriends: json['show_friends'] ?? true,
      showStats: json['show_stats'] ?? true,
      showProfileDetails: json['show_profile_details'] ?? true,
    );
  }

  Map<String, dynamic> toJson() => {
        'user_id': userId,
        'is_profile_public': isProfilePublic,
        'allow_friends_when_private': allowFriendsWhenPrivate,
        'show_library': showLibrary,
        'show_trophies': showTrophies,
        'show_reviews': showReviews,
        'show_activity': showActivity,
        'show_friends': showFriends,
        'show_stats': showStats,
        'show_profile_details': showProfileDetails,
      };

  bool canViewerAccess({
    required bool isOwner,
    required bool isFriend,
    required bool isBlocked,
    required String section,
  }) {
    if (isOwner) return true;
    if (isBlocked) return false;
    if (!isProfilePublic && !(allowFriendsWhenPrivate && isFriend)) {
      return false;
    }
    return switch (section) {
      'profile' => showProfileDetails,
      'library' => showLibrary,
      'trophies' => showTrophies,
      'reviews' => showReviews,
      'activity' => showActivity,
      'friends' => showFriends,
      'stats' => showStats,
      _ => isProfilePublic,
    };
  }

  PrivacySettings copyWith({
    bool? isProfilePublic,
    bool? allowFriendsWhenPrivate,
    bool? showLibrary,
    bool? showTrophies,
    bool? showReviews,
    bool? showActivity,
    bool? showFriends,
    bool? showStats,
    bool? showProfileDetails,
  }) {
    return PrivacySettings(
      userId: userId,
      isProfilePublic: isProfilePublic ?? this.isProfilePublic,
      allowFriendsWhenPrivate:
          allowFriendsWhenPrivate ?? this.allowFriendsWhenPrivate,
      showLibrary: showLibrary ?? this.showLibrary,
      showTrophies: showTrophies ?? this.showTrophies,
      showReviews: showReviews ?? this.showReviews,
      showActivity: showActivity ?? this.showActivity,
      showFriends: showFriends ?? this.showFriends,
      showStats: showStats ?? this.showStats,
      showProfileDetails: showProfileDetails ?? this.showProfileDetails,
    );
  }

  @override
  List<Object?> get props => [
        userId,
        isProfilePublic,
        allowFriendsWhenPrivate,
        showLibrary,
        showTrophies,
        showReviews,
        showActivity,
        showFriends,
        showStats,
        showProfileDetails,
      ];
}

class ConnectedPsnAccount extends Equatable {
  const ConnectedPsnAccount({
    required this.id,
    required this.userId,
    required this.onlineId,
    this.accountId,
    this.avatarUrl,
    this.aboutMe,
    this.isPlus,
    this.trophyLevel = 1,
    this.trophyProgress = 0,
    this.platinumCount = 0,
    this.goldCount = 0,
    this.silverCount = 0,
    this.bronzeCount = 0,
    this.isVerified = false,
    this.syncStatus = 'idle',
    this.syncError,
    this.lastSyncedAt,
  });

  final String id;
  final String userId;
  final String? accountId;
  final String onlineId;
  final String? avatarUrl;
  final String? aboutMe;
  final bool? isPlus;
  final int trophyLevel;
  final int trophyProgress;
  final int platinumCount;
  final int goldCount;
  final int silverCount;
  final int bronzeCount;
  final bool isVerified;
  final String syncStatus;
  final String? syncError;
  final DateTime? lastSyncedAt;

  int get totalTrophies =>
      platinumCount + goldCount + silverCount + bronzeCount;

  factory ConnectedPsnAccount.fromJson(Map<String, dynamic> json) {
    return ConnectedPsnAccount(
      id: json['id']?.toString() ?? '',
      userId: json['user_id']?.toString() ?? '',
      accountId: json['account_id']?.toString(),
      onlineId: json['online_id']?.toString() ?? '',
      avatarUrl: json['avatar_url']?.toString(),
      aboutMe: json['about_me']?.toString(),
      isPlus: json['is_plus'] as bool?,
      trophyLevel: (json['trophy_level'] as num?)?.toInt() ?? 1,
      trophyProgress: (json['trophy_progress'] as num?)?.toInt() ?? 0,
      platinumCount: (json['platinum_count'] as num?)?.toInt() ?? 0,
      goldCount: (json['gold_count'] as num?)?.toInt() ?? 0,
      silverCount: (json['silver_count'] as num?)?.toInt() ?? 0,
      bronzeCount: (json['bronze_count'] as num?)?.toInt() ?? 0,
      isVerified: json['is_verified'] == true,
      syncStatus: json['sync_status']?.toString() ?? 'idle',
      syncError: json['sync_error']?.toString(),
      lastSyncedAt: json['last_synced_at'] != null
          ? DateTime.tryParse(json['last_synced_at'].toString())
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'user_id': userId,
        'account_id': accountId,
        'online_id': onlineId,
        'avatar_url': avatarUrl,
        'about_me': aboutMe,
        'is_plus': isPlus,
        'trophy_level': trophyLevel,
        'trophy_progress': trophyProgress,
        'platinum_count': platinumCount,
        'gold_count': goldCount,
        'silver_count': silverCount,
        'bronze_count': bronzeCount,
        'is_verified': isVerified,
        'sync_status': syncStatus,
        'sync_error': syncError,
        'last_synced_at': lastSyncedAt?.toIso8601String(),
      };

  @override
  List<Object?> get props => [
        id,
        userId,
        onlineId,
        trophyLevel,
        platinumCount,
        goldCount,
        silverCount,
        bronzeCount,
        isVerified,
      ];
}
