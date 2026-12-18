import 'package:equatable/equatable.dart';
import 'game.dart';

enum GameStatus {
  playing('playing', 'Playing'),
  completed('completed', 'Completed'),
  platinumed('platinumed', 'Platinumed'),
  replaying('replaying', 'Replaying'),
  backlog('backlog', 'Backlog'),
  onHold('on_hold', 'On Hold'),
  wantToPlay('want_to_play', 'Want to Play'),
  dropped('dropped', 'Dropped');

  const GameStatus(this.value, this.label);
  final String value;
  final String label;

  static GameStatus fromString(String? raw) {
    return GameStatus.values.firstWhere(
      (e) => e.value == raw,
      orElse: () => GameStatus.backlog,
    );
  }
}

enum TierRank {
  s('S', 'S Tier'),
  a('A', 'A Tier'),
  b('B', 'B Tier'),
  c('C', 'C Tier'),
  d('D', 'D Tier');

  const TierRank(this.value, this.label);
  final String value;
  final String label;

  static TierRank? fromString(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    for (final tier in TierRank.values) {
      if (tier.value == raw.toUpperCase()) return tier;
    }
    return null;
  }
}

class UserGame extends Equatable {
  const UserGame({
    required this.id,
    required this.userId,
    required this.gameId,
    required this.game,
    this.status = GameStatus.backlog,
    this.platform = 'PS5',
    this.numericRating,
    this.tier,
    this.playtimeMinutes,
    this.lastPlayedAt,
    this.earnedPlatinum = 0,
    this.earnedGold = 0,
    this.earnedSilver = 0,
    this.earnedBronze = 0,
    this.totalPlatinum = 0,
    this.totalGold = 0,
    this.totalSilver = 0,
    this.totalBronze = 0,
    this.trophyProgress = 0,
    this.isPsnVerified = false,
    this.psnNpCommId,
    this.notes = '',
    this.startedAt,
    this.completedAt,
    this.updatedAt,
  });

  final String id;
  final String userId;
  final String gameId;
  final Game game;
  final GameStatus status;
  final String platform;
  final double? numericRating;
  final TierRank? tier;
  final int? playtimeMinutes;
  final DateTime? lastPlayedAt;
  final int earnedPlatinum;
  final int earnedGold;
  final int earnedSilver;
  final int earnedBronze;
  final int totalPlatinum;
  final int totalGold;
  final int totalSilver;
  final int totalBronze;
  final int trophyProgress;
  final bool isPsnVerified;
  final String? psnNpCommId;
  final String notes;
  final DateTime? startedAt;
  final DateTime? completedAt;
  final DateTime? updatedAt;

  int get totalEarnedTrophies =>
      earnedPlatinum + earnedGold + earnedSilver + earnedBronze;

  int get totalDefinedTrophies =>
      totalPlatinum + totalGold + totalSilver + totalBronze;

  bool get isNearCompletion =>
      trophyProgress >= 75 && trophyProgress < 100;

  factory UserGame.fromJson(Map<String, dynamic> json, {Game? game}) {
    final nestedGame = json['games'] is Map<String, dynamic>
        ? Game.fromJson(json['games'] as Map<String, dynamic>)
        : game ??
            Game(
              id: json['game_id']?.toString() ?? '',
              title: json['game_title']?.toString() ?? 'Unknown Game',
            );

    return UserGame(
      id: json['id']?.toString() ?? '',
      userId: json['user_id']?.toString() ?? '',
      gameId: json['game_id']?.toString() ?? nestedGame.id,
      game: nestedGame,
      status: GameStatus.fromString(json['status']?.toString()),
      platform: json['platform']?.toString() ?? 'PS5',
      numericRating: (json['numeric_rating'] as num?)?.toDouble(),
      tier: TierRank.fromString(json['tier']?.toString()),
      playtimeMinutes: (json['playtime_minutes'] as num?)?.toInt(),
      lastPlayedAt: json['last_played_at'] != null
          ? DateTime.tryParse(json['last_played_at'].toString())
          : null,
      earnedPlatinum: (json['earned_platinum'] as num?)?.toInt() ?? 0,
      earnedGold: (json['earned_gold'] as num?)?.toInt() ?? 0,
      earnedSilver: (json['earned_silver'] as num?)?.toInt() ?? 0,
      earnedBronze: (json['earned_bronze'] as num?)?.toInt() ?? 0,
      totalPlatinum: (json['total_platinum'] as num?)?.toInt() ?? 0,
      totalGold: (json['total_gold'] as num?)?.toInt() ?? 0,
      totalSilver: (json['total_silver'] as num?)?.toInt() ?? 0,
      totalBronze: (json['total_bronze'] as num?)?.toInt() ?? 0,
      trophyProgress: (json['trophy_progress'] as num?)?.toInt() ?? 0,
      isPsnVerified: json['is_psn_verified'] == true,
      psnNpCommId: json['psn_np_comm_id']?.toString(),
      notes: json['notes']?.toString() ?? '',
      startedAt: json['started_at'] != null
          ? DateTime.tryParse(json['started_at'].toString())
          : null,
      completedAt: json['completed_at'] != null
          ? DateTime.tryParse(json['completed_at'].toString())
          : null,
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'].toString())
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'user_id': userId,
        'game_id': gameId,
        'status': status.value,
        'platform': platform,
        'numeric_rating': numericRating,
        'tier': tier?.value,
        'playtime_minutes': playtimeMinutes,
        'last_played_at': lastPlayedAt?.toIso8601String(),
        'earned_platinum': earnedPlatinum,
        'earned_gold': earnedGold,
        'earned_silver': earnedSilver,
        'earned_bronze': earnedBronze,
        'total_platinum': totalPlatinum,
        'total_gold': totalGold,
        'total_silver': totalSilver,
        'total_bronze': totalBronze,
        'trophy_progress': trophyProgress,
        'is_psn_verified': isPsnVerified,
        'psn_np_comm_id': psnNpCommId,
        'notes': notes,
        'started_at': startedAt?.toIso8601String().split('T').first,
        'completed_at': completedAt?.toIso8601String().split('T').first,
      };

  UserGame copyWith({
    String? id,
    String? userId,
    String? gameId,
    Game? game,
    GameStatus? status,
    String? platform,
    double? numericRating,
    bool clearRating = false,
    TierRank? tier,
    bool clearTier = false,
    int? playtimeMinutes,
    DateTime? lastPlayedAt,
    int? earnedPlatinum,
    int? earnedGold,
    int? earnedSilver,
    int? earnedBronze,
    int? totalPlatinum,
    int? totalGold,
    int? totalSilver,
    int? totalBronze,
    int? trophyProgress,
    bool? isPsnVerified,
    String? psnNpCommId,
    String? notes,
    DateTime? startedAt,
    DateTime? completedAt,
    DateTime? updatedAt,
  }) {
    return UserGame(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      gameId: gameId ?? this.gameId,
      game: game ?? this.game,
      status: status ?? this.status,
      platform: platform ?? this.platform,
      numericRating: clearRating ? null : (numericRating ?? this.numericRating),
      tier: clearTier ? null : (tier ?? this.tier),
      playtimeMinutes: playtimeMinutes ?? this.playtimeMinutes,
      lastPlayedAt: lastPlayedAt ?? this.lastPlayedAt,
      earnedPlatinum: earnedPlatinum ?? this.earnedPlatinum,
      earnedGold: earnedGold ?? this.earnedGold,
      earnedSilver: earnedSilver ?? this.earnedSilver,
      earnedBronze: earnedBronze ?? this.earnedBronze,
      totalPlatinum: totalPlatinum ?? this.totalPlatinum,
      totalGold: totalGold ?? this.totalGold,
      totalSilver: totalSilver ?? this.totalSilver,
      totalBronze: totalBronze ?? this.totalBronze,
      trophyProgress: trophyProgress ?? this.trophyProgress,
      isPsnVerified: isPsnVerified ?? this.isPsnVerified,
      psnNpCommId: psnNpCommId ?? this.psnNpCommId,
      notes: notes ?? this.notes,
      startedAt: startedAt ?? this.startedAt,
      completedAt: completedAt ?? this.completedAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  List<Object?> get props => [
        id,
        userId,
        gameId,
        status,
        platform,
        numericRating,
        tier,
        trophyProgress,
        isPsnVerified,
        notes,
      ];
}
