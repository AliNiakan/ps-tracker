import 'package:equatable/equatable.dart';
import 'profile.dart';

enum FriendRequestStatus {
  pending('pending'),
  accepted('accepted'),
  rejected('rejected'),
  cancelled('cancelled');

  const FriendRequestStatus(this.value);
  final String value;

  static FriendRequestStatus fromString(String? raw) {
    return FriendRequestStatus.values.firstWhere(
      (e) => e.value == raw,
      orElse: () => FriendRequestStatus.pending,
    );
  }
}

class FriendRequest extends Equatable {
  const FriendRequest({
    required this.id,
    required this.senderId,
    required this.receiverId,
    required this.status,
    required this.createdAt,
    this.otherUser,
  });

  final String id;
  final String senderId;
  final String receiverId;
  final FriendRequestStatus status;
  final DateTime createdAt;
  final UserProfile? otherUser;

  bool isIncomingFor(String userId) => receiverId == userId;
  bool isOutgoingFor(String userId) => senderId == userId;

  factory FriendRequest.fromJson(
    Map<String, dynamic> json, {
    UserProfile? otherUser,
  }) {
    return FriendRequest(
      id: json['id']?.toString() ?? '',
      senderId: json['sender_id']?.toString() ?? '',
      receiverId: json['receiver_id']?.toString() ?? '',
      status: FriendRequestStatus.fromString(json['status']?.toString()),
      createdAt: json['created_at'] != null
          ? (DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now())
          : DateTime.now(),
      otherUser: otherUser,
    );
  }

  @override
  List<Object?> get props => [id, senderId, receiverId, status];
}

enum ActivityType {
  earnedPlatinum('earned_platinum', 'Earned Platinum'),
  completedGame('completed_game', 'Completed Game'),
  startedGame('started_game', 'Started Playing'),
  ratedGame('rated_game', 'Rated Game'),
  publishedReview('published_review', 'Published Review'),
  updatedGoty('updated_goty', 'Updated GOTY'),
  reachedGoal('reached_goal', 'Reached Goal');

  const ActivityType(this.value, this.label);
  final String value;
  final String label;

  static ActivityType fromString(String? raw) {
    return ActivityType.values.firstWhere(
      (e) => e.value == raw,
      orElse: () => ActivityType.startedGame,
    );
  }
}

class SocialActivity extends Equatable {
  const SocialActivity({
    required this.id,
    required this.userId,
    required this.activityType,
    required this.summary,
    required this.createdAt,
    this.gameId,
    this.visibility = 'friends',
    this.author,
    this.gameCoverUrl,
    this.metadata = const {},
  });

  final String id;
  final String userId;
  final ActivityType activityType;
  final String? gameId;
  final String summary;
  final String visibility;
  final DateTime createdAt;
  final UserProfile? author;
  final String? gameCoverUrl;
  final Map<String, dynamic> metadata;

  factory SocialActivity.fromJson(Map<String, dynamic> json) {
    final prof = json['profiles'] as Map<String, dynamic>?;
    final game = json['games'] as Map<String, dynamic>?;
    return SocialActivity(
      id: json['id']?.toString() ?? '',
      userId: json['user_id']?.toString() ?? '',
      activityType: ActivityType.fromString(json['activity_type']?.toString()),
      gameId: json['game_id']?.toString(),
      summary: json['summary']?.toString() ?? '',
      visibility: json['visibility']?.toString() ?? 'friends',
      createdAt: json['created_at'] != null
          ? (DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now())
          : DateTime.now(),
      author: prof != null ? UserProfile.fromJson(prof) : null,
      gameCoverUrl: game?['cover_url']?.toString(),
      metadata: (json['metadata'] as Map<String, dynamic>?) ?? const {},
    );
  }

  @override
  List<Object?> get props => [id, userId, activityType, summary, createdAt];
}

class AppNotification extends Equatable {
  const AppNotification({
    required this.id,
    required this.userId,
    required this.notificationType,
    required this.title,
    required this.body,
    required this.createdAt,
    this.actorId,
    this.referenceId,
    this.isRead = false,
  });

  final String id;
  final String userId;
  final String? actorId;
  final String notificationType;
  final String title;
  final String body;
  final String? referenceId;
  final bool isRead;
  final DateTime createdAt;

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    return AppNotification(
      id: json['id']?.toString() ?? '',
      userId: json['user_id']?.toString() ?? '',
      actorId: json['actor_id']?.toString(),
      notificationType: json['notification_type']?.toString() ?? 'social_activity',
      title: json['title']?.toString() ?? '',
      body: json['body']?.toString() ?? '',
      referenceId: json['reference_id']?.toString(),
      isRead: json['is_read'] == true,
      createdAt: json['created_at'] != null
          ? (DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now())
          : DateTime.now(),
    );
  }

  AppNotification copyWith({bool? isRead}) {
    return AppNotification(
      id: id,
      userId: userId,
      actorId: actorId,
      notificationType: notificationType,
      title: title,
      body: body,
      referenceId: referenceId,
      isRead: isRead ?? this.isRead,
      createdAt: createdAt,
    );
  }

  @override
  List<Object?> get props => [id, userId, title, isRead, createdAt];
}
