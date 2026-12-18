import 'dart:convert';
import 'dart:typed_data';
import 'package:share_plus/share_plus.dart';
import '../models/lists.dart';
import '../models/review.dart';
import '../models/user_game.dart';

class ImportValidationResult {
  const ImportValidationResult({
    required this.isValid,
    this.errors = const [],
    this.newGames = const [],
    this.duplicateGames = const [],
    this.newReviews = const [],
    this.newGoals = const [],
    this.newJournalEntries = const [],
  });

  final bool isValid;
  final List<String> errors;
  final List<UserGame> newGames;
  final List<UserGame> duplicateGames;
  final List<GameReview> newReviews;
  final List<GamingGoal> newGoals;
  final List<GamingJournalEntry> newJournalEntries;
}

class ExportImportService {
  static const int currentSchemaVersion = 1;

  String buildExportJson({
    required String userId,
    required List<UserGame> library,
    required List<GameReview> reviews,
    required List<GamingGoal> goals,
    required List<GamingJournalEntry> journal,
    required List<AnticipatedGame> anticipated,
    required List<WantToPlayItem> wantToPlay,
    required List<ReplayItem> replayList,
    required List<GameOfTheYear> gotyList,
  }) {
    final payload = {
      'schema_version': currentSchemaVersion,
      'app': 'ps_tracker',
      'exported_at': DateTime.now().toUtc().toIso8601String(),
      'user_id': userId,
      'library': library
          .map((ug) => {
                ...ug.toJson(),
                'game': ug.game.toJson(),
              })
          .toList(),
      'reviews': reviews.map((r) => r.toJson()).toList(),
      'goals': goals.map((g) => g.toJson()).toList(),
      'journal': journal.map((j) => j.toJson()).toList(),
      'anticipated': anticipated.map((a) => a.toJson()).toList(),
      'want_to_play': wantToPlay.map((w) => w.toJson()).toList(),
      'replay_list': replayList.map((r) => r.toJson()).toList(),
      'game_of_the_year': gotyList.map((g) => g.toJson()).toList(),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  Future<void> shareExportFile(String jsonContent, {String fileName = 'ps_tracker_backup.json'}) async {
    final bytes = Uint8List.fromList(utf8.encode(jsonContent));
    final file = XFile.fromData(
      bytes,
      mimeType: 'application/json',
      name: fileName,
    );
    await Share.shareXFiles([file], subject: 'PS Tracker Backup');
  }

  /// Strictly validates an exported JSON backup and checks duplicates
  /// against the user's current library without modifying cloud data.
  ImportValidationResult validateImportJson({
    required String rawJson,
    required List<UserGame> existingLibrary,
    required String targetUserId,
  }) {
    final errors = <String>[];
    dynamic decoded;
    try {
      decoded = jsonDecode(rawJson);
    } catch (e) {
      return ImportValidationResult(
        isValid: false,
        errors: ['Invalid JSON syntax: $e'],
      );
    }

    if (decoded is! Map<String, dynamic>) {
      return const ImportValidationResult(
        isValid: false,
        errors: ['Backup root must be a JSON object.'],
      );
    }

    if (decoded['app'] != 'ps_tracker') {
      errors.add('Missing or unrecognized "app": "ps_tracker" header.');
    }

    final schemaVersion = decoded['schema_version'];
    if (schemaVersion is! int || schemaVersion < 1 || schemaVersion > currentSchemaVersion) {
      errors.add('Unsupported schema_version: $schemaVersion.');
    }

    final existingGameKeys = existingLibrary
        .map((e) => '${e.game.title.toLowerCase()}::${e.gameId}')
        .toSet();
    final existingTitles = existingLibrary
        .map((e) => e.game.title.toLowerCase())
        .toSet();

    final newGames = <UserGame>[];
    final duplicateGames = <UserGame>[];

    final libraryRaw = decoded['library'];
    if (libraryRaw != null) {
      if (libraryRaw is! List) {
        errors.add('"library" must be a JSON array.');
      } else {
        for (var i = 0; i < libraryRaw.length; i++) {
          final item = libraryRaw[i];
          if (item is! Map<String, dynamic>) {
            errors.add('library[$i] is not an object.');
            continue;
          }
          final gameMap = item['game'];
          if (gameMap is! Map<String, dynamic> ||
              (gameMap['title']?.toString().trim().isEmpty ?? true)) {
            errors.add('library[$i] is missing valid game metadata.');
            continue;
          }
          final rating = (item['numeric_rating'] as num?)?.toDouble();
          if (rating != null && (rating < 1.0 || rating > 10.0 || (rating * 2) % 1 != 0)) {
            errors.add('library[$i] has invalid numeric_rating ($rating).');
            continue;
          }
          final parsed = UserGame.fromJson(
            {...item, 'user_id': targetUserId, 'games': gameMap},
          );
          final key = '${parsed.game.title.toLowerCase()}::${parsed.gameId}';
          if (existingGameKeys.contains(key) ||
              existingTitles.contains(parsed.game.title.toLowerCase())) {
            duplicateGames.add(parsed);
          } else {
            newGames.add(parsed);
          }
        }
      }
    }

    final newReviews = <GameReview>[];
    final reviewsRaw = decoded['reviews'];
    if (reviewsRaw is List) {
      for (final item in reviewsRaw) {
        if (item is Map<String, dynamic> &&
            (item['title']?.toString().isNotEmpty ?? false)) {
          newReviews.add(GameReview.fromJson({...item, 'user_id': targetUserId}));
        }
      }
    }

    final newGoals = <GamingGoal>[];
    final goalsRaw = decoded['goals'];
    if (goalsRaw is List) {
      for (final item in goalsRaw) {
        if (item is Map<String, dynamic> &&
            (item['title']?.toString().isNotEmpty ?? false)) {
          newGoals.add(GamingGoal.fromJson({...item, 'user_id': targetUserId}));
        }
      }
    }

    final newJournal = <GamingJournalEntry>[];
    final journalRaw = decoded['journal'];
    if (journalRaw is List) {
      for (final item in journalRaw) {
        if (item is Map<String, dynamic> &&
            (item['title']?.toString().isNotEmpty ?? false)) {
          newJournal.add(
            GamingJournalEntry.fromJson({...item, 'user_id': targetUserId}),
          );
        }
      }
    }

    return ImportValidationResult(
      isValid: errors.isEmpty,
      errors: errors,
      newGames: newGames,
      duplicateGames: duplicateGames,
      newReviews: newReviews,
      newGoals: newGoals,
      newJournalEntries: newJournal,
    );
  }
}
