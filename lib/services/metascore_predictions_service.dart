import 'package:equatable/equatable.dart';
import 'supabase_service.dart';

/// A single user's community prediction of a game's professional
/// Metacritic Critic Score (integer 0–100).
class MetascorePrediction extends Equatable {
  const MetascorePrediction({
    required this.id,
    required this.userId,
    required this.upcomingGameId,
    required this.predictedScore,
    this.isLocked = false,
    this.lockedAt,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String userId;
  final String upcomingGameId;
  final int predictedScore;
  final bool isLocked;
  final DateTime? lockedAt;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  /// Absolute point difference between prediction and actual Metascore.
  /// Lower is more accurate (0 = perfect prediction).
  int? errorAgainst(int? actualMetascore) {
    if (actualMetascore == null) return null;
    return (predictedScore - actualMetascore).abs();
  }

  factory MetascorePrediction.fromJson(Map<String, dynamic> json) {
    return MetascorePrediction(
      id: json['id']?.toString() ?? '',
      userId: json['user_id']?.toString() ?? '',
      upcomingGameId: json['upcoming_game_id']?.toString() ?? '',
      predictedScore: (json['predicted_score'] as num).round(),
      isLocked: json['is_locked'] == true,
      lockedAt: json['locked_at'] != null
          ? DateTime.tryParse(json['locked_at'].toString())
          : null,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())
          : null,
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'].toString())
          : null,
    );
  }

  @override
  List<Object?> get props => [
        id,
        userId,
        upcomingGameId,
        predictedScore,
        isLocked,
      ];
}

class CommunityGameSummary extends Equatable {
  const CommunityGameSummary({
    required this.count,
    this.average,
  });

  final int count;
  final double? average;

  factory CommunityGameSummary.fromJson(Map<String, dynamic> json) {
    return CommunityGameSummary(
      count: (json['count'] as num?)?.toInt() ?? 0,
      average: (json['average'] as num?)?.toDouble(),
    );
  }

  @override
  List<Object?> get props => [count, average];
}

/// Ordered histogram buckets for community predictions (0–100).
const List<String> kPredictionBuckets = [
  '0-49',
  '50-59',
  '60-69',
  '70-79',
  '80-89',
  '90-100',
];

class UpcomingGameStats extends Equatable {
  const UpcomingGameStats({
    required this.count,
    this.average,
    this.median,
    this.minScore,
    this.maxScore,
    this.distribution = const {},
  });

  final int count;
  final double? average;
  final double? median;
  final int? minScore;
  final int? maxScore;
  final Map<String, int> distribution;

  static const empty = UpcomingGameStats(count: 0);

  int get maxBucketCount {
    if (distribution.isEmpty) return 0;
    var maxVal = 0;
    for (final v in distribution.values) {
      if (v > maxVal) maxVal = v;
    }
    return maxVal;
  }

  factory UpcomingGameStats.fromJson(Map<String, dynamic> json) {
    final distRaw = json['distribution'] as Map<String, dynamic>?;
    final dist = <String, int>{};
    for (final bucket in kPredictionBuckets) {
      dist[bucket] = (distRaw?[bucket] as num?)?.toInt() ?? 0;
    }
    return UpcomingGameStats(
      count: (json['count'] as num?)?.toInt() ?? 0,
      average: (json['average'] as num?)?.toDouble(),
      median: (json['median'] as num?)?.toDouble(),
      minScore: (json['min_score'] as num?)?.toInt(),
      maxScore: (json['max_score'] as num?)?.toInt(),
      distribution: dist,
    );
  }

  /// Pure computation helper for unit tests and local previews.
  factory UpcomingGameStats.fromScores(List<int> rawScores) {
    if (rawScores.isEmpty) return empty;
    final scores = List<int>.from(rawScores)..sort();
    final sum = scores.reduce((a, b) => a + b);
    final avg = double.parse((sum / scores.length).toStringAsFixed(1));
    final mid = scores.length ~/ 2;
    final med = scores.length.isOdd
        ? scores[mid].toDouble()
        : double.parse(((scores[mid - 1] + scores[mid]) / 2).toStringAsFixed(1));

    final dist = <String, int>{for (final b in kPredictionBuckets) b: 0};
    for (final s in scores) {
      dist[bucketForScore(s)] = (dist[bucketForScore(s)] ?? 0) + 1;
    }

    return UpcomingGameStats(
      count: scores.length,
      average: avg,
      median: med,
      minScore: scores.first,
      maxScore: scores.last,
      distribution: dist,
    );
  }

  static String bucketForScore(int score) {
    if (score < 50) return '0-49';
    if (score < 60) return '50-59';
    if (score < 70) return '60-69';
    if (score < 80) return '70-79';
    if (score < 90) return '80-89';
    return '90-100';
  }

  @override
  List<Object?> get props => [count, average, median, minScore, maxScore, distribution];
}

class GamePredictionResultRow extends Equatable {
  const GamePredictionResultRow({
    required this.userId,
    required this.displayName,
    this.avatarUrl,
    required this.predictedScore,
    required this.actualMetascore,
    required this.error,
  });

  final String userId;
  final String displayName;
  final String? avatarUrl;
  final int predictedScore;
  final int actualMetascore;
  final int error;

  factory GamePredictionResultRow.fromJson(Map<String, dynamic> json) {
    return GamePredictionResultRow(
      userId: json['user_id']?.toString() ?? '',
      displayName: json['display_name']?.toString() ?? 'Player',
      avatarUrl: json['avatar_url']?.toString(),
      predictedScore: (json['predicted_score'] as num).round(),
      actualMetascore: (json['actual_metascore'] as num).round(),
      error: (json['error'] as num).round(),
    );
  }

  @override
  List<Object?> get props => [userId, predictedScore, actualMetascore, error];
}

class LeaderboardEntry extends Equatable {
  const LeaderboardEntry({
    required this.userId,
    required this.displayName,
    this.avatarUrl,
    required this.completedCount,
    required this.perfectCount,
    required this.avgError,
    required this.qualified,
    this.minRequired = 3,
  });

  final String userId;
  final String displayName;
  final String? avatarUrl;
  final int completedCount;
  final int perfectCount;
  final double avgError;
  final bool qualified;
  final int minRequired;

  factory LeaderboardEntry.fromJson(Map<String, dynamic> json) {
    return LeaderboardEntry(
      userId: json['user_id']?.toString() ?? '',
      displayName: json['display_name']?.toString() ?? 'Player',
      avatarUrl: json['avatar_url']?.toString(),
      completedCount: (json['completed_count'] as num?)?.toInt() ?? 0,
      perfectCount: (json['perfect_count'] as num?)?.toInt() ?? 0,
      avgError: (json['avg_error'] as num?)?.toDouble() ?? 0,
      qualified: json['qualified'] == true,
      minRequired: (json['min_required'] as num?)?.toInt() ?? 3,
    );
  }

  /// Pure ranking helper: qualified entries first, then lowest avgError (MAE),
  /// then highest completedCount as tie-breaker.
  static List<LeaderboardEntry> sortEntries(List<LeaderboardEntry> entries) {
    final copy = List<LeaderboardEntry>.from(entries);
    copy.sort((a, b) {
      if (a.qualified != b.qualified) return a.qualified ? -1 : 1;
      final errCmp = a.avgError.compareTo(b.avgError);
      if (errCmp != 0) return errCmp;
      return b.completedCount.compareTo(a.completedCount);
    });
    return copy;
  }

  @override
  List<Object?> get props => [
        userId,
        displayName,
        completedCount,
        perfectCount,
        avgError,
        qualified,
        minRequired,
      ];
}

class UserPredictionEntry extends Equatable {
  const UserPredictionEntry({
    required this.id,
    required this.upcomingGameId,
    required this.title,
    this.coverUrl,
    this.predictedScore = 0,
    this.actualMetascore,
    this.isLocked = false,
    this.updatedAt,
  });

  final String id;
  final String upcomingGameId;
  final String title;
  final String? coverUrl;
  final int predictedScore;
  final int? actualMetascore;
  final bool isLocked;
  final DateTime? updatedAt;

  int? get error =>
      actualMetascore == null ? null : (predictedScore - actualMetascore!).abs();

  bool get isScored => actualMetascore != null;

  factory UserPredictionEntry.fromJson(Map<String, dynamic> json) {
    return UserPredictionEntry(
      id: json['id']?.toString() ?? '',
      upcomingGameId: json['upcoming_game_id']?.toString() ?? '',
      title: json['title']?.toString() ?? 'Untitled',
      coverUrl: json['cover_url']?.toString(),
      predictedScore: (json['predicted_score'] as num?)?.round() ?? 0,
      actualMetascore: (json['actual_metascore'] as num?)?.round(),
      isLocked: json['is_locked'] == true,
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'].toString())
          : null,
    );
  }

  @override
  List<Object?> get props => [
        id,
        upcomingGameId,
        title,
        predictedScore,
        actualMetascore,
        isLocked,
      ];
}

abstract class MetascorePredictionsRepository {
  Future<Map<String, MetascorePrediction>> fetchMyPredictions();
  Future<List<UserPredictionEntry>> fetchUserPredictions(String userId);
  Future<Map<String, CommunityGameSummary>> fetchCommunitySummaries();
  Future<UpcomingGameStats> fetchGameStats(String upcomingGameId);
  Future<List<GamePredictionResultRow>> fetchGameResults(String upcomingGameId);
  Future<List<LeaderboardEntry>> fetchLeaderboard({int? periodDays});
  Future<MetascorePrediction> upsertPrediction({
    required String upcomingGameId,
    required int score,
  });
  Future<void> deletePrediction(String upcomingGameId);
}

class SupabaseMetascorePredictionsRepository
    implements MetascorePredictionsRepository {
  const SupabaseMetascorePredictionsRepository();

  static int validateScore(int score) {
    if (score < 0 || score > 100) {
      throw ArgumentError.value(
        score,
        'score',
        'Metascore prediction must be between 0 and 100.',
      );
    }
    return score;
  }

  static bool isUuid(String id) {
    final reg = RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
    );
    return reg.hasMatch(id);
  }

  @override
  Future<Map<String, MetascorePrediction>> fetchMyPredictions() async {
    final client = SupabaseService.instance.client;
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null) return const {};

    try {
      final rows = await client
          .from('metascore_predictions')
          .select()
          .eq('user_id', userId);
      final map = <String, MetascorePrediction>{};
      for (final row in (rows as List<dynamic>).whereType<Map<String, dynamic>>()) {
        final pred = MetascorePrediction.fromJson(row);
        map[pred.upcomingGameId] = pred;
      }
      return map;
    } catch (_) {
      return const {};
    }
  }

  @override
  Future<List<UserPredictionEntry>> fetchUserPredictions(String userId) async {
    final client = SupabaseService.instance.client;
    if (client == null || !isUuid(userId)) return const [];

    try {
      final res = await client.rpc(
        'get_user_metascore_predictions',
        params: {'target_user_id': userId},
      );
      if (res is List<dynamic>) {
        return res
            .whereType<Map<String, dynamic>>()
            .map(UserPredictionEntry.fromJson)
            .toList();
      }
    } catch (_) {
      // Migration 0012 may not be applied yet.
    }
    return const [];
  }

  @override
  Future<Map<String, CommunityGameSummary>> fetchCommunitySummaries() async {
    final client = SupabaseService.instance.client;
    if (client == null) return const {};

    try {
      final res = await client.rpc('get_upcoming_games_community_summary');
      if (res is Map<String, dynamic>) {
        final out = <String, CommunityGameSummary>{};
        res.forEach((key, value) {
          if (value is Map<String, dynamic>) {
            out[key] = CommunityGameSummary.fromJson(value);
          }
        });
        return out;
      }
    } catch (_) {
      // Migration 0010 may not be executed yet.
    }
    return const {};
  }

  @override
  Future<UpcomingGameStats> fetchGameStats(String upcomingGameId) async {
    final client = SupabaseService.instance.client;
    if (client == null || !isUuid(upcomingGameId)) {
      return UpcomingGameStats.empty;
    }

    try {
      final res = await client.rpc(
        'get_upcoming_game_stats',
        params: {'target_game_id': upcomingGameId},
      );
      if (res is Map<String, dynamic>) {
        return UpcomingGameStats.fromJson(res);
      }
    } catch (_) {}
    return UpcomingGameStats.empty;
  }

  @override
  Future<List<GamePredictionResultRow>> fetchGameResults(
    String upcomingGameId,
  ) async {
    final client = SupabaseService.instance.client;
    if (client == null || !isUuid(upcomingGameId)) return const [];

    try {
      final res = await client.rpc(
        'get_game_prediction_results',
        params: {'target_game_id': upcomingGameId},
      );
      if (res is List<dynamic>) {
        return res
            .whereType<Map<String, dynamic>>()
            .map(GamePredictionResultRow.fromJson)
            .toList();
      }
    } catch (_) {}
    return const [];
  }

  @override
  Future<List<LeaderboardEntry>> fetchLeaderboard({int? periodDays}) async {
    final client = SupabaseService.instance.client;
    if (client == null) return const [];

    try {
      final res = await client.rpc(
        'get_prediction_leaderboard',
        params: {'period_days': periodDays},
      );
      if (res is List<dynamic>) {
        return LeaderboardEntry.sortEntries(
          res
              .whereType<Map<String, dynamic>>()
              .map(LeaderboardEntry.fromJson)
              .toList(),
        );
      }
    } catch (_) {}
    return const [];
  }

  @override
  Future<MetascorePrediction> upsertPrediction({
    required String upcomingGameId,
    required int score,
  }) async {
    final validated = validateScore(score);
    final client = SupabaseService.instance.client;
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null) {
      throw StateError('Sign in to submit a Metascore prediction.');
    }
    if (!isUuid(upcomingGameId)) {
      throw StateError(
        'This title has not been synced to the database yet. Apply migration 0010 and redeploy game-search.',
      );
    }

    final res = await client
        .from('metascore_predictions')
        .upsert(
          {
            'user_id': userId,
            'upcoming_game_id': upcomingGameId,
            'predicted_score': validated,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          },
          onConflict: 'user_id,upcoming_game_id',
        )
        .select()
        .single();

    return MetascorePrediction.fromJson(res);
  }

  @override
  Future<void> deletePrediction(String upcomingGameId) async {
    final client = SupabaseService.instance.client;
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null || !isUuid(upcomingGameId)) return;

    await client
        .from('metascore_predictions')
        .delete()
        .eq('user_id', userId)
        .eq('upcoming_game_id', upcomingGameId);
  }
}
