import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ps_tracker/core/widgets/platform_logo_badge.dart';
import 'package:ps_tracker/core/widgets/platinum_rank.dart';
import 'package:ps_tracker/models/game.dart';
import 'package:ps_tracker/models/user_game.dart';

void main() {
  group('Expanded PlatinumRank progression (every 10 Platinums)', () {
    test('preserves early progression and unlocks a higher rank every 10 Platinums', () {
      expect(PlatinumRank.fromCount(0), PlatinumRank.unranked);
      expect(PlatinumRank.fromCount(1), PlatinumRank.copper);
      expect(PlatinumRank.fromCount(2), PlatinumRank.copper);
      expect(PlatinumRank.fromCount(3), PlatinumRank.bronze);
      expect(PlatinumRank.fromCount(5), PlatinumRank.bronze);
      expect(PlatinumRank.fromCount(6), PlatinumRank.silver);
      expect(PlatinumRank.fromCount(9), PlatinumRank.silver);
      expect(PlatinumRank.fromCount(10), PlatinumRank.gold);
      expect(PlatinumRank.fromCount(19), PlatinumRank.gold);
      expect(PlatinumRank.fromCount(20), PlatinumRank.platinum);
      expect(PlatinumRank.fromCount(29), PlatinumRank.platinum);
      expect(PlatinumRank.fromCount(30), PlatinumRank.platinum2);
      expect(PlatinumRank.fromCount(40), PlatinumRank.diamond);
      expect(PlatinumRank.fromCount(49), PlatinumRank.diamond);
      expect(PlatinumRank.fromCount(50), PlatinumRank.diamond2);
      expect(PlatinumRank.fromCount(60), PlatinumRank.master);
      expect(PlatinumRank.fromCount(70), PlatinumRank.master2);
      expect(PlatinumRank.fromCount(80), PlatinumRank.grandmaster);
      expect(PlatinumRank.fromCount(90), PlatinumRank.grandmaster2);
      expect(PlatinumRank.fromCount(99), PlatinumRank.grandmaster2);
      expect(PlatinumRank.fromCount(100), PlatinumRank.legend);

      expect(PlatinumRank.displayLabelForCount(100), 'Legend');
      expect(PlatinumRank.displayLabelForCount(110), 'Legend II');
      expect(PlatinumRank.displayLabelForCount(120), 'Legend III');
    });
  });

  group('23-day Currently Playing cutoff', () {
    final now = DateTime(2026, 12, 27, 12, 0);
    const sampleGame = Game(id: 'g1', title: 'Sample PS5 Game');

    test('includes started games played within 23 days and excludes older than 23 days', () {
      final played22d = UserGame(
        id: '1',
        userId: 'u1',
        gameId: 'g1',
        game: sampleGame,
        status: GameStatus.playing,
        isManualStatus: true,
        trophyProgress: 35,
        lastPlayedAt: now.subtract(const Duration(days: 22)),
      );
      expect(played22d.isCurrentlyPlayingAt(now), isTrue);

      final played23d = played22d.copyWith(
        lastPlayedAt: now.subtract(const Duration(days: 23)),
      );
      expect(played23d.isCurrentlyPlayingAt(now), isTrue);

      final played24d = played22d.copyWith(
        lastPlayedAt: now.subtract(const Duration(days: 24)),
      );
      expect(played24d.isCurrentlyPlayingAt(now), isFalse);
      // Preserves underlying game record & progress.
      expect(played24d.trophyProgress, 35);
      expect(played24d.game.title, 'Sample PS5 Game');
    });

    test('excludes missing timestamp, 0% unplayed, and Platinumed titles', () {
      const noTimestamp = UserGame(
        id: '2',
        userId: 'u1',
        gameId: 'g1',
        game: sampleGame,
        status: GameStatus.playing,
        isManualStatus: true,
        trophyProgress: 40,
      );
      expect(noTimestamp.isCurrentlyPlayingAt(now), isFalse);

      final zeroProgress = UserGame(
        id: '3',
        userId: 'u1',
        gameId: 'g1',
        game: sampleGame,
        status: GameStatus.playing,
        isManualStatus: true,
        trophyProgress: 0,
        lastPlayedAt: now.subtract(const Duration(days: 1)),
      );
      expect(zeroProgress.isCurrentlyPlayingAt(now), isFalse);

      final platinumed = UserGame(
        id: '4',
        userId: 'u1',
        gameId: 'g1',
        game: sampleGame,
        status: GameStatus.playing,
        earnedPlatinum: 1,
        trophyProgress: 100,
        lastPlayedAt: now.subtract(const Duration(days: 1)),
      );
      expect(platinumed.isCurrentlyPlayingAt(now), isFalse);
    });
  });

  group('PlatformLogoBadge (PS4 & PS5 original PNG logos)', () {
    test('maps PS5 and PS4 to supplied PNG asset paths and leaves others to text fallback', () {
      expect(
        PlatformLogoBadge.assetPathForPlatform('PS5'),
        'assets/images/platforms/ps5_logo.png',
      );
      expect(
        PlatformLogoBadge.assetPathForPlatform('PlayStation 5'),
        'assets/images/platforms/ps5_logo.png',
      );
      expect(
        PlatformLogoBadge.assetPathForPlatform('PS4'),
        'assets/images/platforms/ps4_logo.png',
      );
      expect(
        PlatformLogoBadge.assetPathForPlatform('PlayStation 4'),
        'assets/images/platforms/ps4_logo.png',
      );
      expect(PlatformLogoBadge.assetPathForPlatform('PS3'), isNull);
    });

    testWidgets('renders white #FFFFFF bordered #D0D0D0 container with BoxFit.contain',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: PlatformLogoBadge(platform: 'PS5'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final container = tester.widget<Container>(find.byType(Container).first);
      final deco = container.decoration as BoxDecoration;
      expect(deco.color, const Color(0xFFFFFFFF));
      expect((deco.border as Border).top.color, const Color(0xFFD0D0D0));
      expect(deco.borderRadius, BorderRadius.circular(4));

      final img = tester.widget<Image>(find.byType(Image));
      expect(img.fit, BoxFit.contain);
    });
  });
}
