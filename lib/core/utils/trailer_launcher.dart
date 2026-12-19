import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// Builds a legal, reliable YouTube search URL for a game's official PlayStation
/// trailer without hardcoding unverified/fake video IDs or using paid APIs.
Uri buildYouTubeTrailerSearchUri(String gameTitle) {
  final query = '${gameTitle.trim()} PlayStation official trailer';
  return Uri.https('www.youtube.com', '/results', {'search_query': query});
}

Future<void> openOfficialTrailer(
  BuildContext context,
  String gameTitle,
) async {
  final uri = buildYouTubeTrailerSearchUri(gameTitle);
  try {
    final launched = await launchUrl(
      uri,
      mode: LaunchMode.externalApplication,
    );
    if (!launched && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not open official trailer link.'),
        ),
      );
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open trailer: $e')),
      );
    }
  }
}
