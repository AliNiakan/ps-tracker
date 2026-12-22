import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:ps_tracker/core/theme/app_theme.dart';
import 'package:ps_tracker/core/widgets/game_cover_image.dart';
import 'package:ps_tracker/core/widgets/platinum_rank.dart';
import 'package:ps_tracker/features/upcoming/upcoming_games_screen.dart';
import 'package:ps_tracker/models/upcoming_game.dart';
import 'package:ps_tracker/services/metascore_predictions_service.dart';
import 'package:ps_tracker/services/upcoming_games_service.dart';

void main() {
  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    GameCoverImage.enableAmbientShimmer = false;
    PlatinumCollectionFrame.enableAmbientShimmer = false;
  });

  group('Metascore prediction logic', () {
    test('validates integer scores strictly within 0-100', () {
      expect(SupabaseMetascorePredictionsRepository.validateScore(0), 0);
      expect(SupabaseMetascorePredictionsRepository.validateScore(88), 88);
      expect(SupabaseMetascorePredictionsRepository.validateScore(100), 100);
      expect(
        () => SupabaseMetascorePredictionsRepository.validateScore(-1),
        throwsArgumentError,
      );
      expect(
        () => SupabaseMetascorePredictionsRepository.validateScore(101),
        throwsArgumentError,
      );
    });

    test('calculates absolute prediction error accurately', () {
      const pred = MetascorePrediction(
        id: 'p1',
        userId: 'u1',
        upcomingGameId: 'g1',
        predictedScore: 92,
      );
      expect(pred.errorAgainst(88), 4);
      expect(pred.errorAgainst(92), 0);
      expect(pred.errorAgainst(95), 3);
      expect(pred.errorAgainst(null), isNull);
    });

    test('computes average, median, and histogram buckets accurately', () {
      final stats = UpcomingGameStats.fromScores([45, 58, 72, 84, 88, 94]);
      expect(stats.count, 6);
      expect(stats.average, 73.5);
      expect(stats.median, 78.0);
      expect(stats.minScore, 45);
      expect(stats.maxScore, 94);
      expect(stats.distribution['0-49'], 1);
      expect(stats.distribution['50-59'], 1);
      expect(stats.distribution['60-69'], 0);
      expect(stats.distribution['70-79'], 1);
      expect(stats.distribution['80-89'], 2);
      expect(stats.distribution['90-100'], 1);
      expect(stats.maxBucketCount, 2);

      final odd = UpcomingGameStats.fromScores([70, 80, 95]);
      expect(odd.median, 80.0);
    });

    test('sorts leaderboard by qualification, lowest avg error, then count', () {
      const entries = [
        LeaderboardEntry(
          userId: 'unq',
          displayName: 'Newbie',
          completedCount: 2,
          perfectCount: 1,
          avgError: 0.5,
          qualified: false,
        ),
        LeaderboardEntry(
          userId: 'q2',
          displayName: 'RunnerUp',
          completedCount: 4,
          perfectCount: 0,
          avgError: 3.5,
          qualified: true,
        ),
        LeaderboardEntry(
          userId: 'q1',
          displayName: 'Champion',
          completedCount: 5,
          perfectCount: 2,
          avgError: 2.0,
          qualified: true,
        ),
      ];

      final sorted = LeaderboardEntry.sortEntries(entries);
      expect(sorted.map((e) => e.userId).toList(), ['q1', 'q2', 'unq']);
    });
  });

  testWidgets(
      'UpcomingGamesScreen supports prediction sheet, locked results, and leaderboard',
      (tester) async {
    const openGame = UpcomingGame(
      id: '00000000-0000-0000-0000-000000000001',
      externalSource: 'rawg',
      externalId: '1001',
      title: 'Open Upcoming Title',
      releaseWindow: 'Fall 2027',
      predictionStatus: PredictionStatus.open,
    );
    const scoredGame = UpcomingGame(
      id: '00000000-0000-0000-0000-000000000002',
      externalSource: 'rawg',
      externalId: '1002',
      title: 'Verified Scored Title',
      predictionStatus: PredictionStatus.metascoreAvailable,
      actualMetascore: 88,
      scoreSource: 'rawg_metacritic',
    );

    final source = _FakeUpcomingSource(
      const UpcomingGamesResult(
        sourceLabel: 'Test RAWG',
        games: [openGame, scoredGame],
      ),
    );

    for (final size in [const Size(412, 892), const Size(1280, 900)]) {
      final repo = _FakePredictionsRepo();
      await tester.binding.setSurfaceSize(size);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme(),
          home: UpcomingGamesScreen(
            key: ValueKey('mp_${size.width}'),
            dataSource: source,
            predictionsRepository: repo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Open Upcoming Title'), findsOneWidget);
      expect(find.text('Avg 84 (3)'), findsOneWidget);

      // Tap open game -> submit prediction
      await tester.tap(find.text('Open Upcoming Title').first);
      await tester.pumpAndSettle();
      expect(find.text("Predict Critics' Metascore"), findsOneWidget);
      expect(find.text('Submit Prediction'), findsOneWidget);
      await tester.ensureVisible(find.text('Submit Prediction'));
      await tester.tap(find.text('Submit Prediction'));
      await tester.pumpAndSettle();
      expect(find.text('Update Prediction'), findsOneWidget);
      final closeBtn = find.widgetWithText(TextButton, 'Close');
      await tester.ensureVisible(closeBtn);
      await tester.tap(closeBtn);
      await tester.pumpAndSettle();

      // Switch to Leaderboard tab
      await tester.tap(find.widgetWithText(Tab, 'Leaderboard'));
      await tester.pumpAndSettle();
      expect(find.text('AccuracyLeader'), findsOneWidget);
      expect(find.text('AlmostQualified'), findsOneWidget);
      expect(find.text('2/3 completed to qualify'), findsOneWidget);
    }

    await tester.binding.setSurfaceSize(null);
  });
}

class _FakeUpcomingSource implements UpcomingGamesDataSource {
  const _FakeUpcomingSource(this._result);
  final UpcomingGamesResult _result;

  @override
  Future<UpcomingGamesResult> fetchUpcoming() async => _result;
}

class _FakePredictionsRepo implements MetascorePredictionsRepository {
  final Map<String, MetascorePrediction> _mine = {
    '00000000-0000-0000-0000-000000000002': const MetascorePrediction(
      id: 'p_scored',
      userId: 'u1',
      upcomingGameId: '00000000-0000-0000-0000-000000000002',
      predictedScore: 91,
      isLocked: true,
    ),
  };

  @override
  Future<Map<String, MetascorePrediction>> fetchMyPredictions() async =>
      Map.of(_mine);

  @override
  Future<List<UserPredictionEntry>> fetchUserPredictions(String userId) async =>
      const [];

  @override
  Future<Map<String, CommunityGameSummary>> fetchCommunitySummaries() async =>
      const {
        '00000000-0000-0000-0000-000000000001':
            CommunityGameSummary(count: 3, average: 84),
      };

  @override
  Future<UpcomingGameStats> fetchGameStats(String upcomingGameId) async =>
      UpcomingGameStats.fromScores([78, 84, 90]);

  @override
  Future<List<GamePredictionResultRow>> fetchGameResults(
    String upcomingGameId,
  ) async =>
      const [
        GamePredictionResultRow(
          userId: 'u1',
          displayName: 'AccuracyLeader',
          predictedScore: 91,
          actualMetascore: 88,
          error: 3,
        ),
      ];

  @override
  Future<List<LeaderboardEntry>> fetchLeaderboard({int? periodDays}) async =>
      const [
        LeaderboardEntry(
          userId: 'u1',
          displayName: 'AccuracyLeader',
          completedCount: 4,
          perfectCount: 1,
          avgError: 2.5,
          qualified: true,
        ),
        LeaderboardEntry(
          userId: 'u2',
          displayName: 'AlmostQualified',
          completedCount: 2,
          perfectCount: 0,
          avgError: 1.0,
          qualified: false,
        ),
      ];

  @override
  Future<MetascorePrediction> upsertPrediction({
    required String upcomingGameId,
    required int score,
  }) async {
    final pred = MetascorePrediction(
      id: 'p_new',
      userId: 'u1',
      upcomingGameId: upcomingGameId,
      predictedScore: score,
    );
    _mine[upcomingGameId] = pred;
    return pred;
  }

  @override
  Future<void> deletePrediction(String upcomingGameId) async {
    _mine.remove(upcomingGameId);
  }
}
