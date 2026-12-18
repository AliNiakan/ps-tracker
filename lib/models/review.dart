import 'package:equatable/equatable.dart';
import 'game.dart';
import 'user_game.dart';

class GameReview extends Equatable {
  const GameReview({
    required this.id,
    required this.userId,
    required this.gameId,
    required this.title,
    required this.body,
    required this.reviewedAt,
    this.numericRating,
    this.tier,
    this.hasSpoilers = false,
    this.isFeatured = false,
    this.game,
    this.authorName,
    this.authorAvatarUrl,
  });

  final String id;
  final String userId;
  final String gameId;
  final double? numericRating;
  final TierRank? tier;
  final String title;
  final String body;
  final bool hasSpoilers;
  final bool isFeatured;
  final DateTime reviewedAt;
  final Game? game;
  final String? authorName;
  final String? authorAvatarUrl;

  factory GameReview.fromJson(Map<String, dynamic> json) {
    final profile = json['profiles'] as Map<String, dynamic>?;
    final gameJson = json['games'] as Map<String, dynamic>?;
    return GameReview(
      id: json['id']?.toString() ?? '',
      userId: json['user_id']?.toString() ?? '',
      gameId: json['game_id']?.toString() ?? '',
      numericRating: (json['numeric_rating'] as num?)?.toDouble(),
      tier: TierRank.fromString(json['tier']?.toString()),
      title: json['title']?.toString() ?? '',
      body: json['body']?.toString() ?? '',
      hasSpoilers: json['has_spoilers'] == true,
      isFeatured: json['is_featured'] == true,
      reviewedAt: json['reviewed_at'] != null
          ? (DateTime.tryParse(json['reviewed_at'].toString()) ?? DateTime.now())
          : DateTime.now(),
      game: gameJson != null ? Game.fromJson(gameJson) : null,
      authorName: profile?['display_name']?.toString(),
      authorAvatarUrl: profile?['avatar_url']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'user_id': userId,
        'game_id': gameId,
        'numeric_rating': numericRating,
        'tier': tier?.value,
        'title': title,
        'body': body,
        'has_spoilers': hasSpoilers,
        'is_featured': isFeatured,
        'reviewed_at': reviewedAt.toIso8601String(),
      };

  GameReview copyWith({
    double? numericRating,
    TierRank? tier,
    String? title,
    String? body,
    bool? hasSpoilers,
    bool? isFeatured,
    DateTime? reviewedAt,
  }) {
    return GameReview(
      id: id,
      userId: userId,
      gameId: gameId,
      numericRating: numericRating ?? this.numericRating,
      tier: tier ?? this.tier,
      title: title ?? this.title,
      body: body ?? this.body,
      hasSpoilers: hasSpoilers ?? this.hasSpoilers,
      isFeatured: isFeatured ?? this.isFeatured,
      reviewedAt: reviewedAt ?? this.reviewedAt,
      game: game,
      authorName: authorName,
      authorAvatarUrl: authorAvatarUrl,
    );
  }

  @override
  List<Object?> get props => [id, userId, gameId, title, numericRating, tier];
}

class RatingComparisonEntry extends Equatable {
  const RatingComparisonEntry({
    required this.game,
    required this.myRating,
    this.communityAverage,
    this.communityCount = 0,
    this.friendsAverage,
    this.friendsCount = 0,
  });

  final Game game;
  final double myRating;
  final double? communityAverage;
  final int communityCount;
  final double? friendsAverage;
  final int friendsCount;

  /// Only surface community average if sample size >= 3 to avoid misleading stats.
  bool get hasSufficientCommunitySample =>
      communityAverage != null && communityCount >= 3;

  double? get communityDelta =>
      hasSufficientCommunitySample ? (myRating - communityAverage!) : null;

  double? get friendsDelta =>
      (friendsAverage != null && friendsCount >= 1)
          ? (myRating - friendsAverage!)
          : null;

  bool get isSignificantDisagreement =>
      (communityDelta != null && communityDelta!.abs() >= 1.5) ||
      (friendsDelta != null && friendsDelta!.abs() >= 1.5);

  @override
  List<Object?> get props =>
      [game.id, myRating, communityAverage, communityCount, friendsAverage, friendsCount];
}
