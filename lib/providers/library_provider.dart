import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../features/auth/auth_controller.dart';
import '../models/game.dart';
import '../models/lists.dart';
import '../models/review.dart';
import '../models/user_game.dart';
import '../services/export_import_service.dart';
import '../services/local_cache_service.dart';
import '../services/supabase_service.dart';

class LibraryState extends Equatable {
  const LibraryState({
    this.isLoading = false,
    this.games = const [],
    this.reviews = const [],
    this.tierOrder = const {},
    this.anticipated = const [],
    this.wantToPlay = const [],
    this.replayList = const [],
    this.gotyList = const [],
    this.goals = const [],
    this.journal = const [],
    this.featuredTrophies = const [],
    this.errorMessage,
  });

  final bool isLoading;
  final List<UserGame> games;
  final List<GameReview> reviews;
  final Map<String, int> tierOrder; // gameId -> rank_position
  final List<AnticipatedGame> anticipated;
  final List<WantToPlayItem> wantToPlay;
  final List<ReplayItem> replayList;
  final List<GameOfTheYear> gotyList;
  final List<GamingGoal> goals;
  final List<GamingJournalEntry> journal;
  final List<FeaturedTrophy> featuredTrophies;
  final String? errorMessage;

  List<UserGame> gamesForTier(TierRank tier) {
    final target = tier.canonical;
    final list = games.where((g) => g.effectiveTier?.canonical == target).toList();
    list.sort((a, b) {
      final posA = tierOrder[a.gameId] ?? 9999;
      final posB = tierOrder[b.gameId] ?? 9999;
      if (posA != posB) return posA.compareTo(posB);
      final ra = a.numericRating ?? -1;
      final rb = b.numericRating ?? -1;
      if (ra != rb) return rb.compareTo(ra);
      return a.game.title.compareTo(b.game.title);
    });
    return list;
  }

  int get completedCount =>
      games.where((g) => g.isCompletedWithoutPlatinum).length;

  int get platinumGameCount => games.where((g) => g.isPlatinum).length;

  int? gotyYearFor(String gameId) {
    final years = gotyYearsFor(gameId);
    return years.isEmpty ? null : years.first;
  }

  List<int> gotyYearsFor(String gameId) {
    final years = gotyList
        .where((g) => g.gameId == gameId)
        .map((g) => g.year)
        .toSet()
        .toList()
      ..sort((a, b) => b.compareTo(a));
    return years;
  }

  double? get averageRating {
    final rated = games.where((g) => g.numericRating != null).toList();
    if (rated.isEmpty) return null;
    final sum = rated.fold<double>(0, (acc, g) => acc + g.numericRating!);
    return sum / rated.length;
  }

  LibraryState copyWith({
    bool? isLoading,
    List<UserGame>? games,
    List<GameReview>? reviews,
    Map<String, int>? tierOrder,
    List<AnticipatedGame>? anticipated,
    List<WantToPlayItem>? wantToPlay,
    List<ReplayItem>? replayList,
    List<GameOfTheYear>? gotyList,
    List<GamingGoal>? goals,
    List<GamingJournalEntry>? journal,
    List<FeaturedTrophy>? featuredTrophies,
    String? errorMessage,
    bool clearError = false,
  }) {
    return LibraryState(
      isLoading: isLoading ?? this.isLoading,
      games: games ?? this.games,
      reviews: reviews ?? this.reviews,
      tierOrder: tierOrder ?? this.tierOrder,
      anticipated: anticipated ?? this.anticipated,
      wantToPlay: wantToPlay ?? this.wantToPlay,
      replayList: replayList ?? this.replayList,
      gotyList: gotyList ?? this.gotyList,
      goals: goals ?? this.goals,
      journal: journal ?? this.journal,
      featuredTrophies: featuredTrophies ?? this.featuredTrophies,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  List<Object?> get props => [
        isLoading,
        games,
        reviews,
        tierOrder,
        anticipated,
        wantToPlay,
        replayList,
        gotyList,
        goals,
        journal,
        featuredTrophies,
        errorMessage,
      ];
}

class LibraryController extends StateNotifier<LibraryState> {
  LibraryController(this._auth) : super(const LibraryState(isLoading: true)) {
    if (_auth.isSignedIn) {
      load();
    } else {
      state = const LibraryState();
    }
  }

  final AuthState _auth;
  final _cache = LocalCacheService.instance;
  static const _uuid = Uuid();
  final Set<String> _manualStatusGameIds = {};
  Future<void>? _loadInFlight;

  String get _uid => _auth.userId ?? AuthController.localPreviewUserId;
  String get _cacheKey => 'library_bundle_$_uid';

  Future<void> load() {
    return _loadInFlight ??= _performLoad().whenComplete(() {
      _loadInFlight = null;
    });
  }

  Future<void> _performLoad() async {
    state = state.copyWith(isLoading: state.games.isEmpty, clearError: true);
    await _loadFromCache();
    if (!mounted) return;
    // Render cached library immediately while cloud queries refresh in parallel.
    if (state.games.isNotEmpty) {
      state = state.copyWith(isLoading: false);
    }

    final client = SupabaseService.instance.client;
    if (client != null && _auth.isAuthenticated) {
      try {
        final results = await Future.wait([
          client
              .from('user_games')
              .select('*, games(*)')
              .eq('user_id', _uid)
              .order('last_played_at', ascending: false, nullsFirst: false)
              .order('updated_at', ascending: false),
          client.from('game_reviews').select('*, games(*)').eq('user_id', _uid).order('reviewed_at', ascending: false),
          client.from('game_rankings').select().eq('user_id', _uid),
          client.from('anticipated_games').select().eq('user_id', _uid).order('priority', ascending: false),
          client.from('want_to_play').select('*, games(*)').eq('user_id', _uid).order('priority', ascending: false),
          client.from('replay_list').select('*, games(*)').eq('user_id', _uid).order('sort_order'),
          client.from('game_of_the_year').select('*, games(*)').eq('user_id', _uid).order('year', ascending: false),
          client.from('gaming_goals').select().eq('user_id', _uid).order('created_at', ascending: false),
          client.from('gaming_journal').select().eq('user_id', _uid).order('entry_date', ascending: false),
          client.from('featured_trophies').select().eq('user_id', _uid).order('display_order'),
        ]);

        final tierMap = <String, int>{};
        final rankingTierMap = <String, TierRank>{};
        for (final row in (results[2] as List<dynamic>)) {
          final m = row as Map<String, dynamic>;
          final gid = m['game_id']?.toString();
          if (gid != null) {
            tierMap[gid] = (m['rank_position'] as num?)?.toInt() ?? 0;
            final parsedTier = TierRank.fromString(m['tier']?.toString());
            if (parsedTier != null) rankingTierMap[gid] = parsedTier;
          }
        }

        final parsedGames = (results[0] as List<dynamic>).map((e) {
          var ug = UserGame.fromJson(e as Map<String, dynamic>);
          final restoredTier = ug.tier ?? rankingTierMap[ug.gameId];
          final restoredManual =
              ug.isManualStatus || _manualStatusGameIds.contains(ug.gameId);
          if (restoredTier != ug.tier || restoredManual != ug.isManualStatus) {
            ug = ug.copyWith(
              tier: restoredTier,
              isManualStatus: restoredManual,
            );
          }
          return ug;
        }).toList();

        if (!mounted) return;
        state = LibraryState(
          isLoading: false,
          games: parsedGames,
          reviews: (results[1] as List<dynamic>)
              .map((e) => GameReview.fromJson(e as Map<String, dynamic>))
              .toList(),
          tierOrder: tierMap,
          anticipated: (results[3] as List<dynamic>)
              .map((e) => AnticipatedGame.fromJson(e as Map<String, dynamic>))
              .toList(),
          wantToPlay: (results[4] as List<dynamic>)
              .map((e) => WantToPlayItem.fromJson(e as Map<String, dynamic>))
              .toList(),
          replayList: (results[5] as List<dynamic>)
              .map((e) => ReplayItem.fromJson(e as Map<String, dynamic>))
              .toList(),
          gotyList: (results[6] as List<dynamic>)
              .map((e) => GameOfTheYear.fromJson(e as Map<String, dynamic>))
              .toList(),
          goals: (results[7] as List<dynamic>)
              .map((e) => GamingGoal.fromJson(e as Map<String, dynamic>))
              .toList(),
          journal: (results[8] as List<dynamic>)
              .map((e) => GamingJournalEntry.fromJson(e as Map<String, dynamic>))
              .toList(),
          featuredTrophies: (results[9] as List<dynamic>)
              .map((e) => FeaturedTrophy.fromJson(e as Map<String, dynamic>))
              .toList(),
        );
        await _persistCache();
        return;
      } catch (e) {
        state = state.copyWith(
          isLoading: false,
          errorMessage: 'Using cached library (sync error: $e)',
        );
        return;
      }
    }

    state = state.copyWith(isLoading: false);
  }

  Future<void> _loadFromCache() async {
    final cached = await _cache.readJson(_cacheKey);
    if (cached is! Map<String, dynamic>) return;

    List<T> decodeList<T>(String key, T Function(Map<String, dynamic>) parse) {
      final raw = cached[key];
      if (raw is! List) return <T>[];
      return raw
          .whereType<Map<String, dynamic>>()
          .map(parse)
          .toList();
    }

    final rawOrder = cached['tier_order'];
    final tierOrder = <String, int>{};
    if (rawOrder is Map) {
      for (final entry in rawOrder.entries) {
        final v = entry.value;
        if (v is num) tierOrder[entry.key.toString()] = v.toInt();
      }
    }

    final rawManualIds = cached['manual_status_game_ids'];
    if (rawManualIds is List) {
      _manualStatusGameIds
        ..clear()
        ..addAll(rawManualIds.map((e) => e.toString()));
    }

    state = state.copyWith(
      games: decodeList('games', (m) {
        final g = m['game'] is Map<String, dynamic>
            ? Game.fromJson(m['game'] as Map<String, dynamic>)
            : null;
        return UserGame.fromJson(m, game: g);
      }),
      reviews: decodeList('reviews', GameReview.fromJson),
      tierOrder: tierOrder,
      anticipated: decodeList('anticipated', AnticipatedGame.fromJson),
      wantToPlay: decodeList('want_to_play', (m) {
        final g = m['game'] is Map<String, dynamic>
            ? Game.fromJson(m['game'] as Map<String, dynamic>)
            : null;
        return WantToPlayItem.fromJson(m, game: g);
      }),
      replayList: decodeList('replay_list', (m) {
        final g = m['game'] is Map<String, dynamic>
            ? Game.fromJson(m['game'] as Map<String, dynamic>)
            : null;
        return ReplayItem.fromJson(m, game: g);
      }),
      gotyList: decodeList('goty', (m) {
        final g = m['game'] is Map<String, dynamic>
            ? Game.fromJson(m['game'] as Map<String, dynamic>)
            : null;
        return GameOfTheYear.fromJson(m, game: g);
      }),
      goals: decodeList('goals', GamingGoal.fromJson),
      journal: decodeList('journal', GamingJournalEntry.fromJson),
      featuredTrophies: decodeList('featured_trophies', FeaturedTrophy.fromJson),
    );
  }

  Future<void> _persistCache() async {
    await _cache.writeJson(_cacheKey, {
      'games': state.games
          .map((e) => {...e.toJson(), 'game': e.game.toJson()})
          .toList(),
      'reviews': state.reviews.map((e) => e.toJson()).toList(),
      'tier_order': state.tierOrder,
      'manual_status_game_ids': _manualStatusGameIds.toList(),
      'anticipated': state.anticipated.map((e) => e.toJson()).toList(),
      'want_to_play': state.wantToPlay
          .map((e) => {...e.toJson(), 'game': e.game.toJson()})
          .toList(),
      'replay_list': state.replayList
          .map((e) => {...e.toJson(), 'game': e.game.toJson()})
          .toList(),
      'goty': state.gotyList
          .map((e) => {...e.toJson(), 'game': e.game.toJson()})
          .toList(),
      'goals': state.goals.map((e) => e.toJson()).toList(),
      'journal': state.journal.map((e) => e.toJson()).toList(),
      'featured_trophies': state.featuredTrophies.map((e) => e.toJson()).toList(),
    });
  }

  Future<Game> _ensureCloudGame(Game game) async {
    final client = SupabaseService.instance.client;
    if (client == null || !_auth.isAuthenticated) return game;

    final isUuid = RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
    ).hasMatch(game.id);

    final payload = {
      if (isUuid) 'id': game.id,
      'slug': game.slug,
      'title': game.title,
      'cover_url': game.coverUrl,
      'backdrop_url': game.backdropUrl,
      'release_date': game.releaseDate?.toIso8601String().split('T').first,
      'platforms': game.platforms,
      'genres': game.genres,
      'developer': game.developer,
      'publisher': game.publisher,
      'summary': game.summary,
      'source': game.source,
      'external_id': game.externalId ?? game.id,
      'psn_np_comm_id': game.psnNpCommId,
      'metacritic_score': game.metacriticScore,
    };

    final inserted = await client
        .from('games')
        .upsert(payload, onConflict: 'source,external_id')
        .select()
        .single();
    return Game.fromJson(inserted);
  }

  Future<void> _upsertUserGameCloud(dynamic client, UserGame item) async {
    final payload = item.toJson();
    try {
      await client
          .from('user_games')
          .upsert(payload, onConflict: 'user_id,game_id');
    } catch (_) {
      final fallback = Map<String, dynamic>.from(payload)
        ..remove('is_manual_status')
        ..remove('predicted_rating')
        ..remove('predicted_rating_locked')
        ..remove('predicted_at')
        ..remove('drop_reason')
        ..remove('drop_reason_note')
        ..remove('drop_prompt_dismissed_at');
      if (fallback['status'] == GameStatus.none.value) {
        fallback['status'] = GameStatus.backlog.value;
      }
      await client
          .from('user_games')
          .upsert(fallback, onConflict: 'user_id,game_id');
    }
  }

  /// Sets or clears a pre-play predicted rating (1.0–10.0, half steps).
  /// Silently no-ops if the game's prediction is already locked by play.
  Future<void> setPredictedRating({
    required Game game,
    required double? predictedRating,
    String platform = 'PS5',
  }) async {
    final existingIdx = state.games.indexWhere((g) => g.gameId == game.id);
    if (existingIdx >= 0 && state.games[existingIdx].isPredictionLocked) {
      return;
    }

    final syncedGame = await _ensureCloudGame(game);
    final updatedItem = existingIdx >= 0
        ? state.games[existingIdx].copyWith(
            game: syncedGame,
            gameId: syncedGame.id,
            predictedRating: predictedRating,
            clearPredictedRating: predictedRating == null,
            predictedAt: predictedRating == null ? null : DateTime.now(),
            updatedAt: DateTime.now(),
          )
        : UserGame(
            id: _uuid.v4(),
            userId: _uid,
            gameId: syncedGame.id,
            game: syncedGame,
            status: GameStatus.wantToPlay,
            isManualStatus: true,
            platform: platform,
            predictedRating: predictedRating,
            predictedAt: predictedRating == null ? null : DateTime.now(),
            updatedAt: DateTime.now(),
          );

    final nextList = [...state.games];
    if (existingIdx >= 0) {
      nextList[existingIdx] = updatedItem;
    } else {
      nextList.insert(0, updatedItem);
    }
    state = state.copyWith(games: nextList);
    await _persistCache();

    final client = SupabaseService.instance.client;
    if (client != null && _auth.isAuthenticated) {
      await _upsertUserGameCloud(client, updatedItem);
    }
  }

  Future<void> saveDropReason({
    required UserGame userGame,
    required String? reason,
    String? note,
    bool dismissPrompt = false,
  }) async {
    final updated = userGame.copyWith(
      dropReason: reason,
      clearDropReason: reason == null,
      dropReasonNote: note,
      dropPromptDismissedAt:
          dismissPrompt ? DateTime.now() : userGame.dropPromptDismissedAt,
      updatedAt: DateTime.now(),
    );
    final nextList = state.games
        .map((g) => g.gameId == userGame.gameId ? updated : g)
        .toList();
    state = state.copyWith(games: nextList);
    await _persistCache();

    final client = SupabaseService.instance.client;
    if (client != null && _auth.isAuthenticated) {
      await _upsertUserGameCloud(client, updated);
    }
  }

  Future<UserGame> addOrUpdateGame({
    required Game game,
    GameStatus status = GameStatus.none,
    bool isManualStatus = true,
    String platform = 'PS5',
    double? numericRating,
    bool clearRating = false,
    TierRank? tier,
    bool clearTier = false,
    int? playtimeMinutes,
    String? notes,
    bool logActivity = true,
  }) async {
    final syncedGame = await _ensureCloudGame(game);
    final existingIdx = state.games.indexWhere(
      (g) => g.gameId == syncedGame.id || g.game.title.toLowerCase() == syncedGame.title.toLowerCase(),
    );
    final previousGame = existingIdx >= 0 ? state.games[existingIdx] : null;

    if (isManualStatus) {
      _manualStatusGameIds.add(syncedGame.id);
    }

    final effectiveTier = clearTier
        ? null
        : (tier ??
            (numericRating != null ? TierRank.fromRating(numericRating) : null));

    final shouldLockPrediction = (previousGame?.predictedRatingLocked ?? false) ||
        status == GameStatus.playing ||
        status == GameStatus.replaying ||
        status == GameStatus.completed ||
        status == GameStatus.platinumed ||
        status == GameStatus.dropped;

    final updatedItem = existingIdx >= 0
        ? state.games[existingIdx].copyWith(
            game: syncedGame,
            gameId: syncedGame.id,
            status: status,
            isManualStatus: isManualStatus,
            platform: platform,
            numericRating: numericRating,
            clearRating: clearRating,
            tier: effectiveTier,
            clearTier: clearTier,
            playtimeMinutes: playtimeMinutes,
            notes: notes,
            predictedRatingLocked: shouldLockPrediction,
            updatedAt: DateTime.now(),
          )
        : UserGame(
            id: _uuid.v4(),
            userId: _uid,
            gameId: syncedGame.id,
            game: syncedGame,
            status: status,
            isManualStatus: isManualStatus,
            platform: platform,
            numericRating: numericRating,
            tier: effectiveTier,
            playtimeMinutes: playtimeMinutes,
            notes: notes ?? '',
            predictedRatingLocked: shouldLockPrediction,
            updatedAt: DateTime.now(),
          );

    final nextList = [...state.games];
    if (existingIdx >= 0) {
      nextList[existingIdx] = updatedItem;
    } else {
      nextList.insert(0, updatedItem);
    }

    state = state.copyWith(games: nextList);
    await _persistCache();

    final client = SupabaseService.instance.client;
    if (client != null && _auth.isAuthenticated) {
      await _upsertUserGameCloud(client, updatedItem);

      if (clearTier) {
        await client
            .from('game_rankings')
            .delete()
            .eq('user_id', _uid)
            .eq('game_id', syncedGame.id);
      } else if (effectiveTier != null) {
        await client.from('game_rankings').upsert(
          {
            'user_id': _uid,
            'game_id': syncedGame.id,
            'tier': effectiveTier.value,
            'rank_position': state.tierOrder[syncedGame.id] ?? 0,
          },
          onConflict: 'user_id,game_id',
        );
      }

      if (logActivity) {
        if (previousGame == null && status == GameStatus.playing) {
          await _logActivity(
            'started_game',
            syncedGame.id,
            'Started playing ${syncedGame.title}',
          );
        } else if (updatedItem.isPlatinum &&
            (previousGame == null || !previousGame.isPlatinum)) {
          await _logActivity(
            'earned_platinum',
            syncedGame.id,
            'Earned Platinum in ${syncedGame.title}',
          );
        } else if (numericRating != null &&
            previousGame?.numericRating != numericRating) {
          await _logRatingActivity(
            syncedGame.id,
            syncedGame.title,
            numericRating,
            previousRating: previousGame?.numericRating,
          );
        }
      }
    }

    return updatedItem;
  }

  Future<void> removeGame(String userGameId, String gameId) async {
    state = state.copyWith(
      games: state.games.where((g) => g.id != userGameId).toList(),
    );
    await _persistCache();
    final client = SupabaseService.instance.client;
    if (client != null && _auth.isAuthenticated) {
      await client.from('user_games').delete().eq('id', userGameId);
      await client
          .from('game_rankings')
          .delete()
          .eq('user_id', _uid)
          .eq('game_id', gameId);
    }
  }

  /// Computes where a game lands inside [toTier]:
  /// - Moving higher -> lower tier (e.g. S -> B): places at top (0).
  /// - Moving lower -> higher tier (e.g. D -> B): places at bottom ([existingCount]).
  /// - Explicit position (manual reorder) always overrides directional defaults.
  static int computeTierInsertionIndex({
    required TierRank? fromTier,
    required TierRank toTier,
    required int existingCount,
    int? explicitPosition,
  }) {
    if (explicitPosition != null) {
      return explicitPosition.clamp(0, existingCount);
    }
    if (fromTier == null || fromTier == toTier) {
      return existingCount;
    }
    // Lower enum index = higher tier (GOAT=0, S=1, A=2, B=3, C=4, D=5)
    return fromTier.index < toTier.index ? 0 : existingCount;
  }

  Future<void> assignTier({
    required UserGame userGame,
    required TierRank targetTier,
    int? targetPosition,
  }) async {
    final sourceTier = userGame.effectiveTier;
    final nextOrder = Map<String, int>.from(state.tierOrder);

    final remainingInSource = sourceTier != null && sourceTier != targetTier
        ? state
            .gamesForTier(sourceTier)
            .where((g) => g.gameId != userGame.gameId)
            .toList()
        : <UserGame>[];
    for (var i = 0; i < remainingInSource.length; i++) {
      nextOrder[remainingInSource[i].gameId] = i;
    }

    final existingInTier = state
        .gamesForTier(targetTier)
        .where((g) => g.gameId != userGame.gameId)
        .toList();

    final insertAt = computeTierInsertionIndex(
      fromTier: sourceTier,
      toTier: targetTier,
      existingCount: existingInTier.length,
      explicitPosition: targetPosition,
    );

    final updatedEntry = userGame.copyWith(
      tier: targetTier,
      updatedAt: DateTime.now(),
    );
    final reordered = [...existingInTier]..insert(insertAt, updatedEntry);

    for (var i = 0; i < reordered.length; i++) {
      nextOrder[reordered[i].gameId] = i;
    }

    final nextGames = state.games
        .map((g) => g.gameId == userGame.gameId ? updatedEntry : g)
        .toList();

    state = state.copyWith(games: nextGames, tierOrder: nextOrder);
    await _persistCache();

    final client = SupabaseService.instance.client;
    if (client != null && _auth.isAuthenticated) {
      try {
        await _upsertUserGameCloud(client, updatedEntry);

        for (var i = 0; i < remainingInSource.length; i++) {
          await client.from('game_rankings').upsert(
            {
              'user_id': _uid,
              'game_id': remainingInSource[i].gameId,
              'tier': sourceTier!.value,
              'rank_position': i,
            },
            onConflict: 'user_id,game_id',
          );
        }

        for (var i = 0; i < reordered.length; i++) {
          await client.from('game_rankings').upsert(
            {
              'user_id': _uid,
              'game_id': reordered[i].gameId,
              'tier': targetTier.value,
              'rank_position': i,
            },
            onConflict: 'user_id,game_id',
          );
        }
      } catch (e) {
        state = state.copyWith(
          errorMessage: 'Saved locally, cloud tier sync failed: $e',
        );
      }
    }
  }

  Future<void> clearTier(UserGame userGame) async {
    final nextOrder = Map<String, int>.from(state.tierOrder)
      ..remove(userGame.gameId);
    final updatedEntry = userGame.copyWith(
      clearTier: true,
      clearRating: true,
      updatedAt: DateTime.now(),
    );
    final nextGames = state.games
        .map((g) => g.gameId == userGame.gameId ? updatedEntry : g)
        .toList();

    state = state.copyWith(games: nextGames, tierOrder: nextOrder);
    await _persistCache();

    final client = SupabaseService.instance.client;
    if (client != null && _auth.isAuthenticated) {
      try {
        await _upsertUserGameCloud(client, updatedEntry);
        await client
            .from('game_rankings')
            .delete()
            .eq('user_id', _uid)
            .eq('game_id', userGame.gameId);
      } catch (e) {
        state = state.copyWith(
          errorMessage: 'Removed locally, cloud sync failed: $e',
        );
      }
    }
  }

  /// Updates only within-tier ordering (`rank_position`) from a Game Duel result.
  /// Never modifies numeric ratings, tiers, or statuses.
  Future<void> applyDuelWinnerOrder({
    required TierRank tier,
    required Map<String, int> nextOrder,
  }) async {
    state = state.copyWith(tierOrder: nextOrder);
    await _persistCache();

    final client = SupabaseService.instance.client;
    if (client != null && _auth.isAuthenticated) {
      try {
        final tierGames = state.gamesForTier(tier);
        for (var i = 0; i < tierGames.length; i++) {
          final gid = tierGames[i].gameId;
          await client.from('game_rankings').upsert(
            {
              'user_id': _uid,
              'game_id': gid,
              'tier': tier.value,
              'rank_position': nextOrder[gid] ?? i,
            },
            onConflict: 'user_id,game_id',
          );
        }
      } catch (e) {
        state = state.copyWith(
          errorMessage: 'Order saved locally, cloud sync failed: $e',
        );
      }
    }
  }

  Future<void> saveReview({
    required Game game,
    required String title,
    required String body,
    double? numericRating,
    TierRank? tier,
    bool hasSpoilers = false,
  }) async {
    final syncedGame = await _ensureCloudGame(game);
    final existingIdx = state.reviews.indexWhere((r) => r.gameId == syncedGame.id);
    final review = GameReview(
      id: existingIdx >= 0 ? state.reviews[existingIdx].id : _uuid.v4(),
      userId: _uid,
      gameId: syncedGame.id,
      numericRating: numericRating,
      tier: tier,
      title: title.trim(),
      body: body.trim(),
      hasSpoilers: hasSpoilers,
      reviewedAt: DateTime.now(),
      game: syncedGame,
    );

    final next = [...state.reviews];
    if (existingIdx >= 0) {
      next[existingIdx] = review;
    } else {
      next.insert(0, review);
    }
    state = state.copyWith(reviews: next);
    await _persistCache();

    final client = SupabaseService.instance.client;
    if (client != null && _auth.isAuthenticated) {
      await client.from('game_reviews').upsert(
            review.toJson(),
            onConflict: 'user_id,game_id',
          );
      await _logActivity(
        'published_review',
        syncedGame.id,
        'Reviewed ${syncedGame.title}: "${review.title}"',
      );
    }
  }

  Future<void> deleteReview(String reviewId) async {
    state = state.copyWith(
      reviews: state.reviews.where((r) => r.id != reviewId).toList(),
    );
    await _persistCache();
    final client = SupabaseService.instance.client;
    if (client != null && _auth.isAuthenticated) {
      await client.from('game_reviews').delete().eq('id', reviewId);
    }
  }

  // Can't Wait For
  Future<void> addAnticipatedGame({
    required String title,
    String? gameId,
    String? coverUrl,
    DateTime? expectedReleaseDate,
    String? releaseWindowLabel,
    String platform = 'PS5',
    int priority = 3,
    String notes = '',
  }) async {
    final item = AnticipatedGame(
      id: _uuid.v4(),
      userId: _uid,
      gameId: gameId,
      title: title.trim(),
      coverUrl: coverUrl?.trim().isEmpty == true ? null : coverUrl?.trim(),
      expectedReleaseDate: expectedReleaseDate,
      releaseWindowLabel: releaseWindowLabel,
      platform: platform,
      priority: priority,
      notes: notes.trim(),
    );
    state = state.copyWith(anticipated: [item, ...state.anticipated]);
    await _persistCache();
    final client = SupabaseService.instance.client;
    if (client != null && _auth.isAuthenticated) {
      await client.from('anticipated_games').insert(item.toJson());
    }
  }

  Future<void> removeAnticipatedGame(String id) async {
    state = state.copyWith(
      anticipated: state.anticipated.where((a) => a.id != id).toList(),
    );
    await _persistCache();
    final client = SupabaseService.instance.client;
    if (client != null && _auth.isAuthenticated) {
      await client.from('anticipated_games').delete().eq('id', id);
    }
  }

  Future<void> moveAnticipatedToLibrary(AnticipatedGame item) async {
    final game = Game(
      id: item.gameId ?? _uuid.v4(),
      title: item.title,
      coverUrl: item.coverUrl,
      releaseDate: item.expectedReleaseDate,
      platforms: [item.platform],
    );
    await addOrUpdateGame(
      game: game,
      status: GameStatus.backlog,
      platform: item.platform,
      notes: item.notes,
    );
    await removeAnticipatedGame(item.id);
  }

  // Want to Play
  Future<void> addWantToPlay({
    required Game game,
    String platform = 'PS5',
    int priority = 3,
    String notes = '',
  }) async {
    final synced = await _ensureCloudGame(game);
    final item = WantToPlayItem(
      id: _uuid.v4(),
      userId: _uid,
      gameId: synced.id,
      game: synced,
      platform: platform,
      priority: priority,
      notes: notes.trim(),
    );
    final filtered = state.wantToPlay.where((w) => w.gameId != synced.id).toList();
    state = state.copyWith(wantToPlay: [item, ...filtered]);
    await _persistCache();

    final client = SupabaseService.instance.client;
    if (client != null && _auth.isAuthenticated) {
      await client
          .from('want_to_play')
          .upsert(item.toJson(), onConflict: 'user_id,game_id');
    }
  }

  Future<void> removeWantToPlay(String id) async {
    state = state.copyWith(
      wantToPlay: state.wantToPlay.where((w) => w.id != id).toList(),
    );
    await _persistCache();
    final client = SupabaseService.instance.client;
    if (client != null && _auth.isAuthenticated) {
      await client.from('want_to_play').delete().eq('id', id);
    }
  }

  Future<void> moveWantToPlayToLibrary(
    WantToPlayItem item, {
    GameStatus targetStatus = GameStatus.playing,
  }) async {
    await addOrUpdateGame(
      game: item.game,
      status: targetStatus,
      platform: item.platform,
      notes: item.notes,
    );
    await removeWantToPlay(item.id);
  }

  // Replay List
  Future<void> addReplayItem({
    required Game game,
    String reason = '',
    DateTime? targetDate,
  }) async {
    final synced = await _ensureCloudGame(game);
    final item = ReplayItem(
      id: _uuid.v4(),
      userId: _uid,
      gameId: synced.id,
      game: synced,
      sortOrder: state.replayList.length,
      reason: reason.trim(),
      targetDate: targetDate,
    );
    final filtered = state.replayList.where((r) => r.gameId != synced.id).toList();
    state = state.copyWith(replayList: [...filtered, item]);
    await _persistCache();
    final client = SupabaseService.instance.client;
    if (client != null && _auth.isAuthenticated) {
      await client
          .from('replay_list')
          .upsert(item.toJson(), onConflict: 'user_id,game_id');
    }
  }

  Future<void> removeReplayItem(String id) async {
    state = state.copyWith(
      replayList: state.replayList.where((r) => r.id != id).toList(),
    );
    await _persistCache();
    final client = SupabaseService.instance.client;
    if (client != null && _auth.isAuthenticated) {
      await client.from('replay_list').delete().eq('id', id);
    }
  }

  // GOTY
  Future<void> setGoty({
    required int year,
    required Game game,
    String notes = '',
  }) async {
    final synced = await _ensureCloudGame(game);
    final goty = GameOfTheYear(
      id: _uuid.v4(),
      userId: _uid,
      year: year,
      gameId: synced.id,
      game: synced,
      notes: notes.trim(),
    );
    final next = state.gotyList.where((g) => g.year != year).toList()
      ..add(goty)
      ..sort((a, b) => b.year.compareTo(a.year));
    state = state.copyWith(gotyList: next);
    await _persistCache();

    final client = SupabaseService.instance.client;
    if (client != null && _auth.isAuthenticated) {
      await client
          .from('game_of_the_year')
          .upsert(goty.toJson(), onConflict: 'user_id,year');
      await _logActivity('updated_goty', synced.id, 'Selected ${synced.title} as $year GOTY');
    }
  }

  // Gaming Goals
  Future<void> addGoal({
    required String title,
    required GoalType goalType,
    required int targetValue,
    int currentValue = 0,
    DateTime? deadline,
  }) async {
    final goal = GamingGoal(
      id: _uuid.v4(),
      userId: _uid,
      title: title.trim(),
      goalType: goalType,
      targetValue: targetValue,
      currentValue: currentValue,
      deadline: deadline,
      isCompleted: currentValue >= targetValue,
      completedAt: currentValue >= targetValue ? DateTime.now() : null,
    );
    state = state.copyWith(goals: [goal, ...state.goals]);
    await _persistCache();
    final client = SupabaseService.instance.client;
    if (client != null && _auth.isAuthenticated) {
      await client.from('gaming_goals').insert(goal.toJson());
    }
  }

  Future<void> updateGoalProgress(GamingGoal goal, int newValue) async {
    final completed = newValue >= goal.targetValue;
    final updated = goal.copyWith(
      currentValue: newValue.clamp(0, goal.targetValue * 10),
      isCompleted: completed,
      completedAt: completed ? (goal.completedAt ?? DateTime.now()) : null,
    );
    state = state.copyWith(
      goals: state.goals.map((g) => g.id == goal.id ? updated : g).toList(),
    );
    await _persistCache();
    final client = SupabaseService.instance.client;
    if (client != null && _auth.isAuthenticated) {
      await client.from('gaming_goals').update(updated.toJson()).eq('id', goal.id);
      if (completed && !goal.isCompleted) {
        await _logActivity('reached_goal', null, 'Achieved gaming goal: ${goal.title}');
      }
    }
  }

  Future<void> toggleGoalCompleted(GamingGoal goal) async {
    final nextCompleted = !goal.isCompleted;
    final updated = goal.copyWith(
      isCompleted: nextCompleted,
      currentValue: nextCompleted ? goal.targetValue : goal.currentValue,
      completedAt: nextCompleted ? DateTime.now() : null,
    );
    state = state.copyWith(
      goals: state.goals.map((g) => g.id == goal.id ? updated : g).toList(),
    );
    await _persistCache();
    final client = SupabaseService.instance.client;
    if (client != null && _auth.isAuthenticated) {
      await client.from('gaming_goals').update(updated.toJson()).eq('id', goal.id);
      if (nextCompleted) {
        await _logActivity('reached_goal', null, 'Completed gaming goal: ${goal.title}');
      }
    }
  }

  Future<void> deleteGoal(String id) async {
    state = state.copyWith(goals: state.goals.where((g) => g.id != id).toList());
    await _persistCache();
    final client = SupabaseService.instance.client;
    if (client != null && _auth.isAuthenticated) {
      await client.from('gaming_goals').delete().eq('id', id);
    }
  }

  // Gaming Journal
  Future<void> addJournalEntry({
    required String gameTitle,
    required String title,
    required String content,
    DateTime? entryDate,
    String? gameId,
    String? imageUrl,
    String notes = '',
  }) async {
    final entry = GamingJournalEntry(
      id: _uuid.v4(),
      userId: _uid,
      gameId: gameId,
      gameTitle: gameTitle.trim(),
      entryDate: entryDate ?? DateTime.now(),
      title: title.trim(),
      content: content.trim(),
      imageUrl: imageUrl,
      notes: notes.trim(),
    );
    state = state.copyWith(journal: [entry, ...state.journal]);
    await _persistCache();
    final client = SupabaseService.instance.client;
    if (client != null && _auth.isAuthenticated) {
      await client.from('gaming_journal').insert(entry.toJson());
    }
  }

  Future<void> deleteJournalEntry(String id) async {
    state = state.copyWith(
      journal: state.journal.where((j) => j.id != id).toList(),
    );
    await _persistCache();
    final client = SupabaseService.instance.client;
    if (client != null && _auth.isAuthenticated) {
      await client.from('gaming_journal').delete().eq('id', id);
    }
  }

  // Featured Platinum / Trophy Showcase
  Future<void> toggleFeaturedTrophy(UserGame ug) async {
    final existingIdx = state.featuredTrophies.indexWhere(
      (f) => f.gameId == ug.gameId || f.gameTitle == ug.game.title,
    );
    if (existingIdx >= 0) {
      final targetId = state.featuredTrophies[existingIdx].id;
      state = state.copyWith(
        featuredTrophies:
            state.featuredTrophies.where((f) => f.id != targetId).toList(),
      );
      await _persistCache();
      final client = SupabaseService.instance.client;
      if (client != null && _auth.isAuthenticated) {
        await client.from('featured_trophies').delete().eq('id', targetId);
      }
      return;
    }

    if (state.featuredTrophies.length >= 6) return;

    final featured = FeaturedTrophy(
      id: _uuid.v4(),
      userId: _uid,
      gameId: ug.gameId,
      gameTitle: ug.game.title,
      trophyName: '${ug.game.title} Platinum',
      trophyType: TrophyType.platinum,
      gameCoverUrl: ug.game.coverUrl,
      displayOrder: state.featuredTrophies.length,
    );
    state = state.copyWith(
      featuredTrophies: [...state.featuredTrophies, featured],
    );
    await _persistCache();
    final client = SupabaseService.instance.client;
    if (client != null && _auth.isAuthenticated) {
      await client.from('featured_trophies').insert(featured.toJson());
    }
  }

  // Import validated backup without wiping cloud data
  Future<int> importValidatedData(ImportValidationResult validated) async {
    var importedCount = 0;
    for (final ug in validated.newGames) {
      await addOrUpdateGame(
        game: ug.game,
        status: ug.status,
        platform: ug.platform,
        numericRating: ug.numericRating,
        tier: ug.tier,
        playtimeMinutes: ug.playtimeMinutes,
        notes: ug.notes,
        logActivity: false,
      );
      importedCount++;
    }
    for (final g in validated.newGoals) {
      if (!state.goals.any((e) => e.title.toLowerCase() == g.title.toLowerCase())) {
        await addGoal(
          title: g.title,
          goalType: g.goalType,
          targetValue: g.targetValue,
          currentValue: g.currentValue,
          deadline: g.deadline,
        );
        importedCount++;
      }
    }
    for (final j in validated.newJournalEntries) {
      if (!state.journal.any((e) => e.title == j.title && e.entryDate == j.entryDate)) {
        await addJournalEntry(
          gameTitle: j.gameTitle,
          title: j.title,
          content: j.content,
          entryDate: j.entryDate,
          notes: j.notes,
        );
        importedCount++;
      }
    }
    return importedCount;
  }

  Future<void> _logRatingActivity(
    String gameId,
    String title,
    double newRating, {
    double? previousRating,
  }) async {
    final client = SupabaseService.instance.client;
    if (client == null || !_auth.isAuthenticated) return;
    final formattedNew = newRating.toStringAsFixed(1);
    final summary = previousRating != null
        ? 'Updated $title rating from ${previousRating.toStringAsFixed(1)} to $formattedNew/10'
        : 'Rated $title $formattedNew/10';
    try {
      // Deduplicate rapid/intermediate adjustments for the same game within 10 minutes
      final cutoff = DateTime.now()
          .toUtc()
          .subtract(const Duration(minutes: 10))
          .toIso8601String();
      final recent = await client
          .from('activities')
          .select('id, summary')
          .eq('user_id', _uid)
          .eq('activity_type', 'rated_game')
          .eq('game_id', gameId)
          .gte('created_at', cutoff)
          .order('created_at', ascending: false)
          .limit(1);

      if (recent.isNotEmpty) {
        final existingId = recent.first['id'].toString();
        final existingSummary = recent.first['summary']?.toString() ?? '';
        // Preserve original "from X" baseline if we already started a rating update session
        final fromMatch =
            RegExp(r'from (\d+(?:\.\d)?) to ').firstMatch(existingSummary);
        final finalSummary = fromMatch != null
            ? 'Updated $title rating from ${fromMatch.group(1)} to $formattedNew/10'
            : summary;
        await client
            .from('activities')
            .update({'summary': finalSummary})
            .eq('id', existingId);
        return;
      }

      await client.from('activities').insert({
        'user_id': _uid,
        'activity_type': 'rated_game',
        'game_id': gameId,
        'summary': summary,
      });
    } catch (_) {}
  }

  Future<void> _logActivity(String type, String? gameId, String summary) async {
    final client = SupabaseService.instance.client;
    if (client == null || !_auth.isAuthenticated) return;
    try {
      await client.from('activities').insert({
        'user_id': _uid,
        'activity_type': type,
        'game_id': gameId,
        'summary': summary,
      });
    } catch (_) {}
  }
}

final libraryProvider =
    StateNotifierProvider<LibraryController, LibraryState>((ref) {
  final auth = ref.watch(authControllerProvider);
  return LibraryController(auth);
});
