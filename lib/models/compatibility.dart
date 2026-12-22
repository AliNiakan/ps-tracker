class SharedRatedGame {
  const SharedRatedGame({
    required this.gameId,
    required this.title,
    required this.myRating,
    required this.friendRating,
    this.coverUrl,
  });

  final String gameId;
  final String title;
  final String? coverUrl;
  final double myRating;
  final double friendRating;

  double get absDiff => (myRating - friendRating).abs();

  factory SharedRatedGame.fromJson(Map<String, dynamic> json) {
    return SharedRatedGame(
      gameId: json['game_id']?.toString() ?? '',
      title: json['title']?.toString() ?? 'Unknown Game',
      coverUrl: json['cover_url']?.toString(),
      myRating: (json['my_rating'] as num).toDouble(),
      friendRating: (json['friend_rating'] as num).toDouble(),
    );
  }
}

class FriendRecommendation {
  const FriendRecommendation({
    required this.gameId,
    required this.title,
    required this.friendRating,
    this.coverUrl,
  });

  final String gameId;
  final String title;
  final String? coverUrl;
  final double friendRating;

  factory FriendRecommendation.fromJson(Map<String, dynamic> json) {
    return FriendRecommendation(
      gameId: json['game_id']?.toString() ?? '',
      title: json['title']?.toString() ?? 'Unknown Game',
      coverUrl: json['cover_url']?.toString(),
      friendRating: (json['friend_rating'] as num).toDouble(),
    );
  }
}

class TasteCompatibilityResult {
  const TasteCompatibilityResult({
    this.allowed = true,
    this.blockedReason,
    this.sharedGames = const [],
    this.recommendations = const [],
  });

  static const int minimumSharedGames = 5;

  final bool allowed;
  final String? blockedReason;
  final List<SharedRatedGame> sharedGames;
  final List<FriendRecommendation> recommendations;

  int get sharedCount => sharedGames.length;
  bool get hasEnoughGames => sharedCount >= minimumSharedGames;

  /// Score = 100 - (average absolute rating difference / 9 × 100), clamped 0..100.
  static double computeScore(List<SharedRatedGame> games) {
    if (games.isEmpty) return 0;
    final avgDiff =
        games.fold<double>(0, (acc, g) => acc + g.absDiff) / games.length;
    return (100.0 - (avgDiff / 9.0 * 100.0)).clamp(0.0, 100.0);
  }

  double? get score => hasEnoughGames ? computeScore(sharedGames) : null;

  List<SharedRatedGame> get biggestDisagreements {
    final sorted = [...sharedGames]
      ..sort((a, b) => b.absDiff.compareTo(a.absDiff));
    return sorted.take(5).toList();
  }
}
