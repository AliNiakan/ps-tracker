import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:ps_tracker/core/theme/app_theme.dart';
import 'package:ps_tracker/core/widgets/game_cover_image.dart';
import 'package:ps_tracker/core/widgets/platinum_rank.dart';
import 'package:ps_tracker/core/widgets/user_predictions_section.dart';
import 'package:ps_tracker/services/metascore_predictions_service.dart';

void main() {
  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    GameCoverImage.enableAmbientShimmer = false;
    PlatinumCollectionFrame.enableAmbientShimmer = false;
  });

  test('UserPredictionEntry parses scored and pending JSON accurately', () {
    final scored = UserPredictionEntry.fromJson({
      'id': 'p1',
      'upcoming_game_id': 'g1',
      'title': 'Scored Game',
      'predicted_score': 92,
      'actual_metascore': 88,
      'is_locked': true,
    });
    expect(scored.isScored, isTrue);
    expect(scored.error, 4);

    final pending = UserPredictionEntry.fromJson({
      'id': 'p2',
      'upcoming_game_id': 'g2',
      'title': 'Pending Game',
      'predicted_score': 85,
      'actual_metascore': null,
      'is_locked': false,
    });
    expect(pending.isScored, isFalse);
    expect(pending.error, isNull);
  });

  testWidgets('UserPredictionsSection renders summary stats and entries cleanly',
      (tester) async {
    const entries = [
      UserPredictionEntry(
        id: '1',
        upcomingGameId: 'g1',
        title: 'Game One',
        predictedScore: 90,
        actualMetascore: 90,
        isLocked: true,
      ),
      UserPredictionEntry(
        id: '2',
        upcomingGameId: 'g2',
        title: 'Game Two',
        predictedScore: 84,
        actualMetascore: 80,
        isLocked: true,
      ),
      UserPredictionEntry(
        id: '3',
        upcomingGameId: 'g3',
        title: 'Game Three',
        predictedScore: 88,
      ),
    ];

    await tester.binding.setSurfaceSize(const Size(412, 892));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme(),
        home: const Scaffold(
          body: Padding(
            padding: EdgeInsets.all(16),
            child: UserPredictionsSection(
              userId: '00000000-0000-0000-0000-000000000001',
              predictionsOverride: entries,
              actionLabel: 'Upcoming Games',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('3 Predicted'), findsOneWidget);
    expect(find.text('Avg Error ±2.0'), findsOneWidget);
    expect(find.text('1 Exact'), findsOneWidget);
    expect(find.text('Actual 90'), findsOneWidget);
    expect(find.text('Exact'), findsOneWidget);
    expect(find.text('±4'), findsOneWidget);
    expect(find.text('Pending'), findsOneWidget);

    await tester.binding.setSurfaceSize(null);
  });

  testWidgets('UserPredictionsSection hides cleanly when empty and showEmptyHint is false',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme(),
        home: const Scaffold(
          body: UserPredictionsSection(
            userId: '00000000-0000-0000-0000-000000000002',
            predictionsOverride: [],
            showEmptyHint: false,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Metascore Predictions'), findsNothing);
  });
}
