import '../../models/user_game.dart';

class DuelPair {
  const DuelPair({
    required this.left,
    required this.right,
    required this.tier,
  });

  final UserGame left;
  final UserGame right;
  final TierRank tier;

  String get key => GameDuelsEngine.pairKey(left.gameId, right.gameId);
}

class DuelHistoryEntry {
  const DuelHistoryEntry({
    required this.pair,
    required this.previousOrder,
    required this.wasSkipped,
    this.winnerGameId,
  });

  final DuelPair pair;
  final Map<String, int> previousOrder;
  final bool wasSkipped;
  final String? winnerGameId;
}

/// Pure pairing & ordering helper for Game Duels.
/// Never alters numeric ratings or tiers — only refines ordering within a tier.
class GameDuelsEngine {
  const GameDuelsEngine._();

  static const int defaultSessionLimit = 8;

  static String pairKey(String gameIdA, String gameIdB) {
    return gameIdA.compareTo(gameIdB) <= 0
        ? '$gameIdA::$gameIdB'
        : '$gameIdB::$gameIdA';
  }

  /// Picks the best unseen pair of similarly rated games within the same tier.
  /// Prioritizes exact rating ties first, then closest rating distance.
  static DuelPair? pickNextPair({
    required List<UserGame> games,
    required Map<String, int> tierOrder,
    required Set<String> seenKeys,
    TierRank? filterTier,
  }) {
    final tiers = filterTier != null ? [filterTier] : TierRank.values;

    DuelPair? best;
    double bestScoreDiff = double.infinity;
    int bestPosDiff = 999999;

    for (final tier in tiers) {
      final inTier = games.where((g) => g.effectiveTier == tier).toList()
        ..sort((a, b) {
          final pa = tierOrder[a.gameId] ?? 9999;
          final pb = tierOrder[b.gameId] ?? 9999;
          if (pa != pb) return pa.compareTo(pb);
          return (b.numericRating ?? -1).compareTo(a.numericRating ?? -1);
        });

      if (inTier.length < 2) continue;

      for (var i = 0; i < inTier.length; i++) {
        for (var j = i + 1; j < inTier.length; j++) {
          final a = inTier[i];
          final b = inTier[j];
          final key = pairKey(a.gameId, b.gameId);
          if (seenKeys.contains(key)) continue;

          final ra = a.numericRating;
          final rb = b.numericRating;
          final scoreDiff =
              (ra != null && rb != null) ? (ra - rb).abs() : 0.75;
          final posDiff = (j - i).abs();

          if (scoreDiff < bestScoreDiff ||
              (scoreDiff == bestScoreDiff && posDiff < bestPosDiff)) {
            bestScoreDiff = scoreDiff;
            bestPosDiff = posDiff;
            best = DuelPair(left: a, right: b, tier: tier);
            if (scoreDiff == 0.0 && posDiff == 1) {
              return best;
            }
          }
        }
      }
    }

    return best;
  }

  /// Computes a new within-tier `rank_position` map that places [winnerGameId]
  /// above [loserGameId] if it is currently ranked lower. Returns null if the
  /// winner is already ordered above the loser.
  static Map<String, int>? computeWinnerOrder({
    required List<UserGame> tierGames,
    required Map<String, int> currentOrder,
    required String winnerGameId,
    required String loserGameId,
  }) {
    final ids = tierGames.map((g) => g.gameId).toList();
    final winnerIdx = ids.indexOf(winnerGameId);
    final loserIdx = ids.indexOf(loserGameId);
    if (winnerIdx < 0 || loserIdx < 0) return null;

    if (winnerIdx > loserIdx) {
      final winner = ids.removeAt(winnerIdx);
      ids.insert(loserIdx, winner);
    }

    final nextOrder = Map<String, int>.from(currentOrder);
    for (var i = 0; i < ids.length; i++) {
      nextOrder[ids[i]] = i;
    }
    return nextOrder;
  }
}
