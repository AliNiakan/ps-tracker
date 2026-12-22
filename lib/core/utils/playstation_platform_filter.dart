/// Strict PlayStation platform mapper & verifier used across Discover and
/// Upcoming Games so PC-only, Xbox-only, Nintendo-only, or unknown titles
/// are never shown or mislabeled as PlayStation games.
class PlayStationPlatformFilter {
  PlayStationPlatformFilter._();

  /// Official RAWG numeric platform IDs for PlayStation consoles.
  static const Map<int, String> rawgPlatformIdMap = {
    187: 'PS5',
    18: 'PS4',
    16: 'PS3',
    15: 'PS2',
    27: 'PS1',
    19: 'PS Vita',
    17: 'PSP',
  };

  /// Comma-separated RAWG `platforms` query parameter covering PS5/PS4/PS3/PS2/PS1/Vita/PSP.
  static const String rawgPlatformsQueryParam = '187,18,16,15,27,19,17';

  /// Canonical display order for PlayStation platforms.
  static const List<String> _displayOrder = [
    'PS5',
    'PS4',
    'PS3',
    'PS2',
    'PS1',
    'PS Vita',
    'PSP',
  ];

  /// Maps a single platform ID/slug/name to a canonical PlayStation label,
  /// or returns `null` if it is non-PlayStation or unknown.
  static String? mapPlatform({
    int? id,
    String? slug,
    String? name,
  }) {
    if (id != null && rawgPlatformIdMap.containsKey(id)) {
      return rawgPlatformIdMap[id];
    }

    final candidates = <String>[
      if (slug != null && slug.trim().isNotEmpty) slug.trim().toLowerCase(),
      if (name != null && name.trim().isNotEmpty) name.trim().toLowerCase(),
    ];

    for (final raw in candidates) {
      final normalized = raw.replaceAll(RegExp(r'[-_]+'), ' ').trim();
      if (normalized == 'playstation 5' || normalized == 'ps5') return 'PS5';
      if (normalized == 'playstation 4' || normalized == 'ps4') return 'PS4';
      if (normalized == 'playstation 3' || normalized == 'ps3') return 'PS3';
      if (normalized == 'playstation 2' || normalized == 'ps2') return 'PS2';
      if (normalized == 'playstation' ||
          normalized == 'playstation 1' ||
          normalized == 'ps1' ||
          normalized == 'psx' ||
          normalized == 'psone') {
        return 'PS1';
      }
      if (normalized == 'ps vita' ||
          normalized == 'psvita' ||
          normalized == 'playstation vita') {
        return 'PS Vita';
      }
      if (normalized == 'psp' ||
          normalized == 'playstation portable') {
        return 'PSP';
      }
    }

    return null;
  }

  /// Extracts verified PlayStation platforms from a RAWG `platforms` JSON array.
  /// Returns an empty list if none are verified PlayStation platforms or if
  /// platform metadata is missing.
  static List<String> extractFromRawg(dynamic rawPlatforms) {
    if (rawPlatforms is! List) return const [];
    final found = <String>{};

    for (final entry in rawPlatforms) {
      if (entry is Map) {
        final nested = entry['platform'];
        if (nested is Map) {
          final idRaw = nested['id'];
          final id = idRaw is num ? idRaw.toInt() : int.tryParse('$idRaw');
          final mapped = mapPlatform(
            id: id,
            slug: nested['slug']?.toString(),
            name: nested['name']?.toString(),
          );
          if (mapped != null) found.add(mapped);
          continue;
        }
        // Also support flat `{id, slug, name}` maps.
        final idRaw = entry['id'];
        final id = idRaw is num ? idRaw.toInt() : int.tryParse('$idRaw');
        final mapped = mapPlatform(
          id: id,
          slug: entry['slug']?.toString(),
          name: entry['name']?.toString(),
        );
        if (mapped != null) found.add(mapped);
      } else if (entry is String) {
        final mapped = mapPlatform(name: entry);
        if (mapped != null) found.add(mapped);
      }
    }

    if (found.isEmpty) return const [];
    return _displayOrder.where(found.contains).toList();
  }

  /// Extracts verified PlayStation platforms from a plain list of platform strings
  /// (e.g. cached database rows or curated metadata).
  static List<String> extractFromLabels(Iterable<String>? labels) {
    if (labels == null) return const [];
    final found = <String>{};
    for (final label in labels) {
      final mapped = mapPlatform(name: label);
      if (mapped != null) found.add(mapped);
    }
    if (found.isEmpty) return const [];
    return _displayOrder.where(found.contains).toList();
  }

  static bool hasPlayStationPlatform(Iterable<String>? labels) =>
      extractFromLabels(labels).isNotEmpty;
}
