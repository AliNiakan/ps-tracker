import 'package:equatable/equatable.dart';
import '../core/utils/date_formatters.dart';

enum PredictionStatus {
  open('open', 'Predictions Open'),
  metascoreAvailable('metascore_available', 'Metascore Available'),
  closed('closed', 'Predictions Closed');

  const PredictionStatus(this.value, this.label);
  final String value;
  final String label;

  static PredictionStatus fromString(String? raw) {
    return PredictionStatus.values.firstWhere(
      (s) => s.value == raw,
      orElse: () => PredictionStatus.open,
    );
  }
}

enum ReleaseDateKind {
  confirmed,
  window,
  tba,
}

/// An officially announced upcoming PlayStation game tracked for
/// community Metacritic critic score (0–100) predictions.
class UpcomingGame extends Equatable {
  const UpcomingGame({
    required this.id,
    required this.externalSource,
    required this.externalId,
    required this.title,
    this.coverUrl,
    this.backdropUrl,
    this.releaseDate,
    this.releaseWindow,
    this.isTba = false,
    this.platforms = const ['PS5'],
    this.developer,
    this.publisher,
    this.summary,
    this.officialUrl,
    this.predictionStatus = PredictionStatus.open,
    this.actualMetascore,
    this.scoreSource,
    this.scoreSourceUrl,
    this.scoreVerifiedAt,
    this.syncedAt,
  });

  final String id;
  final String externalSource;
  final String externalId;
  final String title;
  final String? coverUrl;
  final String? backdropUrl;
  final DateTime? releaseDate;
  final String? releaseWindow;
  final bool isTba;
  final List<String> platforms;
  final String? developer;
  final String? publisher;
  final String? summary;
  final String? officialUrl;
  final PredictionStatus predictionStatus;
  final int? actualMetascore;
  final String? scoreSource;
  final String? scoreSourceUrl;
  final DateTime? scoreVerifiedAt;
  final DateTime? syncedAt;

  ReleaseDateKind get releaseDateKind {
    if (isTba || (releaseDate == null && (releaseWindow?.isEmpty ?? true))) {
      return ReleaseDateKind.tba;
    }
    if (releaseDate != null) return ReleaseDateKind.confirmed;
    return ReleaseDateKind.window;
  }

  String get releaseDisplayLabel {
    switch (releaseDateKind) {
      case ReleaseDateKind.confirmed:
        return DateFormatters.shortDate(releaseDate);
      case ReleaseDateKind.window:
        return 'Window: ${releaseWindow!}';
      case ReleaseDateKind.tba:
        return 'TBA';
    }
  }

  /// Predictions stay open even after release date passes until a verified
  /// Metacritic critic score is recorded (or an admin manually closes them).
  bool get arePredictionsOpen =>
      predictionStatus == PredictionStatus.open && actualMetascore == null;

  factory UpcomingGame.fromJson(Map<String, dynamic> json) {
    final platformsRaw = json['platforms'] as List<dynamic>?;
    final platforms = platformsRaw
            ?.map((e) => e.toString())
            .where((p) => p.isNotEmpty)
            .toSet()
            .toList() ??
        const ['PS5'];

    final releaseDate = json['release_date'] != null
        ? DateTime.tryParse(json['release_date'].toString())
        : null;
    final window = json['release_window']?.toString().trim();

    return UpcomingGame(
      id: json['id']?.toString() ?? '',
      externalSource: json['external_source']?.toString() ?? 'rawg',
      externalId: json['external_id']?.toString() ?? '',
      title: json['title']?.toString() ?? 'Untitled',
      coverUrl: json['cover_url']?.toString(),
      backdropUrl: json['backdrop_url']?.toString(),
      releaseDate: releaseDate,
      releaseWindow: (window?.isNotEmpty ?? false) ? window : null,
      isTba: json['is_tba'] == true ||
          (releaseDate == null && (window?.isEmpty ?? true)),
      platforms: platforms.isEmpty ? const ['PS5'] : platforms,
      developer: json['developer']?.toString(),
      publisher: json['publisher']?.toString(),
      summary: json['summary']?.toString(),
      officialUrl: json['official_url']?.toString(),
      predictionStatus:
          PredictionStatus.fromString(json['prediction_status']?.toString()),
      actualMetascore: (json['actual_metascore'] as num?)?.toInt(),
      scoreSource: json['score_source']?.toString(),
      scoreSourceUrl: json['score_source_url']?.toString(),
      scoreVerifiedAt: json['score_verified_at'] != null
          ? DateTime.tryParse(json['score_verified_at'].toString())
          : null,
      syncedAt: json['synced_at'] != null
          ? DateTime.tryParse(json['synced_at'].toString())
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
        'external_source': externalSource,
        'external_id': externalId,
        'title': title,
        'cover_url': coverUrl,
        'backdrop_url': backdropUrl,
        'release_date': releaseDate?.toIso8601String().split('T').first,
        'release_window': releaseWindow,
        'is_tba': isTba,
        'platforms': platforms,
        'developer': developer,
        'publisher': publisher,
        'summary': summary,
        'official_url': officialUrl,
        'prediction_status': predictionStatus.value,
        'actual_metascore': actualMetascore,
        'score_source': scoreSource,
        'score_source_url': scoreSourceUrl,
      };

  @override
  List<Object?> get props => [
        id,
        externalSource,
        externalId,
        title,
        releaseDate,
        releaseWindow,
        isTba,
        predictionStatus,
        actualMetascore,
      ];
}
