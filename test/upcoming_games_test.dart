import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:ps_tracker/core/theme/app_theme.dart';
import 'package:ps_tracker/core/widgets/game_cover_image.dart';
import 'package:ps_tracker/core/widgets/platinum_rank.dart';
import 'package:ps_tracker/features/upcoming/upcoming_games_screen.dart';
import 'package:ps_tracker/models/upcoming_game.dart';
import 'package:ps_tracker/services/upcoming_games_service.dart';

void main() {
  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    GameCoverImage.enableAmbientShimmer = false;
    PlatinumCollectionFrame.enableAmbientShimmer = false;
  });

  group('UpcomingGame model & deduplication', () {
    test('distinguishes confirmed dates, windows, and TBA clearly', () {
      final confirmed = UpcomingGame(
        id: '1',
        externalSource: 'rawg',
        externalId: '101',
        title: 'Confirmed Release',
        releaseDate: DateTime(2027, 5, 14),
      );
      expect(confirmed.releaseDateKind, ReleaseDateKind.confirmed);
      expect(confirmed.releaseDisplayLabel, 'May 14, 2027');

      const window = UpcomingGame(
        id: '2',
        externalSource: 'rawg',
        externalId: '102',
        title: 'Window Release',
        releaseWindow: 'Fall 2027',
      );
      expect(window.releaseDateKind, ReleaseDateKind.window);
      expect(window.releaseDisplayLabel, 'Window: Fall 2027');

      const tba = UpcomingGame(
        id: '3',
        externalSource: 'rawg',
        externalId: '103',
        title: 'TBA Release',
        isTba: true,
      );
      expect(tba.releaseDateKind, ReleaseDateKind.tba);
      expect(tba.releaseDisplayLabel, 'TBA');
    });

    test('release date passing does not close predictions without Metascore', () {
      final pastReleaseNoScore = UpcomingGame(
        id: '1',
        externalSource: 'rawg',
        externalId: '201',
        title: 'Released But Unscored',
        releaseDate: DateTime(2020, 1, 1),
        predictionStatus: PredictionStatus.open,
        actualMetascore: null,
      );
      expect(pastReleaseNoScore.arePredictionsOpen, isTrue);

      final scored = UpcomingGame(
        id: '2',
        externalSource: 'rawg',
        externalId: '202',
        title: 'Scored Game',
        predictionStatus: PredictionStatus.metascoreAvailable,
        actualMetascore: 88,
      );
      expect(scored.arePredictionsOpen, isFalse);
    });

    test('deduplicate removes duplicate external_source + external_id entries', () {
      const a = UpcomingGame(
        id: '1',
        externalSource: 'rawg',
        externalId: '55',
        title: 'Game A',
      );
      const b = UpcomingGame(
        id: '2',
        externalSource: 'rawg',
        externalId: '55',
        title: 'Game A Duplicate',
      );
      final deduped = RawgEdgeUpcomingDataSource.deduplicate([a, b]);
      expect(deduped.length, 1);
      expect(deduped.first.title, 'Game A');
    });
  });

  testWidgets('UpcomingGamesScreen renders filters, cards, and TBA state cleanly',
      (tester) async {
    final fakeSource = _FakeUpcomingSource(
      UpcomingGamesResult(
        sourceLabel: 'Test Source',
        games: [
          UpcomingGame(
            id: '1',
            externalSource: 'rawg',
            externalId: '1',
            title: 'Announced PS5 Title',
            releaseDate: DateTime(2027, 6, 10),
            predictionStatus: PredictionStatus.open,
          ),
          const UpcomingGame(
            id: '2',
            externalSource: 'rawg',
            externalId: '2',
            title: 'TBA PS5 Title',
            isTba: true,
            predictionStatus: PredictionStatus.open,
          ),
          const UpcomingGame(
            id: '3',
            externalSource: 'rawg',
            externalId: '3',
            title: 'Scored PS5 Title',
            predictionStatus: PredictionStatus.metascoreAvailable,
            actualMetascore: 91,
          ),
        ],
      ),
    );

    for (final size in [const Size(412, 892), const Size(1280, 900)]) {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme(),
          home: UpcomingGamesScreen(
            key: ValueKey('up_${size.width}'),
            dataSource: fakeSource,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Announced PS5 Title'), findsOneWidget);
      expect(find.text('TBA PS5 Title'), findsOneWidget);
      expect(find.text('Metascore 91'), findsOneWidget);

      final tbaChip = find.widgetWithText(ChoiceChip, 'TBA');
      await tester.ensureVisible(tbaChip);
      await tester.tap(tbaChip);
      await tester.pumpAndSettle();
      expect(find.text('TBA PS5 Title'), findsOneWidget);
      expect(find.text('Announced PS5 Title'), findsNothing);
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
