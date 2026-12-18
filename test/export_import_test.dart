import 'package:flutter_test/flutter_test.dart';
import 'package:ps_tracker/models/game.dart';
import 'package:ps_tracker/models/user_game.dart';
import 'package:ps_tracker/services/export_import_service.dart';

void main() {
  final service = ExportImportService();

  group('Export & Import Validation', () {
    test('Rejects malformed JSON and wrong app header', () {
      final invalidSyntax = service.validateImportJson(
        rawJson: '{bad json',
        existingLibrary: const [],
        targetUserId: 'u1',
      );
      expect(invalidSyntax.isValid, isFalse);

      final wrongApp = service.validateImportJson(
        rawJson: '{"app": "other_app", "schema_version": 1}',
        existingLibrary: const [],
        targetUserId: 'u1',
      );
      expect(wrongApp.isValid, isFalse);
    });

    test('Detects duplicate games and validates new games accurately', () {
      const existing = [
        UserGame(
          id: 'ug1',
          userId: 'u1',
          gameId: 'g1',
          game: Game(id: 'g1', title: 'Bloodborne'),
          status: GameStatus.platinumed,
        ),
      ];

      final exported = service.buildExportJson(
        userId: 'u1',
        library: const [
          UserGame(
            id: 'ug1',
            userId: 'u1',
            gameId: 'g1',
            game: Game(id: 'g1', title: 'Bloodborne'),
            status: GameStatus.platinumed,
            numericRating: 9.5,
          ),
          UserGame(
            id: 'ug2',
            userId: 'u1',
            gameId: 'g2',
            game: Game(id: 'g2', title: 'Astro Bot'),
            status: GameStatus.completed,
            numericRating: 9.0,
          ),
        ],
        reviews: const [],
        goals: const [],
        journal: const [],
        anticipated: const [],
        wantToPlay: const [],
        replayList: const [],
        gotyList: const [],
      );

      final result = service.validateImportJson(
        rawJson: exported,
        existingLibrary: existing,
        targetUserId: 'u1',
      );

      expect(result.isValid, isTrue);
      expect(result.duplicateGames.length, 1);
      expect(result.newGames.length, 1);
      expect(result.newGames.first.game.title, 'Astro Bot');
    });

    test('Rejects invalid rating step in imported backup', () {
      const payload = '''
      {
        "app": "ps_tracker",
        "schema_version": 1,
        "library": [
          {
            "game_id": "g1",
            "status": "playing",
            "numeric_rating": 8.3,
            "game": { "id": "g1", "title": "Returnal" }
          }
        ]
      }
      ''';

      final result = service.validateImportJson(
        rawJson: payload,
        existingLibrary: const [],
        targetUserId: 'u1',
      );
      expect(result.isValid, isFalse);
      expect(result.errors.first, contains('invalid numeric_rating'));
    });
  });
}
