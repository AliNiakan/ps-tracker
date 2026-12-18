import 'package:equatable/equatable.dart';

class Game extends Equatable {
  const Game({
    required this.id,
    required this.title,
    this.slug,
    this.coverUrl,
    this.backdropUrl,
    this.releaseDate,
    this.platforms = const ['PS5'],
    this.genres = const [],
    this.developer,
    this.publisher,
    this.summary,
    this.source = 'manual',
    this.externalId,
    this.psnNpCommId,
    this.metacriticScore,
  });

  final String id;
  final String title;
  final String? slug;
  final String? coverUrl;
  final String? backdropUrl;
  final DateTime? releaseDate;
  final List<String> platforms;
  final List<String> genres;
  final String? developer;
  final String? publisher;
  final String? summary;
  final String source;
  final String? externalId;
  final String? psnNpCommId;
  final int? metacriticScore;

  factory Game.fromJson(Map<String, dynamic> json) {
    return Game(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? 'Untitled Game',
      slug: json['slug']?.toString(),
      coverUrl: json['cover_url']?.toString(),
      backdropUrl: json['backdrop_url']?.toString(),
      releaseDate: json['release_date'] != null
          ? DateTime.tryParse(json['release_date'].toString())
          : null,
      platforms: (json['platforms'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const ['PS5'],
      genres: (json['genres'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      developer: json['developer']?.toString(),
      publisher: json['publisher']?.toString(),
      summary: json['summary']?.toString(),
      source: json['source']?.toString() ?? 'manual',
      externalId: json['external_id']?.toString(),
      psnNpCommId: json['psn_np_comm_id']?.toString(),
      metacriticScore: (json['metacritic_score'] as num?)?.toInt(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'slug': slug,
        'cover_url': coverUrl,
        'backdrop_url': backdropUrl,
        'release_date': releaseDate?.toIso8601String().split('T').first,
        'platforms': platforms,
        'genres': genres,
        'developer': developer,
        'publisher': publisher,
        'summary': summary,
        'source': source,
        'external_id': externalId,
        'psn_np_comm_id': psnNpCommId,
        'metacritic_score': metacriticScore,
      };

  Game copyWith({
    String? id,
    String? title,
    String? slug,
    String? coverUrl,
    String? backdropUrl,
    DateTime? releaseDate,
    List<String>? platforms,
    List<String>? genres,
    String? developer,
    String? publisher,
    String? summary,
    String? source,
    String? externalId,
    String? psnNpCommId,
    int? metacriticScore,
  }) {
    return Game(
      id: id ?? this.id,
      title: title ?? this.title,
      slug: slug ?? this.slug,
      coverUrl: coverUrl ?? this.coverUrl,
      backdropUrl: backdropUrl ?? this.backdropUrl,
      releaseDate: releaseDate ?? this.releaseDate,
      platforms: platforms ?? this.platforms,
      genres: genres ?? this.genres,
      developer: developer ?? this.developer,
      publisher: publisher ?? this.publisher,
      summary: summary ?? this.summary,
      source: source ?? this.source,
      externalId: externalId ?? this.externalId,
      psnNpCommId: psnNpCommId ?? this.psnNpCommId,
      metacriticScore: metacriticScore ?? this.metacriticScore,
    );
  }

  @override
  List<Object?> get props => [id, title, source, externalId, psnNpCommId];
}

enum TrophyType {
  platinum('platinum', 'Platinum'),
  gold('gold', 'Gold'),
  silver('silver', 'Silver'),
  bronze('bronze', 'Bronze');

  const TrophyType(this.value, this.label);
  final String value;
  final String label;

  static TrophyType fromString(String? raw) {
    return TrophyType.values.firstWhere(
      (e) => e.value == raw?.toLowerCase(),
      orElse: () => TrophyType.bronze,
    );
  }
}

class TrophyItem extends Equatable {
  const TrophyItem({
    required this.id,
    required this.gameId,
    required this.trophyType,
    required this.name,
    this.detail = '',
    this.iconUrl,
    this.rarityPercent,
    this.isHidden = false,
    this.earned = false,
    this.earnedAt,
    this.isPsnVerified = false,
    this.gameTitle,
    this.gameCoverUrl,
  });

  final String id;
  final String gameId;
  final TrophyType trophyType;
  final String name;
  final String detail;
  final String? iconUrl;
  final double? rarityPercent;
  final bool isHidden;
  final bool earned;
  final DateTime? earnedAt;
  final bool isPsnVerified;
  final String? gameTitle;
  final String? gameCoverUrl;

  bool get isRare => rarityPercent != null && rarityPercent! < 15.0;

  @override
  List<Object?> get props => [id, gameId, trophyType, name, earned];
}

class FeaturedTrophy extends Equatable {
  const FeaturedTrophy({
    required this.id,
    required this.userId,
    required this.gameTitle,
    required this.trophyName,
    this.gameId,
    this.trophyType = TrophyType.platinum,
    this.iconUrl,
    this.gameCoverUrl,
    this.rarityPercent,
    this.earnedAt,
    this.displayOrder = 0,
  });

  final String id;
  final String userId;
  final String? gameId;
  final String gameTitle;
  final String trophyName;
  final TrophyType trophyType;
  final String? iconUrl;
  final String? gameCoverUrl;
  final double? rarityPercent;
  final DateTime? earnedAt;
  final int displayOrder;

  factory FeaturedTrophy.fromJson(Map<String, dynamic> json) {
    return FeaturedTrophy(
      id: json['id']?.toString() ?? '',
      userId: json['user_id']?.toString() ?? '',
      gameId: json['game_id']?.toString(),
      gameTitle: json['game_title']?.toString() ?? '',
      trophyName: json['trophy_name']?.toString() ?? '',
      trophyType: TrophyType.fromString(json['trophy_type']?.toString()),
      iconUrl: json['icon_url']?.toString(),
      gameCoverUrl: json['game_cover_url']?.toString(),
      rarityPercent: (json['rarity_percent'] as num?)?.toDouble(),
      earnedAt: json['earned_at'] != null
          ? DateTime.tryParse(json['earned_at'].toString())
          : null,
      displayOrder: (json['display_order'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'user_id': userId,
        'game_id': gameId,
        'game_title': gameTitle,
        'trophy_name': trophyName,
        'trophy_type': trophyType.value,
        'icon_url': iconUrl,
        'game_cover_url': gameCoverUrl,
        'rarity_percent': rarityPercent,
        'earned_at': earnedAt?.toIso8601String(),
        'display_order': displayOrder,
      };

  @override
  List<Object?> get props => [id, userId, gameTitle, trophyName];
}
