import 'package:equatable/equatable.dart';
import 'game.dart';

class AnticipatedGame extends Equatable {
  const AnticipatedGame({
    required this.id,
    required this.userId,
    required this.title,
    this.gameId,
    this.coverUrl,
    this.expectedReleaseDate,
    this.releaseWindowLabel,
    this.platform = 'PS5',
    this.priority = 3,
    this.notes = '',
  });

  final String id;
  final String userId;
  final String? gameId;
  final String title;
  final String? coverUrl;
  final DateTime? expectedReleaseDate;
  final String? releaseWindowLabel;
  final String platform;
  final int priority;
  final String notes;

  factory AnticipatedGame.fromJson(Map<String, dynamic> json) {
    return AnticipatedGame(
      id: json['id']?.toString() ?? '',
      userId: json['user_id']?.toString() ?? '',
      gameId: json['game_id']?.toString(),
      title: json['title']?.toString() ?? '',
      coverUrl: json['cover_url']?.toString(),
      expectedReleaseDate: json['expected_release_date'] != null
          ? DateTime.tryParse(json['expected_release_date'].toString())
          : null,
      releaseWindowLabel: json['release_window_label']?.toString(),
      platform: json['platform']?.toString() ?? 'PS5',
      priority: (json['priority'] as num?)?.toInt() ?? 3,
      notes: json['notes']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'user_id': userId,
        'game_id': gameId,
        'title': title,
        'cover_url': coverUrl,
        'expected_release_date':
            expectedReleaseDate?.toIso8601String().split('T').first,
        'release_window_label': releaseWindowLabel,
        'platform': platform,
        'priority': priority,
        'notes': notes,
      };

  @override
  List<Object?> get props => [id, userId, title, expectedReleaseDate, priority];
}

class WantToPlayItem extends Equatable {
  const WantToPlayItem({
    required this.id,
    required this.userId,
    required this.gameId,
    required this.game,
    this.platform = 'PS5',
    this.priority = 3,
    this.notes = '',
  });

  final String id;
  final String userId;
  final String gameId;
  final Game game;
  final String platform;
  final int priority;
  final String notes;

  factory WantToPlayItem.fromJson(Map<String, dynamic> json, {Game? game}) {
    final nestedGame = json['games'] is Map<String, dynamic>
        ? Game.fromJson(json['games'] as Map<String, dynamic>)
        : game ??
            Game(
              id: json['game_id']?.toString() ?? '',
              title: json['title']?.toString() ?? 'Game',
            );
    return WantToPlayItem(
      id: json['id']?.toString() ?? '',
      userId: json['user_id']?.toString() ?? '',
      gameId: json['game_id']?.toString() ?? nestedGame.id,
      game: nestedGame,
      platform: json['platform']?.toString() ?? 'PS5',
      priority: (json['priority'] as num?)?.toInt() ?? 3,
      notes: json['notes']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'user_id': userId,
        'game_id': gameId,
        'platform': platform,
        'priority': priority,
        'notes': notes,
      };

  @override
  List<Object?> get props => [id, userId, gameId, priority];
}

class ReplayItem extends Equatable {
  const ReplayItem({
    required this.id,
    required this.userId,
    required this.gameId,
    required this.game,
    this.sortOrder = 0,
    this.reason = '',
    this.targetDate,
  });

  final String id;
  final String userId;
  final String gameId;
  final Game game;
  final int sortOrder;
  final String reason;
  final DateTime? targetDate;

  factory ReplayItem.fromJson(Map<String, dynamic> json, {Game? game}) {
    final nestedGame = json['games'] is Map<String, dynamic>
        ? Game.fromJson(json['games'] as Map<String, dynamic>)
        : game ??
            Game(
              id: json['game_id']?.toString() ?? '',
              title: 'Game',
            );
    return ReplayItem(
      id: json['id']?.toString() ?? '',
      userId: json['user_id']?.toString() ?? '',
      gameId: json['game_id']?.toString() ?? nestedGame.id,
      game: nestedGame,
      sortOrder: (json['sort_order'] as num?)?.toInt() ?? 0,
      reason: json['reason']?.toString() ?? '',
      targetDate: json['target_date'] != null
          ? DateTime.tryParse(json['target_date'].toString())
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'user_id': userId,
        'game_id': gameId,
        'sort_order': sortOrder,
        'reason': reason,
        'target_date': targetDate?.toIso8601String().split('T').first,
      };

  @override
  List<Object?> get props => [id, userId, gameId, sortOrder];
}

class GameOfTheYear extends Equatable {
  const GameOfTheYear({
    required this.id,
    required this.userId,
    required this.year,
    required this.gameId,
    required this.game,
    this.notes = '',
  });

  final String id;
  final String userId;
  final int year;
  final String gameId;
  final Game game;
  final String notes;

  factory GameOfTheYear.fromJson(Map<String, dynamic> json, {Game? game}) {
    final nestedGame = json['games'] is Map<String, dynamic>
        ? Game.fromJson(json['games'] as Map<String, dynamic>)
        : game ??
            Game(
              id: json['game_id']?.toString() ?? '',
              title: 'Game',
            );
    return GameOfTheYear(
      id: json['id']?.toString() ?? '',
      userId: json['user_id']?.toString() ?? '',
      year: (json['year'] as num?)?.toInt() ?? DateTime.now().year,
      gameId: json['game_id']?.toString() ?? nestedGame.id,
      game: nestedGame,
      notes: json['notes']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'user_id': userId,
        'year': year,
        'game_id': gameId,
        'notes': notes,
      };

  @override
  List<Object?> get props => [id, userId, year, gameId];
}

enum GoalType {
  platinumCount('platinum_count', 'Platinum Trophies'),
  completeCount('complete_count', 'Completed Games'),
  trophyCount('trophy_count', 'Total Trophies'),
  finishGame('finish_game', 'Finish a Game'),
  custom('custom', 'Custom Goal');

  const GoalType(this.value, this.label);
  final String value;
  final String label;

  static GoalType fromString(String? raw) {
    return GoalType.values.firstWhere(
      (e) => e.value == raw,
      orElse: () => GoalType.custom,
    );
  }
}

class GamingGoal extends Equatable {
  const GamingGoal({
    required this.id,
    required this.userId,
    required this.title,
    this.goalType = GoalType.custom,
    this.targetValue = 1,
    this.currentValue = 0,
    this.targetGameId,
    this.deadline,
    this.isCompleted = false,
    this.completedAt,
  });

  final String id;
  final String userId;
  final String title;
  final GoalType goalType;
  final int targetValue;
  final int currentValue;
  final String? targetGameId;
  final DateTime? deadline;
  final bool isCompleted;
  final DateTime? completedAt;

  double get progressRatio {
    if (isCompleted) return 1.0;
    if (targetValue <= 0) return 0.0;
    return (currentValue / targetValue).clamp(0.0, 1.0);
  }

  factory GamingGoal.fromJson(Map<String, dynamic> json) {
    return GamingGoal(
      id: json['id']?.toString() ?? '',
      userId: json['user_id']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      goalType: GoalType.fromString(json['goal_type']?.toString()),
      targetValue: (json['target_value'] as num?)?.toInt() ?? 1,
      currentValue: (json['current_value'] as num?)?.toInt() ?? 0,
      targetGameId: json['target_game_id']?.toString(),
      deadline: json['deadline'] != null
          ? DateTime.tryParse(json['deadline'].toString())
          : null,
      isCompleted: json['is_completed'] == true,
      completedAt: json['completed_at'] != null
          ? DateTime.tryParse(json['completed_at'].toString())
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'user_id': userId,
        'title': title,
        'goal_type': goalType.value,
        'target_value': targetValue,
        'current_value': currentValue,
        'target_game_id': targetGameId,
        'deadline': deadline?.toIso8601String().split('T').first,
        'is_completed': isCompleted,
        'completed_at': completedAt?.toIso8601String(),
      };

  GamingGoal copyWith({
    String? title,
    GoalType? goalType,
    int? targetValue,
    int? currentValue,
    DateTime? deadline,
    bool? isCompleted,
    DateTime? completedAt,
  }) {
    return GamingGoal(
      id: id,
      userId: userId,
      title: title ?? this.title,
      goalType: goalType ?? this.goalType,
      targetValue: targetValue ?? this.targetValue,
      currentValue: currentValue ?? this.currentValue,
      targetGameId: targetGameId,
      deadline: deadline ?? this.deadline,
      isCompleted: isCompleted ?? this.isCompleted,
      completedAt: completedAt ?? this.completedAt,
    );
  }

  @override
  List<Object?> get props => [id, userId, title, currentValue, targetValue, isCompleted];
}

class GamingJournalEntry extends Equatable {
  const GamingJournalEntry({
    required this.id,
    required this.userId,
    required this.gameTitle,
    required this.entryDate,
    required this.title,
    required this.content,
    this.gameId,
    this.imageUrl,
    this.notes = '',
  });

  final String id;
  final String userId;
  final String? gameId;
  final String gameTitle;
  final DateTime entryDate;
  final String title;
  final String content;
  final String? imageUrl;
  final String notes;

  factory GamingJournalEntry.fromJson(Map<String, dynamic> json) {
    return GamingJournalEntry(
      id: json['id']?.toString() ?? '',
      userId: json['user_id']?.toString() ?? '',
      gameId: json['game_id']?.toString(),
      gameTitle: json['game_title']?.toString() ?? '',
      entryDate: json['entry_date'] != null
          ? (DateTime.tryParse(json['entry_date'].toString()) ?? DateTime.now())
          : DateTime.now(),
      title: json['title']?.toString() ?? '',
      content: json['content']?.toString() ?? '',
      imageUrl: json['image_url']?.toString(),
      notes: json['notes']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'user_id': userId,
        'game_id': gameId,
        'game_title': gameTitle,
        'entry_date': entryDate.toIso8601String().split('T').first,
        'title': title,
        'content': content,
        'image_url': imageUrl,
        'notes': notes,
      };

  @override
  List<Object?> get props => [id, userId, gameTitle, entryDate, title];
}
