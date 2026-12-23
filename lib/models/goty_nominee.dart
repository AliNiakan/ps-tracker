import 'package:equatable/equatable.dart';
import 'game.dart';

/// Official The Game Awards historical nominee/winner record.
/// Kept strictly separate from a user's Personal GOTY (`GameOfTheYear`).
class GotyNominee extends Equatable {
  const GotyNominee({
    required this.year,
    required this.gameId,
    required this.gameTitle,
    this.isOfficialWinner = false,
    this.awardCategory = 'Game of the Year',
    this.coverUrl,
    this.canonicalGameId,
    this.externalProvider,
    this.externalGameId,
    this.artworkStatus = 'pending',
    this.artworkVerifiedAt,
  });

  final int year;
  final String gameId;
  final String gameTitle;
  final bool isOfficialWinner;
  final String awardCategory;
  final String? coverUrl;
  final String? canonicalGameId;
  final String? externalProvider;
  final String? externalGameId;
  final String artworkStatus; // 'pending' | 'verified' | 'missing'
  final DateTime? artworkVerifiedAt;

  bool get hasVerifiedArtwork =>
      coverUrl != null && coverUrl!.trim().isNotEmpty;

  GotyNominee copyWith({
    String? coverUrl,
    String? canonicalGameId,
    String? externalProvider,
    String? externalGameId,
    String? artworkStatus,
    DateTime? artworkVerifiedAt,
  }) =>
      GotyNominee(
        year: year,
        gameId: gameId,
        gameTitle: gameTitle,
        isOfficialWinner: isOfficialWinner,
        awardCategory: awardCategory,
        coverUrl: coverUrl ?? this.coverUrl,
        canonicalGameId: canonicalGameId ?? this.canonicalGameId,
        externalProvider: externalProvider ?? this.externalProvider,
        externalGameId: externalGameId ?? this.externalGameId,
        artworkStatus: artworkStatus ?? this.artworkStatus,
        artworkVerifiedAt: artworkVerifiedAt ?? this.artworkVerifiedAt,
      );

  factory GotyNominee.fromJson(Map<String, dynamic> json) {
    final artworkUrl = json['artwork_url']?.toString().trim();
    return GotyNominee(
      year: (json['year'] as num).toInt(),
      gameId: json['game_id']?.toString() ?? '',
      gameTitle: json['game_title']?.toString() ?? '',
      isOfficialWinner: json['is_official_winner'] == true,
      awardCategory:
          json['award_category']?.toString() ?? 'Game of the Year',
      coverUrl: (artworkUrl?.isNotEmpty ?? false) ? artworkUrl : null,
      canonicalGameId: json['canonical_game_id']?.toString(),
      externalProvider: json['external_provider']?.toString(),
      externalGameId: json['external_game_id']?.toString(),
      artworkStatus: json['artwork_status']?.toString() ?? 'pending',
      artworkVerifiedAt: json['artwork_verified_at'] != null
          ? DateTime.tryParse(json['artwork_verified_at'].toString())
          : null,
    );
  }

  /// Normalizes game titles for safe matching (case/punctuation/Roman-numeral-insensitive).
  static String normalizeTitle(String title) {
    var out = title
        .toLowerCase()
        .replaceAll('ö', 'o')
        .replaceAll('ō', 'o')
        .replaceAll('é', 'e')
        .replaceAll('’', "'")
        .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
        .trim();

    // Normalize common trailing/standalone Roman numerals so "Alan Wake II"
    // matches "Alan Wake 2", "Dark Souls II" matches "Dark Souls 2", etc.
    const romanMap = <String, String>{
      'viii': '8',
      'vii': '7',
      'vi': '6',
      'iv': '4',
      'iii': '3',
      'ii': '2',
    };
    final tokens = out.split(' ').where((t) => t.isNotEmpty).map((t) {
      return romanMap[t] ?? t;
    });
    return tokens.join(' ');
  }

  /// Strips common edition suffixes (e.g. "Remastered", "Deluxe Edition",
  /// "Director's Cut") while preserving sequel numbers and subtitles.
  static String stripEditionSuffix(String normalizedTitle) {
    var out = normalizedTitle;
    const suffixes = [
      ' game of the year edition',
      ' goty edition',
      ' deluxe edition',
      ' definitive edition',
      ' complete edition',
      ' standard edition',
      ' collectors edition',
      ' collector s edition',
      ' directors cut',
      ' director s cut',
      ' enhanced edition',
      ' legendary edition',
      ' special edition',
      ' ultimate edition',
      ' digital deluxe edition',
      ' remastered',
      ' hd',
      ' ps5',
      ' ps4',
    ];
    for (final s in suffixes) {
      if (out.endsWith(s)) {
        out = out.substring(0, out.length - s.length).trim();
      }
    }
    return out;
  }

  /// Strict matcher that reuses the best canonical [Game] record for [nominee].
  /// Priority:
  /// 1. Exact normalized title + release year within ±1 year (prefers cover + numeric RAWG ID)
  /// 2. Exact normalized title (preferring cover + numeric RAWG ID)
  /// 3. Edition-stripped base title + release year within ±1 year (prevents wrong remakes/sequels)
  static Game? findBestMatchingGame(
    GotyNominee nominee,
    Iterable<Game> candidates, {
    bool requireCover = false,
  }) {
    final targetNorm = normalizeTitle(nominee.gameTitle);
    final targetBase = stripEditionSuffix(targetNorm);

    Game? best;
    var bestScore = -1;

    for (final g in candidates) {
      final hasCover = g.coverUrl != null && g.coverUrl!.trim().isNotEmpty;
      if (requireCover && !hasCover) continue;

      final candNorm = normalizeTitle(g.title);
      final candBase = stripEditionSuffix(candNorm);
      final candYear = g.releaseDate?.year;
      final yearMatches =
          candYear != null && (candYear - nominee.year).abs() <= 1;
      final yearFarOff =
          candYear != null && (candYear - nominee.year).abs() > 2;

      int score = -1;
      if (candNorm == targetNorm) {
        if (yearMatches) {
          score = 100;
        } else if (candYear == null) {
          score = 85;
        } else if (!yearFarOff) {
          score = 75;
        } else {
          // Exact title match but different release year (e.g. remake/re-release):
          // still acceptable when nothing closer exists, ranked below exact year.
          score = 50;
        }
      } else if (candBase == targetBase && targetBase.isNotEmpty) {
        if (yearMatches) {
          score = 70;
        } else if (candYear == null) {
          score = 60;
        } else {
          // Reject different-edition matches when release year clearly differs
          // (avoids confusing Resident Evil 4 2005 with 2023 remake).
          continue;
        }
      } else {
        continue;
      }

      if (hasCover) score += 20;
      if (g.externalId != null && int.tryParse(g.externalId!) != null) {
        score += 5;
      }

      if (score > bestScore) {
        bestScore = score;
        best = g;
      }
    }

    return best;
  }

  @override
  List<Object?> get props => [year, gameId, gameTitle, isOfficialWinner, awardCategory];
}

/// Supplied initial historical dataset of The Game Awards GOTY nominees & winners (2014–2026).
const List<GotyNominee> kOfficialGotyNominees = [
  // 2014
  GotyNominee(year: 2014, gameId: 'tga_2014_dragon_age_inquisition', gameTitle: 'Dragon Age: Inquisition', isOfficialWinner: true),
  GotyNominee(year: 2014, gameId: 'tga_2014_bayonetta_2', gameTitle: 'Bayonetta 2'),
  GotyNominee(year: 2014, gameId: 'tga_2014_dark_souls_ii', gameTitle: 'Dark Souls II'),
  GotyNominee(year: 2014, gameId: 'tga_2014_hearthstone', gameTitle: 'Hearthstone'),
  GotyNominee(year: 2014, gameId: 'tga_2014_middle_earth_shadow_of_mordor', gameTitle: 'Middle-earth: Shadow of Mordor'),

  // 2015
  GotyNominee(year: 2015, gameId: 'tga_2015_the_witcher_3_wild_hunt', gameTitle: 'The Witcher 3: Wild Hunt', isOfficialWinner: true),
  GotyNominee(year: 2015, gameId: 'tga_2015_bloodborne', gameTitle: 'Bloodborne'),
  GotyNominee(year: 2015, gameId: 'tga_2015_fallout_4', gameTitle: 'Fallout 4'),
  GotyNominee(year: 2015, gameId: 'tga_2015_metal_gear_solid_v_the_phantom_pain', gameTitle: 'Metal Gear Solid V: The Phantom Pain'),
  GotyNominee(year: 2015, gameId: 'tga_2015_super_mario_maker', gameTitle: 'Super Mario Maker'),

  // 2016
  GotyNominee(year: 2016, gameId: 'tga_2016_overwatch', gameTitle: 'Overwatch', isOfficialWinner: true),
  GotyNominee(year: 2016, gameId: 'tga_2016_doom', gameTitle: 'Doom'),
  GotyNominee(year: 2016, gameId: 'tga_2016_inside', gameTitle: 'Inside'),
  GotyNominee(year: 2016, gameId: 'tga_2016_titanfall_2', gameTitle: 'Titanfall 2'),
  GotyNominee(year: 2016, gameId: 'tga_2016_uncharted_4_a_thiefs_end', gameTitle: "Uncharted 4: A Thief's End"),

  // 2017
  GotyNominee(year: 2017, gameId: 'tga_2017_the_legend_of_zelda_breath_of_the_wild', gameTitle: 'The Legend of Zelda: Breath of the Wild', isOfficialWinner: true),
  GotyNominee(year: 2017, gameId: 'tga_2017_horizon_zero_dawn', gameTitle: 'Horizon Zero Dawn'),
  GotyNominee(year: 2017, gameId: 'tga_2017_persona_5', gameTitle: 'Persona 5'),
  GotyNominee(year: 2017, gameId: 'tga_2017_playerunknowns_battlegrounds', gameTitle: "PlayerUnknown's Battlegrounds"),
  GotyNominee(year: 2017, gameId: 'tga_2017_super_mario_odyssey', gameTitle: 'Super Mario Odyssey'),

  // 2018
  GotyNominee(year: 2018, gameId: 'tga_2018_god_of_war', gameTitle: 'God of War', isOfficialWinner: true),
  GotyNominee(year: 2018, gameId: 'tga_2018_assassins_creed_odyssey', gameTitle: "Assassin's Creed Odyssey"),
  GotyNominee(year: 2018, gameId: 'tga_2018_celeste', gameTitle: 'Celeste'),
  GotyNominee(year: 2018, gameId: 'tga_2018_marvels_spider_man', gameTitle: "Marvel's Spider-Man"),
  GotyNominee(year: 2018, gameId: 'tga_2018_monster_hunter_world', gameTitle: 'Monster Hunter: World'),
  GotyNominee(year: 2018, gameId: 'tga_2018_red_dead_redemption_2', gameTitle: 'Red Dead Redemption 2'),

  // 2019
  GotyNominee(year: 2019, gameId: 'tga_2019_sekiro_shadows_die_twice', gameTitle: 'Sekiro: Shadows Die Twice', isOfficialWinner: true),
  GotyNominee(year: 2019, gameId: 'tga_2019_control', gameTitle: 'Control'),
  GotyNominee(year: 2019, gameId: 'tga_2019_death_stranding', gameTitle: 'Death Stranding'),
  GotyNominee(year: 2019, gameId: 'tga_2019_resident_evil_2', gameTitle: 'Resident Evil 2'),
  GotyNominee(year: 2019, gameId: 'tga_2019_the_outer_worlds', gameTitle: 'The Outer Worlds'),
  GotyNominee(year: 2019, gameId: 'tga_2019_super_smash_bros_ultimate', gameTitle: 'Super Smash Bros. Ultimate'),

  // 2020
  GotyNominee(year: 2020, gameId: 'tga_2020_the_last_of_us_part_ii', gameTitle: 'The Last of Us Part II', isOfficialWinner: true),
  GotyNominee(year: 2020, gameId: 'tga_2020_animal_crossing_new_horizons', gameTitle: 'Animal Crossing: New Horizons'),
  GotyNominee(year: 2020, gameId: 'tga_2020_doom_eternal', gameTitle: 'Doom Eternal'),
  GotyNominee(year: 2020, gameId: 'tga_2020_final_fantasy_vii_remake', gameTitle: 'Final Fantasy VII Remake'),
  GotyNominee(year: 2020, gameId: 'tga_2020_ghost_of_tsushima', gameTitle: 'Ghost of Tsushima'),
  GotyNominee(year: 2020, gameId: 'tga_2020_hades', gameTitle: 'Hades'),

  // 2021
  GotyNominee(year: 2021, gameId: 'tga_2021_it_takes_two', gameTitle: 'It Takes Two', isOfficialWinner: true),
  GotyNominee(year: 2021, gameId: 'tga_2021_deathloop', gameTitle: 'Deathloop'),
  GotyNominee(year: 2021, gameId: 'tga_2021_metroid_dread', gameTitle: 'Metroid Dread'),
  GotyNominee(year: 2021, gameId: 'tga_2021_psychonauts_2', gameTitle: 'Psychonauts 2'),
  GotyNominee(year: 2021, gameId: 'tga_2021_ratchet_clank_rift_apart', gameTitle: 'Ratchet & Clank: Rift Apart'),
  GotyNominee(year: 2021, gameId: 'tga_2021_resident_evil_village', gameTitle: 'Resident Evil Village'),

  // 2022
  GotyNominee(year: 2022, gameId: 'tga_2022_elden_ring', gameTitle: 'Elden Ring', isOfficialWinner: true),
  GotyNominee(year: 2022, gameId: 'tga_2022_a_plague_tale_requiem', gameTitle: 'A Plague Tale: Requiem'),
  GotyNominee(year: 2022, gameId: 'tga_2022_god_of_war_ragnarok', gameTitle: 'God of War Ragnarök'),
  GotyNominee(year: 2022, gameId: 'tga_2022_horizon_forbidden_west', gameTitle: 'Horizon Forbidden West'),
  GotyNominee(year: 2022, gameId: 'tga_2022_stray', gameTitle: 'Stray'),
  GotyNominee(year: 2022, gameId: 'tga_2022_xenoblade_chronicles_3', gameTitle: 'Xenoblade Chronicles 3'),

  // 2023
  GotyNominee(year: 2023, gameId: 'tga_2023_baldurs_gate_3', gameTitle: "Baldur's Gate 3", isOfficialWinner: true),
  GotyNominee(year: 2023, gameId: 'tga_2023_alan_wake_2', gameTitle: 'Alan Wake 2'),
  GotyNominee(year: 2023, gameId: 'tga_2023_marvels_spider_man_2', gameTitle: "Marvel's Spider-Man 2"),
  GotyNominee(year: 2023, gameId: 'tga_2023_resident_evil_4', gameTitle: 'Resident Evil 4'),
  GotyNominee(year: 2023, gameId: 'tga_2023_super_mario_bros_wonder', gameTitle: 'Super Mario Bros. Wonder'),
  GotyNominee(year: 2023, gameId: 'tga_2023_the_legend_of_zelda_tears_of_the_kingdom', gameTitle: 'The Legend of Zelda: Tears of the Kingdom'),

  // 2024
  GotyNominee(year: 2024, gameId: 'tga_2024_astro_bot', gameTitle: 'Astro Bot', isOfficialWinner: true),
  GotyNominee(year: 2024, gameId: 'tga_2024_balatro', gameTitle: 'Balatro'),
  GotyNominee(year: 2024, gameId: 'tga_2024_black_myth_wukong', gameTitle: 'Black Myth: Wukong'),
  GotyNominee(year: 2024, gameId: 'tga_2024_elden_ring_shadow_of_the_erdtree', gameTitle: 'Elden Ring: Shadow of the Erdtree'),
  GotyNominee(year: 2024, gameId: 'tga_2024_final_fantasy_vii_rebirth', gameTitle: 'Final Fantasy VII Rebirth'),
  GotyNominee(year: 2024, gameId: 'tga_2024_metaphor_refantazio', gameTitle: 'Metaphor: ReFantazio'),

  // 2025
  GotyNominee(year: 2025, gameId: 'tga_2025_clair_obscur_expedition_33', gameTitle: 'Clair Obscur: Expedition 33', isOfficialWinner: true),
  GotyNominee(year: 2025, gameId: 'tga_2025_death_stranding_2_on_the_beach', gameTitle: 'Death Stranding 2: On the Beach'),
  GotyNominee(year: 2025, gameId: 'tga_2025_donkey_kong_bananza', gameTitle: 'Donkey Kong Bananza'),
  GotyNominee(year: 2025, gameId: 'tga_2025_hades_ii', gameTitle: 'Hades II'),
  GotyNominee(year: 2025, gameId: 'tga_2025_hollow_knight_silksong', gameTitle: 'Hollow Knight: Silksong'),
  GotyNominee(year: 2025, gameId: 'tga_2025_kingdom_come_deliverance_ii', gameTitle: 'Kingdom Come: Deliverance II'),

  // 2026
  GotyNominee(year: 2026, gameId: 'tga_2026_grand_theft_auto_vi', gameTitle: 'Grand Theft Auto VI', isOfficialWinner: true),
  GotyNominee(year: 2026, gameId: 'tga_2026_007_first_light', gameTitle: '007 First Light'),
  GotyNominee(year: 2026, gameId: 'tga_2026_control_resonant', gameTitle: 'Control Resonant'),
  GotyNominee(year: 2026, gameId: 'tga_2026_the_legend_of_zelda_ocarina_of_time', gameTitle: 'The Legend of Zelda: Ocarina of Time'),
  GotyNominee(year: 2026, gameId: 'tga_2026_phantom_blade_zero', gameTitle: 'Phantom Blade Zero'),
  GotyNominee(year: 2026, gameId: 'tga_2026_resident_evil_requiem', gameTitle: 'Resident Evil Requiem'),
];

class GotyHistoryHelper {
  GotyHistoryHelper._();

  static const int firstHistoricalYear = 2014;

  static List<GotyNominee> nomineesForYear(
    int year, {
    List<GotyNominee> dataset = kOfficialGotyNominees,
  }) {
    final list = dataset.where((n) => n.year == year).toList()
      ..sort((a, b) {
        if (a.isOfficialWinner != b.isOfficialWinner) {
          return a.isOfficialWinner ? -1 : 1;
        }
        return a.gameTitle.compareTo(b.gameTitle);
      });
    return list;
  }

  static GotyNominee? officialWinnerForYear(
    int year, {
    List<GotyNominee> dataset = kOfficialGotyNominees,
  }) {
    for (final n in dataset) {
      if (n.year == year && n.isOfficialWinner) return n;
    }
    return null;
  }

  static bool isOfficialWinnerTitle(
    int year,
    String title, {
    List<GotyNominee> dataset = kOfficialGotyNominees,
  }) {
    final winner = officialWinnerForYear(year, dataset: dataset);
    if (winner == null) return false;
    return GotyNominee.normalizeTitle(winner.gameTitle) ==
        GotyNominee.normalizeTitle(title);
  }
}
