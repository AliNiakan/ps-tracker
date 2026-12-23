import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:ps_tracker/core/theme/app_theme.dart';
import 'package:ps_tracker/core/widgets/game_cover_image.dart';
import 'package:ps_tracker/core/widgets/platinum_rank.dart';
import 'package:ps_tracker/features/lists/goty_screen.dart';
import 'package:ps_tracker/models/goty_nominee.dart';

void main() {
  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    GameCoverImage.enableAmbientShimmer = false;
    PlatinumCollectionFrame.enableAmbientShimmer = false;
  });

  group('Historical GOTY dataset (2014-2026)', () {
    test('every year from 2014 to 2026 has supplied nominees and exactly one official winner', () {
      for (var year = 2014; year <= 2026; year++) {
        final nominees = GotyHistoryHelper.nomineesForYear(year);
        final expectedCount = year <= 2017 ? 5 : 6;
        expect(
          nominees.length,
          expectedCount,
          reason: 'Expected $expectedCount nominees for $year',
        );
        final winners = nominees.where((n) => n.isOfficialWinner).toList();
        expect(
          winners.length,
          1,
          reason: 'Expected exactly 1 official winner for $year',
        );
      }
    });

    test('contains exact supplied winners and no duplicate titles per year', () {
      const expectedWinners = {
        2014: 'Dragon Age: Inquisition',
        2015: 'The Witcher 3: Wild Hunt',
        2016: 'Overwatch',
        2017: 'The Legend of Zelda: Breath of the Wild',
        2018: 'God of War',
        2019: 'Sekiro: Shadows Die Twice',
        2020: 'The Last of Us Part II',
        2021: 'It Takes Two',
        2022: 'Elden Ring',
        2023: "Baldur's Gate 3",
        2024: 'Astro Bot',
        2025: 'Clair Obscur: Expedition 33',
        2026: 'Grand Theft Auto VI',
      };

      expectedWinners.forEach((year, expectedTitle) {
        final winner = GotyHistoryHelper.officialWinnerForYear(year);
        expect(winner?.gameTitle, expectedTitle);

        final titles = GotyHistoryHelper.nomineesForYear(year)
            .map((n) => GotyNominee.normalizeTitle(n.gameTitle))
            .toList();
        expect(titles.toSet().length, titles.length,
            reason: 'Duplicate nominee found in $year');
      });
    });

    test('buildYearList spans from 2014 through latest year and extends cleanly', () {
      final years = GotyScreen.buildYearList(const [], currentYear: 2026);
      expect(years.last, 2014);
      expect(years.first, 2026);
      expect(years.length, 13);

      final extended = GotyScreen.buildYearList(const [], currentYear: 2028);
      expect(extended.first, 2028);
      expect(extended.last, 2014);
    });
  });

  testWidgets('GotyScreen shows year selector, OFFICIAL WINNER badge, and never auto-selects winner',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 892));
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.darkTheme(),
          home: const GotyScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('All Years'), findsOneWidget);

    // Filter to 2018
    final chip2018 = find.widgetWithText(ChoiceChip, '2018');
    await tester.ensureVisible(chip2018);
    await tester.tap(chip2018);
    await tester.pumpAndSettle();

    expect(find.text('Select your 2018 Personal GOTY'), findsOneWidget);
    expect(find.text('OFFICIAL WINNER'), findsOneWidget);
    expect(find.text('God of War'), findsOneWidget);

    // Open picker sheet -> Official Winner is NOT auto-selected
    await tester.tap(find.text('Select your 2018 Personal GOTY'));
    await tester.pumpAndSettle();

    expect(find.text('Choose 2018 Personal GOTY'), findsOneWidget);
    expect(find.text('Official Nominees (6)'), findsOneWidget);
    expect(find.text('Select a Game Above'), findsOneWidget);
    expect(find.text('Red Dead Redemption 2'), findsWidgets);

    // User independently selects Red Dead Redemption 2
    await tester.tap(find.text('Red Dead Redemption 2').first);
    await tester.pumpAndSettle();
    expect(
      find.text('Save 2018 GOTY (Red Dead Redemption 2)'),
      findsOneWidget,
    );

    await tester.binding.setSurfaceSize(null);
  });
}
