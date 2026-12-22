import 'package:equatable/equatable.dart';
import 'game.dart';

enum TrophyBorderTier { platinum, gold, silver, none }

enum DropReason {
  tooHard('too_hard', 'Too hard'),
  gotBoring('got_boring', 'Got boring'),
  noTime('no_time', 'No time'),
  other('other', 'Other');

  const DropReason(this.value, this.label);
  final String value;
  final String label;

  static DropReason? fromString(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    for (final r in DropReason.values) {
      if (r.value == raw) return r;
    }
    return null;
  }
}

enum GameStatus {
  none('none', 'No Status'),
  playing('playing', 'Playing'),
  completed('completed', 'Completed'),
  platinumed('platinumed', 'Platinum'),
  replaying('replaying', 'Replaying'),
  backlog('backlog', 'Backlog'),
  onHold('on_hold', 'On Hold'),
  wantToPlay('want_to_play', 'Want to Play'),
  dropped('dropped', 'Dropped');

  const GameStatus(this.value, this.label);
  final String value;
  final String label;

  static GameStatus fromString(String? raw) {
    if (raw == null || raw.isEmpty) return GameStatus.none;
    return GameStatus.values.firstWhere(
      (e) => e.value == raw,
      orElse: () => GameStatus.none,
    );
  }
}

enum TierRank {
  goat('GOAT', 'GOAT', '10.0'),
  s('S', 'S', '9.0 – 9.5'),
  a('A', 'A', '7.5 – 8.5'),
  b('B', 'B', '5.5 – 7.0'),
  c('C', 'C', '3.5 – 5.0'),
  d('D', 'D', '1.0 – 3.0');

  const TierRank(this.value, this.label, this.scoreRange);
  /// Database value kept compatible with existing Supabase CHECK constraints.
  final String value;
  /// User-facing tier label (GOAT, S, A, B, C, D).
  final String label;
  final String scoreRange;

  static const List<TierRank> displayTiers = TierRank.values;

  TierRank get canonical => this;

  String get displayName => label;

  static TierRank? fromString(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    final upper = raw.toUpperCase();
    for (final tier in TierRank.values) {
      if (tier.value == upper) return tier;
    }
    return null;
  }

  /// Confirmed score-to-tier mapping:
  /// 10.0 → GOAT, 9.0–9.5 → S, 7.5–8.5 → A, 5.5–7.0 → B, 3.5–5.0 → C, 1.0–3.0 → D.
  static TierRank? fromRating(double? rating) {
    if (rating == null) return null;
    if (rating >= 10.0) return TierRank.goat;
    if (rating >= 9.0) return TierRank.s;
    if (rating >= 7.5) return TierRank.a;
    if (rating >= 5.5) return TierRank.b;
    if (rating >= 3.5) return TierRank.c;
    return TierRank.d;
  }
}

class UserGame extends Equatable {
  const UserGame({
    required this.id,
    required this.userId,
    required this.gameId,
    required this.game,
    this.status = GameStatus.none,
    this.isManualStatus = false,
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
    this.predictedRating,
    this.predictedRatingLocked = false,
    this.predictedAt,
    this.dropReason,
    this.dropReasonNote,
    this.dropPromptDismissedAt,
  });

  final String id;
  final String userId;
  final String gameId;
  final Game game;
  final GameStatus status;
  final bool isManualStatus;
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
  final double? predictedRating;
  final bool predictedRatingLocked;
  final DateTime? predictedAt;
  final String? dropReason;
  final String? dropReasonNote;
  final DateTime? dropPromptDismissedAt;

  /// Prediction locks once play is detected or game is marked Playing/finished.
  bool get isPredictionLocked =>
      predictedRatingLocked ||
      lastPlayedAt != null ||
      trophyProgress > 0 ||
      totalEarnedTrophies > 0 ||
      status == GameStatus.playing ||
      status == GameStatus.replaying ||
      status == GameStatus.completed ||
      status == GameStatus.platinumed ||
      status == GameStatus.dropped;

  /// Actual rating minus predicted rating (`+` = surprise, `-` = letdown).
  double? get expectationDelta =>
      (predictedRating != null && numericRating != null)
          ? double.parse((numericRating! - predictedRating!).toStringAsFixed(1))
          : null;

  bool get isSurprise => expectationDelta != null && expectationDelta! > 0;
  bool get isLetdown => expectationDelta != null && expectationDelta! < 0;

  DropReason? get parsedDropReason => DropReason.fromString(dropReason);

  bool get isStartedUnfinished =>
      !isPlatinum &&
      trophyProgress < 100 &&
      (trophyProgress > 0 ||
          totalEarnedTrophies > 0 ||
          (playtimeMinutes ?? 0) > 0 ||
          lastPlayedAt != null);

  /// True for started, unfinished games with no activity for 30+ days.
  bool get isDropInsightCandidate =>
      isStartedUnfinished &&
      lastPlayedAt != null &&
      DateTime.now().difference(lastPlayedAt!).inDays >= 30;

  /// True when a dismissible drop-reason prompt should be shown.
  bool get shouldShowDropPrompt =>
      isDropInsightCandidate &&
      dropReason == null &&
      dropPromptDismissedAt == null;

  TierRank? get effectiveTier => tier ?? TierRank.fromRating(numericRating);

  /// True when the user has actually earned the Platinum trophy (or manually
  /// recorded Platinum on an unverified entry).
  bool get isPlatinum =>
      earnedPlatinum > 0 ||
      (status == GameStatus.platinumed && (!isPsnVerified || isManualStatus));

  /// Number of days without activity after which an auto-synced unfinished
  /// PSN game is considered dropped (manual statuses are never overwritten).
  static const int inactiveDaysThreshold = 21;

  /// Normalized status combining trophy truth, 21-day inactivity rule, and manual selections:
  /// - Earned Platinum always displays as Platinum, never Completed.
  /// - Manual statuses are never overwritten.
  /// - Auto-synced 0% PSN titles with 0 earned trophies do not qualify as Playing.
  /// - Auto-synced started unfinished PSN titles inactive for > 21 days count as Dropped.
  GameStatus get effectiveStatus {
    if (isPlatinum) return GameStatus.platinumed;
    if (isManualStatus) return status;

    if (status == GameStatus.playing && isPsnVerified) {
      if (trophyProgress == 0 && totalEarnedTrophies == 0) {
        return GameStatus.none;
      }
      final refDate = lastPlayedAt;
      if (refDate != null &&
          DateTime.now().difference(refDate).inDays > inactiveDaysThreshold) {
        return GameStatus.dropped;
      }
      if (refDate == null && trophyProgress < 100) {
        return GameStatus.dropped;
      }
    }

    if (status == GameStatus.platinumed &&
        isPsnVerified &&
        earnedPlatinum == 0) {
      return trophyProgress == 100 ? GameStatus.completed : GameStatus.none;
    }
    return status;
  }

  /// Completed without Platinum trophy.
  bool get isCompletedWithoutPlatinum =>
      !isPlatinum && effectiveStatus == GameStatus.completed;

  bool get isCurrentlyPlaying =>
      effectiveStatus == GameStatus.playing ||
      effectiveStatus == GameStatus.replaying;

  /// Cover border strictly reflects the user's personal QUALITY tier
  /// (never earned PSN trophy counts):
  /// GOAT → Platinum metallic, S → Gold metallic, A → Silver metallic.
  TrophyBorderTier get trophyBorderTier {
    final t = effectiveTier;
    if (t == TierRank.goat) return TrophyBorderTier.platinum;
    if (t == TierRank.s) return TrophyBorderTier.gold;
    if (t == TierRank.a) return TrophyBorderTier.silver;
    return TrophyBorderTier.none;
  }

  int get totalEarnedTrophies =>
      earnedPlatinum + earnedGold + earnedSilver + earnedBronze;

  int get totalDefinedTrophies =>
      totalPlatinum + totalGold + totalSilver + totalBronze;

  /// Games that have already earned Platinum are excluded even when DLC
  /// trophies leave total progress below 100%.
  bool get isNearCompletion =>
      !isPlatinum && trophyProgress >= 75 && trophyProgress < 100;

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
      isManualStatus: json['is_manual_status'] == true,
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
      predictedRating: (json['predicted_rating'] as num?)?.toDouble(),
      predictedRatingLocked: json['predicted_rating_locked'] == true,
      predictedAt: json['predicted_at'] != null
          ? DateTime.tryParse(json['predicted_at'].toString())
          : null,
      dropReason: json['drop_reason']?.toString(),
      dropReasonNote: json['drop_reason_note']?.toString(),
      dropPromptDismissedAt: json['drop_prompt_dismissed_at'] != null
          ? DateTime.tryParse(json['drop_prompt_dismissed_at'].toString())
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'user_id': userId,
        'game_id': gameId,
        'status': status.value,
        'is_manual_status': isManualStatus,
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
        'predicted_rating': predictedRating,
        'predicted_rating_locked': predictedRatingLocked,
        'predicted_at': predictedAt?.toIso8601String(),
        'drop_reason': dropReason,
        'drop_reason_note': dropReasonNote,
        'drop_prompt_dismissed_at': dropPromptDismissedAt?.toIso8601String(),
      };

  UserGame copyWith({
    String? id,
    String? userId,
    String? gameId,
    Game? game,
    GameStatus? status,
    bool? isManualStatus,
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
    double? predictedRating,
    bool clearPredictedRating = false,
    bool? predictedRatingLocked,
    DateTime? predictedAt,
    String? dropReason,
    bool clearDropReason = false,
    String? dropReasonNote,
    DateTime? dropPromptDismissedAt,
  }) {
    return UserGame(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      gameId: gameId ?? this.gameId,
      game: game ?? this.game,
      status: status ?? this.status,
      isManualStatus: isManualStatus ?? this.isManualStatus,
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
      predictedRating: clearPredictedRating
          ? null
          : (predictedRating ?? this.predictedRating),
      predictedRatingLocked:
          predictedRatingLocked ?? this.predictedRatingLocked,
      predictedAt: predictedAt ?? this.predictedAt,
      dropReason: clearDropReason ? null : (dropReason ?? this.dropReason),
      dropReasonNote: clearDropReason
          ? null
          : (dropReasonNote ?? this.dropReasonNote),
      dropPromptDismissedAt:
          dropPromptDismissedAt ?? this.dropPromptDismissedAt,
    );
  }

  @override
  List<Object?> get props => [
        id,
        userId,
        gameId,
        status,
        isManualStatus,
        platform,
        numericRating,
        tier,
        trophyProgress,
        isPsnVerified,
        notes,
        predictedRating,
        predictedRatingLocked,
        dropReason,
        dropPromptDismissedAt,
      ];
}
