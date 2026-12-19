import 'dart:math';
import 'package:flutter/foundation.dart';
import '../models/user_game.dart';
import '../providers/library_provider.dart';
import 'supabase_service.dart';

class SharedTierItem {
  const SharedTierItem({
    required this.gameId,
    required this.title,
    required this.tier,
    required this.position,
    this.coverUrl,
    this.numericRating,
    this.trophyBorder = TrophyBorderTier.none,
    this.gotyYears = const [],
  });

  final String gameId;
  final String title;
  final String? coverUrl;
  final TierRank tier;
  final int position;
  final double? numericRating;
  final TrophyBorderTier trophyBorder;
  final List<int> gotyYears;

  Map<String, dynamic> toJson() => {
        'game_id': gameId,
        'title': title,
        'cover_url': coverUrl,
        'tier': tier.value,
        'position': position,
        'numeric_rating': numericRating,
        'trophy_border': trophyBorder.name,
        'goty_years': gotyYears,
      };

  factory SharedTierItem.fromJson(Map<String, dynamic> json) {
    final rawBorder = json['trophy_border']?.toString() ?? 'none';
    final border = TrophyBorderTier.values.firstWhere(
      (b) => b.name == rawBorder,
      orElse: () => TrophyBorderTier.none,
    );
    return SharedTierItem(
      gameId: json['game_id']?.toString() ?? '',
      title: json['title']?.toString() ?? 'Untitled',
      coverUrl: json['cover_url']?.toString(),
      tier: TierRank.fromString(json['tier']?.toString()) ?? TierRank.b,
      position: (json['position'] as num?)?.toInt() ?? 0,
      numericRating: (json['numeric_rating'] as num?)?.toDouble(),
      trophyBorder: border,
      gotyYears: (json['goty_years'] as List<dynamic>?)
              ?.map((e) => (e as num).toInt())
              .toList() ??
          const [],
    );
  }
}

class SharedTierListRecord {
  const SharedTierListRecord({
    required this.userId,
    required this.shareToken,
    required this.isEnabled,
    required this.ownerDisplayName,
    this.ownerAvatarUrl,
    this.items = const [],
    this.updatedAt,
  });

  final String userId;
  final String shareToken;
  final bool isEnabled;
  final String ownerDisplayName;
  final String? ownerAvatarUrl;
  final List<SharedTierItem> items;
  final DateTime? updatedAt;

  List<SharedTierItem> itemsForTier(TierRank tier) {
    final list = items.where((i) => i.tier == tier).toList()
      ..sort((a, b) => a.position.compareTo(b.position));
    return list;
  }

  factory SharedTierListRecord.fromJson(Map<String, dynamic> json) {
    final rawItems = (json['tiers_snapshot'] as List<dynamic>?) ?? const [];
    return SharedTierListRecord(
      userId: json['user_id']?.toString() ?? '',
      shareToken: json['share_token']?.toString() ?? '',
      isEnabled: json['is_enabled'] == true,
      ownerDisplayName: json['owner_display_name']?.toString() ?? 'PS Player',
      ownerAvatarUrl: json['owner_avatar_url']?.toString(),
      items: rawItems
          .whereType<Map<String, dynamic>>()
          .map(SharedTierItem.fromJson)
          .toList(),
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'].toString())
          : null,
    );
  }
}

class TierShareService {
  const TierShareService._();

  static String generateShareToken() {
    final rng = Random.secure();
    final bytes = List<int>.generate(12, (_) => rng.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  static String buildPublicShareUrl(String token) {
    if (kIsWeb) {
      final base = Uri.base;
      final path = base.path.endsWith('/') ? base.path : '${base.path}/';
      return '${base.origin}$path#/shared-tier-list/$token';
    }
    return 'https://aliniakan.github.io/ps-tracker/#/shared-tier-list/$token';
  }

  static List<Map<String, dynamic>> buildSnapshot(LibraryState library) {
    final items = <Map<String, dynamic>>[];
    for (final tier in TierRank.displayTiers) {
      final tierGames = library.gamesForTier(tier);
      for (var i = 0; i < tierGames.length; i++) {
        final ug = tierGames[i];
        items.add(
          SharedTierItem(
            gameId: ug.gameId,
            title: ug.game.title,
            coverUrl: ug.game.coverUrl,
            tier: tier,
            position: i,
            numericRating: ug.numericRating,
            trophyBorder: ug.trophyBorderTier,
            gotyYears: library.gotyYearsFor(ug.gameId),
          ).toJson(),
        );
      }
    }
    return items;
  }

  static Future<SharedTierListRecord?> fetchMyShare(String userId) async {
    final client = SupabaseService.instance.client;
    if (client == null) return null;
    final row = await client
        .from('shared_tier_lists')
        .select()
        .eq('user_id', userId)
        .maybeSingle();
    if (row == null) return null;
    return SharedTierListRecord.fromJson(row);
  }

  static Future<SharedTierListRecord> upsertShare({
    required String userId,
    required String ownerDisplayName,
    required String? ownerAvatarUrl,
    required LibraryState library,
    required bool isEnabled,
    String? existingToken,
    bool regenerateToken = false,
  }) async {
    final client = SupabaseService.instance.client;
    if (client == null) {
      throw StateError('Supabase connection required for public sharing.');
    }
    final token = (regenerateToken || existingToken == null || existingToken.isEmpty)
        ? generateShareToken()
        : existingToken;
    final snapshot = buildSnapshot(library);

    final row = await client
        .from('shared_tier_lists')
        .upsert({
          'user_id': userId,
          'share_token': token,
          'is_enabled': isEnabled,
          'owner_display_name': ownerDisplayName,
          'owner_avatar_url': ownerAvatarUrl,
          'tiers_snapshot': snapshot,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        })
        .select()
        .single();
    return SharedTierListRecord.fromJson(row);
  }

  static Future<SharedTierListRecord?> fetchPublicByToken(String token) async {
    final client = SupabaseService.instance.client;
    if (client == null) return null;
    final row = await client
        .from('shared_tier_lists')
        .select()
        .eq('share_token', token)
        .eq('is_enabled', true)
        .maybeSingle();
    if (row == null) return null;
    return SharedTierListRecord.fromJson(row);
  }
}
